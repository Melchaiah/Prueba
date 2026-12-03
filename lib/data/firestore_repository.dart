import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../logic/finance.dart';
import 'fx_service.dart';
import '../models/models.dart';
import 'repository.dart';

/// Implementación con Firebase Auth + Cloud Firestore.
///
/// Estructura:
///   users/{uid}                         {name, householdId, households: {hid: nombre}, prefs}
///   invites/{codigo}                    {householdId, householdName, createdBy}
///   households/{hid}                    {name, memberIds, members: {uid: {name, privacy}},
///                                        currencies, wipe, plan, categories, fx,
///                                        fundEnabled}
///   households/{hid}/expenses/{id}      Expense + {public}
///   households/{hid}/recurring/{id}     RecurringExpense + {public}
///   households/{hid}/incomes/{id}
///   households/{hid}/settlements/{id}
///   households/{hid}/budgets/{id}
///   households/{hid}/goals/{id}
///   households/{hid}/fund/{id}             plata que entra o sale del fondo común
///   households/{hid}/deletions/{col_id}  registro de gastos borrados
///
/// La privacidad se aplica en el servidor (ver firestore.rules): un gasto con
/// `public == false` solo lo puede leer quien lo pagó.
class FirestoreRepository implements Repository {
  FirestoreRepository({FirebaseAuth? auth, FirebaseFirestore? db})
      : _auth = auth ?? FirebaseAuth.instance,
        _db = db ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _db;
  final _rand = Random.secure();

  String get _uid => _auth.currentUser!.uid;

  DocumentReference<Map<String, dynamic>> _household(String hid) =>
      _db.collection('households').doc(hid);
  CollectionReference<Map<String, dynamic>> _col(String hid, String name) =>
      _household(hid).collection(name);

  @override
  String newId() => _db.collection('_').doc().id;

  // --- Sesión ---
  @override
  Stream<AppUser?> watchUser() {
    return _auth.authStateChanges().asyncExpand((u) {
      if (u == null) return Stream.value(null);
      return _retry(() => _db.collection('users').doc(u.uid).snapshots()).map((s) {
        final d = s.data();
        final current = d?['householdId'] as String?;
        final households = <String, String>{
          for (final e in (d?['households'] as Map? ?? {}).entries)
            e.key as String: e.value as String? ?? '',
        };
        // Cuentas creadas antes de que existiera la lista de hogares.
        if (current != null) households.putIfAbsent(current, () => '');
        return AppUser(
          id: u.uid,
          name: d?['name'] as String? ?? u.displayName ?? u.email ?? 'Yo',
          householdId: current,
          households: households,
          prefs: UserPrefs.fromMap(d?['prefs'] as Map?),
        );
      });
    });
  }

  @override
  Future<void> signIn(String email, String password) =>
      _auth.signInWithEmailAndPassword(email: email.trim(), password: password);

  @override
  Future<void> register(String name, String email, String password) async {
    final cred = await _auth.createUserWithEmailAndPassword(
        email: email.trim(), password: password);
    await cred.user!.updateDisplayName(name);
    await _db.collection('users').doc(cred.user!.uid).set({'name': name});
  }

  /// Token de avisos de este celular (se borra de la cuenta al salir).
  String? _pushToken;

  @override
  Future<void> savePushToken(String token) async {
    _pushToken = token;
    await _db.collection('users').doc(_uid).set({
      'fcmTokens': {token: DateTime.now().millisecondsSinceEpoch},
    }, SetOptions(merge: true));
  }

  @override
  Future<void> signOut() async {
    // Que no le sigan llegando a este celular los avisos de esta cuenta.
    final token = _pushToken;
    if (token != null && _auth.currentUser != null) {
      try {
        await _db.collection('users').doc(_uid).update({'fcmTokens.$token': FieldValue.delete()});
      } catch (_) {}
    }
    await _auth.signOut();
  }

  Future<String> _myName() async {
    final d = await _db.collection('users').doc(_uid).get();
    return d.data()?['name'] as String? ?? _auth.currentUser?.displayName ?? 'Yo';
  }

  // --- Hogar ---
  @override
  Future<String> createHousehold(String name) async {
    final hid = newId();
    final code = _code();
    final batch = _db.batch()
      ..set(_household(hid), {
        'name': name,
        'memberIds': [_uid],
        'members': {
          _uid: Member(id: _uid, name: await _myName()).toMap(),
        },
        'inviteCode': code,
        'currencies': [for (final c in defaultCurrencies) c.code],
      })
      ..set(_db.collection('invites').doc(code),
          {'householdId': hid, 'householdName': name, 'createdBy': _uid})
      ..set(
          _db.collection('users').doc(_uid),
          {
            'householdId': hid,
            'households': {hid: name},
          },
          SetOptions(merge: true));
    await batch.commit();
    return code;
  }

