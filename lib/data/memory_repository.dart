import 'dart:async';
import 'dart:math';

import '../logic/finance.dart';
import '../models/models.dart';
import 'repository.dart';

/// Repositorio en memoria. Sirve para probar la app sin configurar Firebase
/// (modo demo) y para los tests. Los datos se pierden al cerrar la app.
class MemoryRepository implements Repository {
  MemoryRepository({bool withDemoData = false}) {
    if (withDemoData) _seedDemo();
  }

  final _rand = Random();
  final _changes = StreamController<void>.broadcast();

  AppUser? _user;
  final Map<String, Map<String, String>> _userHouseholds = {};
  final Map<String, UserPrefs> _prefs = {};

  AppUser _mk(String id, String name, String? hid) => AppUser(
        id: id,
        name: name,
        householdId: hid,
        households: Map.of(_userHouseholds[id] ?? const {}),
        prefs: _prefs[id] ?? const UserPrefs(),
      );
  final Map<String, Household> _households = {};
  final Map<String, String> _invites = {}; // código -> householdId
  final Map<String, Map<String, Expense>> _expenses = {};
  final Map<String, Map<String, RecurringExpense>> _recurring = {};
  final Map<String, Map<String, Income>> _incomes = {};
  final Map<String, Map<String, Settlement>> _settlements = {};
  final Map<String, Map<String, Budget>> _budgets = {};
  final Map<String, Map<String, Goal>> _goals = {};
  final Map<String, Map<String, DeletionRecord>> _deletions = {};
  final Map<String, Map<String, FundMovement>> _fund = {};

  /// Emite el valor actual y lo vuelve a emitir con cada cambio.
  Stream<T> _watch<T>(T Function() read) {
    late StreamController<T> ctrl;
    StreamSubscription<void>? sub;
    ctrl = StreamController<T>(
      onListen: () {
        // Primero se suscribe, así no se pierde ningún cambio.
        sub = _changes.stream.listen((_) => ctrl.add(read()));
        ctrl.add(read());
      },
      onCancel: () => sub?.cancel(),
    );
    return ctrl.stream;
  }

  void _notify() => _changes.add(null);

  @override
  String newId() =>
      List.generate(20, (_) => 'abcdefghijklmnopqrstuvwxyz0123456789'[_rand.nextInt(36)]).join();

  // --- Sesión ---
  @override
  Stream<AppUser?> watchUser() => _watch(() => _user);

  @override
  Future<void> signIn(String email, String password) async {
    _user = _mk(newId(), email.split('@').first, null);
    _notify();
  }

  @override
  Future<void> register(String name, String email, String password) async {
    _user = _mk(newId(), name, null);
    _notify();
  }

  @override
  Future<void> signOut() async {
    _user = null;
    _notify();
  }

  /// Cambia de usuario en el modo demo, para ver la app como la pareja.
  void switchToPartner() {
    final u = _user;
    if (u?.householdId == null) return;
    final partner = _households[u!.householdId]!.partnerOf(u.id);
    if (partner == null) return;
    _user = _mk(partner.id, partner.name, u.householdId);
    _notify();
  }

  // --- Hogar ---
  @override
  Future<String> createHousehold(String name) async {
    final u = _user!;
    final id = newId();
    final code = _code();
    _households[id] = Household(
      id: id,
      name: name,
      members: [Member(id: u.id, name: u.name)],
      inviteCode: code,
    );
    _invites[code] = id;
    _userHouseholds.putIfAbsent(u.id, () => {})[id] = name;
    _user = _mk(u.id, u.name, id);
    _notify();
    return code;
  }

  @override
  Future<void> joinHousehold(String inviteCode) async {
    final u = _user!;
    final id = _invites.remove(inviteCode.trim().toUpperCase());
    if (id == null) throw StateError('Código de invitación inválido');
    final h = _households[id]!;
    if (h.members.length >= 2) throw StateError('El hogar ya está completo');
    _households[id] = Household(
      id: id,
      name: h.name,
      members: [...h.members, Member(id: u.id, name: u.name)],
      currencies: h.currencies,
      customCategories: h.customCategories,
      fx: h.fx,
      fundEnabled: h.fundEnabled,
    );
    _userHouseholds.putIfAbsent(u.id, () => {})[id] = h.name;
    _user = _mk(u.id, u.name, id);
    _notify();
  }

  @override
  Stream<Household> watchHousehold(String householdId) =>
      _watch(() => _households[householdId]!);

  @override
  Future<void> setPrivacy(String householdId, PrivacyMode mode) async {
    final h = _households[householdId]!;
    _households[householdId] = h.copyWith(members: [
      for (final m in h.members) m.id == _user!.id ? m.copyWith(privacy: mode) : m,
    ]);
    _notify();
  }

