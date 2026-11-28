import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../logic/finance.dart';
import '../logic/money.dart';
import '../models/models.dart';
import '../widgets/common.dart';

/// Carga (o edita) un ingreso del mes seleccionado.
Future<void> showIncomeDialog(BuildContext context, {Income? existing}) {
  final s = HouseholdScope.of(context);
  final form = GlobalKey<FormState>();
  final desc = TextEditingController(text: existing?.description ?? 'Sueldo');
  final amount = TextEditingController(
      text: existing == null ? '' : moneyToInput(existing.amount));
  var member = existing?.memberId ?? s.me;
  var currency = existing?.currency ?? s.mainCurrency;

  return showDialog(
    context: context,
    builder: (ctx) => HouseholdScope(
      state: s,
      child: StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: Text('${existing == null ? 'Nuevo' : 'Editar'} ingreso · ${monthLabel(existing?.month ?? s.month)}'),
        content: Form(
          key: form,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              MemberPicker(value: member, onChanged: (v) => setState(() => member = v)),
              const SizedBox(height: 12),
              TextFormField(
                controller: desc,
                decoration: const InputDecoration(labelText: 'Concepto'),
                textCapitalization: TextCapitalization.sentences,
              ),
              const SizedBox(height: 12),
              AmountField(controller: amount, currency: currency, autofocus: existing == null),
              const SizedBox(height: 12),
              CurrencyPicker(value: currency, onChanged: (v) => setState(() => currency = v)),
            ]),
          ),
        ),
        actions: [
          if (existing != null)
            TextButton(
              onPressed: () {
                s.repo.deleteIncome(s.hid, existing.id);
                Navigator.pop(ctx);
              },
              child: const Text('Borrar'),
            ),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () {
              if (!form.currentState!.validate()) return;
              s.repo.saveIncome(
                s.hid,
                Income(
                  id: existing?.id ?? s.repo.newId(),
                  memberId: member,
                  description: desc.text.trim().isEmpty ? 'Ingreso' : desc.text.trim(),
                  amount: parseMoney(amount.text)!,
                  currency: currency,
                  month: existing?.month ?? s.month,
                ),
              );
              Navigator.pop(ctx);
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    )),
  );
}

/// Registra un pago entre la pareja para saldar (total o parcialmente).
Future<void> showSettlementDialog(BuildContext context, Debt debt, Currency currency) {
  final s = HouseholdScope.of(context);
  final form = GlobalKey<FormState>();
  final amount = TextEditingController(text: moneyToInput(debt.amount));
  return showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Registrar pago'),
      content: Form(
        key: form,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('${s.nameOf(debt.from)} le paga a ${s.nameOf(debt.to)}'),
          const SizedBox(height: 12),
          AmountField(controller: amount, currency: currency),
          if (s.partner != null) ...[
            const SizedBox(height: 12),
            Text(
              '${s.partner!.name} lo va a tener que confirmar desde su celular. '
              'Hasta entonces no cuenta para el saldo.',
              style: Theme.of(ctx).textTheme.bodySmall,
            ),
          ],
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
        FilledButton(
          onPressed: () {
            if (!form.currentState!.validate()) return;
            final messenger = ScaffoldMessenger.of(context);
            final partner = s.partner;
            Navigator.pop(ctx);
            s.registerSettlement(debt, parseMoney(amount.text)!, currency).then(
              (_) {
                if (partner != null) {
                  messenger.showSnackBar(SnackBar(
                      content: Text('Listo. Falta que ${partner.name} confirme el pago.')));
                }
              },
              onError: (_) {
                messenger.showSnackBar(const SnackBar(
                    content: Text('No se pudo guardar el pago. Revisá la conexión y probá de nuevo.')));
              },
            );
          },
          child: const Text('Registrar'),
        ),
      ],
    ),
  );
}

