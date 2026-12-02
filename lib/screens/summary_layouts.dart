part of 'summary_tab.dart';

// Diseños del Resumen. Todos muestran lo mismo (saldo, fondo, cómo viene el
// mes y en qué se gastó); cambia cómo se ve. Se elige en Ajustes > Estilo.

List<Widget> _layoutBody(
  BuildContext context,
  HouseholdState s,
  MonthSummary summary,
  Set<Currency> used,
) {
  final funds = [
    if (s.fundEnabled)
      for (final c in s.fundCurrencies) s.fundStatusFor(c),
  ];
  final people = [
    for (final c in used)
      if (c == s.mainCurrency || summary.income.containsKey(c)) c,
  ];
  final shared = [
    for (final c in used)
      if (summary.sharedTotal.containsKey(c)) _SharedCard(s, summary, c),
  ];
  switch (Look.of(context).layout) {
    case LookLayout.classic:
      return [
        _BalanceCard(s),
        for (final f in funds) FundCard(f),
        for (final c in people) _PeopleCard(s, summary, c),
        ...shared,
      ];
    case LookLayout.libreta:
      return [
        _LedgerHero(s),
        for (final f in funds) _FundPicture(f, jar: true),
        for (final c in people) _PeopleCard(s, summary, c),
        ...shared,
      ];
    case LookLayout.tarjetas:
      return [
        _GradientHero(s),
        for (final f in funds) _FundPicture(f, jar: false),
        for (final c in people) _PersonCards(s, summary, c),
        ...shared,
      ];
    case LookLayout.mosaico:
      // El mosaico resume la moneda principal; las otras van abajo.
      return [
        _Bento(s, summary, funds.where((f) => f.currency == s.mainCurrency).firstOrNull),
        for (final f in funds)
          if (f.currency != s.mainCurrency) FundCard(f),
        for (final c in people)
          if (c != s.mainCurrency) _PeopleCard(s, summary, c),
        for (final c in used)
          if (c != s.mainCurrency && summary.sharedTotal.containsKey(c))
            _SharedCard(s, summary, c),
      ];
  }
}

// ------------------------------------------------------------ Datos comunes

/// Deudas entre ustedes, una por moneda.
List<(Currency, Debt)> _debts(HouseholdState s) => [
      for (final e in s.balances.entries)
        if (debtFor(e.value) case final d? when d.amount > 0) (e.key, d),
    ];

String _debtLabel(HouseholdState s, Debt d) =>
    d.from == s.me ? 'Le debés a ${s.nameOf(d.to)}' : '${s.nameOf(d.from)} te debe';

/// Lo de cada persona en el mes: ingreso y todo lo que salió de su bolsillo.
({int income, int spent}) _personMonth(
    HouseholdState s, MonthSummary m, Currency c, String id, Map<String, int> fundPut) {
  final income = m.income[c]?[id] ?? 0;
  final spent = (m.shareOfShared[c]?[id] ?? 0) + (m.personal[c]?[id] ?? 0) + (fundPut[id] ?? 0);
  return (income: income, spent: spent);
}

/// Avisos de pagos sin confirmar, para cualquier diseño.
List<Widget> _pendingNotes(BuildContext context, HouseholdState s, Color color) => [
      for (final x in s.settlements)
        if (x.isPending)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(children: [
              Icon(Icons.hourglass_top, size: 16, color: color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Pago de ${formatMoney(x.amount, x.currency, compact: true)} sin confirmar: '
                  'todavía no cuenta.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: color),
                ),
              ),
            ]),
          ),
    ];

/// Cuánto queda del fondo respecto de lo que hubo este mes (0 a 1).
double _fundRatio(FundStatus f) {
  final had = f.opening + f.put;
  return had <= 0 ? 0 : (f.balance / had).clamp(0, 1).toDouble();
}

/// Etiqueta en mayúsculas de los bloques.
Text _caps(BuildContext context, String text, {Color? color}) => Text(
      text.toUpperCase(),
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
            letterSpacing: 0.9,
            fontWeight: FontWeight.w700,
            color: color ?? Theme.of(context).colorScheme.onSurfaceVariant,
          ),
    );