  @override
  Future<void> setCurrencies(String householdId, List<Currency> currencies) async {
    _households[householdId] = _households[householdId]!.copyWith(currencies: currencies);
    _notify();
  }

  @override
  Future<void> setCategories(String householdId, List<String> customCategories) async {
    _households[householdId] =
        _households[householdId]!.copyWith(customCategories: customCategories);
    _notify();
  }

  @override
  Future<void> setFundEnabled(String householdId, bool enabled) async {
    _households[householdId] = _households[householdId]!.copyWith(fundEnabled: enabled);
    _notify();
  }

  @override
  Future<void> setFx(String householdId, FxSettings fx) async {
    _households[householdId] = _households[householdId]!.copyWith(fx: fx);
    _notify();
  }

  /// En el modo demo la cotización es fija.
  @override
  Future<FxQuote> fetchUsdRate(FxSource source) async =>
      FxQuote(150000, DateTime.now());

  @override
  Future<void> switchHousehold(String? id, {String? name}) async {
    final u = _user!;
    if (id != null && name != null) _userHouseholds.putIfAbsent(u.id, () => {})[id] = name;
    _user = _mk(u.id, u.name, id);
    _notify();
  }

  @override
  Future<void> savePushToken(String token) async {}

  @override
  Future<void> savePrefs(UserPrefs prefs) async {
    final u = _user!;
    _prefs[u.id] = prefs;
    _user = _mk(u.id, u.name, u.householdId);
    _notify();
  }

  @override
  Future<void> setWipe(String householdId, WipeRequest? wipe) async {
    _households[householdId] = _households[householdId]!.copyWith(wipe: () => wipe);
    _notify();
  }

  @override
  Future<void> wipeData(String hid, WipeScope scope) async {
    final me = _user!.id;
    bool mine(ExpenseBase e) => e.isShared || e.paidBy == me;
    _expenses[hid]?.removeWhere((_, e) => mine(e));
    _incomes[hid]?.clear();
    _settlements[hid]?.clear();
    _deletions[hid]?.clear();
    _fund[hid]?.clear();
    if (scope == WipeScope.all) {
      _recurring[hid]?.removeWhere((_, e) => mine(e));
      _budgets[hid]?.clear();
      _goals[hid]?.clear();
    }
    _notify();
  }

  // --- Movimientos ---
  bool _visible(String hid, ExpenseBase e) =>
      isVisibleTo(e, _user!.id, _households[hid]!);

  @override
  Stream<List<Expense>> watchExpenses(String hid) => _watch(() =>
      (_expenses[hid]?.values ?? const <Expense>[]).where((e) => _visible(hid, e)).toList()
        ..sort((a, b) => b.date.compareTo(a.date)));

  @override
  Stream<List<RecurringExpense>> watchRecurring(String hid) => _watch(() =>
      (_recurring[hid]?.values ?? const <RecurringExpense>[])
          .where((e) => _visible(hid, e))
          .toList());

  @override
  Stream<List<Income>> watchIncomes(String hid) =>
      _watch(() => (_incomes[hid]?.values ?? const <Income>[]).toList());

  @override
  Stream<List<Settlement>> watchSettlements(String hid) =>
      _watch(() => (_settlements[hid]?.values ?? const <Settlement>[]).toList());

  @override
  Stream<List<Budget>> watchBudgets(String hid) =>
      _watch(() => (_budgets[hid]?.values ?? const <Budget>[]).toList());

  Future<void> _put<T>(Map<String, Map<String, T>> m, String hid, String id, T v) async {
    m.putIfAbsent(hid, () => {})[id] = v;
    _notify();
  }

  Future<void> _del<T>(Map<String, Map<String, T>> m, String hid, String id) async {
    m[hid]?.remove(id);
    _notify();
  }

  @override
  Future<void> saveExpense(String hid, Expense e) =>
      _put(_expenses, hid, e.id, e.copyWith(updatedBy: _user!.id));
  /// Deja constancia del borrado si el gasto lo ven los dos.
  void _logDeletion(String hid, ExpenseBase e) {
    if (!isPublic(e, _households[hid]!.member(e.paidBy))) return;
    final r = DeletionRecord.of(e, deletedBy: _user!.id, at: DateTime.now());
    _deletions.putIfAbsent(hid, () => {})[r.id] = r;
  }

