import 'dart:convert';
import 'package:http/http.dart' as http;

class ScannedProduct {
  const ScannedProduct({
    required this.barcode,
    required this.name,
    this.quantity = 1,
    this.unit = 'pcs',
  });

  final String barcode;
  final String name;
  final double quantity;
  final String unit;
}

class OpenFoodFactsService {
  OpenFoodFactsService({http.Client? client})
      : _client = client ?? http.Client();

  final http.Client _client;

  Future<ScannedProduct?> lookupBarcode(String barcode) async {
    final clean = barcode.trim();
    if (clean.isEmpty) return null;

    final uri = Uri.https(
      'world.openfoodfacts.org',
      '/api/v2/product/$clean.json',
      {'fields': 'product_name,brands,quantity'},
    );

    final response = await _client.get(
      uri,
      headers: const {'User-Agent': 'CookCue/1.0 (Android)'},
    ).timeout(const Duration(seconds: 8));

    if (response.statusCode != 200) {
      throw Exception('Lookup failed (HTTP ${response.statusCode}).');
    }

    final jsonMap = jsonDecode(response.body) as Map<String, dynamic>;
    if ((jsonMap['status'] as num?)?.toInt() != 1) {
      return null;
    }

    final product = jsonMap['product'] as Map<String, dynamic>?;
    if (product == null) return null;

    final rawName = (product['product_name'] as String?)?.trim() ?? '';
    final brand = (product['brands'] as String?)?.split(',').first.trim() ?? '';
    final displayName = rawName.isNotEmpty
        ? rawName
        : (brand.isNotEmpty ? brand : 'Packaged Item ($clean)');

    final (qty, unit) = parseQuantity(product['quantity'] as String?);
    return ScannedProduct(
      barcode: clean,
      name: displayName,
      quantity: qty,
      unit: unit,
    );
  }

  static (double, String) parseQuantity(String? raw) {
    if (raw == null || raw.trim().isEmpty) return (1, 'pcs');
    final match = RegExp(r'(\d+(?:[.,]\d+)?)\s*([a-zA-Z]+)').firstMatch(raw);
    if (match == null) return (1, 'pcs');

    final qty = double.tryParse(match.group(1)!.replaceAll(',', '.')) ?? 1;
    final unitRaw = match.group(2)!.toLowerCase();
    final unit = switch (unitRaw) {
      'g' || 'gr' || 'gram' || 'grams' => 'g',
      'kg' => 'kg',
      'ml' => 'ml',
      'l' || 'lt' || 'liter' || 'litre' => 'L',
      _ => 'pcs',
    };
    return (qty > 0 ? qty : 1, unit);
  }
}
