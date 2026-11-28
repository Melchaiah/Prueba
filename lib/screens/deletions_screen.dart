import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../logic/money.dart';
import '../models/models.dart';
import '../widgets/common.dart';

/// Abre el registro de gastos borrados.
Future<void> openDeletions(BuildContext context) {
  final s = HouseholdScope.of(context);
  return Navigator.of(context).push(MaterialPageRoute(
    builder: (_) => HouseholdScope(state: s, child: const DeletionsScreen()),
  ));
}

/// Registro de gastos borrados: los compartidos y los personales visibles.
/// Nadie lo puede editar ni borrar, así los dos saben qué se borró.
class DeletionsScreen extends StatelessWidget {
  const DeletionsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = HouseholdScope.of(context);
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final list = s.deletions;

    // Agrupado por mes en que se borró.
    final groups = <YearMonth, List<DeletionRecord>>{};
    for (final r in list) {
      groups.putIfAbsent(YearMonth.fromDate(r.deletedAt), () => []).add(r);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Gastos borrados')),
      body: SafeArea(
        child: ContentWidth(
          child: ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
                child: Text(
                  'Acá queda todo gasto compartido (o personal visible) que se borra, con quién '
                  'lo borró y cuándo. Nadie puede editar ni borrar este registro. Los gastos '
                  'personales privados no aparecen.',
                  style: t.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ),
              if (list.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(40),
                  child: Column(children: [
                    Icon(Icons.verified_outlined, size: 56, color: scheme.outline),
                    const SizedBox(height: 12),
                    Text('No se borró ningún gasto', style: t.titleMedium),
                  ]),
                ),
              for (final e in groups.entries) ...[
                SectionHeader(monthLabel(e.key), dense: true),
                for (final r in e.value) _DeletionTile(r),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _DeletionTile extends StatelessWidget {
  const _DeletionTile(this.r);
  final DeletionRecord r;

  @override
  Widget build(BuildContext context) {
    final s = HouseholdScope.of(context);
    final parts = [
      'Borró ${s.nameOf(r.deletedBy)} el ${formatDate(r.deletedAt)}',
      if (r.requestedBy != null && r.requestedBy != r.deletedBy)
        'lo pidió ${s.nameOf(r.requestedBy!)}',
      'pagó ${s.nameOf(r.paidBy)}',
      if (!r.isShared) 'personal',
      if (r.restored) 'restaurado por ${s.nameOf(r.restoredBy!)}',
    ];
    return ListTile(
      leading: CategoryAvatar(r.category, personal: !r.isShared),
      title: Text(r.description,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: r.restored ? null : const TextStyle(decoration: TextDecoration.lineThrough)),
      subtitle: Text(parts.join(' · ')),
      trailing: TrailingAmount(
        formatMoney(r.amount, r.currency),
        detail: r.recurring ? 'por mes' : null,
      ),
      onTap: () => _details(context, r),
    );
  }
}

Future<void> _details(BuildContext context, DeletionRecord r) {
  final s = HouseholdScope.of(context);
  final data = r.data;
  final installments = (data['installments'] as num?)?.toInt() ?? 1;
  final lines = <String>[
    'Monto: ${formatMoney(r.amount, r.currency)}${r.recurring ? ' por mes (gasto fijo)' : ''}',
    if (installments > 1) 'En $installments cuotas',
    'Categoría: ${r.category}',
    'Pagó: ${s.nameOf(r.paidBy)} · ${r.isShared ? 'compartido' : 'personal'}',
    'Borró: ${s.nameOf(r.deletedBy)}, el ${formatDate(r.deletedAt)}',
    if (r.requestedBy != null && r.requestedBy != r.deletedBy)
      'Lo pidió: ${s.nameOf(r.requestedBy!)}',
    if (r.restored) 'Restaurado por ${s.nameOf(r.restoredBy!)} el ${formatDate(r.restoredAt!)}',
  ];
  return showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(r.description),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final l in lines)
            Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Text(l)),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cerrar')),
        if (s.canRestore(r))
          FilledButton.icon(
            icon: const Icon(Icons.restore),
            label: const Text('Restaurar'),
            onPressed: () {
              Navigator.pop(ctx);
              final messenger = ScaffoldMessenger.of(context);
              s.restoreDeleted(r).then(
                (_) => messenger.showSnackBar(
                    SnackBar(content: Text('"${r.description}" volvió a los movimientos.'))),
                onError: (_) {
                  messenger.showSnackBar(const SnackBar(
                      content: Text('No se pudo restaurar. Revisá la conexión y probá de nuevo.')));
                },
              );
            },
          ),
      ],
    ),
  );
}
