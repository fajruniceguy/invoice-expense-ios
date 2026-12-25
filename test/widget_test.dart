import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:portfolio_ios/models/expense.dart';
import 'package:portfolio_ios/screens/dashboard_screen.dart';
import 'package:portfolio_ios/services/expense_storage.dart';
import 'package:portfolio_ios/state/expense_controller.dart';
import 'package:portfolio_ios/widgets/currency_formatter.dart';

void main() {
  group('Expense model serialization', () {
    test('round-trips toJson and fromJson with all fields', () {
      final date = DateTime(2026, 12, 20, 14, 30);
      final original = Expense(
        id: 'exp-100',
        vendorName: 'Sate Khas Senayan',
        total: 185000,
        currency: 'IDR',
        documentDate: date,
        category: ExpenseCategory.food,
        paymentMethod: 'QRIS',
        subtotal: 165000,
        tax: 20000,
        discount: 0,
        lineItems: const <ExpenseLineItem>[
          ExpenseLineItem(
            name: 'Sate Ayam',
            quantity: 2,
            unitPrice: 65000,
            total: 130000,
          ),
          ExpenseLineItem(
            name: 'Es Teh Manis',
            quantity: 2,
            unitPrice: 17500,
            total: 35000,
          ),
        ],
        notes: 'Team lunch',
        isAiExtracted: true,
      );

      final json = original.toJson();
      final decoded = Expense.fromJson(json);

      expect(decoded, equals(original));
      expect(decoded.currency, 'IDR');
      expect(decoded.isAiExtracted, isTrue);
      expect(decoded.lineItems, hasLength(2));
    });

    test('applies defaults and copyWith clear flags cleanly', () {
      final expense = Expense(
        id: 'exp-1',
        vendorName: 'Tokopedia',
        total: 99000,
        documentDate: DateTime(2026, 12, 1),
        category: ExpenseCategory.shopping,
        paymentMethod: 'Credit',
        notes: 'USB cable',
      );

      expect(expense.currency, 'IDR');
      expect(expense.lineItems, isEmpty);
      expect(expense.isAiExtracted, isFalse);

      final updated = expense.copyWith(
        vendorName: 'Shopee',
        clearPaymentMethod: true,
        clearNotes: true,
      );

      expect(updated.vendorName, 'Shopee');
      expect(updated.paymentMethod, isNull);
      expect(updated.notes, isNull);
      expect(ExpenseCategory.fromName('unknown_cat'), ExpenseCategory.other);
    });
  });

  group('ExpenseStorage persistence', () {
    test('seeds 3 Indonesian expenses on first launch only', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final storage = ExpenseStorage();

      final initial = await storage.loadExpenses();
      expect(initial, hasLength(3));
      expect(initial.map((e) => e.vendorName), contains('Kopi Kenangan'));

      // Deleting all expenses persists an empty list and does NOT re-seed.
      await storage.saveExpenses(<Expense>[]);
      final reloaded = await storage.loadExpenses();
      expect(reloaded, isEmpty);
    });

    test('persists saved expenses across storage instances', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final firstStorage = ExpenseStorage();
      final customExpense = Expense(
        id: 'exp-custom',
        vendorName: 'Alfamart',
        total: 52500,
        documentDate: DateTime(2026, 12, 22, 9, 15),
        category: ExpenseCategory.groceries,
        paymentMethod: 'Cash',
      );

      await firstStorage.saveExpenses(<Expense>[customExpense]);

      final secondStorage = ExpenseStorage();
      final loaded = await secondStorage.loadExpenses();
      expect(loaded, hasLength(1));
      expect(loaded.first, equals(customExpense));
    });
  });

  group('ExpenseController state & calculations', () {
    test('calculates monthly totals, sorts descending, and persists CRUD',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final controller = ExpenseController(storage: ExpenseStorage());
      await controller.load();

      // Seeded total: 42,000 + 340,000 + 68,000 = 450,000
      expect(controller.expenses, hasLength(3));
      expect(controller.currentMonthTotal, 450000);
      expect(controller.currentMonthCount, 3);

      final now = DateTime.now();
      final newExpense = Expense(
        id: 'exp-new',
        vendorName: 'Bluebird Taxi',
        total: 125000,
        documentDate: DateTime(now.year, now.month, now.day, 20, 0),
        category: ExpenseCategory.transport,
        paymentMethod: 'QRIS',
      );

      await controller.addExpense(newExpense);
      expect(controller.expenses, hasLength(4));
      expect(controller.currentMonthTotal, 575000);
      expect(controller.currentMonthCount, 4);

      // Add an expense from a previous month; should not affect current month.
      final lastMonth = DateTime(now.year, now.month - 1, 15);
      await controller.addExpense(
        Expense(
          id: 'exp-prev',
          vendorName: 'PLN',
          total: 250000,
          documentDate: lastMonth,
          category: ExpenseCategory.bills,
        ),
      );
      expect(controller.expenses, hasLength(5));
      expect(controller.currentMonthTotal, 575000);
      expect(controller.totalForMonth(lastMonth), 250000);

      // Update and delete
      await controller.updateExpense(newExpense.copyWith(total: 100000));
      expect(controller.currentMonthTotal, 550000);

      await controller.deleteExpense('exp-new');
      expect(controller.currentMonthTotal, 450000);
      expect(controller.currentMonthCount, 3);
    });
  });

  group('DashboardScreen & AddExpenseSheet widget tests', () {
    testWidgets('displays summary, seeded transactions, and adds new expense',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final controller = ExpenseController(storage: ExpenseStorage());
      await controller.load();

      await tester.pumpWidget(
        CupertinoApp(
          localizationsDelegates: GlobalCupertinoLocalizations.delegates,
          supportedLocales: const <Locale>[
            Locale('en', 'US'),
            Locale('id', 'ID'),
          ],
          home: DashboardScreen(controller: controller),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Expenses'), findsOneWidget);
      expect(find.text(CurrencyFormatter.format(450000)), findsOneWidget);
      expect(find.text('Kopi Kenangan'), findsOneWidget);

      // Open AddExpenseSheet
      await tester.tap(find.byIcon(CupertinoIcons.add_circled_solid));
      await tester.pumpAndSettle();

      expect(find.text('New Expense'), findsOneWidget);

      // Trigger inline validation when empty
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(
        find.text('Please enter a vendor or merchant name.'),
        findsOneWidget,
      );
      expect(
        find.text('Please enter an amount greater than 0.'),
        findsOneWidget,
      );

      // Fill merchant and amount
      await tester.enterText(
        find.widgetWithText(CupertinoTextField, 'e.g. Kopi Kenangan'),
        'Fore Coffee',
      );
      await tester.enterText(
        find.widgetWithText(CupertinoTextField, '0'),
        '35000',
      );
      await tester.tap(find.text('QRIS'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.text('Fore Coffee'), findsOneWidget);
      expect(find.text(CurrencyFormatter.format(485000)), findsOneWidget);
    });

    testWidgets('shows clean empty state when no expenses exist',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        ExpenseStorage.storageKey: '[]',
      });
      final controller = ExpenseController(storage: ExpenseStorage());
      await controller.load();

      await tester.pumpWidget(
        CupertinoApp(
          localizationsDelegates: GlobalCupertinoLocalizations.delegates,
          supportedLocales: const <Locale>[
            Locale('en', 'US'),
            Locale('id', 'ID'),
          ],
          home: DashboardScreen(controller: controller),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('No Expenses Yet'), findsOneWidget);
      expect(find.text('Scan Receipt'), findsOneWidget);
      expect(find.text('Add Manually'), findsOneWidget);
    });
  });
}
