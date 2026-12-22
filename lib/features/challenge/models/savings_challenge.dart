import '../../../core/utils/money.dart';

/// Reto 365 de ahorro (D-039). Solo cuentas, sin base ni pantalla: así cada
/// regla se prueba sola (`test/savings_challenge_test.dart`).
///
/// Son 365 cuadritos y el cuadrito n vale n × [scale]. Cada tachado guarda
/// su fecha.
class SavingsChallenge {
  static const int squares = 365;

  /// 1 + 2 + … + 365.
  static const int unitTotal = squares * (squares + 1) ~/ 2;

  static const List<int> scales = [10, 50, 100, 200];
  static const int defaultScale = 100;

  /// Orden sugerido por parejas: k va con 366 − k, primero el grande.
  /// 365, 1, 364, 2, 363, 3 … 184, 182, 183. Cada pareja suma 366, así lo
  /// que se guarda por mes queda parejo.
  static final List<int> order = List.unmodifiable([
    for (var k = 1; k <= squares ~/ 2; k++) ...[squares + 1 - k, k],
    squares ~/ 2 + 1,
  ]);

  final int scale;
  final DateTime startDate;

  /// Cuadrito → cuándo se tachó.
  final Map<int, DateTime> marks;

  SavingsChallenge({
    this.scale = defaultScale,
    required DateTime startDate,
    Map<int, DateTime> marks = const {},
  }) : startDate = DateTime(startDate.year, startDate.month, startDate.day),
       marks = Map.unmodifiable(marks);

  double amountOf(int square) => (square * scale).toDouble();

  double get total => (unitTotal * scale).toDouble();
  double get saved =>
      (marks.keys.fold<int>(0, (sum, n) => sum + n) * scale).toDouble();
  double get remaining => total - saved;
  double get progress => saved / total;

  int get doneCount => marks.length;
  bool get isComplete => doneCount >= squares;
  bool isDone(int square) => marks.containsKey(square);

  /// Los próximos sin tachar, en el orden sugerido.
  Iterable<int> get _pending => order.where((n) => !isDone(n));

  /// "Hoy te toca": el primero del orden que no esté tachado.
  int? get todaySquare => _pending.firstOrNull;

  /// El que sigue después del de hoy.
  int? get followingSquare => _pending.skip(1).firstOrNull;

  /// El día de inicio es el día 1. Tope 365; 0 si todavía no empezó.
  int elapsedDays(DateTime now) =>
      (_daysBetween(startDate, now) + 1).clamp(0, squares);

  /// Positivo = adelantado, negativo = atrasado, 0 = al día.
  int pace(DateTime now) => doneCount - elapsedDays(now);

  bool savedOn(DateTime day) =>
      marks.values.any((d) => _daysBetween(d, day) == 0);

  /// Inicio + 364 días.
  DateTime get endDate =>
      DateTime(startDate.year, startDate.month, startDate.day + squares - 1);

  /// Días para guardar hasta la fecha final, incluida. Hoy no cuenta si hoy
  /// ya se guardó. Si el reto no empezó, cuenta desde el inicio.
  int daysLeft(DateTime now) {
    final from = _daysBetween(now, startDate) > 0 ? startDate : now;
    final days = _daysBetween(from, endDate) + 1 - (savedOn(from) ? 1 : 0);
    return days < 0 ? 0 : days;
  }

  /// Lo que falta ÷ los días que quedan. Sin días, es todo lo que falta.
  double dailyAverage(DateTime now) {
    final days = daysLeft(now);
    return days == 0 ? remaining : Money.round(remaining / days);
  }

  /// En UTC: un día siempre dura 24 h (con cambio de horario, no).
  static int _daysBetween(DateTime from, DateTime to) => DateTime.utc(
    to.year,
    to.month,
    to.day,
  ).difference(DateTime.utc(from.year, from.month, from.day)).inDays;
}
