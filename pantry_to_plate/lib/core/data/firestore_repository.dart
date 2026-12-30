import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../models/dish.dart';
import '../models/meal_history_entry.dart';
import '../models/meal_plan_day.dart';
import '../models/pantry_item.dart';
import '../models/shopping_item.dart';
import '../models/user_profile.dart';
import '../models/waste_record.dart';
import '../utils/ingredient_matcher.dart';
import 'in_memory_repository.dart';
import 'kitchen_repository.dart';

class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository({
    FirebaseAuth? auth,
    GoogleSignIn? googleSignIn,
  })  : _auth = auth ?? FirebaseAuth.instance,
        _googleSignIn = googleSignIn ?? GoogleSignIn.instance;

  final FirebaseAuth _auth;
  final GoogleSignIn _googleSignIn;
  bool _googleInitialized = false;

  AppUser? _toAppUser(User? user) {
    if (user == null) return null;
    return AppUser(
      uid: user.uid,
      email: user.email ?? '',
      displayName: user.displayName,
    );
  }

  @override
  AppUser? get currentUser => _toAppUser(_auth.currentUser);

  @override
  Stream<AppUser?> authStateChanges() =>
      _auth.authStateChanges().map(_toAppUser);

  @override
  Future<AppUser> signInWithEmail(String email, String password) async {
    try {
      final cred = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      return _toAppUser(cred.user)!;
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(e.message ?? 'Could not sign in.');
    }
  }

  @override
  Future<AppUser> signUpWithEmail(String email, String password) async {
    try {
      final cred = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      return _toAppUser(cred.user)!;
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(e.message ?? 'Could not create account.');
    }
  }

  @override
  Future<AppUser> signInWithGoogle() async {
    try {
      if (!_googleInitialized) {
        await _googleSignIn.initialize();
        _googleInitialized = true;
      }
      final googleUser = await _googleSignIn.authenticate();
      final googleAuth = googleUser.authentication;
      final credential = GoogleAuthProvider.credential(
        idToken: googleAuth.idToken,
      );
      final cred = await _auth.signInWithCredential(credential);
      return _toAppUser(cred.user)!;
    } on GoogleSignInException catch (e) {
      throw AuthFailure(e.description ?? 'Google sign-in was cancelled.');
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(e.message ?? 'Google sign-in failed.');
    }
  }

  @override
  Future<void> signOut() async {
    await Future.wait([
      _auth.signOut(),
      _googleSignIn.signOut(),
    ]);
  }
}

class FirestoreKitchenRepository implements KitchenRepository {
  FirestoreKitchenRepository({FirebaseFirestore? firestore})
      : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  DocumentReference<Map<String, dynamic>> _userDoc(String uid) =>
      _db.collection('users').doc(uid);

  CollectionReference<Map<String, dynamic>> _pantryCol(String uid) =>
      _userDoc(uid).collection('pantry');

  CollectionReference<Map<String, dynamic>> _dishesCol(String uid) =>
      _userDoc(uid).collection('dishes');

  CollectionReference<Map<String, dynamic>> _shoppingCol(String uid) =>
      _userDoc(uid).collection('shopping');

  CollectionReference<Map<String, dynamic>> _historyCol(String uid) =>
      _userDoc(uid).collection('history');

  CollectionReference<Map<String, dynamic>> _wasteCol(String uid) =>
      _userDoc(uid).collection('waste');

  CollectionReference<Map<String, dynamic>> _mealPlansCol(String uid) =>
      _userDoc(uid).collection('mealPlans');

  @override
  Stream<UserProfile?> watchProfile(String uid) {
    return _userDoc(uid).snapshots().map((snap) {
      if (!snap.exists || snap.data() == null) return null;
      return UserProfile.fromMap(snap.data());
    });
  }

  @override
  Future<void> saveProfile(String uid, UserProfile profile) async {
    await _userDoc(uid).set(profile.toMap(), SetOptions(merge: true));
  }

