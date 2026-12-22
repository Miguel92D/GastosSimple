// Reglas de cálculo del Reto 365 (D-039).
import 'package:flutter_test/flutter_test.dart';
import 'package:gastos_simple/features/challenge/models/savings_challenge.dart';

void main() {
  final start = DateTime(2026, 12, 22);

  SavingsChallenge reto(
    Iterable<int> done, {
    int scale = 100,
    DateTime? on,
  }) => SavingsChallenge(
    scale: scale,
    startDate: start,
    marks: {for (final n in done) n: on ?? start},
  );

  test('orden de parejas', () {
    final order = SavingsChallenge.order;
    expect(order.take(6), [365, 1, 364, 2, 363, 3]);
    expect(order.skip(362), [184, 182, 183]);
    expect(order.toSet(), {for (var n = 1; n <= 365; n++) n});
    expect(order, hasLength(365));
    for (var i = 0; i < 364; i += 2) {
      expect(order[i] + order[i + 1], 366);
    }
  });

  test('total por escala', () {
    expect(
      [for (final s in SavingsChallenge.scales) reto([], scale: s).total],
      [667950, 3339750, 6679500, 13359000],
    );
    expect(reto([]).amountOf(1), 100);
    expect(reto([]).amountOf(365), 36500);
  });

  test('el reto de Miguel: 365, 364 y 1 el primer día', () {
    final r = reto([365, 364, 1]);
    expect(r.saved, 73000);
    expect(r.remaining, 6606500);
    expect(r.doneCount, 3);
    expect(r.todaySquare, 2);
    expect(r.followingSquare, 363);
    expect(r.pace(start), 2);
    expect(r.savedOn(start), isTrue);
    expect(r.endDate, DateTime(2027, 12, 21));
    expect(r.daysLeft(start), 364);
    expect(r.dailyAverage(start), 18149.73);
  });

  test('un cuadrito tachado no se vuelve a sugerir', () {
    expect(reto([]).todaySquare, 365);
    expect(reto([365]).todaySquare, 1);
    expect(reto([1]).todaySquare, 365);
    expect(reto([1, 365, 364, 2]).todaySquare, 363);
  });

  test('ritmo: adelantado, al día y atrasado, con tope 365', () {
    final r = reto([365, 1, 364]);
    expect(r.pace(DateTime(2026, 12, 22, 23, 59)), 2);
    expect(r.pace(DateTime(2026, 12, 24)), 0);
    expect(r.pace(DateTime(2026, 12, 29, 0, 1)), -5);
    expect(r.elapsedDays(DateTime(2027, 12, 21)), 365);
    expect(r.elapsedDays(DateTime(2030)), 365);
    expect(r.elapsedDays(DateTime(2026, 12, 1)), 0);
  });

  test('promedio por día: hoy cuenta solo si todavía no guardó', () {
    final sin = reto([]);
    expect(sin.daysLeft(start), 365);
    expect(sin.dailyAverage(start), 18300);
    expect(reto([365]).daysLeft(start), 364);
    expect(reto([365]).daysLeft(DateTime(2026, 12, 23)), 364);
    // Último día y después de la fecha final.
    expect(sin.daysLeft(DateTime(2027, 12, 21)), 1);
    expect(sin.daysLeft(DateTime(2028)), 0);
    expect(sin.dailyAverage(DateTime(2028)), sin.total);
    // Antes de empezar, el plan entero.
    expect(sin.daysLeft(DateTime(2026, 12, 1)), 365);
  });

  test('cambiar la escala mantiene los tachados', () {
    final a = reto([365, 1]);
    final b = reto([365, 1], scale: 200);
    expect(b.doneCount, a.doneCount);
    expect(b.saved, a.saved * 2);
    expect(b.progress, a.progress);
  });

  test('completo', () {
    final r = reto(SavingsChallenge.order);
    expect(r.isComplete, isTrue);
    expect(r.todaySquare, isNull);
    expect(r.remaining, 0);
    expect(r.progress, 1);
    expect(r.dailyAverage(start), 0);
  });
}
