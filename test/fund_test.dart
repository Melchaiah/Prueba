import 'package:flutter_test/flutter_test.dart';
import 'package:gastos_pareja/app_state.dart';
import 'package:gastos_pareja/data/memory_repository.dart';
import 'package:gastos_pareja/logic/finance.dart';
import 'package:gastos_pareja/models/models.dart';

Future<void> settle() => Future<void>.delayed(Duration.zero);

void main() {
  const a = 'yo', b = 'ella';
  const oct = YearMonth(2026, 10), nov = YearMonth(2026, 11);

  Expense gasto(String id, int amount, YearMonth m,
          {String paidBy = b, bool fund = false, bool shared = true, Shares? split, int cuotas = 1}) =>
      Expense(
        id: id,
        description: id,
        category: 'Supermercado',
        amount: amount,
        currency: Currency.ars,
        date: DateTime(m.year, m.month, 10),
        paidBy: paidBy,
        isShared: shared,
        split: split ?? (fund ? const {} : const {a: 50, b: 50}),
        installments: cuotas,
        firstInstallment: m,
        fromFund: fund,
      );

  FundMovement pone(String id, int amount, YearMonth m, {String who = a}) => FundMovement(
      id: id, memberId: who, amount: amount, currency: Currency.ars, date: DateTime(m.year, m.month, 1), createdBy: who);

  test('el fondo arrastra lo que sobra y descuenta las compras de la casa', () {
    final expenses = [
      gasto('super oct', 40000, oct, fund: true),
      gasto('super nov', 70000, nov, fund: true),
      gasto('limpieza nov', 15000, nov, fund: true, paidBy: a),
      gasto('cena', 20000, nov), // compartido común: no toca el fondo
    ];
    final moves = [pone('o', 100000, oct), pone('n', 50000, nov), pone('n2', 10000, nov, who: b)];
    final f = fundStatus(month: nov, currency: Currency.ars, movements: moves, expenses: expenses, recurring: const []);
    expect(f.opening, 60000); // 100.000 - 40.000 de octubre
    expect(f.putBy, {a: 50000, b: 10000});
    expect(f.spentBy, {b: 70000, a: 15000});
    expect(f.balance, 60000 + 60000 - 85000);

    // Si se gasta de más, queda en rojo.
    final rojo = fundStatus(month: nov, currency: Currency.ars, movements: [pone('o', 10000, nov)], expenses: expenses, recurring: const []);
    expect(rojo.balance, 10000 - 40000 - 85000);
  });

  test('los gastos del fondo no generan deudas, pero cuentan como gasto de la casa', () {
    final expenses = [
      gasto('super', 70000, nov, fund: true),
      gasto('cena', 20000, nov), // ella pagó, 50/50: le debo 10.000
    ];
    final charges = chargesUpTo(nov, expenses, const []);
    final bal = computeBalances(memberIds: [a, b], charges: charges, settlements: const [])[Currency.ars]!;
    expect(bal, {a: -10000, b: 10000});

    final m = summarizeMonth(month: nov, charges: charges, incomes: const []);
    expect(m.sharedTotal[Currency.ars], 90000);
    expect(m.sharedByCategory[Currency.ars]!['Supermercado'], 90000);
    expect(m.fromFund[Currency.ars], 70000);
    expect(m.paidShared[Currency.ars], {b: 20000}); // del bolsillo, solo la cena
    expect(m.shareOfShared[Currency.ars], {a: 10000, b: 10000});
  });

  test('"me hago cargo yo" de las cuotas que ella pagó con su tarjeta: le debo cada cuota', () {
    final tele = gasto('tele', 300000, oct, cuotas: 3, split: const {a: 100, b: 0});
    final bal = computeBalances(
        memberIds: [a, b], charges: chargesUpTo(nov, [tele], const []), settlements: const [])[Currency.ars]!;
    expect(bal, {a: -200000, b: 200000}); // dos cuotas de 100.000 hasta noviembre
  });

  test('se guarda y se lee el origen del gasto y la plata del fondo', () {
    final e = Expense.fromMap('x', gasto('x', 100, nov, fund: true).toMap());
    expect(e.fromFund, isTrue);
    expect(Expense.fromMap('y', gasto('y', 100, nov).toMap()).fromFund, isFalse);
    final m = FundMovement.fromMap('m', pone('m', -500, nov).toMap());
    expect(m.isWithdrawal, isTrue);
    expect(m.createdBy, a);
  });

  test('demo: poner y sacar plata del fondo', () async {
    final repo = MemoryRepository(withDemoData: true);
    final ana = (await repo.watchUser().first)!;
    final s = HouseholdState(repo, ana);
    await settle();
    expect(s.fundEnabled, isTrue);
    final before = s.fundStatusFor(Currency.ars, YearMonth.now()).balance;
    await s.moveFund(memberId: s.me, amount: 5000000, currency: Currency.ars);
    await settle();
    expect(s.fundStatusFor(Currency.ars, YearMonth.now()).balance, before + 5000000);
    await s.moveFund(memberId: s.me, amount: -1000000, currency: Currency.ars, note: 'sobró');
    await settle();
    expect(s.fundStatusFor(Currency.ars, YearMonth.now()).balance, before + 4000000);
    await s.setFundEnabled(false);
    await settle();
    expect(s.fundEnabled, isFalse);
    s.dispose();
  });
}