// --------------------------------------------------------------- Libreta

/// Monto grande, como el total de un libro de cuentas, con un sello.
class _LedgerHero extends StatelessWidget {
  const _LedgerHero(this.s);
  final HouseholdState s;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final look = Look.of(context);
    final debts = _debts(s);
    final big = look.number(t.displaySmall)?.copyWith(
        fontSize: 52, fontWeight: FontWeight.w800, height: 1.05, letterSpacing: -1);
    final muted = t.bodyMedium?.copyWith(color: scheme.onSurfaceVariant);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(height: 2, color: scheme.onSurface),
        const SizedBox(height: 14),
        if (s.partner == null)
          Text('Invitá a tu pareja desde Ajustes para empezar a compartir gastos.',
              style: t.bodyLarge)
        else if (debts.isEmpty)
          Row(children: [
            Expanded(child: Text('Están a mano', style: big?.copyWith(fontSize: 38))),
            const _Stamp('A mano'),
          ])
        else ...[
          Stack(children: [
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_debtLabel(s, debts.first.$2), style: muted),
              Padding(
                padding: const EdgeInsets.only(right: 96),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(formatMoney(debts.first.$2.amount, debts.first.$1, compact: true),
                      style: big),
                ),
              ),
            ]),
            const Positioned(right: 0, top: 6, child: _Stamp('Falta\nsaldar')),
          ]),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: scheme.onSurface, foregroundColor: scheme.surface),
              onPressed: () => showSettlementDialog(context, debts.first.$2, debts.first.$1),
              child: const Text('Saldar  →'),
            ),
          ),
          for (final (c, d) in debts.skip(1))
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(children: [
                Expanded(
                  child: Text('${_debtLabel(s, d)} ${formatMoney(d.amount, c, compact: true)}',
                      style: t.titleMedium),
                ),
                TextButton(
                    onPressed: () => showSettlementDialog(context, d, c),
                    child: const Text('Saldar')),
              ]),
            ),
        ],
        ..._pendingNotes(context, s, scheme.onSurfaceVariant),
        const SizedBox(height: 14),
        Divider(color: scheme.outlineVariant),
      ]),
    );
  }
}

/// Sello torcido, como una marca hecha a mano.
class _Stamp extends StatelessWidget {
  const _Stamp(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme.primary;
    return Transform.rotate(
      angle: -0.14,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          border: Border.all(color: c, width: 2),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          text.toUpperCase(),
          textAlign: TextAlign.center,
          style: TextStyle(
              color: c, fontWeight: FontWeight.w700, fontSize: 11, letterSpacing: 1.4, height: 1.2),
        ),
      ),
    );
  }
}

/// Fondo común con un dibujo: un frasco (Libreta) o un anillo (Tarjetas)
/// que muestran cuánto queda.
class _FundPicture extends StatelessWidget {
  const _FundPicture(this.f, {required this.jar});
  final FundStatus f;
  final bool jar;

  @override
  Widget build(BuildContext context) {
    final s = HouseholdScope.of(context);
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final look = Look.of(context);
    final c = f.currency;
    final negative = f.balance < 0;
    final ratio = _fundRatio(f);
    final muted = t.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    String money(int v) => formatMoney(v, c, compact: true);

    final picture = jar
        ? _Jar(ratio)
        : _Ring(ratio, label: formatPercent((ratio * 100).roundToDouble()));
    final info = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(formatMoney(f.balance, c, compact: true),
            style: look.number(t.headlineMedium)?.copyWith(
                fontWeight: FontWeight.w700, color: negative ? scheme.error : null)),
      ),
      Text(
        negative
            ? 'En rojo: faltan ${money(-f.balance)}'
            : 'quedan de ${money(f.opening + f.put)}',
        style: negative ? t.bodySmall?.copyWith(color: scheme.error) : muted,
      ),
      const SizedBox(height: 6),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final id in s.memberIds)
          if ((f.putBy[id] ?? 0) != 0)
            _Pill('${id == s.me ? 'Pusiste' : 'Puso ${s.nameOf(id)}'} ${money(f.putBy[id]!)}'),
        for (final id in s.memberIds)
          if ((f.spentBy[id] ?? 0) != 0)
            _Pill(
                '${id == s.me ? 'Compraste' : 'Compró ${s.nameOf(id)}'} ${money(f.spentBy[id]!)}'),
      ]),
    ]);

    return SectionCard(
      title: 'Fondo común${s.fundCurrencies.length > 1 ? ' · ${c.code}' : ''}',
      action: TextButton.icon(
        icon: const Icon(Icons.add),
        label: const Text('Poner plata'),
        onPressed: () => showFundDialog(context, currency: c),
      ),
      children: [
        Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          if (!jar) ...[picture, const SizedBox(width: 16)],
          Expanded(child: info),
          if (jar) ...[const SizedBox(width: 12), picture],
        ]),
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
}

