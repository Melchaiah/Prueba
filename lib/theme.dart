import 'package:material_ui/material_ui.dart';

// ---------------------------------------------------------------- Estilos
//
// El aspecto de la app se arma con tres partes que se pueden mezclar:
//   - colores  (LookColors)
//   - letra    (LookFonts)
//   - diseño   (LookLayout): forma de las tarjetas y cómo se arma el Resumen.
// Los estilos listos ([lookPresets]) eligen las tres de una vez.

enum LookColors {
  classic('Clásico', 'Un color a elección (abajo).'),
  libreta('Libreta', 'Papel, tinta y terracota.'),
  rosa('Rosa y malva', 'Tonos cálidos y suaves.'),
  esmeralda('Esmeralda', 'Verde sobre fondo oscuro, estilo app de banco.');

  const LookColors(this.label, this.description);
  final String label;
  final String description;
}

enum LookFonts {
  classic('Clásica', null, null, null),
  libreta('Libreta', 'Fraunces', 'InstrumentSans', 'Fraunces'),
  suave('Suave', 'Sora', 'NunitoSans', 'Sora'),
  tecnica('Técnica', 'PlusJakartaSans', 'PlusJakartaSans', 'JetBrainsMono');

  const LookFonts(this.label, this.display, this.body, this.numbers);
  final String label;

  /// Títulos y números grandes.
  final String? display;
  final String? body;

  /// Montos destacados.
  final String? numbers;
}

enum LookLayout {
  classic('Clásico', 'Tarjetas, como hasta ahora.'),
  libreta('Libreta', 'Como un libro de cuentas: monto grande y renglones.'),
  tarjetas('Tarjetas', 'Encabezado de color y una tarjeta por persona.'),
  mosaico('Mosaico', 'Todo en bloques, de un vistazo.');

  const LookLayout(this.label, this.description);
  final String label;
  final String description;
}

class LookPreset {
  final String name;
  final LookColors colors;
  final LookFonts fonts;
  final LookLayout layout;
  const LookPreset(this.name, this.colors, this.fonts, this.layout);

  bool matches(LookColors c, LookFonts f, LookLayout l) =>
      c == colors && f == fonts && l == layout;
}

const lookPresets = [
  LookPreset('Clásico', LookColors.classic, LookFonts.classic, LookLayout.classic),
  LookPreset('Libreta', LookColors.libreta, LookFonts.libreta, LookLayout.libreta),
  LookPreset('Rosa y malva', LookColors.rosa, LookFonts.suave, LookLayout.tarjetas),
  LookPreset('Mosaico', LookColors.esmeralda, LookFonts.tecnica, LookLayout.mosaico),
];

T byName<T extends Enum>(List<T> values, String? name, T fallback) =>
    values.firstWhere((v) => v.name == name, orElse: () => fallback);

/// Paletas del estilo "Clásico". Material 3 genera todos los tonos (claros
/// y oscuros, con contraste accesible) a partir de un solo color.
const palettes = <(String, Color)>[
  ('Verde', Color(0xFF2E7D6B)),
  ('Azul', Color(0xFF2962A8)),
  ('Violeta', Color(0xFF6750A4)),
  ('Rosa', Color(0xFFB0356B)),
  ('Naranja', Color(0xFFB55B12)),
  ('Gris azulado', Color(0xFF4A6572)),
];

Color paletteColor(int index) => palettes[index.clamp(0, palettes.length - 1)].$2;

/// Datos del estilo que los widgets leen con `Look.of(context)`.
class Look extends ThemeExtension<Look> {
  const Look({
    required this.layout,
    this.numberFamily,
    this.displayFamily,
    this.heroGradient,
    required this.warning,
  });

  final LookLayout layout;
  final String? numberFamily;
  final String? displayFamily;

  /// Degradado del encabezado (diseño "Tarjetas").
  final List<Color>? heroGradient;

  /// Color de aviso (presupuesto cerca del tope, gasto alto).
  final Color warning;

  static Look of(BuildContext context) =>
      Theme.of(context).extension<Look>() ??
      const Look(layout: LookLayout.classic, warning: Color(0xFF9A5B00));

  /// Estilo para un monto destacado.
  TextStyle? number(TextStyle? base) => base?.copyWith(
        fontFamily: numberFamily,
        fontFeatures: const [FontFeature.tabularFigures()],
      );

