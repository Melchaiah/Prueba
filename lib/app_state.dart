import 'dart:async';

import 'package:flutter/widgets.dart';

import 'data/repository.dart';
import 'logic/finance.dart';
import 'logic/plan.dart';
import 'logic/money.dart';
import 'models/models.dart';
import 'services/notifier.dart';

/// Cómo se agrupan los movimientos en la lista.
enum GroupBy { day, person, category }

/// De dónde sale la plata de un gasto.
enum MovementKind {
  /// Del fondo común.
  fund,

  /// Compartido entre los dos (genera saldo entre ustedes).
  shared,

  /// De una sola persona.
  personal;

  static MovementKind of(ExpenseBase e) => e.fromFund
      ? MovementKind.fund
      : e.isShared
          ? MovementKind.shared
          : MovementKind.personal;
}

/// Datos del hogar en vivo. Se suscribe a todas las colecciones y avisa a
/// la UI cuando algo cambia (incluidos los cambios que hace la pareja).
class HouseholdState extends ChangeNotifier {
  HouseholdState(this.repo, this.user, {Notifier? notifier, this.partnerAlerts = true})
      : notifier = notifier ?? SilentNotifier() {
    final hid = user.householdId!;
    // Los errores de escucha los reintenta el repositorio; acá solo se evita
    // que un error suelto tire abajo la app.
    void ignore(Object _) {}
    _subs.addAll([
      repo.watchHousehold(hid).listen(_onHousehold, onError: ignore),
      repo.watchExpenses(hid).listen(_onExpenses, onError: ignore),
      repo.watchRecurring(hid).listen(_onRecurring, onError: ignore),
      repo.watchIncomes(hid).listen((v) => _loaded('incomes', () => incomes = v), onError: ignore),
      repo.watchSettlements(hid).listen(_onSettlements, onError: ignore),
      repo.watchBudgets(hid).listen((v) => _loaded('budgets', () => budgets = v), onError: ignore),
      repo.watchGoals(hid).listen((v) => _loaded('goals', () => goals = v), onError: ignore),
      repo.watchDeletions(hid).listen(_onDeletions, onError: ignore),
      repo.watchFund(hid).listen(_onFund, onError: ignore),
    ]);
  }

  final Repository repo;

  /// Muestra los avisos del sistema.
  final Notifier notifier;

  // ------------------------------------------------------------ Avisos
  //
  // Se avisa solo de lo que cambia DESPUÉS de cargar los datos: al abrir la
  // app no se repiten avisos viejos (lo pendiente se ve en el Resumen).

  static const _streams = {
    'household', 'expenses', 'recurring', 'incomes', 'settlements', 'budgets', 'goals',
    'deletions', 'fund',
  };
  final _loadedStreams = <String>{};

  /// Todos los datos llegaron al menos una vez.
  bool get loaded => _loadedStreams.length == _streams.length;

  void _loaded(String stream, VoidCallback update) {
    final wasLoaded = loaded;
    _set(() {
      update();
      _loadedStreams.add(stream);
    });
    if (!wasLoaded && loaded) {
      _budgetLevels = _currentBudgetLevels();
    } else if (loaded) {
      _checkBudgets();
    }
  }

  /// [tag] es la misma que usa el servidor para el aviso push de la misma
  /// novedad (ver functions/notify.js): así no se ve dos veces.
  void _notify(String title, String body, String tag) {
    if (partnerAlerts) notifier.show(title, body, tag: tag);
  }

  /// Si la app avisa por su cuenta lo que hace la pareja. En el celular es
  /// false: eso llega por push (functions/), y si la app también avisara, al
  /// abrirla mostraría de nuevo lo que ya llegó por push.
  final bool partnerAlerts;

  /// Pedidos de borrado que retiré yo (no hay que avisarme que se "rechazaron").
  final _closedByMe = <String>{};

  String _money(int cents, Currency c) => formatMoney(cents, c, compact: true);