  @override
  Future<void> deleteExpense(String hid, Expense e) async {
    final cur = _expenses[hid]?[e.id];
    if (cur == null) return;
    _logDeletion(hid, cur);
    await _del(_expenses, hid, e.id);
  }
  @override
  Future<void> saveRecurring(String hid, RecurringExpense r) =>
      _put(_recurring, hid, r.id, r.copyWith(updatedBy: _user!.id));
  @override
  Future<void> setDeleteRequest(String hid, ExpenseBase e, DeleteRequest? request) async {
    switch (e) {
      case Expense():
        final cur = _expenses[hid]?[e.id] ?? (throw StateError('El gasto ya no existe'));
        await _put(_expenses, hid, e.id, cur.copyWith(deleteRequest: () => request));
      case RecurringExpense():
        final cur = _recurring[hid]?[e.id] ?? (throw StateError('El gasto ya no existe'));
        await _put(_recurring, hid, e.id, cur.copyWith(deleteRequest: () => request));
    }
  }
  @override
  Future<void> deleteRecurring(String hid, RecurringExpense r) async {
    final cur = _recurring[hid]?[r.id];
    if (cur == null) return;
    _logDeletion(hid, cur);
    await _del(_recurring, hid, r.id);
  }

  @override
  Stream<List<DeletionRecord>> watchDeletions(String hid) => _watch(() =>
      (_deletions[hid]?.values ?? const <DeletionRecord>[]).toList()
        ..sort((a, b) => b.deletedAt.compareTo(a.deletedAt)));

  @override
  Future<void> restoreDeleted(String hid, DeletionRecord record) async {
    final e = record.restoreAs(newId());
    if (e is RecurringExpense) {
      _recurring.putIfAbsent(hid, () => {})[e.id] = e.copyWith(updatedBy: _user!.id);
    } else if (e is Expense) {
      _expenses.putIfAbsent(hid, () => {})[e.id] = e.copyWith(updatedBy: _user!.id);
    }
    _deletions[hid]![record.id] = record.markRestored(_user!.id, DateTime.now());
    _notify();
  }
  @override
  Future<void> saveIncome(String hid, Income i) => _put(_incomes, hid, i.id, i);
  @override
  Future<void> deleteIncome(String hid, String id) => _del(_incomes, hid, id);
  @override
  Future<void> saveSettlement(String hid, Settlement s) => _put(_settlements, hid, s.id, s);
  @override
  Future<void> setSettlementStatus(String hid, String id, SettlementStatus status) async {
    final x = _settlements[hid]?[id];
    if (x == null) throw StateError('El pago ya no existe');
    await _put(_settlements, hid, id, x.withStatus(status));
  }
  @override
  Future<void> deleteSettlement(String hid, String id) => _del(_settlements, hid, id);
  @override
  Future<void> saveBudget(String hid, Budget b) => _put(_budgets, hid, b.id, b);
  @override
  Future<void> deleteBudget(String hid, String id) => _del(_budgets, hid, id);

  @override
  Stream<List<FundMovement>> watchFund(String hid) => _watch(() =>
      (_fund[hid]?.values ?? const <FundMovement>[]).toList()
        ..sort((a, b) => b.date.compareTo(a.date)));
  @override
  Future<void> saveFundMovement(String hid, FundMovement m) => _put(_fund, hid, m.id, m);
  @override
  Future<void> deleteFundMovement(String hid, String id) => _del(_fund, hid, id);

  @override
  Stream<List<Goal>> watchGoals(String hid) =>
      _watch(() => (_goals[hid]?.values ?? const <Goal>[]).toList());
  @override
  Future<void> saveGoal(String hid, Goal g) => _put(_goals, hid, g.id, g);
  @override
  Future<void> deleteGoal(String hid, String id) => _del(_goals, hid, id);