class _Pill extends StatelessWidget {
  const _Pill(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(text,
          style: Theme.of(context)
              .textTheme
              .labelMedium
              ?.copyWith(color: scheme.onSecondaryContainer, fontWeight: FontWeight.w700)),
    );
  }
}

/// Frasco que se vacía a medida que se gasta el fondo.
class _Jar extends StatelessWidget {
  const _Jar(this.ratio);
  final double ratio;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: 'Queda el ${formatPercent((ratio * 100).roundToDouble())} del fondo',
      child: CustomPaint(
        size: const Size(58, 72),
        painter: _JarPainter(ratio, scheme.onSurface, scheme.secondary),
      ),
    );
  }
}

class _JarPainter extends CustomPainter {
  _JarPainter(this.ratio, this.ink, this.fill);
  final double ratio;
  final Color ink;
  final Color fill;

  @override
  void paint(Canvas canvas, Size size) {
    final body = RRect.fromRectAndCorners(
      Rect.fromLTWH(1, 8, size.width - 2, size.height - 9),
      topLeft: const Radius.circular(8),
      topRight: const Radius.circular(8),
      bottomLeft: const Radius.circular(14),
      bottomRight: const Radius.circular(14),
    );
    // Contenido con rayas.
    canvas.save();
    canvas.clipRRect(body);
    final top = body.bottom - (body.height * ratio);
    canvas.drawRect(Rect.fromLTRB(0, top, size.width, size.height), Paint()..color = fill);
    final stripe = Paint()
      ..color = Colors.white.withValues(alpha: 0.18)
      ..strokeWidth = 4;
    for (var x = -size.height; x < size.width; x += 10) {
      canvas.drawLine(Offset(x, size.height), Offset(x + size.height, top), stripe);
    }
    canvas.restore();
    // Vidrio y tapa.
    canvas.drawRRect(
        body,
        Paint()
          ..color = ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2);
    canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(4, 0, size.width - 8, 9), const Radius.circular(3)),
        Paint()..color = ink);
  }

  @override
  bool shouldRepaint(_JarPainter old) =>
      old.ratio != ratio || old.ink != ink || old.fill != fill;
}

/// Anillo de avance con el porcentaje en el medio.
class _Ring extends StatelessWidget {
  const _Ring(this.value, {required this.label, this.size = 84});
  final double value;
  final String label;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(fit: StackFit.expand, children: [
        CircularProgressIndicator(
          value: value,
          strokeWidth: size / 8,
          strokeCap: StrokeCap.round,
          color: scheme.secondary,
          backgroundColor: scheme.surfaceContainerHighest,
        ),
        Center(
          child: Text(label,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700, color: scheme.primary)),
        ),
      ]),
    );
  }
}

// --------------------------------------------------------------- Tarjetas