  @override
  Future<void> joinHousehold(String inviteCode) async {
    final code = inviteCode.trim().toUpperCase();
    final invite = await _db.collection('invites').doc(code).get();
    if (!invite.exists) throw StateError('Código de invitación inválido');
    final hid = invite.data()!['householdId'] as String;
    final batch = _db.batch()
      ..update(_household(hid), {
        'memberIds': FieldValue.arrayUnion([_uid]),
        'members.$_uid': Member(id: _uid, name: await _myName()).toMap(),
        'inviteCode': FieldValue.delete(),
      })
      ..delete(invite.reference)
      ..set(
          _db.collection('users').doc(_uid),
          {
            'householdId': hid,
            'households': {hid: invite.data()!['householdName'] as String? ?? ''},
          },
          SetOptions(merge: true));
    await batch.commit();
  }

  Household _householdFrom(DocumentSnapshot<Map<String, dynamic>> s) {
    final d = s.data()!;
    final ids = List<String>.from(d['memberIds'] as List);
    final members = (d['members'] as Map<String, dynamic>? ?? {});
    return Household(
      id: s.id,
      name: d['name'] as String? ?? 'Hogar',
      inviteCode: d['inviteCode'] as String?,
      plan: d['plan'] as String? ?? 'free',
      wipe: WipeRequest.fromMap(d['wipe'] as Map?),
      customCategories: [for (final c in d['categories'] as List? ?? []) c as String],
      fx: FxSettings.fromMap(d['fx'] as Map?),
      fundEnabled: d['fundEnabled'] as bool? ?? false,
      currencies: () {
        final list = [for (final c in d['currencies'] as List? ?? []) Currency.parse(c as String?)];
        return list.isEmpty ? defaultCurrencies : list;
      }(),
      members: [
        for (final id in ids)
          Member.fromMap(id, Map<String, dynamic>.from(members[id] as Map? ?? {})),
      ],
    );
  }

  @override
  Stream<Household> watchHousehold(String hid) =>
      _retry(() => _household(hid).snapshots()).where((s) => s.exists).map(_householdFrom);

  Future<Member?> _me(String hid) async =>
      _householdFrom(await _household(hid).get()).member(_uid);

  @override
  Future<void> setPrivacy(String hid, PrivacyMode mode) async {
    await _household(hid).update({'members.$_uid.privacy': mode.name});
    // Recalcula `public` en mis gastos personales con la nueva configuración.
    final me = (await _me(hid))!.copyWith(privacy: mode);
    final batch = _db.batch();
    final exp = await _col(hid, 'expenses')
        .where('paidBy', isEqualTo: _uid)
        .where('isShared', isEqualTo: false)
        .get();
    for (final d in exp.docs) {
      batch.update(d.reference, {'public': isPublic(Expense.fromMap(d.id, d.data()), me)});
    }
    final rec = await _col(hid, 'recurring')
        .where('paidBy', isEqualTo: _uid)
        .where('isShared', isEqualTo: false)
        .get();
    for (final d in rec.docs) {
      batch.update(d.reference,
          {'public': isPublic(RecurringExpense.fromMap(d.id, d.data()), me)});
    }
    await batch.commit();
  }

  @override
  Future<void> setCurrencies(String hid, List<Currency> currencies) =>
      _household(hid).update({
        'currencies': [for (final c in currencies) c.code],
      });

  @override
  Future<void> setCategories(String hid, List<String> customCategories) =>
      _household(hid).update({'categories': customCategories});

  @override
  Future<void> setFundEnabled(String hid, bool enabled) =>
      _household(hid).update({'fundEnabled': enabled});

  @override
  Future<void> setFx(String hid, FxSettings fx) => _household(hid).update({'fx': fx.toMap()});

  @override
  Future<FxQuote> fetchUsdRate(FxSource source) => fetchUsdQuote(source);

  @override
  Future<void> switchHousehold(String? id, {String? name}) =>
      _db.collection('users').doc(_uid).set({
        'householdId': id,
        if (id != null && name != null) 'households': {id: name},
      }, SetOptions(merge: true));

  @override
  Future<void> savePrefs(UserPrefs prefs) => _db
      .collection('users')
      .doc(_uid)
      .set({'prefs': prefs.toMap()}, SetOptions(merge: true));

  @override
  Future<void> setWipe(String hid, WipeRequest? wipe) =>
      _household(hid).update({'wipe': wipe?.toMap() ?? FieldValue.delete()});

