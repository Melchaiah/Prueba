import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../logic/money.dart';
import '../models/models.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Elegir el estilo de la app: uno de los listos o una mezcla de colores,
/// letra y diseño.
class StylePicker extends StatelessWidget {
  const StylePicker({super.key});

  @override
  Widget build(BuildContext context) {
    final s = HouseholdScope.of(context);
    final prefs = (RepoScope.of(context).user ?? s.user).prefs;
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final colors = byName(LookColors.values, prefs.lookColors, LookColors.classic);
    final fonts = byName(LookFonts.values, prefs.lookFonts, LookFonts.classic);
    final layout = byName(LookLayout.values, prefs.lookLayout, LookLayout.classic);
    final brightness = Theme.of(context).brightness;
    final current = lookPresets.where((p) => p.matches(colors, fonts, layout)).firstOrNull;

    void save({LookColors? c, LookFonts? f, LookLayout? l}) => guard(
          context,
          s.repo.savePrefs(prefs.copyWith(
            lookColors: (c ?? colors).name,
            lookFonts: (f ?? fonts).name,
            lookLayout: (l ?? layout).name,
          )),
        );

    Widget choices<T extends Enum>(String title, List<T> values, T selected,
            String Function(T) label, void Function(T) onSelected) =>
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: t.titleSmall),
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 4, children: [
              for (final v in values)
                ChoiceChip(
                  label: Text(label(v)),
                  selected: v == selected,
                  onSelected: (_) => onSelected(v),
                ),
            ]),
          ]),
        );

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(
        height: 178,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          children: [
            for (final p in lookPresets)
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: _PresetCard(
                  preset: p,
                  palette: prefs.palette,
                  brightness: brightness,
                  selected: current == p,
                  onTap: () => save(c: p.colors, f: p.fonts, l: p.layout),
                ),
              ),
          ],
        ),
      ),
      Theme(
        // Sin las líneas que ExpansionTile dibuja arriba y abajo.
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 20),
          leading: const Icon(Icons.tune),
          title: const Text('Mezclar a gusto'),
          subtitle: Text(current == null
              ? 'Mezcla: ${colors.label} · letra ${fonts.label} · diseño ${layout.label}'
              : 'Colores, letra y diseño por separado'),
          initiallyExpanded: current == null,
          childrenPadding: const EdgeInsets.only(bottom: 12),
          children: [
            choices('Colores', LookColors.values, colors, (v) => v.label, (v) => save(c: v)),
            choices('Letra', LookFonts.values, fonts, (v) => v.label, (v) => save(f: v)),
            choices('Diseño del Resumen', LookLayout.values, layout, (v) => v.label,
                (v) => save(l: v)),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              child: Text(
                '${colors.description} ${layout.description} '
                'El estilo es de cada uno: tu pareja puede usar otro.',
                style: t.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ),
          ],
        ),
      ),
    ]);
  }
}

/// Miniatura de un estilo, dibujada con sus propios colores y letra.
class _PresetCard extends StatelessWidget {
  const _PresetCard({
    required this.preset,
    required this.palette,
    required this.brightness,
    required this.selected,
    required this.onTap,
  });
  final LookPreset preset;
  final int palette;
  final Brightness brightness;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = buildTheme(palette, brightness,
        colors: preset.colors, fonts: preset.fonts, layout: preset.layout);
    final outer = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: 'Estilo ${preset.name}',
      child: Theme(
        data: theme,
        child: Builder(builder: (context) {
          final scheme = Theme.of(context).colorScheme;
          final t = Theme.of(context).textTheme;
          final look = Look.of(context);
          final heroColors = preset.layout == LookLayout.tarjetas
              ? look.heroGradient!
              : [scheme.primaryContainer, scheme.primaryContainer];
          final onHero =
              preset.layout == LookLayout.tarjetas ? Colors.white : scheme.onPrimaryContainer;
          final radius = switch (preset.layout) {
            LookLayout.libreta => 4.0,
            LookLayout.mosaico => 12.0,
            _ => 18.0,
          };
          return InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(20),
            child: Container(
              width: 140,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: scheme.surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: selected ? outer.primary : outer.outlineVariant,
                  width: selected ? 3 : 1,
                ),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                // Mini saldo.
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: heroColors),
                    borderRadius: BorderRadius.circular(radius),
                    border: preset.layout == LookLayout.libreta
                        ? Border(top: BorderSide(color: scheme.onSurface, width: 2))
                        : null,
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Te debe',
                        style: t.labelSmall?.copyWith(color: onHero.withValues(alpha: .8))),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(formatMoney(15200000, Currency.ars, compact: true),
                          style: look.number(t.titleLarge)?.copyWith(
                              color: onHero, fontWeight: FontWeight.w700)),
                    ),
                  ]),
                ),
                const SizedBox(height: 6),
                // Mini bloques.
                Row(children: [
                  for (final w in [0.6, 0.4]) ...[
                    Expanded(
                      flex: (w * 10).round(),
                      child: Container(
                        height: 26,
                        margin: const EdgeInsets.only(right: 4),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(radius / 2),
                          border: Border.all(color: scheme.outlineVariant),
                        ),
                        alignment: Alignment.bottomLeft,
                        padding: const EdgeInsets.all(5),
                        child: FractionallySizedBox(
                          widthFactor: w + .2,
                          child: Container(
                              height: 4,
                              decoration: BoxDecoration(
                                  color: scheme.secondary,
                                  borderRadius: BorderRadius.circular(2))),
                        ),
                      ),
                    ),
                  ],
                ]),
                const Spacer(),
                Row(children: [
                  Expanded(
                    child: Text(preset.name,
                        style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                        overflow: TextOverflow.ellipsis),
                  ),
                  if (selected) Icon(Icons.check_circle, size: 18, color: scheme.primary),
                ]),
              ]),
            ),
          );
        }),
      ),
    );
  }
}