/// Encabezado con degradado, los dos avatares y el saldo grande.
class _GradientHero extends StatelessWidget {
  const _GradientHero(this.s);
  final HouseholdState s;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final look = Look.of(context);
    final debts = _debts(s);
    const on = Colors.white;
    final myName = s.household?.member(s.me)?.name ?? '';
    final ids = s.memberIds;

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: look.heroGradient ?? [Colors.black54, Colors.black87],
        ),
        borderRadius: BorderRadius.circular(32),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // Los dos, juntos.
        SizedBox(
          height: 40,
          width: 40.0 + (ids.length - 1) * 28,
          child: Stack(children: [
            for (final (i, id) in ids.indexed)
              Positioned(
                left: i * 28.0,
                child: Container(
                  decoration: const BoxDecoration(color: on, shape: BoxShape.circle),
                  padding: const EdgeInsets.all(2),
                  child: MemberAvatar(s.household?.member(id)?.name ?? '?',
                      highlight: id == s.me, radius: 18),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 14),
        Text(
          [
            if (myName.isNotEmpty) 'Hola, $myName',
            if (s.partner == null)
              'todavía sin pareja en el hogar'
            else if (debts.isEmpty)
              'están a mano'
            else
              debts.first.$2.from == s.me
                  ? 'le debés a ${s.nameOf(debts.first.$2.to)}'
                  : '${s.nameOf(debts.first.$2.from)} te debe',
          ].join(' · '),
          style: t.titleSmall?.copyWith(color: on.withValues(alpha: 0.92)),
        ),
        if (debts.isNotEmpty) ...[
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              formatMoney(debts.first.$2.amount, debts.first.$1, compact: true),
              style: look.number(t.displaySmall)?.copyWith(
                  color: on, fontWeight: FontWeight.w700, fontSize: 44, letterSpacing: -1),
            ),
          ),
          for (final (c, d) in debts.skip(1))
            Text('${_debtLabel(s, d)} ${formatMoney(d.amount, c, compact: true)}',
                style: t.bodyMedium?.copyWith(color: on)),
        ] else if (s.partner != null)
          Row(children: [
            const Icon(Icons.check_circle_outline, color: on, size: 30),
            const SizedBox(width: 10),
            Text('Están a mano', style: t.headlineSmall?.copyWith(color: on)),
          ]),
        const SizedBox(height: 4),
        Text('Cuentan las cuotas y los gastos fijos hasta hoy',
            style: t.bodySmall?.copyWith(color: on.withValues(alpha: 0.85))),
        ..._pendingNotes(context, s, on),
        if (debts.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (c, d) in debts)
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: on.withValues(alpha: 0.22),
                  foregroundColor: on,
                  minimumSize: const Size(64, 44),
                ),
                icon: const Icon(Icons.handshake_outlined),
                label: Text(debts.length > 1 ? 'Saldar ${c.code}' : 'Saldar'),
                onPressed: () => showSettlementDialog(context, d, c),
              ),
          ]),
        ],
      ]),
    );
  }
}

/// "Cómo viene el mes" con una tarjeta por persona; la tabla completa se
/// abre con "Ver tabla".
class _PersonCards extends StatefulWidget {
  const _PersonCards(this.s, this.summary, this.c);
  final HouseholdState s;
  final MonthSummary summary;
  final Currency c;

  @override
  State<_PersonCards> createState() => _PersonCardsState();
}

class _PersonCardsState extends State<_PersonCards> {
  bool _table = false;

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final c = widget.c;
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final look = Look.of(context);
    final fundPut = s.fundEnabled ? s.fundStatusFor(c).putBy : const <String, int>{};
    final multi = s.currencies.length > 1 || c != s.mainCurrency;