  @override
  Stream<List<PantryItem>> watchPantry(String uid) {
    return _pantryCol(uid).orderBy('expiryDate').snapshots().map((snap) {
      return snap.docs
          .map((doc) => PantryItem.fromMap(doc.id, doc.data()))
          .toList();
    });
  }

  @override
  Future<void> upsertPantryItem(String uid, PantryItem item) async {
    if (item.id.isEmpty) {
      await _pantryCol(uid).add(item.toMap());
    } else {
      await _pantryCol(uid).doc(item.id).set(item.toMap(), SetOptions(merge: true));
    }
  }

  @override
  Future<void> deletePantryItem(String uid, String itemId) async {
    await _pantryCol(uid).doc(itemId).delete();
  }

  @override
  Stream<List<Dish>> watchDishes(String uid) {
    return _dishesCol(uid).orderBy('name').snapshots().map((snap) {
      return snap.docs.map((doc) => Dish.fromMap(doc.id, doc.data())).toList();
    });
  }

  @override
  Future<void> upsertDish(String uid, Dish dish) async {
    if (dish.id.isEmpty) {
      await _dishesCol(uid).add(dish.toMap());
    } else {
      await _dishesCol(uid).doc(dish.id).set(dish.toMap(), SetOptions(merge: true));
    }
  }

  @override
  Future<void> deleteDish(String uid, String dishId) async {
    await _dishesCol(uid).doc(dishId).delete();
  }

  @override
  Future<void> addStarterDishes(String uid, List<Dish> dishes) async {
    final batch = _db.batch();
    for (final dish in dishes) {
      final doc = dish.id.isEmpty
          ? _dishesCol(uid).doc()
          : _dishesCol(uid).doc(dish.id);
      batch.set(doc, dish.toMap(), SetOptions(merge: true));
    }
    await batch.commit();
  }

  @override
  Stream<List<ShoppingItem>> watchShopping(String uid) {
    return _shoppingCol(uid).orderBy('name').snapshots().map((snap) {
      return snap.docs
          .map((doc) => ShoppingItem.fromMap(doc.id, doc.data()))
          .toList();
    });
  }

  @override
  Future<void> upsertShoppingItem(String uid, ShoppingItem item) async {
    if (item.id.isEmpty) {
      await _shoppingCol(uid).add(item.toMap());
    } else {
      await _shoppingCol(uid)
          .doc(item.id)
          .set(item.toMap(), SetOptions(merge: true));
    }
  }

  @override
  Future<void> deleteShoppingItem(String uid, String itemId) async {
    await _shoppingCol(uid).doc(itemId).delete();
  }

  @override
  Stream<List<MealHistoryEntry>> watchHistory(String uid) {
    return _historyCol(uid)
        .orderBy('date', descending: true)
        .snapshots()
        .map((snap) {
      return snap.docs
          .map((doc) => MealHistoryEntry.fromMap(doc.id, doc.data()))
          .toList();
    });
  }

  @override
  Future<void> addHistoryEntry(String uid, MealHistoryEntry entry) async {
    await _historyCol(uid).add(entry.toMap());
  }

  @override
  Stream<List<WasteRecord>> watchWaste(String uid) {
    return _wasteCol(uid)
        .orderBy('date', descending: true)
        .snapshots()
        .map((snap) {
      return snap.docs
          .map((doc) => WasteRecord.fromMap(doc.id, doc.data()))
          .toList();
    });
  }

  @override
  Stream<List<MealPlanDay>> watchMealPlans(String uid) {
    return _mealPlansCol(uid).orderBy('dayKey').snapshots().map((snap) {
      return snap.docs
          .map((doc) => MealPlanDay.fromMap(doc.id, doc.data()))
          .toList();
    });
  }

  @override
  Future<void> saveMealPlanDay(String uid, MealPlanDay day) async {
    await _mealPlansCol(uid).doc(day.dayKey).set(day.toMap(), SetOptions(merge: true));
  }

