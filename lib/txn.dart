class Txn {
  final int? id;
  final double amount;
  final String currency;
  final int dateEpochMs;
  final String? note;
  final int categoryId;

  const Txn({
    this.id,
    required this.amount,
    required this.currency,
    required this.dateEpochMs,
    required this.categoryId,
    this.note,
  });

  Map<String, Object?> toMap() => {
    'id': id,
    'amount': amount,
    'currency': currency,
    'date': dateEpochMs,
    'note': note,
    'category_id': categoryId,
  };

  static Txn fromMap(Map<String, Object?> m) => Txn(
    id: m['id'] as int?,
    amount: (m['amount'] as num).toDouble(),
    currency: m['currency'] as String,
    dateEpochMs: m['date'] as int,
    note: m['note'] as String?,
    categoryId: m['category_id'] as int,
  );
}
