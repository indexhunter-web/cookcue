enum WasteOutcome {
  used('used', 'Used'),
  discarded('discarded', 'Discarded');

  const WasteOutcome(this.value, this.label);
  final String value;
  final String label;

  static WasteOutcome fromValue(String? value) {
    return WasteOutcome.values.firstWhere(
      (o) => o.value == value,
      orElse: () => WasteOutcome.used,
    );
  }
}

class WasteRecord {
  const WasteRecord({
    required this.id,
    required this.itemName,
    required this.quantity,
    required this.date,
    required this.outcome,
  });

  final String id;
  final String itemName;
  final double quantity;
  final DateTime date;
  final WasteOutcome outcome;

  Map<String, dynamic> toMap() => {
        'itemName': itemName.trim(),
        'quantity': quantity,
        'date': date.toIso8601String(),
        'outcome': outcome.value,
      };

  factory WasteRecord.fromMap(String id, Map<String, dynamic> map) {
    return WasteRecord(
      id: id,
      itemName: (map['itemName'] as String?) ?? '',
      quantity: (map['quantity'] as num?)?.toDouble() ?? 1,
      date: _parseDate(map['date']) ?? DateTime.now(),
      outcome: WasteOutcome.fromValue(map['outcome'] as String?),
    );
  }

  static DateTime? _parseDate(dynamic raw) {
    if (raw == null) return null;
    if (raw is DateTime) return raw;
    if (raw is String) return DateTime.tryParse(raw);
    try {
      return (raw as dynamic).toDate() as DateTime;
    } catch (_) {
      return null;
    }
  }
}
