// Reto 365 con base de verdad (D-039, D-014): tachar, deshacer, Ahorro en las
// sumas, respaldo y recordatorio.
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gastos_simple/database/database_helper.dart';
import 'package:gastos_simple/features/challenge/controllers/challenge_controller.dart';
import 'package:gastos_simple/features/settings/controllers/backup_controller.dart';
import 'package:gastos_simple/features/transactions/models/transaction.dart';
import 'package:gastos_simple/features/transactions/utils/transaction_csv.dart';
import 'package:gastos_simple/features/transactions/utils/transaction_filter.dart';
import 'package:gastos_simple/services/daily_allowance_service.dart';
import 'package:gastos_simple/services/monthly_finance_service.dart';
import 'package:gastos_simple/services/notification_service.dart';
import 'package:gastos_simple/services/stats_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final day1 = DateTime(2026, 12, 22, 10);
  final db = DatabaseHelper.instance;
  late ChallengeController c;

  Transaction mov(String type, double amount) => Transaction(
    amount: amount,
    category: 'X',
    type: type,
    date: DateTime(2026, 12, 1),
  );

  Future<List<Transaction>> savings() async =>
      (await db.getAllTransactions()).where((t) => t.isSavings).toList();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    DatabaseHelper.pathOverride = inMemoryDatabasePath;
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await DatabaseHelper.resetForTesting();
    ChallengeController.clock = () => day1;
    c = ChallengeController();
    await c.load();
  });

  tearDownAll(() async {
    ChallengeController.clock = DateTime.now;
    await DatabaseHelper.resetForTesting();
  });

  test('cargar el reto de Miguel desde la grilla', () async {
    await c.setStartDate(day1);
    for (final n in [365, 364, 1]) {
      expect(await c.toggle(n), isTrue);
    }
    // Se lee de nuevo de la base, como al abrir la app otro día.
    ChallengeController.clock = () => DateTime(2026, 12, 23, 9);
    final again = ChallengeController();
    await again.load();
    final r = again.challenge!;
    expect(r.startDate, DateTime(2026, 12, 22));
    expect(r.marks, {1: day1, 364: day1, 365: day1});
    expect(r.saved, 73000);
    expect(r.todaySquare, 2);
    expect(r.pace(again.now), 1);
    expect(r.savedOn(again.now), isFalse);
    // La grilla solo tacha: no anota movimientos.
    expect(await savings(), isEmpty);
  });

  test('"Ya lo guardé" anota un Ahorro que baja el saldo', () async {
    await db.insertTransaction(mov('ingreso', 100000));
    await c.load();
    expect(await c.saveToday(), 365);
    final t = (await savings()).single;
    expect(t.amount, 36500);
    expect(t.challengeSquare, 365);
    expect(t.date, day1);
    expect(c.monthBalance, 63500);
    expect(c.challenge!.isDone(365), isTrue);
  });

  test('con el interruptor apagado solo tacha', () async {
    await c.setRegisterSavings(false);
    await c.saveToday();
    expect(c.challenge!.doneCount, 1);
    expect(await savings(), isEmpty);
  });

  test('doble toque en el botón guarda uno solo', () async {
    final r = await Future.wait([c.saveToday(), c.saveToday()]);
    expect(r, [365, null]);
    expect(c.challenge!.doneCount, 1);
    expect(await savings(), hasLength(1));
  });

  test('deshacer "Ya lo guardé" saca el tachado y su ahorro', () async {
    await c.saveToday();
    await c.undo();
    expect(c.challenge!.doneCount, 0);
    expect(await savings(), isEmpty);
    expect(c.canUndo, isFalse);
  });

  test('destachar borra su ahorro y deshacer devuelve los dos', () async {
    await c.saveToday();
    ChallengeController.clock = () => DateTime(2026, 12, 25);
    final before = (await savings()).single.toMap();
    expect(await c.toggle(365), isFalse);
    expect(await savings(), isEmpty);
    await c.undo();
    expect((await savings()).single.toMap(), before);
    expect(c.challenge!.marks, {365: day1}); // con su fecha original
  });

  test('deshacer un toque en la grilla no toca los otros', () async {
    await c.toggle(10);
    await c.toggle(20);
    await c.undo();
    expect(c.challenge!.marks.keys, [10]);
  });

  test('cambiar la fecha de un tachado, y deshacerlo', () async {
    await c.toggle(5);
    await c.changeMarkDate(5, DateTime(2026, 12, 20));
    expect(c.challenge!.marks[5], DateTime(2026, 12, 20));
    await c.undo();
    expect(c.challenge!.marks[5], day1);
  });

  test('cambiar escala y fecha mantiene los tachados', () async {
    await c.toggle(365);
    await c.setScale(50);
    await c.setStartDate(DateTime(2026, 12, 1));
    expect(c.challenge!.saved, 18250);
    expect(c.challenge!.startDate, DateTime(2026, 12, 1));
    expect(c.challenge!.doneCount, 1);
  });

  group('Ahorro no es gasto', () {
    final items = [
      mov('ingreso', 1000),
      mov('gasto', 200),
      mov('ahorro', 300),
    ];

    test('saldo y estadísticas', () {
      expect(MonthlyFinanceService.calculateExpenses(items), 200);
      expect(MonthlyFinanceService.calculateSavings(items), 300);
      expect(MonthlyFinanceService.calculateBalance(items), 500);
      expect(StatsService.expensesByCategory(items).single.value, 200);
      final month = StatsService.monthlyTrend(
        items,
        endMonth: DateTime(2026, 12),
      ).last;
      expect((month.income, month.expense), (1000, 200));
    });

    test('"Puedes gastar hoy": baja sin presupuesto, no con presupuesto', () {
      DailyAllowance of(List<Transaction> t, [double? budget]) =>
          DailyAllowanceService.compute(
            monthTransactions: t,
            recurring: const [],
            now: day1,
            monthlyBudget: budget,
          );
      expect(of(items).available, 500);
      expect(of(items).spentToday, 0);
      expect(of(items, 900).available, 700);
    });

    test('filtro y CSV', () {
      List<Transaction> only(TypeFilter f) =>
          TransactionFilter(type: f).apply(items, now: day1);
      expect(only(TypeFilter.savings).single.amount, 300);
      expect(only(TypeFilter.expense).single.amount, 200);
      final csv = TransactionCsv.build(
        [items.last],
        headers: const [],
        typeLabels: (income: 'I', expense: 'G', savings: 'Ahorro'),
      );
      expect(csv, contains(';Ahorro;X;-300,00;'));
    });
  });

  group('respaldo', () {
    Future<String> phoneA() async {
      await c.setScale(200);
      await c.saveToday();
      await c.toggle(1);
      return BackupController.buildBackupJson();
    }

    test('ida y vuelta a un teléfono vacío, dos veces', () async {
      final json = await phoneA();
      await DatabaseHelper.resetForTesting();
      for (var i = 0; i < 2; i++) {
        await BackupController.restoreBackupJson(json);
        await c.load();
        expect(c.challenge!.scale, 200);
        expect(c.challenge!.marks, {1: day1, 365: day1});
        expect((await savings()).single.challengeSquare, 365);
      }
      // El vínculo sigue: destachar borra el ahorro restaurado.
      await c.toggle(365);
      expect(await savings(), isEmpty);
    });

    test('no pisa el reto que ya está en el teléfono', () async {
      final json = await phoneA();
      await DatabaseHelper.resetForTesting();
      final later = DateTime(2026, 12, 30);
      ChallengeController.clock = () => later;
      await c.load();
      await c.toggle(1);
      await c.toggle(7);
      await BackupController.restoreBackupJson(json);
      await c.load();
      expect(c.challenge!.scale, 100);
      expect(c.challenge!.marks, {1: later, 7: later, 365: day1});
    });

    test('un respaldo viejo, sin reto, no lo toca', () async {
      await c.toggle(9);
      await BackupController.restoreBackupJson(
        jsonEncode({'version': 3, 'transactions': []}),
      );
      await c.load();
      expect(c.challenge!.marks.keys, [9]);
    });

    test('un reto roto no escribe nada', () async {
      final bad = jsonDecode(await phoneA()) as Map<String, dynamic>;
      bad['challenge']['marks']['999'] = day1.toIso8601String();
      await DatabaseHelper.resetForTesting();
      await expectLater(
        BackupController.restoreBackupJson(jsonEncode(bad)),
        throwsFormatException,
      );
      expect(await db.getAllTransactions(), isEmpty);
      expect(await db.getChallenge(), isNull);
    });
  });

  group('recordatorio', () {
    const channel = MethodChannel('dexterous.com/flutter/local_notifications');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final scheduled = <int>{};
    var granted = true;

    setUp(() async {
      scheduled.clear();
      granted = true;
      AndroidFlutterLocalNotificationsPlugin.registerWith();
      messenger.setMockMethodCallHandler(channel, (call) async {
        final args = call.arguments;
        switch (call.method) {
          case 'initialize':
            return true;
          case 'requestNotificationsPermission':
            return granted;
          case 'zonedSchedule':
            scheduled.add(args['id'] as int);
          case 'cancel':
            scheduled.remove(args['id'] as int);
        }
        return null;
      });
      await NotificationService.instance.init();
      // El servicio usa la hora real; 23:59 para que "hoy" no haya pasado.
      ChallengeController.clock = DateTime.now;
      await c.setReminderTime(23, 59);
    });

    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    test('apagado de entrada', () async {
      await c.load();
      expect(scheduled, isEmpty);
    });

    test('si hoy ya guardó se saltea hoy; al deshacer vuelve', () async {
      final today = 100 + DateTime.now().weekday;
      final all = {for (var d = 101; d <= 107; d++) d};
      expect(await c.setReminderEnabled(true), isTrue);
      expect(scheduled, all);
      await c.saveToday();
      expect(scheduled, all.difference({today}));
      await c.undo();
      expect(scheduled, all);
      await c.setReminderEnabled(false);
      expect(scheduled, isEmpty);
    });

    test('sin permiso no se prende', () async {
      granted = false;
      expect(await c.setReminderEnabled(true), isFalse);
      expect(scheduled, isEmpty);
    });
  });
}