  void _onExpenses(List<Expense> v) {
    final before = {for (final e in expenses) e.id: e};
    final first = !_loadedStreams.contains('expenses');
    _loaded('expenses', () => expenses = v);
    if (!first) _compareMovements(before, v);
  }

  void _onRecurring(List<RecurringExpense> v) {
    final before = {for (final e in recurring) e.id: e};
    final first = !_loadedStreams.contains('recurring');
    _loaded('recurring', () => recurring = v);
    if (!first) _compareMovements(before, v);
  }

  /// Contenido de un gasto sin los datos de control, para saber si cambió.
  static String _content(ExpenseBase e) {
    final m = switch (e) {
      Expense() => e.toMap(),
      RecurringExpense() => e.toMap(),
      _ => <String, dynamic>{},
    }
      ..remove('deleteRequest')
      ..remove('updatedBy');
    return m.toString();
  }

  /// Avisos por gastos nuevos, modificados y pedidos de borrado.
  void _compareMovements(Map<String, ExpenseBase> before, List<ExpenseBase> after) {
    final now = {for (final e in after) e.id: e};
    String amount(ExpenseBase e) =>
        _money(e is RecurringExpense ? e.amount : (e as Expense).amount, e.currency);
    String label(ExpenseBase e) => '"${e.description}" (${amount(e)})';
    for (final e in after) {
      final old = before[e.id];
      final req = e.deleteRequest;
      if (old == null) {
        // Quien lo cargó (o, en gastos viejos, quien lo pagó).
        final author = e.updatedBy ?? e.paidBy;
        if (user.prefs.notifyExpenses && e.isShared && author != me) {
          _notify('${nameOf(author)} cargó un gasto${e is RecurringExpense ? ' fijo' : ''}',
              '${e.description} · ${amount(e)}', 'gasto-${e.id}-nuevo');
        }
        continue;
      }
      final oldReq = old.deleteRequest;
      if (req != null && oldReq == null && req.by != me) {
        _notify('${nameOf(req.by)} quiere borrar un gasto',
            '${label(e)}. Entrá a la app para aceptar o rechazar.', 'gasto-${e.id}-borrar');
      } else if (req == null && oldReq != null && oldReq.by == me) {
        if (!_closedByMe.remove(e.id)) {
          _notify('Pedido de borrado rechazado', '${nameOf(e.paidBy)} prefirió dejar ${label(e)}.',
              'gasto-${e.id}-borrar-no');
        }
      } else if (user.prefs.notifyExpenses &&
          e.updatedBy != null &&
          e.updatedBy != me &&
          (e.isShared || e.paidBy == me) &&
          _content(e) != _content(old)) {
        _notify('${nameOf(e.updatedBy!)} modificó un gasto', label(e), 'gasto-${e.id}-editado');
      }
    }
    for (final old in before.values) {
      if (!now.containsKey(old.id) && old.deleteRequest?.by == me) {
        _notify('Gasto borrado', '${nameOf(old.paidBy)} aceptó borrar ${label(old)}.',
            'borrado-${DeletionRecord.idFor(old)}');
      }
    }
  }

  void _onSettlements(List<Settlement> v) {
    final before = {for (final x in settlements) x.id: x};
    final first = !_loadedStreams.contains('settlements');
    _loaded('settlements', () => settlements = v);
    if (first) return;
    for (final x in v) {
      final old = before[x.id];
      final amount = _money(x.amount, x.currency);
      if (x.isPending && x.createdBy != me && (old == null || !old.isPending)) {
        _notify('Pago para confirmar', settlementQuestion(x), 'pago-${x.id}-pendiente');
      } else if (x.createdBy == me && old != null && old.isPending) {
        final who = nameOf(x.createdBy == x.from ? x.to : x.from);
        if (x.isConfirmed) {
          _notify('Pago confirmado', '$who confirmó el pago de $amount.', 'pago-${x.id}-confirmado');
        }
        if (x.isRejected) {
          _notify('Pago no confirmado', '$who no confirmó el pago de $amount.',
              'pago-${x.id}-rechazado');
        }
      }
    }
  }

  Map<String, BudgetLevel> _budgetLevels = {};