  @override
  Future<void> wipeData(String hid, WipeScope scope) async {
    final refs = <DocumentReference>[];
    // Gastos: los compartidos y los propios (las reglas no dejan borrar los
    // personales de la pareja; esos los borra su app).
    for (final col in ['expenses', if (scope == WipeScope.all) 'recurring']) {
      final shared = await _col(hid, col).where('isShared', isEqualTo: true)
          .where('public', isEqualTo: true).get();
      final mine = await _col(hid, col).where('paidBy', isEqualTo: _uid).get();
      refs.addAll({
        for (final d in [...shared.docs, ...mine.docs]) d.reference.path: d.reference,
      }.values);
    }
    for (final col in [
      'incomes',
      'settlements',
      'deletions',
      'fund',
      if (scope == WipeScope.all) ...['budgets', 'goals'],
    ]) {
      refs.addAll((await _col(hid, col).get()).docs.map((d) => d.reference));
    }
    for (var i = 0; i < refs.length; i += 400) {
      final batch = _db.batch();
      for (final r in refs.skip(i).take(400)) {
        batch.delete(r);
      }
      await batch.commit();
    }
  }

  // --- Movimientos ---

  /// Gastos públicos del hogar + todos los míos (incluidos los privados).
  /// Son dos consultas porque Firestore exige que cada consulta cumpla las
  /// reglas de seguridad por sí sola.
  Stream<List<T>> _visible<T>(
    String hid,
    String col,
    T Function(String id, Map<String, dynamic> m) parse,
  ) {
    final public = _retry(() => _col(hid, col).where('public', isEqualTo: true).snapshots());
    final mine = _retry(() => _col(hid, col).where('paidBy', isEqualTo: _uid).snapshots());
    return _combine(public, mine).map((pair) {
      final byId = <String, T>{};
      for (final snap in pair) {
        for (final d in snap.docs) {
          byId[d.id] = parse(d.id, d.data());
        }
      }
      return byId.values.toList();
    });
  }

  @override
  Stream<List<Expense>> watchExpenses(String hid) =>
      _visible(hid, 'expenses', Expense.fromMap)
          .map((l) => l..sort((a, b) => b.date.compareTo(a.date)));

  @override
  Stream<List<RecurringExpense>> watchRecurring(String hid) =>
      _visible(hid, 'recurring', RecurringExpense.fromMap);

  Stream<List<T>> _all<T>(String hid, String col,
          T Function(String id, Map<String, dynamic> m) parse) =>
      _retry(() => _col(hid, col).snapshots())
          .map((s) => [for (final d in s.docs) parse(d.id, d.data())]);

  @override
  Stream<List<Income>> watchIncomes(String hid) => _all(hid, 'incomes', Income.fromMap);
  @override
  Stream<List<Settlement>> watchSettlements(String hid) =>
      _all(hid, 'settlements', Settlement.fromMap);
  @override
  Stream<List<Budget>> watchBudgets(String hid) => _all(hid, 'budgets', Budget.fromMap);

  Future<Member?> _owner(String hid, String memberId) async =>
      _householdFrom(await _household(hid).get()).member(memberId);

  @override
  Future<void> saveExpense(String hid, Expense e) async {
    final owner = await _owner(hid, e.paidBy);
    await _col(hid, 'expenses')
        .doc(e.id)
        .set({...e.toMap(), 'updatedBy': _uid, 'public': isPublic(e, owner)});
  }

  /// Borra un gasto. Si lo ven los dos, en la misma operación deja el
  /// registro del borrado (las reglas de Firestore lo exigen).
  Future<void> _deleteLogged(String hid, String col, ExpenseBase e) async {
    final owner = await _owner(hid, e.paidBy);
    final batch = _db.batch();
    if (isPublic(e, owner)) {
      final r = DeletionRecord.of(e, deletedBy: _uid, at: DateTime.now());
      batch.set(_col(hid, 'deletions').doc(r.id), r.toMap());
    }
    batch.delete(_col(hid, col).doc(e.id));
    await batch.commit();
  }

  @override
  Future<void> deleteExpense(String hid, Expense e) => _deleteLogged(hid, 'expenses', e);

  @override
  Future<void> saveRecurring(String hid, RecurringExpense r) async {
    final owner = await _owner(hid, r.paidBy);
    await _col(hid, 'recurring')
        .doc(r.id)
        .set({...r.toMap(), 'updatedBy': _uid, 'public': isPublic(r, owner)});
  }

  @override
  Future<void> setDeleteRequest(String hid, ExpenseBase e, DeleteRequest? request) async {
    final col = e is RecurringExpense ? 'recurring' : 'expenses';
    await _col(hid, col).doc(e.id).update({
      'deleteRequest': request?.toMap() ?? FieldValue.delete(),
      // Quién cerró el pedido: si lo retiró quien lo pidió, no se avisa.
      if (request == null) 'deleteRequestClosedBy': _uid,
    });
  }

  @override
  Future<void> deleteRecurring(String hid, RecurringExpense r) =>
      _deleteLogged(hid, 'recurring', r);

