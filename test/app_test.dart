import 'package:flutter_test/flutter_test.dart';
import 'package:gastos_pareja/data/memory_repository.dart';
import 'package:gastos_pareja/main.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('modo demo: navega las pestañas y carga un gasto', (tester) async {
    await tester.binding.setSurfaceSize(const Size(600, 1000));
    final repo = MemoryRepository(withDemoData: true);
    await tester.pumpWidget(GastosApp(repo: repo, demo: true));
    await tester.pumpAndSettle();

    expect(find.text('Saldo entre ustedes'), findsOneWidget);
    // Juan avisó que le pagó: Ana lo ve arriba, con el globito en Resumen.
    expect(find.textContaining('Juan dice que te pagó'), findsOneWidget);
    expect(find.byType(Badge), findsWidgets);
    expect(find.textContaining('sin confirmar'), findsOneWidget);
    await tester.tap(find.text('Sí, lo recibí'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Juan dice que te pagó'), findsNothing);
    expect(find.textContaining('sin confirmar'), findsNothing);
    // El fondo común: cuánto hay y quién compró.
    expect(find.text('Fondo común'), findsWidgets);
    expect(find.text('Compró Juan'), findsOneWidget);
    // La tabla del mes tiene una columna de total.
    expect(find.text('Total'), findsOneWidget);
    expect(find.text('Le queda'), findsOneWidget);
    // El regalo privado de Juan no se ve desde la cuenta de Ana.
    await tester.tap(find.text('Movimientos').last);
    await tester.pumpAndSettle();
    expect(find.text('Supermercado semanal'), findsOneWidget);
    expect(find.text('Regalo sorpresa'), findsNothing);

    // Ajustar un gasto fijo solo para este mes.
    await tester.tap(find.text('Alquiler'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Ajustar solo'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).last, '700000');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.textContaining('700.000'), findsWidgets);
    expect(find.textContaining('ajustado'), findsOneWidget);

    // Filtrar por quién pagó y agrupar por persona.
    await tester.tap(find.widgetWithText(FilterChip, 'Pagó Juan'));
    await tester.pumpAndSettle();
    expect(find.text('Supermercado semanal'), findsOneWidget);
    expect(find.text('Alquiler'), findsNothing);
    expect(find.textContaining('con este filtro'), findsOneWidget);
    await tester.ensureVisible(find.widgetWithText(FilterChip, 'Pagó Juan'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilterChip, 'Pagó Juan'));
    await tester.pumpAndSettle();
    await tester.drag(find.widgetWithText(FilterChip, 'Pagó Juan'), const Offset(600, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Por día'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Por persona').last);
    await tester.pumpAndSettle();
    expect(find.text('Pagaste vos'), findsOneWidget);

    // Desde el resumen, tocar una categoría muestra su detalle.
    await tester.tap(find.text('Resumen').last);
    await tester.pumpAndSettle();
    // La lista se arma a medida que se baja: bajar hasta que aparezca.
    for (var i = 0; i < 10 && find.text('Salidas').evaluate().isEmpty; i++) {
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -300));
      await tester.pumpAndSettle();
    }
    await tester.ensureVisible(find.text('Salidas').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Salidas').first);
    await tester.pumpAndSettle();
    expect(find.text('Cena'), findsOneWidget);
    expect(find.text('Supermercado semanal'), findsNothing);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Movimientos').last);
    await tester.pumpAndSettle();

    // Cargar un gasto nuevo.
    await tester.tap(find.text('Gasto'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, '200000');
    // El monto se formatea solo mientras se escribe.
    expect(find.text('200.000'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextFormField, 'Descripción (opcional)'), 'Farmacia');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.text('Farmacia'), findsOneWidget);

    // Ana no puede borrar la cena que pagó Juan: se lo pide.
    for (var i = 0; i < 10 && find.text('Cena').evaluate().isEmpty; i++) {
      await tester.drag(find.byType(Scrollable).last, const Offset(0, -300));
      await tester.pumpAndSettle();
    }
    await tester.ensureVisible(find.text('Cena'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cena'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Pedir que se borre'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pedir borrado'));
    await tester.pumpAndSettle();
    expect(find.text('Cena'), findsOneWidget); // sigue estando
    expect(find.textContaining('Borrado pedido'), findsOneWidget);

    // Juan sí ve su regalo privado, y el pedido de borrar la cena.
    await tester.tap(find.textContaining('Ver como'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Resumen').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('Ana quiere borrar "Cena"'), findsOneWidget);
    await tester.tap(find.text('Borrarlo'));
    await tester.pumpAndSettle();
    expect(find.text('Pedidos para borrar'), findsNothing);
    // Queda en el registro de gastos borrados.
    await tester.tap(find.text('Movimientos').last);
    await tester.pumpAndSettle();
    for (var i = 0; i < 10 && find.textContaining('Ver gastos borrados').evaluate().isEmpty; i++) {
      await tester.drag(find.byType(Scrollable).last, const Offset(0, -400));
      await tester.pumpAndSettle();
    }
    // Que se vaya el mensaje de abajo y bajar hasta el final de la lista.
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(Scrollable).last, const Offset(0, -3000));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Ver gastos borrados (2)'));
    await tester.pumpAndSettle();
    expect(find.text('Cena'), findsOneWidget);
    expect(find.textContaining('lo pidió Ana'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(Scrollable).last, const Offset(0, 3000));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Movimientos').last);
    await tester.pumpAndSettle();
    for (var i = 0; i < 10 && find.text('Regalo sorpresa').evaluate().isEmpty; i++) {
      await tester.drag(find.byType(Scrollable).last, const Offset(0, -300));
      await tester.pumpAndSettle();
    }
    expect(find.text('Regalo sorpresa'), findsOneWidget);

    for (final tab in ['Planificación', 'Ajustes']) {
      await tester.tap(find.text(tab).last);
      await tester.pumpAndSettle();
    }
    // Ajustes: tema oscuro y sin centavos.
    expect(find.text('Oscuro'), findsOneWidget);
    await tester.tap(find.text('Oscuro'));
    await tester.pumpAndSettle();
    expect(Theme.of(tester.element(find.text('Oscuro'))).brightness, Brightness.dark);

    await tester.scrollUntilVisible(find.text('Mostrar centavos'), 200,
        scrollable: find.byType(Scrollable).first);
    expect(find.textContaining('200.000,50'), findsOneWidget);
    await tester.tap(find.text('Mostrar centavos'));
    await tester.pumpAndSettle();
    expect(find.textContaining('200.000,50'), findsNothing);

    await tester.scrollUntilVisible(find.text('Elegir en cada gasto'), 200,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('Privacidad de tus gastos personales'), findsOneWidget);

    // Deslizar hacia el costado cambia de mes.
    await tester.tap(find.text('Resumen').last);
    await tester.pumpAndSettle();
    final month = tester.widget<Text>(find.textContaining(RegExp(r'^[A-Z][a-z]+ \d{4}$'))).data;
    await tester.fling(find.text('Saldo entre ustedes'), const Offset(-300, 0), 1200);
    await tester.pumpAndSettle();
    expect(find.text(month!), findsNothing);
  });
}