    Widget person(String id) {
      final p = _personMonth(s, widget.summary, c, id, fundPut);
      final left = p.income - p.spent;
      final ratio = p.income > 0 ? p.spent / p.income : null;
      final barColor = left < 0
          ? scheme.error
          : (ratio ?? 0) >= 0.8
              ? look.warning
              : scheme.secondary;
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: scheme.surfaceContainer,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            MemberAvatar(s.household?.member(id)?.name ?? '?', highlight: id == s.me, radius: 13),
            const SizedBox(width: 8),
            Expanded(
                child: Text(s.nameOf(id), style: t.titleSmall, overflow: TextOverflow.ellipsis)),
          ]),
          const SizedBox(height: 8),
          Text('Le queda', style: t.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(formatMoney(left, c, compact: true),
                style: look.number(t.titleLarge)?.copyWith(
                    fontWeight: FontWeight.w700, color: left < 0 ? scheme.error : null)),
          ),
          const SizedBox(height: 6),
          LinearProgressIndicator(
            value: (ratio ?? 0).clamp(0, 1).toDouble(),
            minHeight: 6,
            borderRadius: BorderRadius.circular(3),
            color: barColor,
            backgroundColor: scheme.surfaceContainerHighest,
          ),
          const SizedBox(height: 4),
          Text(
            ratio == null
                ? 'Sin ingresos cargados'
                : 'Gastó el ${formatPercent((ratio * 100).roundToDouble())} del ingreso',
            style: t.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ]),
      );
    }

    final ids = s.memberIds;
    return SectionCard(
      title: 'Cómo viene el mes${multi ? ' · ${c.code}' : ''}',
      action: TextButton(
        onPressed: () => setState(() => _table = !_table),
        child: Text(_table ? 'Ocultar tabla' : 'Ver tabla'),
      ),
      children: [
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (i, id) in ids.indexed) ...[
              if (i > 0) const SizedBox(width: 10),
              Expanded(child: person(id)),
            ],
          ]),
        ),
        if (_table) ...[
          const SizedBox(height: 12),
          _PeopleCard(s, widget.summary, c, embedded: true),
        ],
        if (c == s.mainCurrency)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(Icons.add),
              label: const Text('Cargar ingreso'),
              onPressed: () => showIncomeDialog(context),
            ),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------- Mosaico

/// Todo el mes en bloques: saldo, fondo, gasto de la casa, cuánto le queda a
/// cada uno y en qué se fue.
class _Bento extends StatelessWidget {
  const _Bento(this.s, this.summary, this.fund);
  final HouseholdState s;
  final MonthSummary summary;
  final FundStatus? fund;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final look = Look.of(context);
    final c = s.mainCurrency;
    final debts = _debts(s);
    String money(int v, [Currency? cur]) => formatMoney(v, cur ?? c, compact: true);
    const gap = SizedBox(width: 10, height: 10);

