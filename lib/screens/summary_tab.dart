import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../logic/finance.dart';
import '../logic/money.dart';
import '../models/models.dart';
import '../widgets/common.dart';
import 'dialogs.dart';
import 'fund_screen.dart';
import 'goals.dart';
import '../theme.dart';
import 'movements_tab.dart' show openCategoryDetail;

part 'summary_layouts.dart';

class SummaryTab extends StatelessWidget {
  const SummaryTab({super.key});

  @override
  Widget build(BuildContext context) {
    final s = HouseholdScope.of(context);
    final summary = s.summary;
    final budgets = budgetStatuses(s.budgets, summary);
    // Monedas con algún dato este mes; la principal siempre primero.
    final used = <Currency>{
      s.mainCurrency,
      ...summary.sharedTotal.keys,
      ...summary.income.keys,
      ...summary.personal.keys,
    };
    return Column(
      children: [
        const MonthHeader(),
        Expanded(
          child: MonthSwiper(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
              children: [
                if (s.household?.wipe != null) WipeBanner(s),
                if (s.settlementsToConfirm.isNotEmpty || s.mySettlementsWaiting.isNotEmpty)
                  _SettlementsInbox(s),
                if (s.deleteRequestsToAnswer.isNotEmpty || s.myDeleteRequests.isNotEmpty)
                  _DeleteRequestsInbox(s),
                // La parte de arriba cambia según el diseño elegido en Ajustes.
                ..._layoutBody(context, s, summary, used),
                if (summary.sharedTotal.isEmpty)
                  const SectionCard(
                    title: 'Gastos compartidos',
                    children: [
                      Text('Todavía no hay gastos este mes. Tocá "Gasto" para cargar el primero.'),
                    ],
                  ),
                if (budgets.isNotEmpty) _BudgetsCard(budgets),
                // En el mosaico la evolución ya está en un bloque.
                if (Look.of(context).layout != LookLayout.mosaico) _EvolutionCard(s),
                if (s.goals.isNotEmpty) _GoalsCard(s),
                if (s.fxEnabled) _FxCard(s),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Aviso del pedido de borrado de datos, con las acciones de cada parte.
class WipeBanner extends StatelessWidget {
  const WipeBanner(this.s, {super.key});
  final HouseholdState s;

  @override
  Widget build(BuildContext context) {
    final w = s.household!.wipe!;
    final scheme = Theme.of(context).colorScheme;
    final mine = w.requestedBy == s.me;
    final what = w.scope == WipeScope.all
        ? 'todos los datos del hogar'
        : 'los gastos, ingresos y pagos del hogar';
    return SectionCard(
      color: scheme.errorContainer,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.delete_sweep_outlined, color: scheme.onErrorContainer),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                w.approved
                    ? 'Borrando $what…'
                    : mine
                    ? 'Pediste borrar $what. Falta que ${s.partner?.name ?? 'tu pareja'} lo acepte.'
                    : '${s.nameOf(w.requestedBy)} pidió borrar $what. Si aceptás, no se puede deshacer.',
                style: TextStyle(color: scheme.onErrorContainer),
              ),
            ),
          ],
        ),
        if (!w.approved) ...[
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () => guard(context, s.cancelWipe()),
                child: Text(mine ? 'Cancelar pedido' : 'Rechazar'),
              ),
              if (!mine) ...[
                const SizedBox(width: 8),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: scheme.error,
                    foregroundColor: scheme.onError,
                  ),
                  onPressed: () => guard(context, s.approveWipe()),
                  child: const Text('Aceptar y borrar'),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard(this.s);
  final HouseholdState s;

  @override
  Widget build(BuildContext context) {
    final debts = <(Currency, Debt)>[];
    s.balances.forEach((c, net) {
      final d = debtFor(net);
      if (d != null && d.amount > 0) debts.add((c, d));
    });
    final scheme = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final on = scheme.onPrimaryContainer;
    return SectionCard(
      color: scheme.primaryContainer,
      children: [
        const SizedBox(height: 4),
        Text('Saldo entre ustedes', style: t.labelLarge?.copyWith(color: on)),
        const SizedBox(height: 8),
        if (s.partner == null)
          Text(
            'Invitá a tu pareja desde Ajustes para empezar a compartir gastos.',
            style: t.bodyLarge?.copyWith(color: on),
          )
        else if (debts.isEmpty)
          Row(
            children: [
              Icon(Icons.check_circle_outline, color: on, size: 32),
              const SizedBox(width: 12),
              Text('Están a mano', style: t.headlineSmall?.copyWith(color: on)),
            ],
          )
        else
          for (final (c, d) in debts)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          d.from == s.me
                              ? 'Le debés a ${s.nameOf(d.to)}'
                              : '${s.nameOf(d.from)} te debe',
                          style: t.bodyMedium?.copyWith(color: on),
                        ),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            formatMoney(d.amount, c),
                            style: t.headlineMedium?.copyWith(
                              color: on,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.tonalIcon(
                    icon: const Icon(Icons.handshake_outlined),
                    label: const Text('Saldar'),
                    onPressed: () => showSettlementDialog(context, d, c),
                  ),
                ],
              ),
            ),
        for (final x in s.settlements)
          if (x.isPending)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  Icon(Icons.hourglass_top, size: 16, color: on),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Pago de ${formatMoney(x.amount, x.currency, compact: true)} sin confirmar: '
                      'todavía no cuenta.',
                      style: t.bodySmall?.copyWith(color: on),
                    ),
                  ),
                ],
              ),
            ),
        const SizedBox(height: 4),
        Text(
          'Cuenta cuotas y gastos fijos hasta hoy.',
          style: t.bodySmall?.copyWith(color: on.withValues(alpha: 0.8)),
        ),
      ],
    );
  }
}