  String _code() => List.generate(
      6, (_) => 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'[_rand.nextInt(32)]).join();

  /// Datos de ejemplo: una pareja con sueldos distintos y algunos gastos.
  void _seedDemo() {
    const hid = 'demo';
    const a = 'ana', b = 'juan';
    final now = YearMonth.now();
    final today = DateTime.now();
    _userHouseholds[a] = {hid: 'Casa'};
    _userHouseholds[b] = {hid: 'Casa'};
    _user = _mk(a, 'Ana', hid);
    _households[hid] = const Household(id: hid, name: 'Casa', fundEnabled: true, members: [
      Member(id: a, name: 'Ana'),
      Member(id: b, name: 'Juan', privacy: PrivacyMode.perExpense),
    ]);
    _incomes[hid] = {
      'i1': Income(id: 'i1', memberId: a, description: 'Sueldo', amount: 180000000, currency: Currency.ars, month: now),
      'i2': Income(id: 'i2', memberId: b, description: 'Sueldo', amount: 120000000, currency: Currency.ars, month: now),
    };
    const prop = {a: 60.0, b: 40.0};
    const half = {a: 50.0, b: 50.0};
    _recurring[hid] = {
      'r1': RecurringExpense(id: 'r1', description: 'Alquiler', category: 'Alquiler / Expensas', amount: 65000000, currency: Currency.ars, paidBy: a, isShared: true, split: prop, dayOfMonth: 5, start: now.add(-2)),
      'r2': RecurringExpense(id: 'r2', description: 'Streaming', category: 'Suscripciones', amount: 1200, currency: Currency.usd, paidBy: b, isShared: true, split: half, start: now.add(-2)),
    };
    _expenses[hid] = {
      'e1': Expense(id: 'e1', description: 'Supermercado semanal', category: 'Supermercado', amount: 8550000, currency: Currency.ars, date: today, paidBy: b, isShared: true, split: prop, firstInstallment: now),
      'e2': Expense(id: 'e2', description: 'Heladera', category: 'Hogar', amount: 120000000, currency: Currency.ars, date: today.subtract(const Duration(days: 40)), paidBy: a, isShared: true, split: half, installments: 6, firstInstallment: now.add(-1)),
      'e3': Expense(id: 'e3', description: 'Cena', category: 'Salidas', amount: 4200000, currency: Currency.ars, date: today.subtract(const Duration(days: 3)), paidBy: b, isShared: true, split: half, firstInstallment: now),
      'e4': Expense(id: 'e4', description: 'Zapatillas', category: 'Ropa', amount: 15000000, currency: Currency.ars, date: today.subtract(const Duration(days: 2)), paidBy: a, isShared: false, split: const {a: 100}, firstInstallment: now),
      'e6': Expense(id: 'e6', description: 'Supermercado', category: 'Supermercado', amount: 31000000, currency: Currency.ars, date: DateTime(now.add(-1).year, now.add(-1).month, 12), paidBy: a, isShared: true, split: prop, firstInstallment: now.add(-1)),
      'e7': Expense(id: 'e7', description: 'Supermercado', category: 'Supermercado', amount: 24500000, currency: Currency.ars, date: DateTime(now.add(-2).year, now.add(-2).month, 9), paidBy: b, isShared: true, split: prop, firstInstallment: now.add(-2)),
      'e8': Expense(id: 'e8', description: 'Nafta', category: 'Transporte', amount: 6800000, currency: Currency.ars, date: today.subtract(const Duration(days: 5)), paidBy: a, isShared: true, split: half, firstInstallment: now),
      'e5': Expense(id: 'e5', description: 'Regalo sorpresa', category: 'Regalos', amount: 3000000, currency: Currency.ars, date: today.subtract(const Duration(days: 1)), paidBy: b, isShared: false, split: const {b: 100}, firstInstallment: now, visibleToPartner: false),
    };
    _goals[hid] = {
      'g1': Goal(id: 'g1', name: 'Vacaciones', target: 300000000, currency: Currency.ars, deadline: now.add(5), contributions: [
        Contribution(memberId: a, amount: 60000000, date: today.subtract(const Duration(days: 35))),
        Contribution(memberId: b, amount: 40000000, date: today.subtract(const Duration(days: 33))),
        Contribution(memberId: a, amount: 30000000, date: today.subtract(const Duration(days: 4))),
      ]),
    };
    // Juan avisó que le pagó a Ana; falta que ella lo confirme.
    _settlements[hid] = {
      'x1': Settlement(id: 'x1', from: b, to: a, amount: 5000000, currency: Currency.ars, date: today, createdBy: b, status: SettlementStatus.pending),
    };
    // Juan borró una compra y quedó en el registro.
    final borrado = Expense(id: 'd1', description: 'Pedido delivery', category: 'Salidas', amount: 1850000, currency: Currency.ars, date: today.subtract(const Duration(days: 6)), paidBy: b, isShared: true, split: half, firstInstallment: now);
    _deletions[hid] = {
      'expenses_d1': DeletionRecord.of(borrado, deletedBy: b, at: today.subtract(const Duration(days: 2))),
    };
    // Ana le da plata a Juan para las compras de la casa.
    _fund[hid] = {
      'f1': FundMovement(id: 'f1', memberId: a, amount: 30000000, currency: Currency.ars, date: DateTime(now.year, now.month, 1), note: 'Para la casa', createdBy: a),
    };
    _expenses[hid]!.addAll({
      'k1': Expense(id: 'k1', description: 'Verdulería', category: 'Supermercado', amount: 1250000, currency: Currency.ars, date: today, paidBy: b, isShared: true, split: const {}, firstInstallment: now, fromFund: true),
      'k2': Expense(id: 'k2', description: 'Artículos de limpieza', category: 'Limpieza', amount: 1800000, currency: Currency.ars, date: today.subtract(const Duration(days: 1)), paidBy: b, isShared: true, split: const {}, firstInstallment: now, fromFund: true),
    });
    _budgets[hid] = {
      'b1': const Budget(id: 'b1', category: 'Supermercado', limit: 40000000, currency: Currency.ars),
      'b2': const Budget(id: 'b2', category: 'Salidas', limit: 5000000, currency: Currency.ars),
    };
  }
}
