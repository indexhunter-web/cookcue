class ShoppingItem {
  const ShoppingItem({
    required this.id,
    required this.name,
    required this.quantity,
    required this.unit,
    this.done = false,
  });

  final String id;
  final String name;
  final double quantity;
  final String unit;
  final bool done;

  Map<String, dynamic> toMap() => {
        'name': name.trim(),
        'quantity': quantity,
        'unit': unit.trim(),
        'done': done,
      };

  factory ShoppingItem.fromMap(String id, Map<String, dynamic> map) {
    return ShoppingItem(
      id: id,
      name: (map['name'] as String?) ?? '',
      quantity: (map['quantity'] as num?)?.toDouble() ?? 1,
      unit: (map['unit'] as String?) ?? 'pcs',
      done: (map['done'] as bool?) ?? false,
    );
  }

  ShoppingItem copyWith({
    String? id,
    String? name,
    double? quantity,
    String? unit,
    bool? done,
  }) {
    return ShoppingItem(
      id: id ?? this.id,
      name: name ?? this.name,
      quantity: quantity ?? this.quantity,
      unit: unit ?? this.unit,
      done: done ?? this.done,
    );
  }
}