  @override
  Look copyWith({LookLayout? layout}) => Look(
        layout: layout ?? this.layout,
        numberFamily: numberFamily,
        displayFamily: displayFamily,
        heroGradient: heroGradient,
        warning: warning,
      );

  @override
  Look lerp(Look? other, double t) => t < 0.5 || other == null ? this : other;
}

/// Colores fijos de cada estilo (sin generar desde una semilla, para que se
/// vean como en los prototipos), en claro y en oscuro.
ColorScheme _scheme(LookColors colors, int palette, Brightness b) {
  final dark = b == Brightness.dark;
  ColorScheme fixed(Color seed, Map<String, int> c) =>
      ColorScheme.fromSeed(seedColor: seed, brightness: b).copyWith(
        surface: Color(c['surface']!),
        surfaceContainerLowest: Color(c['lowest']!),
        surfaceContainerLow: Color(c['low']!),
        surfaceContainer: Color(c['container']!),
        surfaceContainerHigh: Color(c['high']!),
        surfaceContainerHighest: Color(c['highest']!),
        onSurface: Color(c['onSurface']!),
        onSurfaceVariant: Color(c['onSurfaceVariant']!),
        primary: Color(c['primary']!),
        onPrimary: Color(c['onPrimary']!),
        primaryContainer: Color(c['primaryContainer']!),
        onPrimaryContainer: Color(c['onPrimaryContainer']!),
        secondary: Color(c['secondary']!),
        onSecondary: Color(c['onSecondary']!),
        secondaryContainer: Color(c['secondaryContainer']!),
        onSecondaryContainer: Color(c['onSecondaryContainer']!),
        tertiary: Color(c['tertiary']!),
        onTertiary: Color(c['onTertiary']!),
        tertiaryContainer: Color(c['tertiaryContainer']!),
        onTertiaryContainer: Color(c['onTertiaryContainer']!),
        outline: Color(c['outline']!),
        outlineVariant: Color(c['outlineVariant']!),
      );

  switch (colors) {
    case LookColors.classic:
      return ColorScheme.fromSeed(seedColor: paletteColor(palette), brightness: b);
    case LookColors.libreta:
      return fixed(const Color(0xFFB9502A), dark
          ? {
              'surface': 0xFF1C1814, 'lowest': 0xFF15120F, 'low': 0xFF221D18,
              'container': 0xFF28221C, 'high': 0xFF312A23, 'highest': 0xFF3A322A,
              'onSurface': 0xFFEFE6D8, 'onSurfaceVariant': 0xFFBBAE9C,
              'primary': 0xFFE58A62, 'onPrimary': 0xFF3D1505,
              'primaryContainer': 0xFF6B2C12, 'onPrimaryContainer': 0xFFFFDCCB,
              'secondary': 0xFFA9BE97, 'onSecondary': 0xFF1F2B17,
              'secondaryContainer': 0xFF3B4A31, 'onSecondaryContainer': 0xFFDCE5D0,
              'tertiary': 0xFFD9BE83, 'onTertiary': 0xFF3A2A05,
              'tertiaryContainer': 0xFF5A4515, 'onTertiaryContainer': 0xFFF5E3B8,
              'outline': 0xFF857868, 'outlineVariant': 0xFF4A4136,
            }
          : {
              'surface': 0xFFF3ECDF, 'lowest': 0xFFFBF7F0, 'low': 0xFFF8F2E8,
              'container': 0xFFEBE2D2, 'high': 0xFFE5DBC9, 'highest': 0xFFDED3BF,
              'onSurface': 0xFF221D17, 'onSurfaceVariant': 0xFF6F6456,
              'primary': 0xFFB9502A, 'onPrimary': 0xFFFFFFFF,
              'primaryContainer': 0xFFF2D3C3, 'onPrimaryContainer': 0xFF4A1A08,
              'secondary': 0xFF5E7350, 'onSecondary': 0xFFFFFFFF,
              'secondaryContainer': 0xFFDCE5D0, 'onSecondaryContainer': 0xFF1F2B17,
              'tertiary': 0xFF8A6A2E, 'onTertiary': 0xFFFFFFFF,
              'tertiaryContainer': 0xFFEFDDB4, 'onTertiaryContainer': 0xFF2E2205,
              'outline': 0xFF9C8F7C, 'outlineVariant': 0xFFD6CBB8,
            });
    case LookColors.rosa:
      return fixed(const Color(0xFF7D5A78), dark
          ? {
              'surface': 0xFF1E171B, 'lowest': 0xFF171115, 'low': 0xFF271E24,
              'container': 0xFF2D232A, 'high': 0xFF362A32, 'highest': 0xFF40333B,
              'onSurface': 0xFFF2E4E9, 'onSurfaceVariant': 0xFFC7B1B9,
              'primary': 0xFFE0B3D8, 'onPrimary': 0xFF41263E,
              'primaryContainer': 0xFF5C3F58, 'onPrimaryContainer': 0xFFF8D8F0,
              'secondary': 0xFFF0B3A8, 'onSecondary': 0xFF4A1F19,
              'secondaryContainer': 0xFF6E3B33, 'onSecondaryContainer': 0xFFFFDAD3,
              'tertiary': 0xFFE9C0A5, 'onTertiary': 0xFF3A2010,
              'tertiaryContainer': 0xFF5E3F2A, 'onTertiaryContainer': 0xFFFFDCC6,
              'outline': 0xFF9E8790, 'outlineVariant': 0xFF4E3E47,
            }
          : {
              'surface': 0xFFF8F0EC, 'lowest': 0xFFFFFFFF, 'low': 0xFFFFFFFF,
              'container': 0xFFF3E6E1, 'high': 0xFFEEDDD7, 'highest': 0xFFE8D4CD,
              'onSurface': 0xFF3B2A33, 'onSurfaceVariant': 0xFF8D7A80,
              'primary': 0xFF7D5A78, 'onPrimary': 0xFFFFFFFF,
              'primaryContainer': 0xFFF0D9EA, 'onPrimaryContainer': 0xFF3A1F37,
              'secondary': 0xFFB86E64, 'onSecondary': 0xFFFFFFFF,
              'secondaryContainer': 0xFFF4D9D2, 'onSecondaryContainer': 0xFF4A1F19,
              'tertiary': 0xFF9A6B4F, 'onTertiary': 0xFFFFFFFF,
              'tertiaryContainer': 0xFFF6E0D0, 'onTertiaryContainer': 0xFF3A2010,
              'outline': 0xFFB39CA3, 'outlineVariant': 0xFFE6D5D7,
            });
    case LookColors.esmeralda:
      return fixed(const Color(0xFF0E8A63), dark
          ? {
              'surface': 0xFF0A0E13, 'lowest': 0xFF070A0E, 'low': 0xFF121820,
              'container': 0xFF151C25, 'high': 0xFF18202A, 'highest': 0xFF1E2833,
              'onSurface': 0xFFE8EEF4, 'onSurfaceVariant': 0xFF8796A8,
              'primary': 0xFF34D399, 'onPrimary': 0xFF04150E,
              'primaryContainer': 0xFF0F3B2C, 'onPrimaryContainer': 0xFFA7F3D0,
              'secondary': 0xFF7DD3FC, 'onSecondary': 0xFF03202E,
              'secondaryContainer': 0xFF0E3346, 'onSecondaryContainer': 0xFFC9EBFF,
              'tertiary': 0xFFFBBF24, 'onTertiary': 0xFF2A1E00,
              'tertiaryContainer': 0xFF3A2E10, 'onTertiaryContainer': 0xFFFDE7A7,
              'outline': 0xFF3A4757, 'outlineVariant': 0xFF232D39,
            }
          : {
              'surface': 0xFFF4F7F6, 'lowest': 0xFFFFFFFF, 'low': 0xFFFFFFFF,
              'container': 0xFFEEF3F1, 'high': 0xFFE6EDEA, 'highest': 0xFFDDE6E2,
              'onSurface': 0xFF0F1A17, 'onSurfaceVariant': 0xFF5B6B66,
              'primary': 0xFF0E8A63, 'onPrimary': 0xFFFFFFFF,
              'primaryContainer': 0xFFC9F2E1, 'onPrimaryContainer': 0xFF00382A,
              'secondary': 0xFF0E7490, 'onSecondary': 0xFFFFFFFF,
              'secondaryContainer': 0xFFCFF0F7, 'onSecondaryContainer': 0xFF083344,
              'tertiary': 0xFFB45309, 'onTertiary': 0xFFFFFFFF,
              'tertiaryContainer': 0xFFFDE7C6, 'onTertiaryContainer': 0xFF3D1A00,
              'outline': 0xFF9AABA5, 'outlineVariant': 0xFFDCE5E1,
            });
  }
}