  Map<String, BudgetLevel> _currentBudgetLevels() {
    final now = YearMonth.now();
    final summary = summarizeMonth(
        month: now, charges: chargesForMonth(now, expenses, recurring), incomes: const []);
    return {
      for (final b in budgetStatuses(budgets, summary)) '${b.budget.id}/${now.key}': b.level,
    };
  }

  /// Avisa cuando un presupuesto del mes en curso pasa a "cerca del tope" o
  /// "se pasaron". Cada nivel se avisa una vez.
  void _checkBudgets() {
    final levels = _currentBudgetLevels();
    if (user.prefs.notifyBudgets) {
      for (final b in budgets) {
        final key = '${b.id}/${YearMonth.now().key}';
        final level = levels[key];
        final old = _budgetLevels[key] ?? BudgetLevel.ok;
        if (level == null || level.index <= old.index) continue;
        // Los presupuestos solo los calcula la app: este aviso va siempre.
        notifier.show(
          level == BudgetLevel.exceeded ? 'Se pasaron del presupuesto' : 'Cerca del tope',
          level == BudgetLevel.exceeded
              ? '${b.category} superó el tope de ${_money(b.limit, b.currency)}.'
              : '${b.category} ya usó el 80% de ${_money(b.limit, b.currency)}.',
          tag: 'presupuesto-$key-${level.name}',
        );
      }
    }
    // Se guarda el máximo alcanzado, así bajar y volver a subir no repite.
    for (final e in levels.entries) {
      final old = _budgetLevels[e.key];
      if (old == null || e.value.index > old.index) _budgetLevels[e.key] = e.value;
    }
  }

  void _onFund(List<FundMovement> v) {
    final before = {for (final m in fund) m.id};
    final first = !_loadedStreams.contains('fund');
    _loaded('fund', () => fund = v);
    if (first || !user.prefs.notifyExpenses) return;
    for (final m in v) {
      if (before.contains(m.id) || m.createdBy == me) continue;
      final who = nameOf(m.memberId);
      _notify(
        m.isWithdrawal ? '$who sacó plata del fondo' : '$who puso plata en el fondo',
        _money(m.amount.abs(), m.currency) + (m.note.isEmpty ? '' : ' · ${m.note}'),
        'fondo-${m.id}',
      );
    }
  }

  void _onDeletions(List<DeletionRecord> v) {
    final before = {for (final r in deletions) r.id: r};
    final first = !_loadedStreams.contains('deletions');
    _loaded('deletions', () => deletions = v);
    if (first) return;
    for (final r in v) {
      final old = before[r.id];
      final what = '"${r.description}" (${_money(r.amount, r.currency)})';
      if (old == null && r.deletedBy != me && r.requestedBy != me) {
        // Los que pedí yo ya se avisan como "Gasto borrado".
        _notify('${nameOf(r.deletedBy)} borró un gasto',
            '$what. Queda en el registro de gastos borrados.', 'borrado-${r.id}');
      } else if (old != null && !old.restored && r.restored && r.restoredBy != me) {
        _notify('${nameOf(r.restoredBy!)} restauró un gasto', what, 'borrado-${r.id}-restaurado');
      }
    }
  }

  // ------------------------------------------------- Pagos entre ustedes

  /// Texto para quien tiene que confirmar un pago pendiente.
  String settlementQuestion(Settlement x) {
    final amount = formatMoney(x.amount, x.currency, compact: true);
    final author = nameOf(x.createdBy ?? x.from);
    return x.createdBy == x.from
        ? '$author dice que te pagó $amount. ¿Lo recibiste?'
        : '$author registró que le pagaste $amount. ¿Es correcto?';
  }

  /// Pagos que esperan que YO los confirme.
  List<Settlement> get settlementsToConfirm => [
        for (final x in settlements)
          if (x.isPending && x.createdBy != null && x.createdBy != me) x,
      ];

  /// Pagos que registré y todavía no se confirmaron (o me rechazaron).
  List<Settlement> get mySettlementsWaiting => [
        for (final x in settlements)
          if (x.createdBy == me && !x.isConfirmed) x,
      ];

