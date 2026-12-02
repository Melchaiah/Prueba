// Modelo de datos de la app.
//
// Todos los montos se guardan en centavos (int) para evitar errores de
// redondeo con double. Los meses se representan con [YearMonth].

enum Currency {
  ars('ARS', r'$', 'Peso argentino'),
  usd('USD', r'US$', 'Dólar estadounidense'),
  eur('EUR', '€', 'Euro'),
  brl('BRL', r'R$', 'Real brasileño'),
  uyu('UYU', r'$U', 'Peso uruguayo'),
  clp('CLP', r'CLP$', 'Peso chileno'),
  mxn('MXN', r'MX$', 'Peso mexicano');

  const Currency(this.code, this.symbol, this.label);
  final String code;
  final String symbol;
  final String label;

  static Currency parse(String? s) =>
      values.firstWhere((c) => c.code == s, orElse: () => ars);
}

/// Monedas que usa un hogar si no eligió otras.
const defaultCurrencies = [Currency.ars, Currency.usd];

enum ThemePref { system, light, dark }

/// Preferencias personales (se guardan con la cuenta, no con el hogar).
class UserPrefs {
  final ThemePref theme;

  /// Índice en la lista de paletas de `theme.dart`.
  final int palette;

  /// Mostrar y cargar centavos.
  final bool showDecimals;

  /// Avisar cuando la pareja carga un gasto compartido.
  final bool notifyExpenses;

  /// Avisar cuando un presupuesto llega al 80% o se pasa.
  final bool notifyBudgets;

  /// Estilo de la app: colores, letra y diseño (nombres de los enums de
  /// `theme.dart`; se guardan como texto para no depender de la UI).
  final String lookColors;
  final String lookFonts;
  final String lookLayout;

  const UserPrefs({
    this.theme = ThemePref.system,
    this.palette = 0,
    this.showDecimals = true,
    this.notifyExpenses = true,
    this.notifyBudgets = true,
    this.lookColors = 'classic',
    this.lookFonts = 'classic',
    this.lookLayout = 'classic',
  });

  UserPrefs copyWith({
    ThemePref? theme,
    int? palette,
    bool? showDecimals,
    bool? notifyExpenses,
    bool? notifyBudgets,
    String? lookColors,
    String? lookFonts,
    String? lookLayout,
  }) =>
      UserPrefs(
        theme: theme ?? this.theme,
        palette: palette ?? this.palette,
        showDecimals: showDecimals ?? this.showDecimals,
        notifyExpenses: notifyExpenses ?? this.notifyExpenses,
        notifyBudgets: notifyBudgets ?? this.notifyBudgets,
        lookColors: lookColors ?? this.lookColors,
        lookFonts: lookFonts ?? this.lookFonts,
        lookLayout: lookLayout ?? this.lookLayout,
      );

  Map<String, dynamic> toMap() => {
        'theme': theme.name,
        'palette': palette,
        'showDecimals': showDecimals,
        'notifyExpenses': notifyExpenses,
        'notifyBudgets': notifyBudgets,
        'lookColors': lookColors,
        'lookFonts': lookFonts,
        'lookLayout': lookLayout,
      };

  factory UserPrefs.fromMap(Map? m) => UserPrefs(
        theme: ThemePref.values.firstWhere((t) => t.name == m?['theme'],
            orElse: () => ThemePref.system),
        palette: (m?['palette'] as num?)?.toInt() ?? 0,
        showDecimals: m?['showDecimals'] as bool? ?? true,
        notifyExpenses: m?['notifyExpenses'] as bool? ?? true,
        notifyBudgets: m?['notifyBudgets'] as bool? ?? true,
        lookColors: m?['lookColors'] as String? ?? 'classic',
        lookFonts: m?['lookFonts'] as String? ?? 'classic',
        lookLayout: m?['lookLayout'] as String? ?? 'classic',
      );
}

/// Qué se borra al reiniciar los datos de un hogar.
enum WipeScope {
  /// Gastos, ingresos y pagos. Quedan los gastos fijos y presupuestos.
  movements,

  /// Todo: también gastos fijos y presupuestos.
  all,
}