/// Pagos entre ustedes que esperan una respuesta: los que tengo que
/// confirmar y los que registré yo y todavía no se confirmaron.
class _SettlementsInbox extends StatelessWidget {
  const _SettlementsInbox(this.s);
  final HouseholdState s;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final on = scheme.onTertiaryContainer;
    final partner = s.partner?.name ?? 'Tu pareja';
    return SectionCard(
      color: scheme.tertiaryContainer,
      children: [
        Row(
          children: [
            Icon(Icons.notifications_active_outlined, color: on),
            const SizedBox(width: 12),
            Expanded(
              child: Text('Pagos entre ustedes', style: t.titleMedium?.copyWith(color: on)),
            ),
          ],
        ),
        for (final x in s.settlementsToConfirm) ...[
          const SizedBox(height: 12),
          Text(s.settlementQuestion(x), style: t.bodyLarge?.copyWith(color: on)),
          Text(
            'Registrado el ${formatDate(x.date)}. Hasta que lo confirmes no cuenta para el saldo.',
            style: t.bodySmall?.copyWith(color: on),
          ),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            runSpacing: 4,
            children: [
              TextButton(
                onPressed: () => guard(context, s.answerSettlement(x, confirmed: false)),
                child: Text(x.createdBy == x.from ? 'No lo recibí' : 'No es correcto'),
              ),
              FilledButton.icon(
                icon: const Icon(Icons.check),
                label: Text(x.createdBy == x.from ? 'Sí, lo recibí' : 'Confirmar'),
                onPressed: () => guard(context, s.answerSettlement(x, confirmed: true)),
              ),
            ],
          ),
        ],
        for (final x in s.mySettlementsWaiting) ...[
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(x.isRejected ? Icons.block : Icons.hourglass_top, size: 20, color: on),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  x.isRejected
                      ? '$partner no confirmó el pago de ${formatMoney(x.amount, x.currency, compact: true)}.'
                      : 'Esperando que $partner confirme el pago de ${formatMoney(x.amount, x.currency, compact: true)}.',
                  style: t.bodyMedium?.copyWith(color: on),
                ),
              ),
            ],
          ),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            children: [
              TextButton(
                onPressed: () => guard(context, s.cancelSettlement(x)),
                child: Text(x.isRejected ? 'Borrar' : 'Cancelar'),
              ),
              if (x.isRejected)
                TextButton(
                  onPressed: () => guard(context, s.resendSettlement(x)),
                  child: const Text('Volver a enviar'),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Pedidos para borrar gastos que pagó la otra persona.
class _DeleteRequestsInbox extends StatelessWidget {
  const _DeleteRequestsInbox(this.s);
  final HouseholdState s;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final on = scheme.onTertiaryContainer;
    return SectionCard(
      color: scheme.tertiaryContainer,
      children: [
        Row(
          children: [
            Icon(Icons.delete_sweep_outlined, color: on),
            const SizedBox(width: 12),
            Expanded(
              child: Text('Pedidos para borrar', style: t.titleMedium?.copyWith(color: on)),
            ),
          ],
        ),
        for (final e in [...s.deleteRequestsToAnswer, ...s.myDeleteRequests]) ...[
          const SizedBox(height: 12),
          DeleteRequestNotice(e, color: on),
        ],
      ],
    );
  }
}

/// Ingresos, gastos y lo que le queda a cada uno en el mes, como una tabla:
/// una columna por persona y, con pareja, una de total.
class _PeopleCard extends StatelessWidget {
  const _PeopleCard(this.s, this.summary, this.c, {this.embedded = false});
  final HouseholdState s;

  /// Solo la tabla, sin la tarjeta (para ponerla dentro de otra).
  final bool embedded;
  final MonthSummary summary;
  final Currency c;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final income = summary.income[c] ?? const {};
    final share = summary.shareOfShared[c] ?? const {};
    final personal = summary.personal[c] ?? const {};
    final hasIncome = income.values.any((v) => v > 0);
    final split = s.proportional(c);
    final ids = s.memberIds;
    final withTotal = ids.length > 1;

    int inc(String id) => income[id] ?? 0;
    // Lo que cada uno puso en el fondo común este mes (sale de su bolsillo).
    final fundPut = s.fundEnabled ? s.fundStatusFor(c).putBy : const <String, int>{};
    final showFund = s.fundEnabled && fundPut.values.any((v) => v != 0);
    int spent(String id) => (share[id] ?? 0) + (personal[id] ?? 0) + (fundPut[id] ?? 0);
    int left(String id) => inc(id) - spent(id);
    int sum(int Function(String) f) => ids.fold(0, (a, id) => a + f(id));
    // El símbolo de la moneda va una sola vez, en el encabezado, para que
    // los números entren en la pantalla del celular.
    String money(int v) => formatMoney(
      v,
      c,
      compact: true,
    ).replaceFirst('${c.symbol} ', '').replaceFirst(c.symbol, '');
    String pct(int part, int whole) =>
        whole <= 0 ? '—' : formatPercent((part * 100 / whole).roundToDouble());

    // Se achican solo si no entran (las etiquetas largas van en dos líneas).
    Widget cell(String text, {TextStyle? style, bool end = true, Color? color}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
      child: end
          ? FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(text, style: (style ?? t.bodyMedium)?.copyWith(color: color)),
            )
          : FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(text, style: (style ?? t.bodyMedium)?.copyWith(color: color)),
            ),
    );

    var stripe = false;
    TableRow row(
      String label,
      String Function(String id) value, {
      String? total,
      bool strong = false,
      Color? Function(String id)? color,
      bool topLine = false,
    }) {
      stripe = !stripe;
      final style = strong ? t.titleSmall : t.bodyMedium;
      return TableRow(
        decoration: BoxDecoration(
          color: stripe ? null : scheme.surfaceContainerHighest.withValues(alpha: 0.45),
          border: topLine ? Border(top: BorderSide(color: scheme.outlineVariant)) : null,
        ),
        children: [
          cell(label, end: false, style: style),
          for (final id in ids) cell(value(id), style: style, color: color?.call(id)),
          if (withTotal) cell(total ?? '', style: style?.copyWith(fontWeight: FontWeight.w700)),
        ],
      );
    }

    Color? negative(int v) => v < 0 ? scheme.error : null;

    final multi = s.currencies.length > 1 || c != s.mainCurrency;
    final children = <Widget>[
      ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(color: scheme.outlineVariant),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Table(
            columnWidths: {
              0: const FlexColumnWidth(1.25),
              for (var i = 1; i <= ids.length + (withTotal ? 1 : 0); i++)
                i: const FlexColumnWidth(1),
            },
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            children: [
              // Encabezado: una columna por persona.
              TableRow(
                decoration: BoxDecoration(color: scheme.secondaryContainer),
                children: [
                  cell(
                    'En ${c.symbol}',
                    end: false,
                    style: t.labelMedium,
                    color: scheme.onSecondaryContainer,
                  ),
                  for (final id in ids)
                    cell(
                      s.nameOf(id),
                      style: t.labelLarge?.copyWith(
                        fontWeight: id == s.me ? FontWeight.w700 : FontWeight.w500,
                      ),
                      color: scheme.onSecondaryContainer,
                    ),
                  if (withTotal)
                    cell('Total', style: t.labelLarge, color: scheme.onSecondaryContainer),
                ],
              ),
              row('Ingresos', (id) => money(inc(id)), total: money(sum(inc))),
              row(
                'Compartidos\n(su parte)',
                (id) => money(share[id] ?? 0),
                total: money(sum((id) => share[id] ?? 0)),
              ),
              row(
                'Personales',
                (id) => money(personal[id] ?? 0),
                total: money(sum((id) => personal[id] ?? 0)),
              ),
              if (showFund)
                row(
                  'Puso en el\nfondo',
                  (id) => money(fundPut[id] ?? 0),
                  total: money(sum((id) => fundPut[id] ?? 0)),
                ),
              row(
                showFund ? 'Total que\nsalió' : 'Total\ngastado',
                (id) => money(spent(id)),
                total: money(sum(spent)),
              ),
              row(
                'Le queda',
                (id) => money(left(id)),
                total: money(sum(left)),
                strong: true,
                topLine: true,
                color: (id) => negative(left(id)),
              ),
              if (hasIncome)
                row(
                  '% del ingreso',
                  (id) => pct(spent(id), inc(id)),
                  total: pct(sum(spent), sum(inc)),
                ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 8),
      if (!hasIncome)
        Text(
          'Cargá los sueldos del mes para ver cuánto le queda a cada uno y poder repartir en proporción.',
          style: t.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
        )
      else ...[
        if (withTotal)
          Text(
            'Reparto según ingresos: ${[for (final id in ids) '${s.nameOf(id)} ${formatPercent(split[id] ?? 0)}'].join(' · ')}',
            style: t.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
        if (s.partner != null && s.partner!.privacy != PrivacyMode.allVisible)
          Text(
            'De ${s.partner!.name} solo se cuentan los gastos personales que comparte con vos.',
            style: t.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
      ],
    ];
    if (embedded) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
    }
    return SectionCard(
      title: 'Cómo viene el mes${multi ? ' · ${c.code}' : ''}',
      action: c == s.mainCurrency
          ? TextButton.icon(
              icon: const Icon(Icons.add),
              label: const Text('Ingreso'),
              onPressed: () => showIncomeDialog(context),
            )
          : null,
      children: children,
    );
  }
}

/// Total compartido del mes y ranking por categoría (barras de un solo
/// color, de mayor a menor: se comparan mejor que una torta).
class _SharedCard extends StatelessWidget {
  const _SharedCard(this.s, this.summary, this.c);
  final HouseholdState s;
  final MonthSummary summary;
  final Currency c;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final total = summary.sharedTotal[c]!;
    final entries = summary.sharedByCategory[c]!.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final max = entries.first.value;
    final paid = summary.paidShared[c] ?? const {};
    return SectionCard(
      title: 'Gastos compartidos',
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            formatMoney(total, c),
            style: t.headlineMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          [
            for (final id in s.memberIds)
              '${id == s.me ? 'Pagaste' : '${s.nameOf(id)} pagó'} ${formatMoney(paid[id] ?? 0, c, compact: true)}',
            if ((summary.fromFund[c] ?? 0) > 0)
              'Del fondo ${formatMoney(summary.fromFund[c]!, c, compact: true)}',
          ].join(' · '),
          style: t.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
        ),
        if (c == Currency.usd && s.fxEnabled && s.usdQuote != null)
          Text(
            'Equivale a ${formatMoney(usdToArs(total, s.usdQuote!.rate), Currency.ars, compact: true)} '
            'al dólar ${s.fx.source.label}',
            style: t.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
        const SizedBox(height: 8),
        Text(
          'Tocá una categoría para ver el detalle.',
          style: t.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 4),
        for (final e in entries)
          Semantics(
            button: true,
            label:
                '${e.key}: ${formatMoney(e.value, c, compact: true)}, ${formatPercent((e.value * 100 / total).roundToDouble())} del total. Ver detalle',
            excludeSemantics: true,
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => openCategoryDetail(context, e.key, c),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(categoryIcon(e.key), size: 18, color: scheme.onSurfaceVariant),
                        const SizedBox(width: 8),
                        Expanded(child: Text(e.key, overflow: TextOverflow.ellipsis)),
                        Text(formatMoney(e.value, c, compact: true), style: t.titleSmall),
                        SizedBox(
                          width: 44,
                          child: Text(
                            formatPercent((e.value * 100 / total).roundToDouble()),
                            textAlign: TextAlign.end,
                            style: t.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ),
                        Icon(Icons.chevron_right, size: 20, color: scheme.onSurfaceVariant),
                      ],
                    ),
                    const SizedBox(height: 6),
                    LinearProgressIndicator(
                      value: e.value / max,
                      minHeight: 8,
                      borderRadius: BorderRadius.circular(4),
                      backgroundColor: scheme.surfaceContainerHighest,
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Gasto compartido de los últimos meses. Una sola serie: barras de un
/// color, con el mes que se está mirando resaltado. Tocar una barra lleva a
/// ese mes.
class _EvolutionCard extends StatelessWidget {
  const _EvolutionCard(this.s);
  final HouseholdState s;

  static const _months = 6;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final now = YearMonth.now();
    final last = s.month >= now.add(-(_months - 1)) ? (s.month > now ? s.month : now) : s.month;
    final c = s.mainCurrency;
    final data = sharedTotalsByMonth(
      last: last,
      count: _months,
      currency: c,
      expenses: s.expenses,
      recurring: s.recurring,
    );
    final max = data.fold(0, (a, e) => e.$2 > a ? e.$2 : a);
    final current = data.firstWhere((e) => e.$1 == s.month).$2;
    final previous = data.where((e) => e.$1 == s.month.add(-1)).firstOrNull?.$2;
    String short(YearMonth m) => monthLabel(m).substring(0, 3).toLowerCase();
    String name(YearMonth m) => monthLabel(m).split(' ').first.toLowerCase();

    String? change;
    IconData? changeIcon;
    if (previous != null && previous > 0 && current > 0) {
      final pct = ((current - previous) * 100 / previous).round();
      if (pct == 0) {
        change = 'Igual que en ${name(s.month.add(-1))}';
        changeIcon = Icons.trending_flat;
      } else {
        change = '${pct.abs()}% ${pct > 0 ? 'más' : 'menos'} que en ${name(s.month.add(-1))}';
        changeIcon = pct > 0 ? Icons.trending_up : Icons.trending_down;
      }
    }

    return SectionCard(
      title: 'Evolución mes a mes',
      children: [
        Text(
          'Gasto compartido en ${name(s.month)}',
          style: t.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            formatMoney(current, c, compact: true),
            style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        if (change != null)
          Row(
            children: [
              Icon(changeIcon, size: 18, color: scheme.onSurfaceVariant),
              const SizedBox(width: 6),
              Text(change, style: t.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
            ],
          ),
        const SizedBox(height: 16),
        SizedBox(
          height: 148,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (m, v) in data)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: m == s.month,
                    label: '${monthLabel(m)}: ${formatMoney(v, c, compact: true)}',
                    excludeSemantics: true,
                    child: Tooltip(
                      message: '${monthLabel(m)}: ${formatMoney(v, c, compact: true)}',
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => s.setMonth(m),
                        child: Column(
                          children: [
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 6),
                                child: Align(
                                  alignment: Alignment.bottomCenter,
                                  child: FractionallySizedBox(
                                    heightFactor: max == 0 ? 0.02 : (v / max).clamp(0.02, 1.0),
                                    child: Container(
                                      constraints: const BoxConstraints(maxWidth: 36),
                                      decoration: BoxDecoration(
                                        color: m == s.month
                                            ? scheme.primary
                                            : scheme.primary.withValues(alpha: 0.35),
                                        borderRadius: const BorderRadius.vertical(
                                          top: Radius.circular(4),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Container(height: 1, color: scheme.outlineVariant),
                            const SizedBox(height: 6),
                            Text(
                              short(m),
                              style: t.labelMedium?.copyWith(
                                color: m == s.month ? scheme.onSurface : scheme.onSurfaceVariant,
                                fontWeight: m == s.month ? FontWeight.w700 : null,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Tocá un mes para verlo. Incluye cuotas y gastos fijos'
          '${s.currencies.length > 1 ? ', solo en ${c.code}' : ''}.',
          style: t.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
        ),
      ],
    );
  }
}

/// Avance de las metas de ahorro.
class _GoalsCard extends StatelessWidget {
  const _GoalsCard(this.s);
  final HouseholdState s;

  @override
  Widget build(BuildContext context) => SectionCard(
    title: 'Metas de ahorro',
    children: [for (final g in s.goals) GoalMeter(g, onTap: () => showGoalSheet(context, g.id))],
  );
}

/// Cotización del dólar que usa el hogar.
class _FxCard extends StatelessWidget {
  const _FxCard(this.s);
  final HouseholdState s;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final q = s.usdQuote;
    return SectionCard(
      children: [
        Row(
          children: [
            Icon(Icons.currency_exchange, color: scheme.onSurfaceVariant),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Dólar ${s.fx.source.label}',
                    style: t.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                  Text(
                    q != null
                        ? formatMoney(q.rate, Currency.ars)
                        : s.fxLoading
                        ? 'Consultando…'
                        : s.fx.source == FxSource.manual
                        ? 'Cargá el valor en Ajustes'
                        : 'Sin conexión',
                    style: t.titleMedium,
                  ),
                  if (q?.date != null)
                    Text(
                      'Actualizado el ${formatDate(q!.date!)}',
                      style: t.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                ],
              ),
            ),
            if (s.fx.source != FxSource.manual)
              IconButton(
                icon: const Icon(Icons.refresh),
                tooltip: 'Actualizar cotización',
                onPressed: s.fxLoading ? null : s.refreshFx,
              ),
          ],
        ),
      ],
    );
  }
}

class _BudgetsCard extends StatelessWidget {
  const _BudgetsCard(this.statuses);
  final List<BudgetStatus> statuses;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final warning = Look.of(context).warning;
    return SectionCard(
      title: 'Presupuestos',
      children: [
        for (final b in statuses)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(b.budget.category, overflow: TextOverflow.ellipsis)),
                    const SizedBox(width: 8),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(
                          '${formatMoney(b.spent, b.budget.currency, compact: true)} de ${formatMoney(b.budget.limit, b.budget.currency, compact: true)}',
                          style: t.bodyMedium,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                LinearProgressIndicator(
                  value: b.ratio.clamp(0, 1).toDouble(),
                  minHeight: 8,
                  borderRadius: BorderRadius.circular(4),
                  backgroundColor: scheme.surfaceContainerHighest,
                  color: switch (b.level) {
                    BudgetLevel.ok => scheme.primary,
                    BudgetLevel.warning => warning,
                    BudgetLevel.exceeded => scheme.error,
                  },
                ),
                if (b.level != BudgetLevel.ok)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Row(
                      children: [
                        Icon(
                          b.level == BudgetLevel.exceeded
                              ? Icons.error_outline
                              : Icons.warning_amber_outlined,
                          size: 16,
                          color: b.level == BudgetLevel.exceeded ? scheme.error : warning,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            b.remaining < 0
                                ? 'Se pasaron por ${formatMoney(-b.remaining, b.budget.currency, compact: true)}'
                                : 'Cerca del tope: quedan ${formatMoney(b.remaining, b.budget.currency, compact: true)}',
                            style: t.bodySmall,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
