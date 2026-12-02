import 'package:flutter_test/flutter_test.dart';
import 'package:gastos_pareja/data/memory_repository.dart';
import 'package:gastos_pareja/main.dart';
import 'package:gastos_pareja/models/models.dart';
import 'package:gastos_pareja/theme.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  // Cada estilo listo y algunas mezclas, en claro y oscuro, en un celular
  // angosto: la pantalla tiene que armarse sin errores ni textos desbordados.
  final combos = [
    for (final p in lookPresets) (p.colors, p.fonts, p.layout),
    (LookColors.rosa, LookFonts.tecnica, LookLayout.mosaico),
    (LookColors.esmeralda, LookFonts.libreta, LookLayout.tarjetas),
    (LookColors.classic, LookFonts.suave, LookLayout.libreta),
  ];
  for (final (colors, fonts, layout) in combos) {
    for (final theme in [ThemePref.light, ThemePref.dark]) {
      testWidgets('Resumen con ${colors.name}/${fonts.name}/${layout.name} (${theme.name})',
          (tester) async {
        // Celular angosto: 360 x 2400 puntos (alto de sobra para ver todo).
        tester.view.devicePixelRatio = 3;
        tester.view.physicalSize = const Size(360 * 3, 2400 * 3);
        addTearDown(tester.view.reset);
        final repo = MemoryRepository(withDemoData: true);
        await repo.savePrefs(UserPrefs(
          theme: theme,
          lookColors: colors.name,
          lookFonts: fonts.name,
          lookLayout: layout.name,
        ));
        await tester.pumpWidget(GastosApp(repo: repo, demo: true));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(Look.of(tester.element(find.text('Resumen').first)).layout, layout);
        // Lo importante está en todos los diseños.
        expect(find.textContaining('152.000').evaluate().isNotEmpty ||
            find.textContaining('te debe').evaluate().isNotEmpty ||
            find.textContaining('Te debe').evaluate().isNotEmpty, isTrue);
        expect(find.textContaining(RegExp('fondo común', caseSensitive: false)), findsWidgets);
        expect(find.text('Supermercado'), findsWidgets);
      });
    }
  }

  testWidgets('elegir un estilo desde Ajustes y mezclar', (tester) async {
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(412 * 3, 1400 * 3);
    addTearDown(tester.view.reset);
    final repo = MemoryRepository(withDemoData: true);
    await tester.pumpWidget(GastosApp(repo: repo, demo: true));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ajustes').last);
    await tester.pumpAndSettle();
    for (var i = 0; i < 10 && find.text('Mezclar a gusto').evaluate().isEmpty; i++) {
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -400));
      await tester.pumpAndSettle();
    }
    // Las miniaturas de los estilos se deslizan hacia el costado.
    await tester.drag(find.text('Libreta'), const Offset(-400, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mosaico'));
    await tester.pumpAndSettle();
    var prefs = (await tester.runAsync(() => repo.watchUser().first))!.prefs;
    expect((prefs.lookColors, prefs.lookFonts, prefs.lookLayout), ('esmeralda', 'tecnica', 'mosaico'));

    await tester.ensureVisible(find.text('Mezclar a gusto'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mezclar a gusto'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Rosa y malva'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'Rosa y malva'));
    await tester.pumpAndSettle();
    prefs = (await tester.runAsync(() => repo.watchUser().first))!.prefs;
    expect((prefs.lookColors, prefs.lookLayout), ('rosa', 'mosaico'));
    expect(tester.takeException(), isNull);
  });
}