  // ------------------------------------------------------ Fondo común

  bool get fundEnabled => household?.fundEnabled ?? false;

  FundStatus fundStatusFor(Currency c, [YearMonth? m]) => fundStatus(
        month: m ?? month,
        currency: c,
        movements: fund,
        expenses: expenses,
        recurring: recurring,
      );

  /// Monedas con movimiento en el fondo; la principal siempre.
  List<Currency> get fundCurrencies => {
        mainCurrency,
        for (final m in fund) m.currency,
        for (final e in [...expenses, ...recurring])
          if (e.fromFund) e.currency,
      }.toList();

  Future<void> setFundEnabled(bool v) => repo.setFundEnabled(hid, v);

  /// Pone (o con [amount] negativo, saca) plata del fondo.
  Future<void> moveFund({
    required String memberId,
    required int amount,
    required Currency currency,
    String note = '',
  }) =>
      repo.saveFundMovement(
        hid,
        FundMovement(
          id: repo.newId(),
          memberId: memberId,
          amount: amount,
          currency: currency,
          date: DateTime.now(),
          note: note,
          createdBy: me,
        ),
      );

  Future<void> deleteFundMovement(FundMovement m) => repo.deleteFundMovement(hid, m.id);

  // ------------------------------------------------------ Borrar gastos

  List<ExpenseBase> get _allExpenses => [...expenses, ...recurring];

  /// Hay que pedirle permiso a la pareja para borrar este gasto: es
  /// compartido y lo pagó ella.
  bool needsDeleteApproval(ExpenseBase e) => partner != null && e.paidBy != me;

  /// Pedidos de borrado sobre gastos que pagué yo.
  List<ExpenseBase> get deleteRequestsToAnswer => [
        for (final e in _allExpenses)
          if (e.deleteRequest != null && e.deleteRequest!.by != me && e.paidBy == me) e,
      ];

  /// Pedidos de borrado que hice yo y esperan respuesta.
  List<ExpenseBase> get myDeleteRequests => [
        for (final e in _allExpenses)
          if (e.deleteRequest?.by == me) e,
      ];

  Future<void> deleteMovement(ExpenseBase e) => e is RecurringExpense
      ? repo.deleteRecurring(hid, e)
      : repo.deleteExpense(hid, e as Expense);

  Future<void> restoreDeleted(DeletionRecord r) => repo.restoreDeleted(hid, r);

  /// Si puedo restaurar un gasto borrado: los compartidos cualquiera, los
  /// personales solo su dueño.
  bool canRestore(DeletionRecord r) => !r.restored && (r.isShared || r.paidBy == me);

  Future<void> requestDelete(ExpenseBase e) =>
      repo.setDeleteRequest(hid, e, DeleteRequest(by: me, at: DateTime.now()));

  Future<void> cancelDeleteRequest(ExpenseBase e) {
    _closedByMe.add(e.id);
    return repo.setDeleteRequest(hid, e, null);
  }

  /// Quien pagó el gasto acepta (se borra) o lo deja como está.
  Future<void> answerDeleteRequest(ExpenseBase e, {required bool accept}) =>
      accept ? deleteMovement(e) : repo.setDeleteRequest(hid, e, null);

  /// Cosas que necesitan una respuesta mía (para el globito del Resumen).
  int get pendingActions =>
      deleteRequestsToAnswer.length +
      settlementsToConfirm.length +
      settlements.where((x) => x.createdBy == me && x.isRejected).length +
      (household?.wipe != null && household!.wipe!.requestedBy != me && !household!.wipe!.approved
          ? 1
          : 0);

  /// Registra un pago. Si hay pareja, queda pendiente hasta que lo confirme.
  Future<void> registerSettlement(Debt debt, int amount, Currency currency) =>
      repo.saveSettlement(
        hid,
        Settlement(
          id: repo.newId(),
          from: debt.from,
          to: debt.to,
          amount: amount,
          currency: currency,
          date: DateTime.now(),
          createdBy: me,
          status: partner == null ? SettlementStatus.confirmed : SettlementStatus.pending,
        ),
      );