/// Pedido de borrado de datos. Con dos personas en el hogar, una lo pide y
/// la otra lo tiene que aceptar.
class WipeRequest {
  final String requestedBy;
  final WipeScope scope;
  final String? approvedBy;
  const WipeRequest({required this.requestedBy, required this.scope, this.approvedBy});

  bool get approved => approvedBy != null;

  Map<String, dynamic> toMap() =>
      {'requestedBy': requestedBy, 'scope': scope.name, 'approvedBy': approvedBy};

  static WipeRequest? fromMap(Map? m) => m == null || m['requestedBy'] == null
      ? null
      : WipeRequest(
          requestedBy: m['requestedBy'] as String,
          scope: WipeScope.values
              .firstWhere((x) => x.name == m['scope'], orElse: () => WipeScope.movements),
          approvedBy: m['approvedBy'] as String?,
        );
}

/// Qué ve tu pareja de tus gastos personales. Lo elige cada persona.
enum PrivacyMode {
  /// Tu pareja ve todos tus gastos personales.
  allVisible,

  /// Tu pareja solo ve los gastos compartidos.
  sharedOnly,

  /// Al cargar cada gasto personal elegís si es visible o privado.
  perExpense,
}

extension PrivacyModeX on PrivacyMode {
  String get title => switch (this) {
        PrivacyMode.allVisible => 'Todo visible',
        PrivacyMode.sharedOnly => 'Solo compartidos',
        PrivacyMode.perExpense => 'Elegir en cada gasto',
      };
  String get description => switch (this) {
        PrivacyMode.allVisible =>
          'Tu pareja ve todos tus gastos, también los personales.',
        PrivacyMode.sharedOnly =>
          'Tus gastos personales son privados. Tu pareja solo ve los compartidos.',
        PrivacyMode.perExpense =>
          'Cada vez que cargás un gasto personal elegís si es visible o privado.',
      };
  static PrivacyMode parse(String? s) => PrivacyMode.values
      .firstWhere((m) => m.name == s, orElse: () => PrivacyMode.allVisible);
}

/// De dónde sale la cotización del dólar (pesos por dólar).
enum FxSource {
  bcra('Oficial BCRA', 'Tipo de cambio de referencia que publica el Banco Central.'),
  oficial('Oficial bancos', 'Precio de venta promedio en los bancos.'),
  blue('Blue', 'Dólar informal.'),
  mep('MEP (bolsa)', 'Dólar que se compra con bonos.'),
  tarjeta('Tarjeta', 'Oficial más impuestos, para consumos con tarjeta.'),
  manual('Manual', 'El valor que escriban ustedes.');

  const FxSource(this.label, this.description);
  final String label;
  final String description;
}

/// Configuración de la cotización del dólar del hogar.
class FxSettings {
  final FxSource source;

  /// Valor manual: centavos de peso por dólar.
  final int manual;
  const FxSettings({this.source = FxSource.bcra, this.manual = 0});

  Map<String, dynamic> toMap() => {'source': source.name, 'manual': manual};

  factory FxSettings.fromMap(Map? m) => FxSettings(
        source: FxSource.values
            .firstWhere((x) => x.name == m?['source'], orElse: () => FxSource.bcra),
        manual: (m?['manual'] as num?)?.toInt() ?? 0,
      );

  @override
  bool operator ==(Object other) =>
      other is FxSettings && other.source == source && other.manual == manual;
  @override
  int get hashCode => Object.hash(source, manual);
}

/// Cotización obtenida: centavos de peso por dólar y de cuándo es.
class FxQuote {
  final int rate;
  final DateTime? date;
  const FxQuote(this.rate, [this.date]);
}

class YearMonth implements Comparable<YearMonth> {
  final int year;
  final int month; // 1..12
  const YearMonth(this.year, this.month);

  factory YearMonth.fromDate(DateTime d) => YearMonth(d.year, d.month);
  factory YearMonth.now() => YearMonth.fromDate(DateTime.now());

  /// Índice absoluto de meses, útil para restar meses.
  int get index => year * 12 + (month - 1);
  factory YearMonth.fromIndex(int i) => YearMonth(i ~/ 12, i % 12 + 1);

  YearMonth add(int months) => YearMonth.fromIndex(index + months);
  int monthsSince(YearMonth other) => index - other.index;

