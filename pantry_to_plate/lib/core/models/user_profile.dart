enum DietType {
  veg('veg', 'Vegetarian'),
  egg('egg', 'Eggetarian'),
  nonVeg('non-veg', 'Non-Veg');

  const DietType(this.value, this.label);
  final String value;
  final String label;

  static DietType fromValue(String? value) {
    return DietType.values.firstWhere(
      (d) => d.value == value,
      orElse: () => DietType.veg,
    );
  }
}

enum SpiceLevel {
  mild('mild', 'Mild'),
  medium('medium', 'Medium'),
  spicy('spicy', 'Spicy');

  const SpiceLevel(this.value, this.label);
  final String value;
  final String label;

  static SpiceLevel fromValue(String? value) {
    return SpiceLevel.values.firstWhere(
      (s) => s.value == value,
      orElse: () => SpiceLevel.medium,
    );
  }
}

enum MealType {
  breakfast('breakfast', 'Breakfast'),
  lunch('lunch', 'Lunch'),
  dinner('dinner', 'Dinner');

  const MealType(this.value, this.label);
  final String value;
  final String label;

  static MealType fromValue(String? value) {
    return MealType.values.firstWhere(
      (m) => m.value == value,
      orElse: () => MealType.breakfast,
    );
  }
}

class MealTimes {
  const MealTimes({
    this.breakfast = '08:00',
    this.lunch = '13:00',
    this.dinner = '20:00',
  });

  final String breakfast;
  final String lunch;
  final String dinner;

  Map<String, dynamic> toMap() => {
        'breakfast': breakfast,
        'lunch': lunch,
        'dinner': dinner,
      };

  factory MealTimes.fromMap(Map<String, dynamic>? map) {
    if (map == null) return const MealTimes();
    return MealTimes(
      breakfast: (map['breakfast'] as String?) ?? '08:00',
      lunch: (map['lunch'] as String?) ?? '13:00',
      dinner: (map['dinner'] as String?) ?? '20:00',
    );
  }

  MealTimes copyWith({
    String? breakfast,
    String? lunch,
    String? dinner,
  }) {
    return MealTimes(
      breakfast: breakfast ?? this.breakfast,
      lunch: lunch ?? this.lunch,
      dinner: dinner ?? this.dinner,
    );
  }
}

class UserProfile {
  const UserProfile({
    required this.diet,
    required this.spiceLevel,
    required this.dislikes,
    required this.mealTimes,
    this.leadMinutes = 45,
    this.onboardingComplete = false,
    this.language = 'en',
  });

  final DietType diet;
  final SpiceLevel spiceLevel;
  final List<String> dislikes;
  final MealTimes mealTimes;
  final int leadMinutes;
  final bool onboardingComplete;
  final String language;

  Map<String, dynamic> toMap() => {
        'diet': diet.value,
        'spiceLevel': spiceLevel.value,
        'dislikes': dislikes,
        'mealTimes': mealTimes.toMap(),
        'leadMinutes': leadMinutes,
        'onboardingComplete': onboardingComplete,
        'language': language,
      };

  factory UserProfile.fromMap(Map<String, dynamic>? map) {
    if (map == null) {
      return const UserProfile(
        diet: DietType.veg,
        spiceLevel: SpiceLevel.medium,
        dislikes: [],
        mealTimes: MealTimes(),
        leadMinutes: 45,
        onboardingComplete: false,
        language: 'en',
      );
    }
    return UserProfile(
      diet: DietType.fromValue(map['diet'] as String?),
      spiceLevel: SpiceLevel.fromValue(map['spiceLevel'] as String?),
      dislikes: List<String>.from((map['dislikes'] as List?) ?? const []),
      mealTimes: MealTimes.fromMap(
        map['mealTimes'] as Map<String, dynamic>?,
      ),
      leadMinutes: (map['leadMinutes'] as num?)?.toInt() ?? 45,
      onboardingComplete: (map['onboardingComplete'] as bool?) ?? false,
      language: (map['language'] as String?) ?? 'en',
    );
  }

  UserProfile copyWith({
    DietType? diet,
    SpiceLevel? spiceLevel,
    List<String>? dislikes,
    MealTimes? mealTimes,
    int? leadMinutes,
    bool? onboardingComplete,
    String? language,
  }) {
    return UserProfile(
      diet: diet ?? this.diet,
      spiceLevel: spiceLevel ?? this.spiceLevel,
      dislikes: dislikes ?? this.dislikes,
      mealTimes: mealTimes ?? this.mealTimes,
      leadMinutes: leadMinutes ?? this.leadMinutes,
      onboardingComplete: onboardingComplete ?? this.onboardingComplete,
      language: language ?? this.language,
    );
  }
}
