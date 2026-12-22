// Avisos flotantes (P-22, D-040): con o sin botones abajo, el aviso tiene que
// verse adentro de la pantalla, no arriba del borde.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gastos_simple/core/ui/app_fab.dart';
import 'package:gastos_simple/core/ui/app_theme.dart';
import 'package:gastos_simple/core/ui/layout/app_scaffold.dart';

Future<void> _showAviso(
  WidgetTester tester,
  Widget? drawer,
  Widget? fab,
) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.brandTheme,
      home: AppScaffold(
        title: 'Prueba',
        drawer: drawer,
        floatingActionButton: fab,
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => ScaffoldMessenger.of(
              context,
            ).showSnackBar(const SnackBar(content: Text('Aviso'))),
            child: const Text('Mostrar'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Mostrar'));
  await tester.pumpAndSettle();
}

void main() {
  for (final (nombre, menu, fab) in <(String, Widget?, Widget?)>[
    ('sin botones', null, null),
    ('con menú', const Drawer(), null),
    (
      'menú y +, como Deudas',
      const Drawer(),
      const SizedBox.square(dimension: 56),
    ),
    ('menú, + y −, como Inicio', const Drawer(), const AppFAB()),
    ('solo + y −, como la Bóveda', null, const AppFAB()),
  ]) {
    testWidgets('el aviso se ve adentro de la pantalla ($nombre)', (
      tester,
    ) async {
      await _showAviso(tester, menu, fab);
      expect(tester.takeException(), isNull);
      final rect = tester.getRect(find.byType(SnackBar));
      final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
      expect(rect.top, greaterThanOrEqualTo(0));
      expect(rect.bottom, lessThanOrEqualTo(screen.height));
      // Queda en la mitad de abajo, donde se espera un aviso.
      expect(rect.top, greaterThan(screen.height / 2));
    });
  }
}