  @override
  int compareTo(YearMonth other) => index.compareTo(other.index);
  bool operator <(YearMonth o) => index < o.index;
  bool operator <=(YearMonth o) => index <= o.index;
  bool operator >(YearMonth o) => index > o.index;
  bool operator >=(YearMonth o) => index >= o.index;

  @override
  bool operator ==(Object other) =>
      other is YearMonth && other.index == index;
  @override
  int get hashCode => index;

  /// Formato `2026-11`, ordenable como texto (se usa en Firestore).
  String get key => '$year-${month.toString().padLeft(2, '0')}';
  static YearMonth parse(String key) {
    final p = key.split('-');
    return YearMonth(int.parse(p[0]), int.parse(p[1]));
  }

  @override
  String toString() => key;
}

class Member {
  final String id;
  final String name;
  final PrivacyMode privacy;
  const Member({required this.id, required this.name, this.privacy = PrivacyMode.allVisible});

  Member copyWith({String? name, PrivacyMode? privacy}) =>
      Member(id: id, name: name ?? this.name, privacy: privacy ?? this.privacy);

  Map<String, dynamic> toMap() => {'name': name, 'privacy': privacy.name};
  factory Member.fromMap(String id, Map<String, dynamic> m) => Member(
        id: id,
        name: m['name'] as String? ?? 'Sin nombre',
        privacy: PrivacyModeX.parse(m['privacy'] as String?),
      );
}

class Household {
  final String id;
  final String name;
  final List<Member> members;
  final String? inviteCode;

  /// Monedas habilitadas; la primera es la principal.
  final List<Currency> currencies;
  final WipeRequest? wipe;

  /// Plan del hogar ('free', 'premium'). Solo lo escribe el servidor.
  final String plan;

  /// Categorías propias del hogar, además de las que trae la app.
  final List<String> customCategories;
  final FxSettings fx;

  /// Usan un fondo común para los gastos de la casa.
  final bool fundEnabled;

  const Household({
    required this.id,
    required this.name,
    required this.members,
    this.inviteCode,
    this.currencies = defaultCurrencies,
    this.wipe,
    this.plan = 'free',
    this.customCategories = const [],
    this.fx = const FxSettings(),
    this.fundEnabled = false,
  });

  /// Todas las categorías: las de la app, las propias y "Otros" al final.
  List<String> get categories => [
        for (final c in defaultCategories)
          if (c != 'Otros') c,
        for (final c in customCategories)
          if (!defaultCategories.contains(c)) c,
        'Otros',
      ];

  Household copyWith({
    List<Member>? members,
    List<Currency>? currencies,
    WipeRequest? Function()? wipe,
    List<String>? customCategories,
    FxSettings? fx,
    bool? fundEnabled,
  }) =>
      Household(
        id: id,
        name: name,
        inviteCode: inviteCode,
        plan: plan,
        members: members ?? this.members,
        currencies: currencies ?? this.currencies,
        wipe: wipe != null ? wipe() : this.wipe,
        customCategories: customCategories ?? this.customCategories,
        fx: fx ?? this.fx,
        fundEnabled: fundEnabled ?? this.fundEnabled,
      );

  Member? member(String id) {
    for (final m in members) {
      if (m.id == id) return m;
    }
    return null;
  }

  Member? partnerOf(String id) {
    for (final m in members) {
      if (m.id != id) return m;
    }
    return null;
  }
}

const defaultCategories = <String>[
  'Supermercado',
  'Alquiler / Expensas',
  'Servicios',
  'Transporte',
  'Salidas',
  'Salud',
  'Ropa',
  'Hogar',
  'Limpieza',
  'Suscripciones',
  'Educación',
  'Regalos',
  'Otros',
];

/// Cómo se reparte un gasto compartido: miembro -> porcentaje (suma 100).
typedef Shares = Map<String, double>;

/// Pedido para borrar un gasto que pagó la otra persona: no se borra hasta
/// que quien lo pagó lo acepta.
class DeleteRequest {
  final String by;
  final DateTime at;
  const DeleteRequest({required this.by, required this.at});