  Future<void> answerSettlement(Settlement x, {required bool confirmed}) =>
      repo.setSettlementStatus(
          hid, x.id, confirmed ? SettlementStatus.confirmed : SettlementStatus.rejected);

  Future<void> resendSettlement(Settlement x) =>
      repo.setSettlementStatus(hid, x.id, SettlementStatus.pending);

  Future<void> cancelSettlement(Settlement x) => repo.deleteSettlement(hid, x.id);

  /// Se actualiza cuando cambian sus preferencias o su lista de hogares.
  AppUser user;
  final _subs = <StreamSubscription>[];

  Household? household;
  List<Expense> expenses = [];
  List<RecurringExpense> recurring = [];
  List<Income> incomes = [];
  List<Settlement> settlements = [];
  List<Budget> budgets = [];
  List<Goal> goals = [];

  /// Plata que entró y salió del fondo común, de lo más nuevo a lo más viejo.
  List<FundMovement> fund = [];

  /// Registro de gastos borrados, del más nuevo al más viejo.
  List<DeletionRecord> deletions = [];

  // --- Filtros de la pestaña Movimientos ---
  /// Quién pagó (null = todos).
  String? filterPayer;

  /// Tipo de gasto a mostrar (null = todos).
  MovementKind? filterKind;
  GroupBy groupBy = GroupBy.day;

  void setFilter({
    String? Function()? payer,
    MovementKind? Function()? kind,
    GroupBy? group,
  }) =>
      _set(() {
        if (payer != null) filterPayer = payer();
        if (kind != null) filterKind = kind();
        if (group != null) groupBy = group;
      });

  // --- Cotización del dólar ---
  /// Centavos de peso por dólar; null si todavía no se pudo obtener.
  FxQuote? usdQuote;
  bool fxLoading = false;
  bool fxFailed = false;
  FxSettings? _fxLoaded;

  FxSettings get fx => household?.fx ?? const FxSettings();

  /// La cotización solo tiene sentido si el hogar usa pesos y dólares.
  bool get fxEnabled =>
      currencies.contains(Currency.ars) && currencies.contains(Currency.usd);

  /// Vuelve a consultar la cotización (o toma la manual).
  Future<void> refreshFx() async {
    final settings = fx;
    _fxLoaded = settings;
    if (settings.source == FxSource.manual) {
      _set(() {
        usdQuote = settings.manual > 0 ? FxQuote(settings.manual) : null;
        fxLoading = false;
        fxFailed = false;
      });
      return;
    }
    _set(() => fxLoading = true);
    try {
      final q = await repo.fetchUsdRate(settings.source);
      if (_fxLoaded != settings) return; // cambió la fuente mientras tanto
      _set(() {
        usdQuote = q;
        fxFailed = false;
      });
    } catch (_) {
      if (_fxLoaded == settings) _set(() => fxFailed = true);
    } finally {
      if (_fxLoaded == settings) _set(() => fxLoading = false);
    }
  }

  /// Categorías del hogar (las de la app más las propias).
  List<String> get categories =>
      household?.categories ?? const Household(id: '', name: '', members: []).categories;

  /// Mes que se está mirando en las pantallas.
  YearMonth month = YearMonth.now();

  /// Refresca las pantallas si cambiaron las preferencias o los hogares.
  void updateUser(AppUser u) {
    if (identical(u, user)) return;
    user = u;
    scheduleMicrotask(() => _set(() {}));
  }

  bool _wiping = false;
  String? _wipeDone;
  bool _disposed = false;

  void _onHousehold(Household h) {
    final oldWipe = household?.wipe;
    final first = !_loadedStreams.contains('household');
    _loaded('household', () => household = h);
    final w = h.wipe;
    if (!first && w != null && oldWipe == null && w.requestedBy != me) {
      _notify('Pedido para borrar datos',
          '${nameOf(w.requestedBy)} pidió borrar datos del hogar. Entrá a la app para responder.',
          'borrado-datos');
    }
    // Mantiene al día el nombre del hogar guardado en la cuenta.
    if (user.households[h.id] != h.name) {
      repo.switchHousehold(h.id, name: h.name).catchError((_) {});
    }
    _runApprovedWipe(h);
    if (fxEnabled && _fxLoaded != h.fx) {
      if (_fxLoaded != null && _fxLoaded!.source != h.fx.source) usdQuote = null;
      refreshFx();
    }
  }

