// Pantalla Reto de verdad, con base en memoria (D-039).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gastos_simple/core/i18n/app_locale_controller.dart';
import 'package:gastos_simple/core/router/app_router.dart';
import 'package:gastos_simple/core/router/navigation_service.dart';
import 'package:gastos_simple/core/state/app_state.dart';
import 'package:gastos_simple/core/ui/app_colors.dart';
import 'package:gastos_simple/core/ui/app_drawer.dart';
import 'package:gastos_simple/core/ui/app_icons.dart';
import 'package:gastos_simple/core/ui/app_theme.dart';
import 'package:gastos_simple/core/ui/widgets/app_challenge_square.dart';
import 'package:gastos_simple/core/ui/widgets/app_pill.dart';
import 'package:gastos_simple/database/database_helper.dart';
import 'package:gastos_simple/features/challenge/controllers/challenge_controller.dart';
import 'package:gastos_simple/features/challenge/screens/challenge_screen.dart';
import 'package:gastos_simple/features/transactions/models/transaction.dart';
import 'package:gastos_simple/services/currency_service.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;

void main() {
  setUpAll(() async {
    await initializeDateFormatting();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    DatabaseHelper.pathOverride = inMemoryDatabasePath;
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await DatabaseHelper.resetForTesting();
    ChallengeController.resetForTesting();
    ChallengeController.clock = () => DateTime(2026, 12, 22, 10);
  });

  tearDownAll(() async {
    ChallengeController.clock = DateTime.now;
    await DatabaseHelper.resetForTesting();
  });

  Widget app(Widget home, {double textScale = 1}) => MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: AppLocaleController.instance),
      ChangeNotifierProvider.value(value: AppState.instance),
      ChangeNotifierProvider.value(value: CurrencyService.instance),
    ],
    child: MaterialApp(
      theme: AppTheme.brandTheme,
      navigatorKey: NavigationService.navigatorKey,
      onGenerateRoute: AppRouter.generateRoute,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: home,
    ),
  );

  void useSize(WidgetTester t, Size size) {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
  }

  // La base trabaja en otro hilo: se le da tiempo real.
  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 6; i++) {
      await t.runAsync(() => Future.delayed(const Duration(milliseconds: 40)));
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Finder square(int n) => find.byWidgetPredicate(
    (w) => w is AppChallengeSquare && w.number == n,
  );

  testWidgets('guardar, disponible del mes y deshacer', (t) async {
    useSize(t, const Size(360, 1400));
    await t.runAsync(
      () => DatabaseHelper.instance.insertTransaction(
        Transaction(
          amount: 100000,
          category: 'Salario',
          type: 'ingreso',
          date: DateTime(2026, 12, 1),
        ),
      ),
    );
    await t.pumpWidget(app(const ChallengeScreen()));
    await settle(t);

    expect(find.text('HOY TE TOCA'), findsOneWidget);
    expect(find.textContaining('te quedan \$ 63.500'), findsOneWidget);

    await t.tap(find.text('YA LO GUARDÉ'));
    await settle(t);
    expect(find.text('Hoy ya guardaste'), findsOneWidget);
    expect(find.text('Vas al día'), findsOneWidget);
    expect(find.text('1 / 365'), findsOneWidget);
    expect(find.textContaining('te quedan \$ 63.400'), findsOneWidget);

    await t.tap(find.byIcon(AppIcons.undo));
    await settle(t);
    expect(find.text('0 / 365'), findsOneWidget);
    expect(find.text('Hoy ya guardaste'), findsNothing);
  });

  testWidgets('la grilla tacha, destacha y resalta el de hoy', (t) async {
    useSize(t, const Size(360, 1400));
    await t.pumpWidget(app(const ChallengeScreen()));
    await settle(t);

    AppChallengeSquare widgetOf(int n) =>
        t.widget<AppChallengeSquare>(square(n));
    await t.tap(square(1));
    await settle(t);
    expect(widgetOf(1).done, isTrue);
    await t.tap(square(1));
    await settle(t);
    expect(widgetOf(1).done, isFalse);

    // Con el 365 tachado, el de hoy pasa a ser el 1.
    await t.runAsync(() => ChallengeController.instance.toggle(365));
    await settle(t);
    expect(widgetOf(1).today, isTrue);
    expect(widgetOf(2).today, isFalse);
    // Sin plata cargada avisa sin retar.
    expect(find.textContaining('no llega a este cuadrito'), findsOneWidget);
  });

  testWidgets('zona táctil de 44 o más y nada se desborda', (t) async {
    for (final (width, scale) in [
      (320.0, 1.0),
      (360.0, 1.0),
      (360.0, 1.5),
      (411.0, 1.3),
      (600.0, 1.0),
    ]) {
      useSize(t, Size(width, 1600));
      await t.pumpWidget(app(const ChallengeScreen(), textScale: scale));
      await settle(t);
      final size = t.getSize(square(1));
      expect(size.width, greaterThanOrEqualTo(44), reason: '$width');
      expect(size.height, greaterThanOrEqualTo(44), reason: '$width');
      expect(t.takeException(), isNull, reason: '$width x$scale');
    }
  });

  testWidgets('ajustes: cambiar la escala recalcula', (t) async {
    useSize(t, const Size(360, 1000));
    await t.pumpWidget(app(const ChallengeScreen()));
    await settle(t);
    await t.tap(find.byIcon(AppIcons.filter));
    await settle(t);
    await t.tap(find.widgetWithText(AppPill, '\$ 200'));
    await settle(t);
    expect(find.textContaining('\$ 13.359.000'), findsWidgets);
    expect(find.text('22 dic, 2026'), findsOneWidget);
  });

  testWidgets('el menú tiene "Reto", también en Gratis, y abre', (t) async {
    useSize(t, const Size(400, 1400));
    await t.pumpWidget(app(const Scaffold(body: AppDrawer())));
    await t.pump();
    await t.tap(find.text('Reto'));
    await settle(t);
    expect(find.byType(ChallengeScreen), findsOneWidget);
  });

  testWidgets('tachado violeta, sin verde ni rojo', (t) async {
    await t.pumpWidget(
      app(
        const Scaffold(
          body: AppChallengeSquare(number: 1, amount: '1', done: true),
        ),
      ),
    );
    final box = t.widget<Container>(
      find.descendant(
        of: find.byType(AppChallengeSquare),
        matching: find.byType(Container),
      ),
    );
    expect(
      (box.decoration! as BoxDecoration).color,
      AppColors.primaryPurple,
    );
  });
}