  Map<String, dynamic> toMap() => {'by': by, 'at': at.millisecondsSinceEpoch};

  static DeleteRequest? fromMap(Object? m) => m is Map && m['by'] is String
      ? DeleteRequest(
          by: m['by'] as String,
          at: DateTime.fromMillisecondsSinceEpoch((m['at'] as num?)?.toInt() ?? 0))
      : null;
}

/// Campos comunes a un gasto puntual y a uno recurrente.
abstract class ExpenseBase {
  String get id;
  String get description;
  String get category;
  Currency get currency;
  String get paidBy;
  bool get isShared;
  Shares get split;
  bool get visibleToPartner;

  /// Pedido de borrado pendiente (null si no hay).
  DeleteRequest? get deleteRequest;

  /// Quién lo guardó por última vez (null en gastos viejos). Lo completa el
  /// repositorio al guardar.
  String? get updatedBy;

  /// Sale del fondo común: no genera deudas entre ustedes, descuenta del
  /// fondo. Se guarda como compartido (lo ven los dos) y [paidBy] es quién
  /// hizo la compra.
  bool get fromFund;
}

class Expense implements ExpenseBase {
  @override
  final String id;
  @override
  final String description;
  @override
  final String category;

  /// Monto total en centavos (si es en cuotas, el total de todas).
  final int amount;
  @override
  final Currency currency;
  final DateTime date;
  @override
  final String paidBy;
  @override
  final bool isShared;
  @override
  final Shares split;

  /// Cantidad de cuotas (1 = pago único). Cada cuota cae en un mes, a
  /// partir de [firstInstallment].
  final int installments;
  final YearMonth firstInstallment;
  @override
  final bool visibleToPartner;
  @override
  final DeleteRequest? deleteRequest;
  @override
  final String? updatedBy;
  @override
  final bool fromFund;

  const Expense({
    required this.id,
    required this.description,
    required this.category,
    required this.amount,
    required this.currency,
    required this.date,
    required this.paidBy,
    required this.isShared,
    required this.split,
    this.installments = 1,
    required this.firstInstallment,
    this.visibleToPartner = true,
    this.deleteRequest,
    this.updatedBy,
    this.fromFund = false,
  });

  YearMonth get lastInstallment => firstInstallment.add(installments - 1);

  Expense copyWith({DeleteRequest? Function()? deleteRequest, String? updatedBy}) => Expense(
        id: id,
        description: description,
        category: category,
        amount: amount,
        currency: currency,
        date: date,
        paidBy: paidBy,
        isShared: isShared,
        split: split,
        installments: installments,
        firstInstallment: firstInstallment,
        visibleToPartner: visibleToPartner,
        deleteRequest: deleteRequest != null ? deleteRequest() : this.deleteRequest,
        updatedBy: updatedBy ?? this.updatedBy,
        fromFund: fromFund,
      );

  Map<String, dynamic> toMap() => {
        'description': description,
        'category': category,
        'amount': amount,
        'currency': currency.code,
        'date': date.millisecondsSinceEpoch,
        'paidBy': paidBy,
        'isShared': isShared,
        'split': split,
        'installments': installments,
        'firstInstallment': firstInstallment.key,
        'lastInstallment': lastInstallment.key,
        'visibleToPartner': visibleToPartner,
        'deleteRequest': deleteRequest?.toMap(),
        'updatedBy': updatedBy,
        'fromFund': fromFund,
      };

  factory Expense.fromMap(String id, Map<String, dynamic> m) => Expense(
        id: id,
        description: m['description'] as String? ?? '',
        category: m['category'] as String? ?? 'Otros',
        amount: (m['amount'] as num).toInt(),
        currency: Currency.parse(m['currency'] as String?),
        date: DateTime.fromMillisecondsSinceEpoch((m['date'] as num).toInt()),
        paidBy: m['paidBy'] as String,
        isShared: m['isShared'] as bool? ?? true,
        split: _splitFrom(m['split']),
        installments: (m['installments'] as num?)?.toInt() ?? 1,
        firstInstallment: YearMonth.parse(m['firstInstallment'] as String),
        visibleToPartner: m['visibleToPartner'] as bool? ?? true,
        deleteRequest: DeleteRequest.fromMap(m['deleteRequest']),
        updatedBy: m['updatedBy'] as String?,
        fromFund: m['fromFund'] as bool? ?? false,
      );
}