    Widget tile(Widget child, {Color? color, VoidCallback? onTap}) => Card(
          color: color,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(padding: const EdgeInsets.all(14), child: child),
          ),
        );

    // ---- Saldo
    final onHero = scheme.onPrimaryContainer;
    final hero = tile(
      color: scheme.primaryContainer,
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _caps(context, 'Saldo entre ustedes', color: onHero),
        const SizedBox(height: 6),
        if (s.partner == null)
          Text('Invitá a tu pareja desde Ajustes.', style: t.bodyLarge?.copyWith(color: onHero))
        else if (debts.isEmpty)
          Text('Están a mano', style: t.headlineSmall?.copyWith(color: onHero))
        else
          for (final (i, (cur, d)) in debts.indexed)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(money(d.amount, cur),
                          style: look.number(i == 0 ? t.displaySmall : t.titleLarge)?.copyWith(
                              // En oscuro el color principal resalta más.
                              color: scheme.brightness == Brightness.dark ? scheme.primary : onHero,
                              fontWeight: FontWeight.w700,
                              fontSize: i == 0 ? 34 : null)),
                    ),
                    Text('${_debtLabel(s, d)} · hasta hoy',
                        style: t.bodySmall?.copyWith(color: onHero.withValues(alpha: 0.85))),
                  ]),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size(64, 44)),
                  onPressed: () => showSettlementDialog(context, d, cur),
                  child: const Text('Saldar'),
                ),
              ]),
            ),
        ..._pendingNotes(context, s, onHero),
      ]),
    );

    // ---- Fondo
    final f = fund;
    final fundTile = f == null
        ? null
        : tile(
            onTap: () => openFundScreen(context, c),
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _caps(context, 'Fondo común'),
              const SizedBox(height: 8),
              _Ring(_fundRatio(f),
                  label: formatPercent((_fundRatio(f) * 100).roundToDouble()), size: 62),
              const SizedBox(height: 8),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(money(f.balance),
                    style: look.number(t.titleLarge)?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: f.balance < 0 ? scheme.error : null)),
              ),
              Text(
                f.spent > 0 ? 'Se gastó ${money(f.spent)}' : 'Sin gastos este mes',
                style: t.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ]),
          );

    // ---- Gasto de la casa, con los últimos meses
    final months = sharedTotalsByMonth(
      last: s.month,
      count: 6,
      currency: c,
      expenses: s.expenses,
      recurring: s.recurring,
    );
    final top = months.fold(0, (a, e) => e.$2 > a ? e.$2 : a);
    final now = months.last.$2;
    final prev = months[months.length - 2].$2;
    final change = prev > 0 && now > 0 ? ((now - prev) * 100 / prev).round() : null;
    final sharedTile = tile(
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _caps(context, 'Gasto de la casa'),
        const SizedBox(height: 8),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(money(now),
              style: look.number(t.titleLarge)?.copyWith(fontWeight: FontWeight.w700)),
        ),
        Text(
          change == null
              ? 'Últimos 6 meses'
              : '${change > 0 ? '+' : ''}$change% vs ${monthLabel(s.month.add(-1)).split(' ').first.toLowerCase()}',
          style: t.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 44,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (final (m, v) in months)
              Expanded(
                child: Tooltip(
                  message: '${monthLabel(m)}: ${money(v)}',
                  child: GestureDetector(
                    onTap: () => s.setMonth(m),
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      height: top == 0 ? 3 : (44 * v / top).clamp(3, 44).toDouble(),
                      decoration: BoxDecoration(
                        color: m == s.month
                            ? scheme.primary
                            : scheme.primary.withValues(alpha: 0.3),
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                      ),
                    ),
                  ),
                ),
              ),
          ]),
        ),
      ]),
    );

    // ---- Cuánto le queda a cada uno
    final fundPut = s.fundEnabled ? s.fundStatusFor(c).putBy : const <String, int>{};
    Widget person(String id) {
      final p = _personMonth(s, summary, c, id, fundPut);
      final left = p.income - p.spent;
      final ratio = p.income > 0 ? p.spent / p.income : null;
      final alert = left < 0
          ? scheme.error
          : (ratio ?? 0) >= 0.7
              ? look.warning
              : scheme.onSurfaceVariant;
      return tile(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          MemberAvatar(s.household?.member(id)?.name ?? '?', highlight: id == s.me, radius: 11),
          const SizedBox(width: 6),
          Expanded(child: _caps(context, '${s.nameOf(id)} · le queda')),
        ]),
        const SizedBox(height: 8),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(money(left),
              style: look.number(t.titleLarge)?.copyWith(
                  fontWeight: FontWeight.w700, color: left < 0 ? scheme.error : null)),
        ),
        Text(
          ratio == null
              ? 'Sin ingresos cargados'
              : 'Gastó el ${formatPercent((ratio * 100).roundToDouble())} del ingreso',
          style: t.bodySmall?.copyWith(color: alert),
        ),
      ]));
    }

    // ---- En qué se fue
    final cats = (summary.sharedByCategory[c] ?? const <String, int>{}).entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final maxCat = cats.isEmpty ? 1 : cats.first.value;
    final catsTile = tile(
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _caps(context, 'En qué se fue'),
        const SizedBox(height: 4),
        if (cats.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('Todavía no hay gastos de la casa este mes.',
                style: t.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
          ),
        for (final e in cats.take(5))
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => openCategoryDetail(context, e.key, c),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(children: [
                SizedBox(
                    width: 104,
                    child: Text(e.key, overflow: TextOverflow.ellipsis, style: t.bodyMedium)),
                Expanded(
                  child: LinearProgressIndicator(
                    value: e.value / maxCat,
                    minHeight: 6,
                    borderRadius: BorderRadius.circular(3),
                    backgroundColor: scheme.surfaceContainerHighest,
                  ),
                ),
                SizedBox(
                  width: 84,
                  child: Text(money(e.value),
                      textAlign: TextAlign.end,
                      style: look.number(t.bodyMedium)?.copyWith(fontWeight: FontWeight.w700)),
                ),
              ]),
            ),
          ),
      ]),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        hero,
        gap,
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (fundTile != null) ...[Expanded(child: fundTile), gap],
            Expanded(child: sharedTile),
          ]),
        ),
        gap,
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (i, id) in s.memberIds.indexed) ...[
              if (i > 0) gap,
              Expanded(child: person(id)),
            ],
          ]),
        ),
        gap,
        catsTile,
      ]),
    );
  }
}
