import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../models/dish.dart';
import '../models/pantry_item.dart';
import '../models/user_profile.dart';
import '../utils/expiry_estimator.dart';

class ExtractedGroceryItem {
  const ExtractedGroceryItem({
    required this.name,
    required this.quantity,
    required this.unit,
    required this.estimatedDaysToExpiry,
    this.selected = true,
  });

  final String name;
  final double quantity;
  final String unit;
  final int estimatedDaysToExpiry;
  final bool selected;

  ExtractedGroceryItem copyWith({
    String? name,
    double? quantity,
    String? unit,
    int? estimatedDaysToExpiry,
    bool? selected,
  }) {
    return ExtractedGroceryItem(
      name: name ?? this.name,
      quantity: quantity ?? this.quantity,
      unit: unit ?? this.unit,
      estimatedDaysToExpiry:
          estimatedDaysToExpiry ?? this.estimatedDaysToExpiry,
      selected: selected ?? this.selected,
    );
  }
}

class AiServiceFailure implements Exception {
  AiServiceFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Calls the Cookcue AI backend proxy so no provider keys live in the mobile app.
class AiService {
  AiService({
    http.Client? client,
    String? backendUrl,
    Future<String?> Function()? authTokenProvider,
  })  : _client = client ?? http.Client(),
        _backendUrl = (backendUrl ??
                const String.fromEnvironment(
                  'COOKCUE_BACKEND_URL',
                  defaultValue: 'https://cookcue.onrender.com',
                ))
            .trim()
            .replaceFirst(RegExp(r'/+$'), ''),
        _authTokenProvider = authTokenProvider;

  final http.Client _client;
  final String _backendUrl;
  final Future<String?> Function()? _authTokenProvider;

  bool get isConfigured => _backendUrl.isNotEmpty;
  String get backendUrl => _backendUrl;

  String dishImageUrl(String dishName) =>
      '$_backendUrl/api/ai/dish-image?name=${Uri.encodeQueryComponent(dishName.trim())}';

  Future<bool> checkHealth() async {
    if (!isConfigured) return false;
    try {
      final resp = await _client
          .get(Uri.parse('$_backendUrl/health'))
          .timeout(const Duration(seconds: 5));
      if (resp.statusCode < 200 || resp.statusCode >= 300) return false;
      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      return data['status'] == 'ok' && data['aiReady'] == true;
    } catch (_) {
      return false;
    }
  }