class RecurringExpense implements ExpenseBase {
  @override
  final String id;
  @override
  final String description;
  @override
  final String category;

  /// Monto mensual en centavos.
  final int amount;
  @override
  final Currency currency;
  @override
  final String paidBy;
  @override
  final bool isShared;
  @override
  final Shares split;
  final int dayOfMonth;
  final YearMonth start;

  /// Último mes incluido; null = sigue vigente.
  final YearMonth? end;
  @override
  final bool visibleToPartner;

  /// Ajustes para meses puntuales: mes -> monto en centavos. Un monto 0
  /// significa que ese mes no se paga. Los meses sin ajuste usan [amount].
  final Map<YearMonth, int> overrides;
  @override
  final DeleteRequest? deleteRequest;
  @override
  final String? updatedBy;
  @override
  final bool fromFund;

  const RecurringExpense({
    required this.id,
    required this.description,
    required this.category,
    required this.amount,
    required this.currency,
    required this.paidBy,
    required this.isShared,
    required this.split,
    this.dayOfMonth = 1,
    required this.start,
    this.end,
    this.visibleToPartner = true,
    this.overrides = const {},
    this.deleteRequest,
    this.updatedBy,
    this.fromFund = false,
  });

  bool activeIn(YearMonth m) => m >= start && (end == null || m <= end!);

  /// Monto que corresponde a [m]: el ajustado si lo hay, o el habitual.
  int amountIn(YearMonth m) => overrides[m] ?? amount;

  /// Copia con el monto de [m] ajustado; con [value] null vuelve al habitual.
  RecurringExpense withOverride(YearMonth m, int? value) {
    final next = Map.of(overrides);
    if (value == null || value == amount) {
      next.remove(m);
    } else {
      next[m] = value;
    }
    return copyWith(overrides: next);
  }

  RecurringExpense copyWith({
    YearMonth? Function()? end,
    Map<YearMonth, int>? overrides,
    DeleteRequest? Function()? deleteRequest,
    String? updatedBy,
  }) =>
      RecurringExpense(
        id: id,
        description: description,
        category: category,
        amount: amount,
        currency: currency,
        paidBy: paidBy,
        isShared: isShared,
        split: split,
        dayOfMonth: dayOfMonth,
        start: start,
        end: end != null ? end() : this.end,
        visibleToPartner: visibleToPartner,
        overrides: overrides ?? this.overrides,
        deleteRequest: deleteRequest != null ? deleteRequest() : this.deleteRequest,
        updatedBy: updatedBy ?? this.updatedBy,
        fromFund: fromFund,
      );

  Map<String, dynamic> toMap() => {
        'description': description,
        'category': category,
        'amount': amount,
        'currency': currency.code,
        'paidBy': paidBy,
        'isShared': isShared,
        'split': split,
        'dayOfMonth': dayOfMonth,
        'start': start.key,
        'end': end?.key,
        'visibleToPartner': visibleToPartner,
        'overrides': {for (final e in overrides.entries) e.key.key: e.value},
        'deleteRequest': deleteRequest?.toMap(),
        'updatedBy': updatedBy,
        'fromFund': fromFund,
      };

  factory RecurringExpense.fromMap(String id, Map<String, dynamic> m) =>
      RecurringExpense(
        id: id,
        description: m['description'] as String? ?? '',
        category: m['category'] as String? ?? 'Otros',
        amount: (m['amount'] as num).toInt(),
        currency: Currency.parse(m['currency'] as String?),
        paidBy: m['paidBy'] as String,
        isShared: m['isShared'] as bool? ?? true,
        split: _splitFrom(m['split']),
        dayOfMonth: (m['dayOfMonth'] as num?)?.toInt() ?? 1,
        start: YearMonth.parse(m['start'] as String),
        end: m['end'] == null ? null : YearMonth.parse(m['end'] as String),
        visibleToPartner: m['visibleToPartner'] as bool? ?? true,
        overrides: {
          for (final e in (m['overrides'] as Map? ?? {}).entries)
            YearMonth.parse(e.key as String): (e.value as num).toInt(),
        },
        deleteRequest: DeleteRequest.fromMap(m['deleteRequest']),
        updatedBy: m['updatedBy'] as String?,
        fromFund: m['fromFund'] as bool? ?? false,
      );
}