/// Crea o edita el tope mensual de una categoría.
Future<void> showBudgetDialog(BuildContext context, {Budget? existing}) {
  final s = HouseholdScope.of(context);
  final form = GlobalKey<FormState>();
  final used = s.budgets.map((b) => b.category).toSet();
  final options = [
    for (final c in {...s.categories, ?existing?.category})
      if (c == existing?.category || !used.contains(c)) c,
  ];
  if (options.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ya hay presupuesto para todas las categorías.')));
    return Future.value();
  }
  var category = existing?.category ?? options.first;
  var currency = existing?.currency ?? s.mainCurrency;
  final limit = TextEditingController(text: existing == null ? '' : moneyToInput(existing.limit));
  return showDialog(
    context: context,
    builder: (ctx) => HouseholdScope(
      state: s,
      child: StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: Text(existing == null ? 'Nuevo presupuesto' : 'Editar presupuesto'),
        content: Form(
          key: form,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButtonFormField<String>(
              initialValue: category,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Categoría'),
              items: [for (final c in options) DropdownMenuItem(value: c, child: Text(c))],
              onChanged: existing != null ? null : (v) => setState(() => category = v!),
            ),
            const SizedBox(height: 12),
            AmountField(controller: limit, currency: currency, label: 'Tope mensual (compartido)'),
            const SizedBox(height: 12),
            CurrencyPicker(value: currency, onChanged: (v) => setState(() => currency = v)),
          ]),
        ),
        actions: [
          if (existing != null)
            TextButton(
              onPressed: () {
                s.repo.deleteBudget(s.hid, existing.id);
                Navigator.pop(ctx);
              },
              child: const Text('Borrar'),
            ),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () {
              if (!form.currentState!.validate()) return;
              s.repo.saveBudget(
                s.hid,
                Budget(
                  id: existing?.id ?? s.repo.newId(),
                  category: category,
                  limit: parseMoney(limit.text)!,
                  currency: currency,
                ),
              );
              Navigator.pop(ctx);
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    )),
  );
}

/// Ajusta el monto de un gasto fijo solo para [month] (por ejemplo, la luz
/// que varía). Devuelve true si se guardó algún cambio.
Future<bool> showMonthAdjustDialog(
    BuildContext context, RecurringExpense r, YearMonth month) async {
  final s = HouseholdScope.of(context);
  final form = GlobalKey<FormState>();
  final current = r.amountIn(month);
  final hasOverride = r.overrides.containsKey(month);
  final amount = TextEditingController(text: current > 0 ? moneyToInput(current) : '');

  Future<void> save(BuildContext ctx, int? value) async {
    Navigator.pop(ctx, true);
    await guard(context, s.repo.saveRecurring(s.hid, r.withOverride(month, value)));
  }

  final changed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('${r.description} · ${monthLabel(month)}'),
      content: Form(
        key: form,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(
              'Monto habitual: ${formatMoney(r.amount, r.currency, compact: true)}. '
              'El cambio vale solo para ${monthLabel(month)}.',
            ),
            const SizedBox(height: 16),
            AmountField(
              controller: amount,
              currency: r.currency,
              label: 'Monto de ${monthLabel(month)}',
              autofocus: true,
            ),
            const SizedBox(height: 8),
            if (current > 0)
              TextButton.icon(
                icon: const Icon(Icons.money_off),
                label: const Text('Este mes no se paga'),
                onPressed: () => save(ctx, 0),
              ),
            if (hasOverride)
              TextButton.icon(
                icon: const Icon(Icons.undo),
                label: const Text('Volver al monto habitual'),
                onPressed: () => save(ctx, null),
              ),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
        FilledButton(
          onPressed: () {
            if (!form.currentState!.validate()) return;
            save(ctx, parseMoney(amount.text)!);
          },
          child: const Text('Guardar'),
        ),
      ],
    ),
  );
  return changed ?? false;
}

/// Agrega una categoría propia al hogar. Devuelve el nombre, o null si se
/// canceló.
Future<String?> showCategoryDialog(BuildContext context) async {
  final s = HouseholdScope.of(context);
  final form = GlobalKey<FormState>();
  final name = TextEditingController();
  final created = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Nueva categoría'),
      content: Form(
        key: form,
        child: TextFormField(
          controller: name,
          autofocus: true,
          maxLength: 24,
          decoration: const InputDecoration(labelText: 'Nombre', hintText: 'Mascotas, Gimnasio…'),
          textCapitalization: TextCapitalization.sentences,
          validator: (v) {
            final n = (v ?? '').trim();
            if (n.isEmpty) return 'Escribí un nombre';
            if (s.categories.any((c) => c.toLowerCase() == n.toLowerCase())) {
              return 'Esa categoría ya existe';
            }
            return null;
          },
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
        FilledButton(
          onPressed: () {
            if (form.currentState!.validate()) Navigator.pop(ctx, name.text.trim());
          },
          child: const Text('Agregar'),
        ),
      ],
    ),
  );
  if (created == null || !context.mounted) return null;
  await guard(
      context,
      s.repo.setCategories(
          s.hid, [...?s.household?.customCategories, created]));
  return created;
}