  Future<String> _chatCompletion({
    required List<Map<String, dynamic>> messages,
    double temperature = 0.4,
    int maxTokens = 1000,
    bool vision = false,
  }) async {
    if (!isConfigured) {
      throw AiServiceFailure(
        'Cookcue AI backend URL is not configured in Profile.',
      );
    }

    final headers = <String, String>{
      'Content-Type': 'application/json',
    };
    if (_authTokenProvider != null) {
      try {
        final token = await _authTokenProvider();
        if (token != null && token.trim().isNotEmpty) {
          headers['Authorization'] = 'Bearer ${token.trim()}';
        }
      } catch (_) {}
    }

    final payload = <String, dynamic>{
      'messages': messages,
      'temperature': temperature,
      'maxTokens': maxTokens,
      'vision': vision,
    };

    late final http.Response response;
    try {
      response = await _client
          .post(
            Uri.parse('$_backendUrl/api/ai/chat'),
            headers: headers,
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 45));
    } catch (_) {
      throw AiServiceFailure(
        'Could not reach Cookcue AI server at $_backendUrl. '
        'Ensure the backend is running or update its URL in Profile.',
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      String detail = 'HTTP ${response.statusCode}';
      try {
        final err = jsonDecode(response.body) as Map<String, dynamic>;
        detail = (err['error'] as String?) ??
            (err['detail'] as String?) ??
            detail;
      } catch (_) {}
      throw AiServiceFailure('AI backend error: $detail');
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final directContent = data['content'] as String?;
    if (directContent != null && directContent.trim().isNotEmpty) {
      return directContent.trim();
    }

    final choices = data['choices'] as List?;
    String? fallbackContent;
    if (choices != null && choices.isNotEmpty) {
      final first = choices.first;
      if (first is Map && first['message'] is Map) {
        fallbackContent = first['message']['content'] as String?;
      }
    }
    if (fallbackContent != null && fallbackContent.trim().isNotEmpty) {
      return fallbackContent.trim();
    }

    throw AiServiceFailure('Empty response from AI backend.');
  }

  static dynamic _extractJson(String raw) {
    var cleaned = raw
        .replaceAll(RegExp(r'^```json\s*', multiLine: true), '')
        .replaceAll(RegExp(r'^```\s*', multiLine: true), '')
        .replaceAll(RegExp(r'```$', multiLine: true), '')
        .trim();
    try {
      return jsonDecode(cleaned);
    } catch (_) {
      final arrStart = cleaned.indexOf('[');
      final arrEnd = cleaned.lastIndexOf(']');
      final objStart = cleaned.indexOf('{');
      final objEnd = cleaned.lastIndexOf('}');
      if (arrStart != -1 &&
          arrEnd > arrStart &&
          (objStart == -1 || arrStart < objStart)) {
        cleaned = cleaned.substring(arrStart, arrEnd + 1);
      } else if (objStart != -1 && objEnd > objStart) {
        cleaned = cleaned.substring(objStart, objEnd + 1);
      }
      return jsonDecode(cleaned);
    }
  }

  /// Photo-to-Pantry: extracts grocery items from a photo of groceries or a bill.
  Future<List<ExtractedGroceryItem>> extractItemsFromPhoto({
    required Uint8List imageBytes,
    String mimeType = 'image/jpeg',
    String languageName = 'English',
  }) async {
    final b64 = base64Encode(imageBytes);
    final raw = await _chatCompletion(
      temperature: 0.2,
      vision: true,
      messages: [
        {
          'role': 'user',
          'content': [
            {
              'type': 'text',
              'text':
                  'Identify all grocery/food items in this photo or receipt. '
                      'Return ONLY a JSON array of objects with keys: '
                      'name (string, concise item name in $languageName or English), '
                      'quantity (number > 0), '
                      'unit (one of: pcs, g, kg, ml, L, cup, tbsp, tsp, bunch, pack), '
                      'estimatedDaysToExpiry (integer shelf-life in days). '
                      'Example: [{"name":"Tomato","quantity":4,"unit":"pcs","estimatedDaysToExpiry":6}]',
            },
            {
              'type': 'image_url',
              'image_url': {'url': 'data:$mimeType;base64,$b64'},
            },
          ],
        },
      ],
    );

    final decoded = _extractJson(raw);
    if (decoded is! List) {
      throw AiServiceFailure('Unexpected photo extraction format.');
    }
    return decoded.whereType<Map>().map((m) {
      final map = Map<String, dynamic>.from(m);
      final name = (map['name'] as String?)?.trim() ?? '';
      final qty = (map['quantity'] as num?)?.toDouble() ?? 1;
      final unit = (map['unit'] as String?)?.trim() ?? 'pcs';
      final days = (map['estimatedDaysToExpiry'] as num?)?.toInt() ??
          ExpiryEstimator.estimateOffline(name).days;
      return ExtractedGroceryItem(
        name: name.isEmpty ? 'Grocery Item' : name,
        quantity: qty > 0 ? qty : 1,
        unit: unit.isEmpty ? 'pcs' : unit,
        estimatedDaysToExpiry: days > 0 ? days : 7,
      );
    }).toList();
  }

  /// Recipe Generator: creates a dish from current pantry respecting diet & dislikes.
  Future<Dish> generateRecipe({
    required UserProfile profile,
    required List<PantryItem> pantry,
    required MealType mealType,
    String? promptHint,
    String languageName = 'English',
  }) async {
    final available = pantry
        .where((p) => p.quantity > 0 && p.expiryStatus() != ExpiryStatus.expired)
        .map((p) => '${p.name} (${p.quantity} ${p.unit})')
        .join(', ');

    final raw = await _chatCompletion(
      temperature: 0.6,
      messages: [
        {
          'role': 'system',
          'content':
              'You are Cookcue, a practical home kitchen recipe generator. '
                  'Strictly respect diet (${profile.diet.label}), spice (${profile.spiceLevel.label}), '
                  'and NEVER include disliked ingredients: ${profile.dislikes.join(', ')}. '
                  'Write dish name and steps in $languageName. Return ONLY valid JSON.',
        },
        {
          'role': 'user',
          'content': 'Create 1 ${mealType.label} recipe using available pantry items: '
              '[${available.isEmpty ? 'basic home staples' : available}]. '
              '${promptHint != null && promptHint.trim().isNotEmpty ? 'Request: $promptHint. ' : ''}'
              'JSON schema: {"name": string, "cookMinutes": int, "prepAheadHours": int, '
              '"ingredients": [{"name": string, "quantity": number, "unit": string, "optional": bool}], '
              '"steps": [string]}.',
        },
      ],
    );

    final map = Map<String, dynamic>.from(_extractJson(raw) as Map);
    final rawIngredients = (map['ingredients'] as List?) ?? const [];
    final steps = List<String>.from((map['steps'] as List?) ?? const []);

    return Dish(
      id: '',
      name: (map['name'] as String?)?.trim() ?? 'Kitchen Special',
      mealTypes: [mealType],
      diet: profile.diet,
      spiceLevel: profile.spiceLevel,
      cookMinutes: (map['cookMinutes'] as num?)?.toInt() ?? 20,
      prepAheadHours: (map['prepAheadHours'] as num?)?.toInt() ?? 0,
      ingredients: rawIngredients
          .whereType<Map>()
          .map((m) => DishIngredient.fromMap(Map<String, dynamic>.from(m)))
          .toList(),
      steps: steps,
    );
  }

  /// Kitchen Assistant: answers questions like "What can I make in 15 minutes?".
  Future<String> chatKitchenAssistant({
    required String question,
    required UserProfile profile,
    required List<PantryItem> pantry,
    required List<Dish> dishes,
    required List<Map<String, String>> history,
    String languageName = 'English',
  }) async {
    final pantryList = pantry
        .where((p) => p.quantity > 0)
        .map(
          (p) =>
              '${p.name}: ${p.quantity} ${p.unit} (${p.expiryStatus().label})',
        )
        .join('; ');
    final dishList = dishes
        .map((d) => '${d.name} (${d.cookMinutes} min)')
        .join('; ');

    final messages = <Map<String, dynamic>>[
      {
        'role': 'system',
        'content':
            'You are Cookcue Kitchen Assistant. Reply concisely in $languageName. '
                'User diet: ${profile.diet.label}, spice: ${profile.spiceLevel.label}, '
                'dislikes: ${profile.dislikes.isEmpty ? 'none' : profile.dislikes.join(', ')}. '
                'Current pantry: [$pantryList]. '
                'Usual dishes: [$dishList]. '
                'Prioritize items expiring soon and never recommend expired food.',
      },
      ...history.map((m) => {'role': m['role']!, 'content': m['content']!}),
      {'role': 'user', 'content': question},
    ];

    return _chatCompletion(messages: messages, temperature: 0.5, maxTokens: 600);
  }

  /// Expiry Estimator: uses backend AI when reachable, else offline heuristic.
  Future<ExpiryEstimate> estimateExpiry({
    required String itemName,
    String languageName = 'English',
  }) async {
    if (!isConfigured) {
      return ExpiryEstimator.estimateOffline(itemName);
    }
    try {
      final raw = await _chatCompletion(
        temperature: 0.2,
        maxTokens: 160,
        messages: [
          {
            'role': 'user',
            'content':
                'Estimate typical home fridge/pantry shelf life in days for "$itemName". '
                    'Return ONLY JSON: {"days": int, "reason": string in $languageName}.',
          },
        ],
      );
      final map = Map<String, dynamic>.from(_extractJson(raw) as Map);
      final days = ((map['days'] as num?)?.toInt() ?? 7).clamp(1, 730);
      final reason = (map['reason'] as String?)?.trim() ??
          ExpiryEstimator.estimateOffline(itemName).reason;
      return ExpiryEstimate(days: days, reason: reason, fromAi: true);
    } catch (_) {
      return ExpiryEstimator.estimateOffline(itemName);
    }
  }

  /// Substitutes & Leftovers: replaces missing ingredients or turns leftovers into a dish.
  Future<String> suggestSubstitutesOrLeftovers({
    required UserProfile profile,
    required List<PantryItem> pantry,
    Dish? targetDish,
    List<String> missingIngredients = const [],
    String? leftoverDescription,
    String languageName = 'English',
  }) async {
    final available = pantry
        .where((p) => p.quantity > 0 && p.expiryStatus() != ExpiryStatus.expired)
        .map((p) => '${p.name} (${p.quantity} ${p.unit})')
        .join(', ');

    final prompt = leftoverDescription != null &&
            leftoverDescription.trim().isNotEmpty
        ? 'Turn these leftovers into a fresh meal idea: "$leftoverDescription". '
            'Available pantry: [$available]. Respect ${profile.diet.label} diet and avoid ${profile.dislikes.join(', ')}.'
        : 'Suggest practical kitchen substitutes for missing ingredients [${missingIngredients.join(', ')}] '
            'in "${targetDish?.name ?? 'my dish'}" using my pantry [$available].';

    return _chatCompletion(
      temperature: 0.5,
      maxTokens: 500,
      messages: [
        {
          'role': 'system',
          'content':
              'You are Cookcue. Give clear, concise bulleted suggestions in $languageName.',
        },
        {'role': 'user', 'content': prompt},
      ],
    );
  }

  /// Voice Cooking Guide: short, spoken-friendly answers while hands are busy.
  Future<String> answerCookingQuestion({
    required Dish dish,
    required int currentStepIndex,
    required String question,
    String languageName = 'English',
  }) async {
    final currentStep = currentStepIndex >= 0 && currentStepIndex < dish.steps.length
        ? dish.steps[currentStepIndex]
        : 'Preparing ingredients';
    return _chatCompletion(
      temperature: 0.4,
      maxTokens: 220,
      messages: [
        {
          'role': 'system',
          'content':
              'You are Cookcue Voice Guide. Answer in 1–2 short spoken sentences in $languageName. '
                  'Dish: ${dish.name}. Current step: $currentStep.',
        },
        {'role': 'user', 'content': question},
      ],
    );
  }
}
