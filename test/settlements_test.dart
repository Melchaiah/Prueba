import 'package:flutter_test/flutter_test.dart';
import 'package:gastos_pareja/app_state.dart';
import 'package:gastos_pareja/data/memory_repository.dart';
import 'package:gastos_pareja/data/repository.dart';
import 'package:gastos_pareja/logic/finance.dart';
import 'package:gastos_pareja/models/models.dart';
import 'package:gastos_pareja/services/notifier.dart';

/// Deja correr los streams del repositorio en memoria.
Future<void> settle() => Future<void>.delayed(Duration.zero);

void main() {
  const a = 'ana', b = 'juan';

  test('un pago pendiente o rechazado no cuenta para el saldo', () {
    final ym = YearMonth.now();
    final charges = [
      Charge(
        source: Expense(id: 'e', description: '', category: 'Otros', amount: 10000, currency: Currency.ars, date: DateTime.now(), paidBy: a, isShared: true, split: const {a: 50, b: 50}, firstInstallment: ym),
        month: ym,
        amount: 10000,
      ),
    ];
    Map<String, int> bal(SettlementStatus status) => computeBalances(
          memberIds: [a, b],
          charges: charges,
          settlements: [
            Settlement(id: 's', from: b, to: a, amount: 5000, currency: Currency.ars, date: DateTime.now(), createdBy: b, status: status),
          ],
        )[Currency.ars]!;
    expect(bal(SettlementStatus.pending), {a: 5000, b: -5000});
    expect(bal(SettlementStatus.rejected), {a: 5000, b: -5000});
    expect(bal(SettlementStatus.confirmed), {a: 0, b: 0});
  });

  test('los pagos viejos (sin estado) se toman como confirmados', () {
    final x = Settlement.fromMap('s', {
      'from': b, 'to': a, 'amount': 100, 'currency': 'ARS', 'date': 0,
    });
    expect(x.isConfirmed, isTrue);
    expect(x.createdBy, isNull);
    final y = Settlement.fromMap('s', x.withStatus(SettlementStatus.pending).toMap());
    expect(y.isPending, isTrue);
  });

  test('confirmar un pago: avisos para los dos y el saldo cambia recién al confirmar', () async {
    final repo = MemoryRepository(withDemoData: true);
    // La demo arranca como Ana, con un pago de Juan esperando confirmación.
    final ana = (await repo.watchUser().first)!;
    final anaAlerts = SilentNotifier();
    final anaState = HouseholdState(repo, ana, notifier: anaAlerts);
    await settle();
    expect(anaState.loaded, isTrue);
    expect(anaState.settlementsToConfirm, hasLength(1));
    expect(anaState.pendingActions, 1);
    // Lo que ya estaba al abrir la app no se avisa de nuevo.
    expect(anaAlerts.shown, isEmpty);
    final before = debtFor(anaState.balances[Currency.ars]!)!.amount;

    // Juan registra otro pago: a Ana le llega el aviso.
    await repo.saveSettlement(
      'demo',
      Settlement(id: 'x2', from: b, to: a, amount: 1000000, currency: Currency.ars, date: DateTime.now(), createdBy: b, status: SettlementStatus.pending),
    );
    await settle();
    expect(anaAlerts.shown.single.$1, 'Pago para confirmar');
    expect(anaAlerts.shown.single.$2, contains('Juan dice que te pagó'));
    expect(debtFor(anaState.balances[Currency.ars]!)!.amount, before);

    // Ana confirma: el saldo baja.
    await anaState.answerSettlement(anaState.settlementsToConfirm.firstWhere((x) => x.id == 'x2'),
        confirmed: true);
    await settle();
    expect(debtFor(anaState.balances[Currency.ars]!)!.amount, before - 1000000);
    expect(anaState.settlementsToConfirm, hasLength(1));
    anaState.dispose();
  });

  test('quien registró el pago se entera si se lo rechazan y puede reenviarlo', () async {
    final repo = MemoryRepository(withDemoData: true);
    repo.switchToPartner(); // ahora la app es la de Juan
    final juan = (await repo.watchUser().first)!;
    final alerts = SilentNotifier();
    final juanState = HouseholdState(repo, juan, notifier: alerts);
    await settle();
    expect(juanState.mySettlementsWaiting.single.isPending, isTrue);
    expect(juanState.pendingActions, 0);

    // Ana lo rechaza desde su celular.
    await repo.setSettlementStatus('demo', 'x1', SettlementStatus.rejected);
    await settle();
    expect(alerts.shown.single.$1, 'Pago no confirmado');
    expect(juanState.pendingActions, 1);

    await juanState.resendSettlement(juanState.mySettlementsWaiting.single);
    await settle();
    expect(juanState.mySettlementsWaiting.single.isPending, isTrue);
    await juanState.cancelSettlement(juanState.mySettlementsWaiting.single);
    await settle();
    expect(juanState.settlements, isEmpty);
    juanState.dispose();
  });

  test('avisa los gastos nuevos de la pareja y los presupuestos que llegan al tope', () async {
    final repo = MemoryRepository(withDemoData: true);
    final ana = (await repo.watchUser().first)!;
    final alerts = SilentNotifier();
    final state = HouseholdState(repo, ana, notifier: alerts);
    await settle();

    // Juan carga una salida que pasa el tope de Salidas ($ 50.000; ya van $ 42.000).
    await repo.saveExpense(
      'demo',
      Expense(id: 'n1', description: 'Pizza', category: 'Salidas', amount: 2000000, currency: Currency.ars, date: DateTime.now(), paidBy: b, isShared: true, split: const {a: 50, b: 50}, firstInstallment: YearMonth.now()),
    );
    await settle();
    final titles = alerts.shown.map((x) => x.$1).toList();
    expect(titles, contains('Juan cargó un gasto'));
    expect(titles, contains('Se pasaron del presupuesto'));

    // Un gasto propio no se avisa, y el mismo nivel de presupuesto no se repite.
    alerts.shown.clear();
    await repo.saveExpense(
      'demo',
      Expense(id: 'n2', description: 'Café', category: 'Salidas', amount: 100000, currency: Currency.ars, date: DateTime.now(), paidBy: a, isShared: true, split: const {a: 50, b: 50}, firstInstallment: YearMonth.now()),
    );
    await settle();
    expect(alerts.shown, isEmpty);

    // Con el aviso de gastos apagado, no se avisa.
    state.updateUser(AppUser(id: ana.id, name: ana.name, householdId: ana.householdId,
        households: ana.households, prefs: const UserPrefs(notifyExpenses: false)));
    await repo.saveExpense(
      'demo',
      Expense(id: 'n3', description: 'Taxi', category: 'Transporte', amount: 100000, currency: Currency.ars, date: DateTime.now(), paidBy: b, isShared: true, split: const {a: 50, b: 50}, firstInstallment: YearMonth.now()),
    );
    await settle();
    expect(alerts.shown, isEmpty);
    state.dispose();
  });
}
