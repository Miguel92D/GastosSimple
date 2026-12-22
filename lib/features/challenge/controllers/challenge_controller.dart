import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/notifiers/transaction_notifier.dart';
import '../../../database/database_helper.dart';
import '../../../services/monthly_finance_service.dart';
import '../../../services/notification_service.dart';
import '../../transactions/controllers/transaction_controller.dart';
import '../../transactions/models/transaction.dart';
import '../models/savings_challenge.dart';

/// Reto 365 (D-039): une las cuentas (`SavingsChallenge`), la base y el
/// recordatorio.
class ChallengeController extends ChangeNotifier {
  static ChallengeController _instance = ChallengeController();
  static ChallengeController get instance => _instance;

  /// Solo para tests: empezar sin nada cargado ni cambios en curso.
  @visibleForTesting
  static void resetForTesting() => _instance = ChallengeController();

  /// Categoría del movimiento que anota "Ya lo guardé".
  static const String savingsCategory = 'Ahorro';
  static const _registerKey = 'challenge_register_savings';

  /// Solo para tests: la fecha de hoy.
  @visibleForTesting
  static DateTime Function() clock = DateTime.now;

  SavingsChallenge? _challenge;
  double _monthBalance = 0;
  bool _registerSavings = true;
  Future<void> Function()? _undo;
  Future<void> _queue = Future.value();
  bool _savingToday = false;

  DateTime get now => clock();

  /// null hasta la primera carga.
  SavingsChallenge? get challenge => _challenge;

  /// Saldo de este mes, el mismo de la tarjeta del inicio.
  double get monthBalance => _monthBalance;
  bool get registerSavings => _registerSavings;
  bool get canUndo => _undo != null;

  /// De a uno: dos toques rápidos no se pisan.
  Future<T> _run<T>(Future<T> Function() action) {
    final result = _queue.then((_) => action());
    _queue = result.then((_) {}, onError: (_) {});
    return result;
  }

  Future<void> load() => _run(_reload);

  Future<void> _reload() async {
    final prefs = await SharedPreferences.getInstance();
    _registerSavings = prefs.getBool(_registerKey) ?? true;
    _challenge =
        await DatabaseHelper.instance.getChallenge() ??
        SavingsChallenge(startDate: now);
    _monthBalance = MonthlyFinanceService.calculateBalance(
      await TransactionController.getTransactionsInMonth(month: now),
    );
    notifyListeners();
    await _syncReminder();
  }

  /// "Ya lo guardé": tacha el de hoy y, si está prendido, anota el ahorro.
  /// Devuelve el cuadrito, o null si no había nada para tachar.
  Future<int?> saveToday() async {
    if (_savingToday) return null; // doble toque
    _savingToday = true;
    try {
      return await _run(() async {
        final c = await _current();
        final square = c.todaySquare;
        if (square == null) return null;
        final date = now;
        await _mark(
          c,
          square,
          date,
          savings: [
            if (_registerSavings)
              Transaction(
                amount: c.amountOf(square),
                category: savingsCategory,
                type: Transaction.typeSavings,
                date: date,
                challengeSquare: square,
              ),
          ],
        );
        _undo = () => _unmark(square);
        await _reload();
        return square;
      });
    } finally {
      _savingToday = false;
    }
  }

  /// Tocar la grilla: tacha con fecha de hoy (sin anotar movimiento) o
  /// destacha. Devuelve true si quedó tachado.
  Future<bool> toggle(int square) => _run(() async {
    final c = await _current();
    final previous = c.marks[square];
    if (previous == null) {
      await _mark(c, square, now);
      _undo = () => _unmark(square);
    } else {
      final removed = await _unmark(square);
      _undo = () async =>
          _mark(await _current(), square, previous, savings: removed);
    }
    await _reload();
    return previous == null;
  });

  /// Corrige cuándo se tachó un cuadrito (cargar un reto ya empezado).
  Future<void> changeMarkDate(int square, DateTime date) => _run(() async {
    final c = await _current();
    final previous = c.marks[square];
    if (previous == null) return;
    await _mark(c, square, date);
    _undo = () async => _mark(await _current(), square, previous);
    await _reload();
  });

  /// Deshace el último cambio de cuadritos (uno solo).
  Future<void> undo() => _run(() async {
    final action = _undo;
    if (action == null) return;
    await action();
    _undo = null;
    await _reload();
  });

  Future<void> setScale(int scale) =>
      _saveSettings((c) => (scale: scale, start: c.startDate));

  Future<void> setStartDate(DateTime date) => _saveSettings(
    (c) => (scale: c.scale, start: DateTime(date.year, date.month, date.day)),
  );

  Future<void> _saveSettings(
    ({int scale, DateTime start}) Function(SavingsChallenge) change,
  ) => _run(() async {
    final s = change(await _current());
    await DatabaseHelper.instance.saveChallengeSettings(s.scale, s.start);
    await _reload();
  });

  Future<void> setRegisterSavings(bool value) async {
    _registerSavings = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_registerKey, value);
  }

  Future<SavingsChallenge> _current() async =>
      await DatabaseHelper.instance.getChallenge() ??
      SavingsChallenge(startDate: _challenge?.startDate ?? now);

  Future<void> _mark(
    SavingsChallenge c,
    int square,
    DateTime date, {
    List<Transaction> savings = const [],
  }) async {
    await DatabaseHelper.instance.markChallengeSquare(
      c,
      square,
      date,
      savings: savings,
    );
    if (savings.isNotEmpty) TransactionNotifier.instance.refresh();
  }

  Future<List<Transaction>> _unmark(int square) async {
    final removed = await DatabaseHelper.instance.unmarkChallengeSquare(square);
    if (removed.isNotEmpty) TransactionNotifier.instance.refresh();
    return removed;
  }

  // ── Recordatorio ──

  /// Al abrir o volver a la app: reprograma si está prendido, porque ayer se
  /// pudo haber salteado el aviso de ese día.
  Future<void> refreshReminder() async {
    try {
      final s = await NotificationService.instance.getChallengeReminder();
      if (s.enabled) await load();
    } catch (e) {
      debugPrint('No se pudo revisar el recordatorio del reto: $e');
    }
  }

  Future<void> _syncReminder() async {
    final c = _challenge!;
    await NotificationService.instance.scheduleChallengeReminder(
      savedToday: c.savedOn(now),
      finished: c.isComplete,
    );
  }

  /// false si el usuario negó el permiso de avisos.
  Future<bool> setReminderEnabled(bool enabled) async {
    final ok = await NotificationService.instance.setChallengeReminderEnabled(
      enabled,
    );
    if (ok) await load();
    return ok;
  }

  Future<void> setReminderTime(int hour, int minute) async {
    await NotificationService.instance.setChallengeReminderTime(hour, minute);
    await load();
  }
}