ThemeData buildTheme(
  int palette,
  Brightness brightness, {
  LookColors colors = LookColors.classic,
  LookFonts fonts = LookFonts.classic,
  LookLayout layout = LookLayout.classic,
}) {
  final scheme = _scheme(colors, palette, brightness);
  final dark = brightness == Brightness.dark;
  final base = ThemeData(colorScheme: scheme, useMaterial3: true, fontFamily: fonts.body);

  // Títulos con la letra de "display" del estilo.
  TextStyle? display(TextStyle? s) =>
      fonts.display == null ? s : s?.copyWith(fontFamily: fonts.display);
  final text = base.textTheme.copyWith(
    displayLarge: display(base.textTheme.displayLarge),
    displayMedium: display(base.textTheme.displayMedium),
    displaySmall: display(base.textTheme.displaySmall),
    headlineLarge: display(base.textTheme.headlineLarge),
    headlineMedium: display(base.textTheme.headlineMedium),
    headlineSmall: display(base.textTheme.headlineSmall),
    titleLarge: display(base.textTheme.titleLarge),
    titleMedium: display(base.textTheme.titleMedium),
  );

  // Forma de las tarjetas según el diseño.
  final cardTheme = switch (layout) {
    LookLayout.classic => CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainerLow,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
    // Hojas de papel: casi sin redondeo y con una línea fina.
    LookLayout.libreta => CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainerLow,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(6),
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
    // Tarjetas blancas flotando, con sombra suave.
    LookLayout.tarjetas => CardThemeData(
        elevation: dark ? 0 : 4,
        shadowColor: scheme.primary.withValues(alpha: 0.18),
        color: scheme.surfaceContainerLow,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      ),
    // Bloques con borde.
    LookLayout.mosaico => CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainerLow,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
  };
  final radius = switch (layout) {
    LookLayout.libreta => 6.0,
    LookLayout.mosaico => 14.0,
    _ => 16.0,
  };

  return base.copyWith(
    scaffoldBackgroundColor: scheme.surface,
    textTheme: text,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontSize: 24,
        fontWeight: fonts.display == null ? FontWeight.w600 : FontWeight.w700,
        fontFamily: fonts.display,
        color: scheme.onSurface,
      ),
    ),
    cardTheme: cardTheme,
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(radius),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(radius),
        borderSide: BorderSide(color: scheme.primary, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(radius),
        borderSide: BorderSide(color: scheme.error),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 52),
        shape: layout == LookLayout.libreta ? const StadiumBorder() : null,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(minimumSize: const Size(64, 52)),
    ),
    dialogTheme: DialogThemeData(
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(layout == LookLayout.libreta ? 8 : 28)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: layout == LookLayout.classic ? null : scheme.surface,
      indicatorColor: colors == LookColors.classic ? null : scheme.primaryContainer,
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant, space: 1),
    extensions: [
      Look(
        layout: layout,
        numberFamily: fonts.numbers,
        displayFamily: fonts.display,
        heroGradient: switch (colors) {
          LookColors.rosa => dark
              ? const [Color(0xFF8F5B57), Color(0xFF6E4864), Color(0xFF3E2B3E)]
              : const [Color(0xFFD89A8C), Color(0xFFB9788F), Color(0xFF7D5A78)],
          LookColors.libreta => dark
              ? const [Color(0xFF6B2C12), Color(0xFF3A1E12)]
              : const [Color(0xFFD9774F), Color(0xFFB9502A)],
          LookColors.esmeralda => dark
              ? const [Color(0xFF0F3B2C), Color(0xFF121820)]
              : const [Color(0xFF2BB585), Color(0xFF0E8A63)],
          LookColors.classic => [scheme.primary, Color.lerp(scheme.primary, scheme.tertiary, .6)!],
        },
        warning: switch (colors) {
          LookColors.esmeralda => dark ? const Color(0xFFFBBF24) : const Color(0xFFB45309),
          _ => dark ? const Color(0xFFFFB95C) : const Color(0xFF9A5B00),
        },
      ),
    ],
  );
}

ThemeMode themeModeOf(String name) => switch (name) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
