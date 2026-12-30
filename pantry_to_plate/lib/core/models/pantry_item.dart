enum ExpiryStatus {
  fresh('Fresh'),
  expiringSoon('Expiring soon'),
  expired('Expired');

  const ExpiryStatus(this.label);
  final String label;
}

class PantryItem {
  const PantryItem({
    required this.id,
    required this.name,
    required this.quantity,
    required this.unit,
    required this.expiryDate,
    required this.addedAt,
  });

  final String id;
  final String name;
  final double quantity;
  final String unit;
  final DateTime expiryDate;
  final DateTime addedAt;

  /// Fresh (> 3 days), Expiring (<= 3 days and >= 0 days), Expired (< 0 days).
  ExpiryStatus expiryStatus({DateTime? now}) {
    final reference = now ?? DateTime.now();
    final today = DateTime(reference.year, reference.month, reference.day);
    final expiryDay = DateTime(expiryDate.year, expiryDate.month, expiryDate.day);
    final daysRemaining = expiryDay.difference(today).inDays;

    if (daysRemaining < 0) return ExpiryStatus.expired;
    if (daysRemaining <= 3) return ExpiryStatus.expiringSoon;
    return ExpiryStatus.fresh;
  }

  int daysUntilExpiry({DateTime? now}) {
    final reference = now ?? DateTime.now();
    final today = DateTime(reference.year, reference.month, reference.day);
    final expiryDay = DateTime(expiryDate.year, expiryDate.month, expiryDate.day);
    return expiryDay.difference(today).inDays;
  }

  Map<String, dynamic> toMap() => {
        'name': name.trim(),
        'quantity': quantity,
        'unit': unit.trim(),
        'expiryDate': expiryDate.toIso8601String(),
        'addedAt': addedAt.toIso8601String(),
      };

  factory PantryItem.fromMap(String id, Map<String, dynamic> map) {
    return PantryItem(
      id: id,
      name: (map['name'] as String?) ?? '',
      quantity: (map['quantity'] as num?)?.toDouble() ?? 0,
      unit: (map['unit'] as String?) ?? 'pcs',
      expiryDate: _parseDate(map['expiryDate']) ?? DateTime.now(),
      addedAt: _parseDate(map['addedAt']) ?? DateTime.now(),
    );
  }

  PantryItem copyWith({
    String? id,
    String? name,
    double? quantity,
    String? unit,
    DateTime? expiryDate,
    DateTime? addedAt,
  }) {
    return PantryItem(
      id: id ?? this.id,
      name: name ?? this.name,
      quantity: quantity ?? this.quantity,
      unit: unit ?? this.unit,
      expiryDate: expiryDate ?? this.expiryDate,
      addedAt: addedAt ?? this.addedAt,
    );
  }

  static DateTime? _parseDate(dynamic raw) {
    if (raw == null) return null;
    if (raw is DateTime) return raw;
    if (raw is String) return DateTime.tryParse(raw);
    try {
      // Supports Firestore Timestamp without coupling core model to cloud_firestore.
      return (raw as dynamic).toDate() as DateTime;
    } catch (_) {
      return null;
    }
  }
}