  /// Cuando el borrado fue aceptado, cada app borra lo que le corresponde.
  /// Quien lo pidió, además, cierra el pedido.
  Future<void> _runApprovedWipe(Household h) async {
    final w = h.wipe;
    if (w == null) {
      _wipeDone = null;
      return;
    }
    // Cada pedido aprobado se procesa una sola vez en esta app.
    final key = '${w.requestedBy}/${w.scope.name}/${w.approvedBy}';
    if (!w.approved || _wiping || _wipeDone == key) return;
    _wiping = true;
    try {
      await repo.wipeData(h.id, w.scope);
      _wipeDone = key;
      if (w.requestedBy == me) await repo.setWipe(h.id, null);
    } catch (_) {
      // Se reintenta la próxima vez que llegue el hogar.
    } finally {
      _wiping = false;
    }
  }

  /// Pide borrar los datos. Si no hay pareja en el hogar, borra directamente.
  Future<void> requestWipe(WipeScope scope) async {
    if (partner == null) return repo.wipeData(hid, scope);
    await repo.setWipe(hid, WipeRequest(requestedBy: me, scope: scope));
  }

  Future<void> approveWipe() async {
    final w = household?.wipe;
    if (w == null || w.requestedBy == me) return;
    await repo.setWipe(
        hid, WipeRequest(requestedBy: w.requestedBy, scope: w.scope, approvedBy: me));
  }

  Future<void> cancelWipe() => repo.setWipe(hid, null);

  List<Currency> get currencies => household?.currencies ?? defaultCurrencies;
  Currency get mainCurrency => currencies.first;
  Entitlements get entitlements => Entitlements.of(household);

  String get hid => user.householdId!;
  String get me => user.id;
  Member? get partner => household?.partnerOf(me);
  List<String> get memberIds => household?.members.map((m) => m.id).toList() ?? [me];

  String nameOf(String id) =>
      id == me ? 'Vos' : household?.member(id)?.name ?? 'Tu pareja';

  void setMonth(YearMonth m) => _set(() => month = m);

  void _set(VoidCallback f) {
    if (_disposed) return;
    f();
    notifyListeners();
  }

  List<Charge> get monthCharges => chargesForMonth(month, expenses, recurring);

  MonthSummary get summary =>
      summarizeMonth(month: month, charges: monthCharges, incomes: incomes);

  /// Saldo acumulado hasta el mes actual (las cuotas futuras no cuentan).
  Map<Currency, Map<String, int>> get balances => computeBalances(
        memberIds: memberIds,
        charges: chargesUpTo(YearMonth.now(), expenses, recurring),
        settlements: settlements,
      );

  Shares proportional(Currency c) =>
      proportionalSplit(memberIds, incomes, month, currency: c);

  @override
  void dispose() {
    _disposed = true;
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }
}

/// Da acceso a [HouseholdState] desde cualquier pantalla.
class HouseholdScope extends InheritedNotifier<HouseholdState> {
  const HouseholdScope({super.key, required HouseholdState state, required super.child})
      : super(notifier: state);

  static HouseholdState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<HouseholdScope>()!.notifier!;
}

/// Da acceso al repositorio (y a si estamos en modo demo).
class RepoScope extends InheritedWidget {
  const RepoScope({
    super.key,
    required this.repo,
    required this.demo,
    this.user,
    required super.child,
  });
  final Repository repo;
  final bool demo;

  /// Usuario logueado (null en la pantalla de login).
  final AppUser? user;

  static RepoScope of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<RepoScope>()!;

  @override
  bool updateShouldNotify(RepoScope old) => old.repo != repo || old.user != user;
}