class Income {
  final String id;
  final String memberId;
  final String description;
  final int amount; // centavos
  final Currency currency;
  final YearMonth month;

  const Income({
    required this.id,
    required this.memberId,
    required this.description,
    required this.amount,
    required this.currency,
    required this.month,
  });

  Map<String, dynamic> toMap() => {
        'memberId': memberId,
        'description': description,
        'amount': amount,
        'currency': currency.code,
        'month': month.key,
      };

  factory Income.fromMap(String id, Map<String, dynamic> m) => Income(
        id: id,
        memberId: m['memberId'] as String,
        description: m['description'] as String? ?? 'Sueldo',
        amount: (m['amount'] as num).toInt(),
        currency: Currency.parse(m['currency'] as String?),
        month: YearMonth.parse(m['month'] as String),
      );
}

/// Estado de un pago entre la pareja. Lo registra una persona y la otra lo
/// tiene que confirmar; mientras tanto no cuenta para el saldo.
enum SettlementStatus { pending, confirmed, rejected }

/// Pago entre la pareja para saldar deudas.
class Settlement {
  final String id;
  final String from;
  final String to;
  final int amount; // centavos
  final Currency currency;
  final DateTime date;

  /// Quién lo registró en la app (null en pagos viejos, antes de que
  /// existiera la confirmación).
  final String? createdBy;
  final SettlementStatus status;

  const Settlement({
    required this.id,
    required this.from,
    required this.to,
    required this.amount,
    required this.currency,
    required this.date,
    this.createdBy,
    this.status = SettlementStatus.confirmed,
  });

  bool get isPending => status == SettlementStatus.pending;
  bool get isConfirmed => status == SettlementStatus.confirmed;
  bool get isRejected => status == SettlementStatus.rejected;

  Settlement withStatus(SettlementStatus status) => Settlement(
        id: id,
        from: from,
        to: to,
        amount: amount,
        currency: currency,
        date: date,
        createdBy: createdBy,
        status: status,
      );

  Map<String, dynamic> toMap() => {
        'from': from,
        'to': to,
        'amount': amount,
        'currency': currency.code,
        'date': date.millisecondsSinceEpoch,
        'createdBy': createdBy,
        'status': status.name,
      };

  factory Settlement.fromMap(String id, Map<String, dynamic> m) => Settlement(
        id: id,
        from: m['from'] as String,
        to: m['to'] as String,
        amount: (m['amount'] as num).toInt(),
        currency: Currency.parse(m['currency'] as String?),
        date: DateTime.fromMillisecondsSinceEpoch((m['date'] as num).toInt()),
        createdBy: m['createdBy'] as String?,
        // Los pagos anteriores a la confirmación se toman como confirmados.
        status: SettlementStatus.values.firstWhere((x) => x.name == m['status'],
            orElse: () => SettlementStatus.confirmed),
      );
}

/// Registro de un gasto borrado. Se guarda solo para los gastos que ven los
/// dos (compartidos o personales visibles); nadie lo puede editar ni borrar,
/// salvo con un borrado de datos aceptado por los dos.
class DeletionRecord {
  /// `expenses_<id>` o `recurring_<id>`: un registro por gasto borrado.
  final String id;
  final bool recurring;
  final String expenseId;
  final String description;
  final String category;

  /// Monto total (o el mensual, si es un gasto fijo).
  final int amount;
  final Currency currency;
  final String paidBy;
  final bool isShared;
  final String deletedBy;
  final DateTime deletedAt;

  /// Quién pidió el borrado, si lo pidió la otra persona.
  final String? requestedBy;

  /// El gasto completo, para poder restaurarlo.
  final Map<String, dynamic> data;
  final String? restoredBy;
  final DateTime? restoredAt;

  const DeletionRecord({
    required this.id,
    required this.recurring,
    required this.expenseId,
    required this.description,
    required this.category,
    required this.amount,
    required this.currency,
    required this.paidBy,
    required this.isShared,
    required this.deletedBy,
    required this.deletedAt,
    this.requestedBy,
    this.data = const {},
    this.restoredBy,
    this.restoredAt,
  });

