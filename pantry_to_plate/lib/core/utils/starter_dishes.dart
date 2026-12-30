import '../models/dish.dart';
import '../models/user_profile.dart';

/// Curated starter dishes for onboarding so users can quickly pick >= 3 per meal.
class StarterDishes {
  static List<Dish> forDiet(DietType diet) {
    return all.where((dish) {
      return switch (diet) {
        DietType.veg => dish.diet == DietType.veg,
        DietType.egg =>
          dish.diet == DietType.veg || dish.diet == DietType.egg,
        DietType.nonVeg => true,
      };
    }).toList();
  }

  static final List<Dish> all = [
    // Breakfast
    const Dish(
      id: 'starter_poha',
      name: 'Kanda Poha',
      mealTypes: [MealType.breakfast],
      diet: DietType.veg,
      spiceLevel: SpiceLevel.mild,
      cookMinutes: 15,
      ingredients: [
        DishIngredient(name: 'Poha (Flattened Rice)', quantity: 2, unit: 'cup'),
        DishIngredient(name: 'Onion', quantity: 1, unit: 'pcs'),
        DishIngredient(name: 'Potato', quantity: 1, unit: 'pcs', optional: true),
        DishIngredient(name: 'Mustard Seeds', quantity: 1, unit: 'tsp'),
        DishIngredient(name: 'Turmeric Powder', quantity: 0.5, unit: 'tsp'),
        DishIngredient(name: 'Lemon', quantity: 0.5, unit: 'pcs', optional: true),
      ],
      steps: [
        'Rinse poha in a colander and drain well.',
        'Temper mustard seeds and green chilli in oil, then sauté chopped onion.',
        'Add turmeric and poha, toss gently for 3 minutes, and finish with lemon.',
      ],
    ),
    const Dish(
      id: 'starter_upma',
      name: 'Vegetable Upma',
      mealTypes: [MealType.breakfast],
      diet: DietType.veg,
      spiceLevel: SpiceLevel.mild,
      cookMinutes: 20,
      ingredients: [
        DishIngredient(name: 'Rava (Semolina)', quantity: 1, unit: 'cup'),
        DishIngredient(name: 'Onion', quantity: 1, unit: 'pcs'),
        DishIngredient(name: 'Carrot', quantity: 1, unit: 'pcs', optional: true),
        DishIngredient(name: 'Peas', quantity: 0.5, unit: 'cup', optional: true),
        DishIngredient(name: 'Mustard Seeds', quantity: 1, unit: 'tsp'),
      ],
      steps: [
        'Dry roast rava for 3 minutes and set aside.',
        'Sauté mustard seeds, onion, and vegetables.',
        'Pour 2.5 cups hot water, stir in rava, cover, and cook for 4 minutes.',
      ],
    ),
    const Dish(
      id: 'starter_oats',
      name: 'Banana Oats Porridge',
      mealTypes: [MealType.breakfast],
      diet: DietType.veg,
      spiceLevel: SpiceLevel.mild,
      cookMinutes: 10,
      ingredients: [
        DishIngredient(name: 'Oats', quantity: 0.5, unit: 'cup'),
        DishIngredient(name: 'Milk', quantity: 1, unit: 'cup'),
        DishIngredient(name: 'Banana', quantity: 1, unit: 'pcs'),
      ],
      steps: [
        'Simmer oats in milk for 5 minutes until creamy.',
        'Top with sliced banana and serve warm.',
      ],
    ),
    const Dish(
      id: 'starter_toast',
      name: 'Masala Cheese Toast',
      mealTypes: [MealType.breakfast],
      diet: DietType.veg,
      spiceLevel: SpiceLevel.medium,
      cookMinutes: 10,
      ingredients: [
        DishIngredient(name: 'Bread', quantity: 4, unit: 'pcs'),
        DishIngredient(name: 'Cheese', quantity: 50, unit: 'g'),
        DishIngredient(name: 'Onion', quantity: 0.5, unit: 'pcs'),
        DishIngredient(name: 'Tomato', quantity: 0.5, unit: 'pcs'),
        DishIngredient(name: 'Butter', quantity: 1, unit: 'tbsp'),
      ],
      steps: [
        'Mix finely chopped onion, tomato, and grated cheese.',
        'Spread on bread slices and toast with butter until crisp.',
      ],
    ),
    const Dish(
      id: 'starter_omelette',
      name: 'Masala Omelette & Toast',
      mealTypes: [MealType.breakfast],
      diet: DietType.egg,
      spiceLevel: SpiceLevel.medium,
      cookMinutes: 10,
      ingredients: [
        DishIngredient(name: 'Eggs', quantity: 2, unit: 'pcs'),
        DishIngredient(name: 'Onion', quantity: 0.5, unit: 'pcs'),
        DishIngredient(name: 'Tomato', quantity: 0.5, unit: 'pcs'),
        DishIngredient(name: 'Bread', quantity: 2, unit: 'pcs'),
      ],
      steps: [
        'Whisk eggs with chopped onion, tomato, salt, and chilli.',
        'Cook in a greased pan for 2 minutes per side and serve with toast.',
      ],
    ),
    // Lunch
    const Dish(
      id: 'starter_dal_rice',
      name: 'Dal Tadka & Rice',
      mealTypes: [MealType.lunch, MealType.dinner],
      diet: DietType.veg,
      spiceLevel: SpiceLevel.medium,
      cookMinutes: 30,
      ingredients: [
        DishIngredient(name: 'Toor Dal', quantity: 1, unit: 'cup'),
        DishIngredient(name: 'Rice', quantity: 1, unit: 'cup'),
        DishIngredient(name: 'Onion', quantity: 1, unit: 'pcs'),
        DishIngredient(name: 'Tomato', quantity: 1, unit: 'pcs'),
        DishIngredient(name: 'Cumin Seeds', quantity: 1, unit: 'tsp'),
        DishIngredient(name: 'Ghee', quantity: 1, unit: 'tbsp'),
      ],
      steps: [
        'Pressure cook toor dal with turmeric and salt; steam rice separately.',
        'Temper cumin, garlic, onion, and tomato in ghee and pour over dal.',
      ],
    ),
    const Dish(
      id: 'starter_paneer_bhurji',
      name: 'Paneer Bhurji & Roti',
      mealTypes: [MealType.lunch, MealType.dinner],
      diet: DietType.veg,
      spiceLevel: SpiceLevel.medium,
      cookMinutes: 25,
      ingredients: [
        DishIngredient(name: 'Paneer', quantity: 200, unit: 'g'),
        DishIngredient(name: 'Onion', quantity: 1, unit: 'pcs'),
        DishIngredient(name: 'Tomato', quantity: 1, unit: 'pcs'),
        DishIngredient(name: 'Atta (Whole Wheat Flour)', quantity: 1, unit: 'cup'),
        DishIngredient(name: 'Capsicum', quantity: 1, unit: 'pcs', optional: true),
      ],
      steps: [
        'Sauté onion, tomato, and capsicum with spices.',
        'Crumble in paneer, cook for 4 minutes, and serve with warm rotis.',
      ],
    ),
    const Dish(
      id: 'starter_khichdi',
      name: 'Moong Dal Khichdi',
      mealTypes: [MealType.lunch, MealType.dinner],
      diet: DietType.veg,
      spiceLevel: SpiceLevel.mild,
      cookMinutes: 25,
      ingredients: [
        DishIngredient(name: 'Rice', quantity: 0.5, unit: 'cup'),
        DishIngredient(name: 'Moong Dal', quantity: 0.5, unit: 'cup'),
        DishIngredient(name: 'Turmeric Powder', quantity: 0.5, unit: 'tsp'),
        DishIngredient(name: 'Cumin Seeds', quantity: 1, unit: 'tsp'),
        DishIngredient(name: 'Ghee', quantity: 1, unit: 'tbsp'),
      ],
      steps: [
        'Wash rice and moong dal together.',
        'Temper cumin in ghee, add rice, dal, turmeric, and 3.5 cups water; pressure cook.',
      ],
    ),
    const Dish(
      id: 'starter_aloo_paratha',
      name: 'Aloo Paratha & Curd',
      mealTypes: [MealType.breakfast, MealType.lunch],
      diet: DietType.veg,
      spiceLevel: SpiceLevel.medium,
      cookMinutes: 30,
      ingredients: [
        DishIngredient(name: 'Atta (Whole Wheat Flour)', quantity: 1.5, unit: 'cup'),
        DishIngredient(name: 'Potato', quantity: 2, unit: 'pcs'),
        DishIngredient(name: 'Curd (Yogurt)', quantity: 1, unit: 'cup'),
        DishIngredient(name: 'Coriander Leaves', quantity: 1, unit: 'bunch', optional: true),
      ],
      steps: [
        'Boil and mash potatoes with salt, chilli, and coriander.',
        'Stuff into whole wheat dough balls, roll, and roast with ghee.',
      ],
    ),
    const Dish(
      id: 'starter_egg_curry',
      name: 'Egg Curry & Rice',
      mealTypes: [MealType.lunch, MealType.dinner],
      diet: DietType.egg,
      spiceLevel: SpiceLevel.spicy,
      cookMinutes: 30,
      ingredients: [
        DishIngredient(name: 'Eggs', quantity: 4, unit: 'pcs'),
        DishIngredient(name: 'Onion', quantity: 2, unit: 'pcs'),
        DishIngredient(name: 'Tomato', quantity: 2, unit: 'pcs'),
        DishIngredient(name: 'Rice', quantity: 1, unit: 'cup'),
      ],
      steps: [
        'Boil and peel eggs.',
        'Simmer onion-tomato masala with spices, add eggs, and serve with rice.',
      ],
    ),
    const Dish(
      id: 'starter_chicken_pulao',
      name: 'Chicken Pulao',
      mealTypes: [MealType.lunch, MealType.dinner],
      diet: DietType.nonVeg,
      spiceLevel: SpiceLevel.medium,
      cookMinutes: 35,
      ingredients: [
        DishIngredient(name: 'Chicken Breast', quantity: 300, unit: 'g'),
        DishIngredient(name: 'Basmati Rice', quantity: 1.5, unit: 'cup'),
        DishIngredient(name: 'Onion', quantity: 1, unit: 'pcs'),
        DishIngredient(name: 'Curd (Yogurt)', quantity: 0.5, unit: 'cup'),
      ],
      steps: [
        'Sauté sliced onions and spices, sear chicken pieces with yogurt.',
        'Add soaked basmati rice and water; cook covered until fluffy.',
      ],
    ),
    // Dinner
    const Dish(
      id: 'starter_pasta',
      name: 'Garlic Tomato Pasta',
      mealTypes: [MealType.dinner],
      diet: DietType.veg,
      spiceLevel: SpiceLevel.mild,
      cookMinutes: 20,
      ingredients: [
        DishIngredient(name: 'Pasta', quantity: 200, unit: 'g'),
        DishIngredient(name: 'Tomato', quantity: 3, unit: 'pcs'),
        DishIngredient(name: 'Garlic', quantity: 4, unit: 'pcs'),
        DishIngredient(name: 'Olive Oil', quantity: 1, unit: 'tbsp'),
        DishIngredient(name: 'Cheese', quantity: 30, unit: 'g', optional: true),
      ],
      steps: [
        'Boil pasta until al dente.',
        'Simmer crushed garlic and chopped tomatoes in olive oil, toss with pasta.',
      ],
    ),
    const Dish(
      id: 'starter_palak_paneer',
      name: 'Palak Paneer & Roti',
      mealTypes: [MealType.lunch, MealType.dinner],
      diet: DietType.veg,
      spiceLevel: SpiceLevel.medium,
      cookMinutes: 30,
      ingredients: [
        DishIngredient(name: 'Spinach', quantity: 1, unit: 'bunch'),
        DishIngredient(name: 'Paneer', quantity: 200, unit: 'g'),
        DishIngredient(name: 'Garlic', quantity: 3, unit: 'pcs'),
        DishIngredient(name: 'Atta (Whole Wheat Flour)', quantity: 1, unit: 'cup'),
      ],
      steps: [
        'Blanch and purée spinach.',
        'Sauté garlic and spices, add spinach purée and paneer cubes.',
      ],
    ),
    const Dish(
      id: 'starter_curd_rice',
      name: 'Tempered Curd Rice',
      mealTypes: [MealType.lunch, MealType.dinner],
      diet: DietType.veg,
      spiceLevel: SpiceLevel.mild,
      cookMinutes: 15,
      ingredients: [
        DishIngredient(name: 'Rice', quantity: 1, unit: 'cup'),
        DishIngredient(name: 'Curd (Yogurt)', quantity: 1, unit: 'cup'),
        DishIngredient(name: 'Mustard Seeds', quantity: 1, unit: 'tsp'),
        DishIngredient(name: 'Green Chilli', quantity: 1, unit: 'pcs', optional: true),
      ],
      steps: [
        'Mash cooked rice lightly and fold in curd and salt.',
        'Top with tempered mustard seeds and green chilli.',
      ],
    ),
  ];
}
