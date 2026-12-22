// lib/models/transaction.dart
import '../../../core/utils/money.dart';

class Transaction {
  static const String typeIncome = 'ingreso';
  static const String typeExpense = 'gasto';

  /// Plata apartada (Reto 365, D-039): baja el saldo pero no es un gasto.
  static const String typeSavings = 'ahorro';

  final int? id;
  final double amount;
  final String category;
  final String type; // "gasto", "ingreso" o "ahorro"
  final DateTime date;
  final int isSecret; // 0 = normal, 1 = secret
  final String? note;
  final bool isRecurring;
  final int? goalId;
  final double? goalAmount;

  /// Cuadrito del Reto 365 que originó este ahorro (o null). El vínculo va
  /// acá y no como id en el reto: al restaurar un respaldo los ids cambian.
  final int? challengeSquare;

  Transaction({
    this.id,
    required this.amount,
    required this.category,
    required this.type,
    required this.date,
    this.isSecret = 0,
    this.note,
    this.isRecurring = false,
    this.goalId,
    this.goalAmount,
    this.challengeSquare,
  });

  static String normalizeType(String? value) {
    final normalized = (value ?? '').trim().toLowerCase();
    if (normalized == typeIncome || normalized == 'income') {
      return typeIncome;
    }
    if (normalized == typeExpense || normalized == 'expense') {
      return typeExpense;
    }
    if (normalized == typeSavings || normalized == 'savings') {
      return typeSavings;
    }
    return typeExpense;
  }

  bool get isIncome => normalizeType(type) == typeIncome;
  bool get isExpense => normalizeType(type) == typeExpense;
  bool get isSavings => normalizeType(type) == typeSavings;

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      // Siempre a centavos: evita arrastrar errores de punto flotante.
      'amount': Money.round(amount),
      'category': category,
      'type': normalizeType(type),
      'date': date.toIso8601String(),
      'is_secret': isSecret,
      'note': note,
      'is_recurring': isRecurring ? 1 : 0,
      'goal_id': goalId,
      'goal_amount': goalAmount == null ? null : Money.round(goalAmount!),
      'challenge_square': challengeSquare,
    };
  }

  Transaction copyWith({
    int? id,
    double? amount,
    String? category,
    String? type,
    DateTime? date,
    int? isSecret,
    String? note,
    bool? isRecurring,
    int? goalId,
    double? goalAmount,
    int? challengeSquare,
  }) {
    return Transaction(
      id: id ?? this.id,
      amount: amount ?? this.amount,
      category: category ?? this.category,
      type: normalizeType(type ?? this.type),
      date: date ?? this.date,
      isSecret: isSecret ?? this.isSecret,
      note: note ?? this.note,
      isRecurring: isRecurring ?? this.isRecurring,
      goalId: goalId ?? this.goalId,
      goalAmount: goalAmount ?? this.goalAmount,
      challengeSquare: challengeSquare ?? this.challengeSquare,
    );
  }

  factory Transaction.fromMap(Map<String, dynamic> map) {
    return Transaction(
      id: map['id'],
      amount: (map['amount'] ?? map['monto'] ?? 0.0).toDouble(),
      category: map['category'] ?? map['categoria'] ?? 'Otros',
      type: normalizeType(map['type'] ?? map['tipo']),
      date: DateTime.parse(map['date'] ?? map['fecha']),
      isSecret: map['is_secret'] ?? map['archived'] ?? 0,
      note: map['note'] ?? map['nota'],
      isRecurring: (map['is_recurring'] ?? 0) == 1,
      goalId: map['goal_id'],
      // null se mantiene null: al editar no se inventa un 0 en la meta.
      goalAmount: (map['goal_amount'] as num?)?.toDouble(),
      challengeSquare: map['challenge_square'] as int?,
    );
  }
}