  static String idFor(ExpenseBase e) =>
      '${e is RecurringExpense ? 'recurring' : 'expenses'}_${e.id}';

  factory DeletionRecord.of(ExpenseBase e, {required String deletedBy, required DateTime at}) {
    final data = switch (e) {
      RecurringExpense r => r.toMap(),
      Expense x => x.toMap(),
      _ => <String, dynamic>{},
    }
      ..remove('deleteRequest')
      ..remove('updatedBy');
    return DeletionRecord(
      id: idFor(e),
      recurring: e is RecurringExpense,
      expenseId: e.id,
      description: e.description,
      category: e.category,
      amount: (data['amount'] as num?)?.toInt() ?? 0,
      currency: e.currency,
      paidBy: e.paidBy,
      isShared: e.isShared,
      deletedBy: deletedBy,
      deletedAt: at,
      requestedBy: e.deleteRequest?.by,
      data: data,
    );
  }

  bool get restored => restoredBy != null;

  /// El gasto como estaba, con un id nuevo (así el registro queda como está).
  ExpenseBase restoreAs(String newId) => recurring
      ? RecurringExpense.fromMap(newId, Map.of(data))
      : Expense.fromMap(newId, Map.of(data));

  Map<String, dynamic> toMap() => {
        'col': recurring ? 'recurring' : 'expenses',
        'expenseId': expenseId,
        'description': description,
        'category': category,
        'amount': amount,
        'currency': currency.code,
        'paidBy': paidBy,
        'isShared': isShared,
        'deletedBy': deletedBy,
        'deletedAt': deletedAt.millisecondsSinceEpoch,
        'requestedBy': requestedBy,
        'data': data,
        'restoredBy': restoredBy,
        'restoredAt': restoredAt?.millisecondsSinceEpoch,
      };

  factory DeletionRecord.fromMap(String id, Map<String, dynamic> m) => DeletionRecord(
        id: id,
        recurring: m['col'] == 'recurring',
        expenseId: m['expenseId'] as String? ?? '',
        description: m['description'] as String? ?? '',
        category: m['category'] as String? ?? 'Otros',
        amount: (m['amount'] as num?)?.toInt() ?? 0,
        currency: Currency.parse(m['currency'] as String?),
        paidBy: m['paidBy'] as String? ?? '',
        isShared: m['isShared'] as bool? ?? true,
        deletedBy: m['deletedBy'] as String? ?? '',
        deletedAt: DateTime.fromMillisecondsSinceEpoch((m['deletedAt'] as num?)?.toInt() ?? 0),
        requestedBy: m['requestedBy'] as String?,
        data: Map<String, dynamic>.from(m['data'] as Map? ?? {}),
        restoredBy: m['restoredBy'] as String?,
        restoredAt: m['restoredAt'] == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch((m['restoredAt'] as num).toInt()),
      );

  DeletionRecord markRestored(String by, DateTime at) => DeletionRecord.fromMap(
      id, {...toMap(), 'restoredBy': by, 'restoredAt': at.millisecondsSinceEpoch});
}

/// Plata que entra al fondo común (o sale, si [amount] es negativo: por
/// ejemplo, devolver lo que sobró).
class FundMovement {
  final String id;

  /// De quién es la plata que entra (o a quién vuelve si sale).
  final String memberId;
  final int amount; // centavos
  final Currency currency;
  final DateTime date;
  final String note;

  /// Quién lo cargó (solo esa persona lo puede editar o borrar).
  final String createdBy;

  const FundMovement({
    required this.id,
    required this.memberId,
    required this.amount,
    required this.currency,
    required this.date,
    this.note = '',
    required this.createdBy,
  });

  bool get isWithdrawal => amount < 0;

  Map<String, dynamic> toMap() => {
        'memberId': memberId,
        'amount': amount,
        'currency': currency.code,
        'date': date.millisecondsSinceEpoch,
        'note': note,
        'createdBy': createdBy,
      };