  @override
  Stream<List<DeletionRecord>> watchDeletions(String hid) =>
      _all(hid, 'deletions', DeletionRecord.fromMap)
          .map((l) => l..sort((a, b) => b.deletedAt.compareTo(a.deletedAt)));

  @override
  Future<void> restoreDeleted(String hid, DeletionRecord record) async {
    final e = record.restoreAs(newId());
    final col = e is RecurringExpense ? 'recurring' : 'expenses';
    final owner = await _owner(hid, e.paidBy);
    final data = switch (e) {
      RecurringExpense r => r.toMap(),
      Expense x => x.toMap(),
      _ => <String, dynamic>{},
    };
    final batch = _db.batch()
      ..set(_col(hid, col).doc(e.id), {...data, 'updatedBy': _uid, 'public': isPublic(e, owner)})
      ..update(_col(hid, 'deletions').doc(record.id), {
        'restoredBy': _uid,
        'restoredAt': DateTime.now().millisecondsSinceEpoch,
      });
    await batch.commit();
  }
  @override
  Future<void> saveIncome(String hid, Income i) => _col(hid, 'incomes').doc(i.id).set(i.toMap());
  @override
  Future<void> deleteIncome(String hid, String id) => _col(hid, 'incomes').doc(id).delete();
  @override
  Future<void> saveSettlement(String hid, Settlement s) =>
      _col(hid, 'settlements').doc(s.id).set(s.toMap());
  @override
  Future<void> setSettlementStatus(String hid, String id, SettlementStatus status) =>
      _col(hid, 'settlements').doc(id).update({'status': status.name});
  @override
  Future<void> deleteSettlement(String hid, String id) =>
      _col(hid, 'settlements').doc(id).delete();
  @override
  Future<void> saveBudget(String hid, Budget b) => _col(hid, 'budgets').doc(b.id).set(b.toMap());
  @override
  Future<void> deleteBudget(String hid, String id) => _col(hid, 'budgets').doc(id).delete();

  @override
  Stream<List<FundMovement>> watchFund(String hid) => _all(hid, 'fund', FundMovement.fromMap)
      .map((l) => l..sort((a, b) => b.date.compareTo(a.date)));
  @override
  Future<void> saveFundMovement(String hid, FundMovement m) =>
      _col(hid, 'fund').doc(m.id).set(m.toMap());
  @override
  Future<void> deleteFundMovement(String hid, String id) => _col(hid, 'fund').doc(id).delete();

  @override
  Stream<List<Goal>> watchGoals(String hid) => _all(hid, 'goals', Goal.fromMap);
  @override
  Future<void> saveGoal(String hid, Goal g) => _col(hid, 'goals').doc(g.id).set(g.toMap());
  @override
  Future<void> deleteGoal(String hid, String id) => _col(hid, 'goals').doc(id).delete();

  String _code() => List.generate(
      8, (_) => 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'[_rand.nextInt(32)]).join();
}

/// Combina dos streams y emite el último valor de ambos cada vez que
/// cualquiera cambia (empieza cuando los dos emitieron al menos una vez).
Stream<List<T>> _combine<T>(Stream<T> a, Stream<T> b) {
  late StreamController<List<T>> ctrl;
  StreamSubscription<T>? sa, sb;
  T? la, lb;
  var hasA = false, hasB = false;
  void emit() {
    if (hasA && hasB) ctrl.add([la as T, lb as T]);
  }

  ctrl = StreamController<List<T>>(
    onListen: () {
      sa = a.listen((v) {
        la = v;
        hasA = true;
        emit();
      }, onError: ctrl.addError);
      sb = b.listen((v) {
        lb = v;
        hasB = true;
        emit();
      }, onError: ctrl.addError);
    },
    onCancel: () async {
      await sa?.cancel();
      await sb?.cancel();
    },
  );
  return ctrl.stream;
}

/// Vuelve a suscribirse si el stream falla. Pasa, por ejemplo, justo al crear
/// o unirse a un hogar: la app empieza a escuchar antes de que el servidor
/// termine de registrar el alta, Firestore rechaza la escucha por permisos y
/// sin reintento los datos no se actualizaban hasta reiniciar la app.
Stream<T> _retry<T>(Stream<T> Function() make) {
  late StreamController<T> ctrl;
  StreamSubscription<T>? sub;
  Timer? timer;
  var delay = 1;
  var closed = false;

  void listen() {
    sub = make().listen(
      (v) {
        delay = 1;
        ctrl.add(v);
      },
      onError: (Object e) {
        sub?.cancel();
        if (closed) return;
        timer = Timer(Duration(seconds: delay), listen);
        delay = min(delay * 2, 30);
      },
    );
  }

  ctrl = StreamController<T>(
    onListen: listen,
    onCancel: () async {
      closed = true;
      timer?.cancel();
      await sub?.cancel();
    },
  );
  return ctrl.stream;
}
