import 'package:cupertino_ui/cupertino_ui.dart';

import '../models/expense.dart';
import '../services/expense_storage.dart';

class CategorySpend {
  const CategorySpend({
    required this.category,
    required this.total,
    required this.count,
    required this.percentage,
  });

  final ExpenseCategory category;
  final double total;
  final int count;
  final double percentage;
}

class ExpenseController extends ChangeNotifier {
  ExpenseController({ExpenseStorage? storage})
      : _storage = storage ?? ExpenseStorage();

  final ExpenseStorage _storage;

  List<Expense> _expenses = <Expense>[];
  bool _isLoading = false;
  bool _isInitialized = false;
  String? _error;

  List<Expense> get expenses => List<Expense>.unmodifiable(_expenses);
  bool get isLoading => _isLoading;
  bool get isInitialized => _isInitialized;
  String? get error => _error;

  List<Expense> filteredExpenses({
    String query = '',
    ExpenseCategory? category,
  }) {
    final normalizedQuery = query.trim().toLowerCase();
    return _expenses.where((expense) {
      if (category != null && expense.category != category) {
        return false;
      }
      if (normalizedQuery.isEmpty) {
        return true;
      }
      final vendorMatch =
          expense.vendorName.toLowerCase().contains(normalizedQuery);
      final notesMatch =
          (expense.notes ?? '').toLowerCase().contains(normalizedQuery);
      return vendorMatch || notesMatch;
    }).toList();
  }

  List<Expense> expensesForMonth(DateTime month) {
    return _expenses
        .where(
          (e) =>
              e.documentDate.year == month.year &&
              e.documentDate.month == month.month,
        )
        .toList();
  }

  List<Expense> get currentMonthExpenses => expensesForMonth(DateTime.now());

  double totalForMonth(DateTime month) {
    return expensesForMonth(month).fold<double>(
      0.0,
      (sum, item) => sum + item.total,
    );
  }

  double get currentMonthTotal => totalForMonth(DateTime.now());

  int get currentMonthCount => currentMonthExpenses.length;

  double averageForMonth(DateTime month) {
    final monthExpenses = expensesForMonth(month);
    if (monthExpenses.isEmpty) return 0.0;
    return totalForMonth(month) / monthExpenses.length;
  }

  int aiExtractedCountForMonth(DateTime month) {
    return expensesForMonth(month).where((e) => e.isAiExtracted).length;
  }

  int manualCountForMonth(DateTime month) {
    return expensesForMonth(month).where((e) => !e.isAiExtracted).length;
  }

  List<CategorySpend> categoryBreakdownForMonth(DateTime month) {
    final monthExpenses = expensesForMonth(month);
    if (monthExpenses.isEmpty) return const <CategorySpend>[];

    final monthTotal = totalForMonth(month);
    final totalsByCategory = <ExpenseCategory, double>{};
    final countsByCategory = <ExpenseCategory, int>{};

    for (final expense in monthExpenses) {
      totalsByCategory.update(
        expense.category,
        (value) => value + expense.total,
        ifAbsent: () => expense.total,
      );
      countsByCategory.update(
        expense.category,
        (value) => value + 1,
        ifAbsent: () => 1,
      );
    }

    final breakdown = totalsByCategory.entries.map((entry) {
      final share = monthTotal > 0 ? (entry.value / monthTotal) : 0.0;
      return CategorySpend(
        category: entry.key,
        total: entry.value,
        count: countsByCategory[entry.key] ?? 0,
        percentage: share,
      );
    }).toList()
      ..sort((a, b) => b.total.compareTo(a.total));

    return breakdown;
  }

  ExpenseCategory? topCategoryForMonth(DateTime month) {
    final breakdown = categoryBreakdownForMonth(month);
    return breakdown.isEmpty ? null : breakdown.first.category;
  }

  Future<void> load() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final loaded = await _storage.loadExpenses();
      _expenses = _sorted(loaded);
      _isInitialized = true;
    } catch (e) {
      _error = 'Failed to load expenses: $e';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> addExpense(Expense expense) async {
    _expenses = _sorted(<Expense>[expense, ..._expenses]);
    _error = null;
    notifyListeners();
    await _persist();
  }

  Future<void> updateExpense(Expense updated) async {
    final index = _expenses.indexWhere((e) => e.id == updated.id);
    if (index == -1) {
      await addExpense(updated);
      return;
    }
    final next = List<Expense>.from(_expenses);
    next[index] = updated;
    _expenses = _sorted(next);
    _error = null;
    notifyListeners();
    await _persist();
  }

  Future<void> deleteExpense(String id) async {
    _expenses = _expenses.where((e) => e.id != id).toList();
    _error = null;
    notifyListeners();
    await _persist();
  }

  void clearError() {
    if (_error != null) {
      _error = null;
      notifyListeners();
    }
  }

  Future<void> _persist() async {
    try {
      await _storage.saveExpenses(_expenses);
    } catch (e) {
      _error = 'Failed to save expenses: $e';
      notifyListeners();
    }
  }

  List<Expense> _sorted(List<Expense> items) {
    final copy = List<Expense>.from(items);
    copy.sort((a, b) => b.documentDate.compareTo(a.documentDate));
    return copy;
  }
}