  factory FundMovement.fromMap(String id, Map<String, dynamic> m) => FundMovement(
        id: id,
        memberId: m['memberId'] as String,
        amount: (m['amount'] as num).toInt(),
        currency: Currency.parse(m['currency'] as String?),
        date: DateTime.fromMillisecondsSinceEpoch((m['date'] as num).toInt()),
        note: m['note'] as String? ?? '',
        createdBy: m['createdBy'] as String? ?? m['memberId'] as String,
      );
}

/// Tope mensual de gasto compartido para una categoría.
class Budget {
  final String id;
  final String category;
  final int limit; // centavos
  final Currency currency;

  const Budget({required this.id, required this.category, required this.limit, required this.currency});

  Map<String, dynamic> toMap() =>
      {'category': category, 'limit': limit, 'currency': currency.code};

  factory Budget.fromMap(String id, Map<String, dynamic> m) => Budget(
        id: id,
        category: m['category'] as String,
        limit: (m['limit'] as num).toInt(),
        currency: Currency.parse(m['currency'] as String?),
      );
}

/// Aporte de una persona a una meta de ahorro.
class Contribution {
  final String memberId;
  final int amount; // centavos; negativo = retiro
  final DateTime date;
  const Contribution({required this.memberId, required this.amount, required this.date});

  Map<String, dynamic> toMap() =>
      {'memberId': memberId, 'amount': amount, 'date': date.millisecondsSinceEpoch};

  factory Contribution.fromMap(Map m) => Contribution(
        memberId: m['memberId'] as String,
        amount: (m['amount'] as num).toInt(),
        date: DateTime.fromMillisecondsSinceEpoch((m['date'] as num).toInt()),
      );
}

/// Meta de ahorro en común (vacaciones, auto, fondo de emergencia…).
class Goal {
  final String id;
  final String name;
  final int target; // centavos
  final Currency currency;

  /// Mes en que la quieren cumplir (opcional).
  final YearMonth? deadline;
  final List<Contribution> contributions;

  const Goal({
    required this.id,
    required this.name,
    required this.target,
    required this.currency,
    this.deadline,
    this.contributions = const [],
  });

  int get saved => contributions.fold(0, (a, c) => a + c.amount);
  int get remaining => target - saved;
  double get ratio => target <= 0 ? 0 : (saved / target).clamp(0, 1).toDouble();
  bool get reached => saved >= target;

  int savedBy(String memberId) => contributions
      .where((c) => c.memberId == memberId)
      .fold(0, (a, c) => a + c.amount);

  /// Cuánto hay que juntar por mes para llegar a [deadline], contando desde
  /// [from] inclusive. Null si no hay fecha, ya pasó o ya se cumplió.
  int? monthlyNeeded(YearMonth from) {
    final d = deadline;
    if (d == null || reached || d < from) return null;
    // Redondeado para arriba a pesos enteros.
    return (remaining / (d.monthsSince(from) + 1) / 100).ceil() * 100;
  }

  Goal copyWith({
    String? name,
    int? target,
    Currency? currency,
    YearMonth? Function()? deadline,
    List<Contribution>? contributions,
  }) =>
      Goal(
        id: id,
        name: name ?? this.name,
        target: target ?? this.target,
        currency: currency ?? this.currency,
        deadline: deadline != null ? deadline() : this.deadline,
        contributions: contributions ?? this.contributions,
      );

  Map<String, dynamic> toMap() => {
        'name': name,
        'target': target,
        'currency': currency.code,
        'deadline': deadline?.key,
        'contributions': [for (final c in contributions) c.toMap()],
      };

  factory Goal.fromMap(String id, Map<String, dynamic> m) => Goal(
        id: id,
        name: m['name'] as String? ?? 'Meta',
        target: (m['target'] as num?)?.toInt() ?? 0,
        currency: Currency.parse(m['currency'] as String?),
        deadline: m['deadline'] == null ? null : YearMonth.parse(m['deadline'] as String),
        contributions: [
          for (final c in m['contributions'] as List? ?? []) Contribution.fromMap(c as Map),
        ],
      );
}

Shares _splitFrom(dynamic raw) {
  if (raw is! Map) return {};
  return raw.map((k, v) => MapEntry(k as String, (v as num).toDouble()));
}