  @override
  Future<void> addWasteRecord(String uid, WasteRecord record) async {
    await _wasteCol(uid).add(record.toMap());
  }

  @override
  Future<List<String>> cookDish({
    required String uid,
    required Dish dish,
    required MealType mealType,
    required List<IngredientDeduction> deductions,
  }) async {
    final now = DateTime.now();
    final pantrySnap = await _pantryCol(uid).get();
    final shoppingSnap = await _shoppingCol(uid).get();

    final pantry = pantrySnap.docs
        .map((d) => PantryItem.fromMap(d.id, d.data()))
        .toList();
    final shopping = shoppingSnap.docs
        .map((d) => ShoppingItem.fromMap(d.id, d.data()))
        .toList();

    final batch = _db.batch();
    final depletedNames = <String>[];

    for (final deduction in deductions) {
      if (deduction.quantity <= 0) continue;
      final matchIdx = pantry.indexWhere(
        (p) =>
            p.expiryStatus(now: now) != ExpiryStatus.expired &&
            IngredientMatcher.matches(p.name, deduction.ingredientName),
      );
      if (matchIdx < 0) continue;

      final item = pantry[matchIdx];
      final usedAmount = deduction.quantity.clamp(0.0, item.quantity);
      final remaining = item.quantity - deduction.quantity;

      batch.set(
        _wasteCol(uid).doc(),
        WasteRecord(
          id: '',
          itemName: item.name,
          quantity: usedAmount,
          date: now,
          outcome: WasteOutcome.used,
        ).toMap(),
      );

      if (remaining <= 0.001) {
        pantry.removeAt(matchIdx);
        batch.delete(_pantryCol(uid).doc(item.id));
        depletedNames.add(item.name);

        final existingShop = shopping.where(
          (s) => IngredientMatcher.matches(s.name, item.name),
        );
        if (existingShop.isEmpty) {
          batch.set(
            _shoppingCol(uid).doc(),
            ShoppingItem(
              id: '',
              name: item.name,
              quantity: 1,
              unit: item.unit,
              done: false,
            ).toMap(),
          );
        } else {
          batch.update(_shoppingCol(uid).doc(existingShop.first.id), {
            'done': false,
          });
        }
      } else {
        pantry[matchIdx] = item.copyWith(quantity: remaining);
        batch.update(_pantryCol(uid).doc(item.id), {'quantity': remaining});
      }
    }

    batch.update(_dishesCol(uid).doc(dish.id), {
      'lastCooked': now.toIso8601String(),
      'timesChosen': dish.timesChosen + 1,
    });

    batch.set(
      _historyCol(uid).doc(),
      MealHistoryEntry(
        id: '',
        dishId: dish.id,
        mealType: mealType,
        date: now,
        action: MealAction.cooked,
      ).toMap(),
    );

    await batch.commit();
    return depletedNames;
  }

  @override
  Future<void> moveShoppingItemToPantry({
    required String uid,
    required ShoppingItem item,
    required DateTime expiryDate,
  }) async {
    final batch = _db.batch();
    batch.set(
      _pantryCol(uid).doc(),
      PantryItem(
        id: '',
        name: item.name,
        quantity: item.quantity,
        unit: item.unit,
        expiryDate: expiryDate,
        addedAt: DateTime.now(),
      ).toMap(),
    );
    batch.delete(_shoppingCol(uid).doc(item.id));
    await batch.commit();
  }

  @override
  Future<void> recordPantryOutcome({
    required String uid,
    required PantryItem item,
    required WasteOutcome outcome,
  }) async {
    final batch = _db.batch();
    batch.set(
      _wasteCol(uid).doc(),
      WasteRecord(
        id: '',
        itemName: item.name,
        quantity: item.quantity,
        date: DateTime.now(),
        outcome: outcome,
      ).toMap(),
    );
    batch.delete(_pantryCol(uid).doc(item.id));
    await batch.commit();
  }
}