/// Opciones sobre un pago entre ustedes: confirmar, rechazar, cancelar o
/// volver a enviar, según quién lo registró y en qué estado está.
Future<void> showSettlementActions(BuildContext context, Settlement x) {
  final s = HouseholdScope.of(context);
  final amount = formatMoney(x.amount, x.currency);
  final mine = x.createdBy == s.me;
  final other = s.nameOf(x.from == s.me ? x.to : x.from);
  final actions = <Widget>[];
  String text;
  if (x.isConfirmed) {
    text = x.createdBy == null
        ? 'Pago registrado el ${formatDate(x.date)}.'
        : 'Pago confirmado. Lo registró ${s.nameOf(x.createdBy!)} el ${formatDate(x.date)}.';
  } else if (x.isPending && !mine) {
    text = s.settlementQuestion(x);
    actions.addAll([
      TextButton(
        onPressed: () {
          Navigator.pop(context);
          guard(context, s.answerSettlement(x, confirmed: false));
        },
        child: const Text('No'),
      ),
      FilledButton(
        onPressed: () {
          Navigator.pop(context);
          guard(context, s.answerSettlement(x, confirmed: true));
        },
        child: const Text('Confirmar'),
      ),
    ]);
  } else if (x.isPending) {
    text = 'Esperando que $other confirme el pago de $amount.';
    actions.add(TextButton(
      onPressed: () {
        Navigator.pop(context);
        guard(context, s.cancelSettlement(x));
      },
      child: const Text('Cancelar el pago'),
    ));
  } else {
    text = mine
        ? '$other no confirmó el pago de $amount. Si fue un error, podés volver a enviarlo.'
        : 'No confirmaste este pago de $amount.';
    if (mine) {
      actions.addAll([
        TextButton(
          onPressed: () {
            Navigator.pop(context);
            guard(context, s.cancelSettlement(x));
          },
          child: const Text('Borrar'),
        ),
        FilledButton(
          onPressed: () {
            Navigator.pop(context);
            guard(context, s.resendSettlement(x));
          },
          child: const Text('Volver a enviar'),
        ),
      ]);
    }
  }
  return showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('${s.nameOf(x.from)} le pagó a ${s.nameOf(x.to)}'),
      content: Text(text),
      actions: [
        if (actions.isEmpty)
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cerrar'))
        else ...[
          if (x.isPending && !mine)
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Después')),
          ...actions,
        ],
      ],
    ),
  );
}

/// Estado de un pago en pocas palabras, para las listas.
String settlementStatusLabel(Settlement x) => switch (x.status) {
      SettlementStatus.pending => 'Esperando confirmación',
      SettlementStatus.rejected => 'No confirmado',
      SettlementStatus.confirmed => 'Confirmado',
    };

/// Monto habitual de un gasto (el total si es en cuotas).
int movementAmount(ExpenseBase e) => switch (e) {
      RecurringExpense r => r.amount,
      Expense x => x.amount,
      _ => 0,
    };

/// Pedido de borrado de un gasto, con las acciones de cada parte: quien lo
/// pagó lo acepta o lo rechaza; quien lo pidió lo puede retirar.
class DeleteRequestNotice extends StatelessWidget {
  const DeleteRequestNotice(this.e, {super.key, this.color, this.onDone, this.showName = true});
  final ExpenseBase e;
  final Color? color;

  /// Se llama después de responder (por ejemplo, para cerrar el formulario).
  final VoidCallback? onDone;

  /// Mostrar el nombre del gasto (en el formulario ya se ve arriba).
  final bool showName;

  @override
  Widget build(BuildContext context) {
    final s = HouseholdScope.of(context);
    final t = Theme.of(context).textTheme;
    final req = e.deleteRequest!;
    final mine = req.by == s.me;
    final what = showName
        ? '"${e.description}" (${formatMoney(movementAmount(e), e.currency, compact: true)})'
        : 'este gasto';
    Future<void> act(Future<void> f) async {
      await guard(context, f);
      onDone?.call();
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.delete_outline, size: 20, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            mine
                ? 'Pediste borrar $what. Falta que ${s.nameOf(e.paidBy)} lo acepte.'
                : '${s.nameOf(req.by)} quiere borrar $what. Hasta que respondas, sigue contando.',
            style: t.bodyMedium?.copyWith(color: color),
          ),
        ),
      ]),
      Wrap(alignment: WrapAlignment.end, spacing: 8, children: [
        if (mine)
          TextButton(
            onPressed: () => act(s.cancelDeleteRequest(e)),
            child: const Text('Retirar pedido'),
          )
        else ...[
          TextButton(
            onPressed: () => act(s.answerDeleteRequest(e, accept: false)),
            child: const Text('Dejarlo'),
          ),
          TextButton(
            onPressed: () => act(s.answerDeleteRequest(e, accept: true)),
            child: const Text('Borrarlo'),
          ),
        ],
      ]),
    ]);
  }
}
