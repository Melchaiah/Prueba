import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../logic/finance.dart';
import '../logic/money.dart';
import '../models/models.dart';
import '../widgets/common.dart';
import 'movements_tab.dart' show FundMovementTile, chargeGroups;

/// Tarjeta del Resumen: cuánto hay en el fondo común y cómo se movió en el mes.
class FundCard extends StatelessWidget {
  const FundCard(this.f, {super.key});
  final FundStatus f;

  @override
  Widget build(BuildContext context) {
    final s = HouseholdScope.of(context);
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final c = f.currency;
    String money(int v) => formatMoney(v, c, compact: true);
    final negative = f.balance < 0;
    final muted = t.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    final multi = s.fundCurrencies.length > 1;

    return SectionCard(
      title: 'Fondo común${multi ? ' · ${c.code}' : ''}',
      action: TextButton.icon(
        icon: const Icon(Icons.add),
        label: const Text('Poner plata'),
        onPressed: () => showFundDialog(context, currency: c),
      ),
      children: [
        Text(s.month == YearMonth.now() ? 'Hay hoy' : 'Quedó al terminar el mes', style: muted),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            formatMoney(f.balance, c),
            style: t.headlineMedium?.copyWith(
                fontWeight: FontWeight.w700, color: negative ? scheme.error : null),
          ),
        ),
        if (negative)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Row(children: [
              Icon(Icons.warning_amber_outlined, size: 16, color: scheme.error),
              const SizedBox(width: 6),
              Expanded(
                child: Text('Se gastó más de lo que había: faltan ${money(-f.balance)}.',
                    style: t.bodySmall?.copyWith(color: scheme.error)),
              ),
            ]),
          ),
        const SizedBox(height: 12),
        // Cuentas del mes: lo que había + lo que entró - lo que se gastó.
        _line(context, 'Había al empezar el mes', money(f.opening)),
        for (final id in s.memberIds)
          if ((f.putBy[id] ?? 0) != 0)
            _line(context, id == s.me ? 'Pusiste' : 'Puso ${s.nameOf(id)}',
                '+ ${money(f.putBy[id]!)}'),
        for (final id in s.memberIds)
          if ((f.spentBy[id] ?? 0) != 0)
            _line(context, id == s.me ? 'Compraste' : 'Compró ${s.nameOf(id)}',
                '− ${money(f.spentBy[id]!)}'),
        const SizedBox(height: 4),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            icon: const Icon(Icons.receipt_long_outlined),
            label: const Text('Ver el detalle'),
            onPressed: () => openFundScreen(context, c),
          ),
        ),
      ],
    );
  }

  Widget _line(BuildContext context, String label, String value) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(children: [
        Expanded(child: Text(label, style: t.bodyMedium)),
        Text(value, style: t.titleSmall),
      ]),
    );
  }
}

/// Poner (o sacar) plata del fondo.
Future<void> showFundDialog(BuildContext context,
    {required Currency currency, bool withdraw = false}) {
  final s = HouseholdScope.of(context);
  final form = GlobalKey<FormState>();
  final amount = TextEditingController();
  final note = TextEditingController();
  var member = s.me;
  var cur = currency;
  return showDialog(
    context: context,
    builder: (ctx) => HouseholdScope(
      state: s,
      child: StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(withdraw ? 'Sacar plata del fondo' : 'Poner plata en el fondo'),
          content: Form(
            key: form,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                if (s.partner != null) ...[
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(withdraw ? '¿Para quién es la plata?' : '¿De quién es la plata?',
                        style: Theme.of(ctx).textTheme.titleSmall),
                  ),
                  const SizedBox(height: 8),
                  MemberPicker(value: member, onChanged: (v) => setState(() => member = v)),
                  const SizedBox(height: 12),
                ],
                AmountField(controller: amount, currency: cur, autofocus: true),
                const SizedBox(height: 12),
                CurrencyPicker(value: cur, onChanged: (v) => setState(() => cur = v)),
                const SizedBox(height: 12),
                TextFormField(
                  controller: note,
                  decoration: InputDecoration(
                      labelText: 'Nota (opcional)',
                      hintText: withdraw ? 'Lo que sobró del mes' : 'Para las compras de la semana'),
                  textCapitalization: TextCapitalization.sentences,
                ),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            FilledButton(
              onPressed: () {
                if (!form.currentState!.validate()) return;
                final value = parseMoney(amount.text)!;
                Navigator.pop(ctx);
                guard(
                  context,
                  s.moveFund(
                    memberId: member,
                    amount: withdraw ? -value : value,
                    currency: cur,
                    note: note.text.trim(),
                  ),
                );
              },
              child: Text(withdraw ? 'Sacar' : 'Poner'),
            ),
          ],
        ),
      ),
    ),
  );
}

Future<void> openFundScreen(BuildContext context, Currency currency) {
  final s = HouseholdScope.of(context);
  return Navigator.of(context).push(MaterialPageRoute(
    builder: (_) => HouseholdScope(state: s, child: FundScreen(currency: currency)),
  ));
}

/// Detalle del fondo en el mes: la plata que entró y en qué se gastó,
/// agrupado por quién hizo cada compra.
class FundScreen extends StatelessWidget {
  const FundScreen({super.key, required this.currency});
  final Currency currency;

  @override
  Widget build(BuildContext context) {
    final s = HouseholdScope.of(context);
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final f = s.fundStatusFor(currency);
    final moves = s.fund
        .where((m) => m.currency == currency && YearMonth.fromDate(m.date) == s.month)
        .toList();
    final charges =
        s.monthCharges.where((c) => c.fromFund && c.currency == currency).toList();
    return Scaffold(
      appBar: AppBar(title: Text('Fondo común · ${monthLabel(s.month)}')),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: const Text('Poner plata'),
        onPressed: () => showFundDialog(context, currency: currency),
      ),
      body: SafeArea(
        child: ContentWidth(
          child: ListView(
            padding: const EdgeInsets.only(bottom: 96),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Saldo', style: t.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
                  Text(formatMoney(f.balance, currency),
                      style: t.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: f.balance < 0 ? scheme.error : null)),
                  Text(
                    'Entró ${formatMoney(f.put, currency, compact: true)} · '
                    'se gastó ${formatMoney(f.spent, currency, compact: true)} este mes',
                    style: t.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.outbox_outlined),
                    label: const Text('Sacar plata (por ejemplo, lo que sobró)'),
                    onPressed: f.balance <= 0
                        ? null
                        : () => showFundDialog(context, currency: currency, withdraw: true),
                  ),
                ]),
              ),
              const SectionHeader('Plata que entró y salió'),
              if (moves.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Text('Este mes nadie puso plata en el fondo.',
                      style: t.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
                ),
              for (final m in moves) FundMovementTile(m),
              const SectionHeader('Compras con el fondo'),
              if (charges.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Text('Todavía no se usó el fondo este mes.',
                      style: t.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
                ),
              ...chargeGroups(s, charges, GroupBy.person),
            ],
          ),
        ),
      ),
    );
  }
}
