import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/expense.dart';

class ExpenseStorage {
  ExpenseStorage({this._preferences});

  static const String storageKey = 'expenses_v1';

  SharedPreferences? _preferences;

  Future<SharedPreferences> _getPrefs() async {
    return _preferences ??= await SharedPreferences.getInstance();
  }

  Future<List<Expense>> loadExpenses() async {
    final prefs = await _getPrefs();

    // Seed realistic Indonesian sample transactions ONLY on first launch
    // when the storage key has never been written.
    if (!prefs.containsKey(storageKey)) {
      final seeded = _createSeedExpenses();
      await saveExpenses(seeded);
      return seeded;
    }

    final raw = prefs.getString(storageKey);
    if (raw == null || raw.trim().isEmpty) {
      return <Expense>[];
    }

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        return <Expense>[];
      }
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(Expense.fromJson)
          .toList();
    } on FormatException {
      return <Expense>[];
    }
  }

  Future<void> saveExpenses(List<Expense> expenses) async {
    final prefs = await _getPrefs();
    final encoded = jsonEncode(
      expenses.map((expense) => expense.toJson()).toList(),
    );
    await prefs.setString(storageKey, encoded);
  }

  List<Expense> _createSeedExpenses() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day, 10, 30);
    final yesterday = DateTime(
      now.year,
      now.month,
      now.day > 1 ? now.day - 1 : 1,
      18,
      15,
    );
    final earlierThisMonth = DateTime(
      now.year,
      now.month,
      now.day > 2 ? now.day - 2 : 1,
      9,
      0,
    );

    return <Expense>[
      Expense(
        id: 'seed-1',
        vendorName: 'Kopi Kenangan',
        total: 42000,
        currency: 'IDR',
        documentDate: today,
        category: ExpenseCategory.food,
        paymentMethod: 'QRIS',
        notes: 'Kopi Susu Mantan & croissant',
      ),
      Expense(
        id: 'seed-2',
        vendorName: 'Grand Lucky Superstore',
        total: 340000,
        currency: 'IDR',
        documentDate: yesterday,
        category: ExpenseCategory.groceries,
        paymentMethod: 'Debit',
        notes: 'Weekly groceries and fresh fruit',
      ),
      Expense(
        id: 'seed-3',
        vendorName: 'Gojek Ride',
        total: 68000,
        currency: 'IDR',
        documentDate: earlierThisMonth,
        category: ExpenseCategory.transport,
        paymentMethod: 'QRIS',
        notes: 'Commute to SCBD office',
      ),
    ];
  }
}
