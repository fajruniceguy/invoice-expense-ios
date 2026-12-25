import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:portfolio_ios/models/expense.dart';
import 'package:portfolio_ios/models/extraction_result.dart';
import 'package:portfolio_ios/screens/home_tabs_screen.dart';
import 'package:portfolio_ios/screens/review_extraction_screen.dart';
import 'package:portfolio_ios/services/expense_storage.dart';
import 'package:portfolio_ios/state/expense_controller.dart';
import 'package:portfolio_ios/widgets/currency_formatter.dart';

void main() {
  group('Coffee & cafe category inference', () {
    test('infers ExpenseCategory.food across coffee/cafe keywords in vendor and line items',
        () {
      const keywords = <String>[
        'coffee',
        'kopi',
        'cafe',
        'caffe',
        'café',
        'latte',
        'espresso',
        'americano',
        'cappuccino',
        'mocha',
        'macchiato',
        'matcha',
        'tea',
        'teh',
        'boba',
        'bakery',
        'croissant',
        'pastry',
        'donut',
        'Starbucks Reserve',
        'Fore Coffee',
        'Toko Kopi Tuku',
        'Kopi Kenangan',
        'Janji Jiwa',
      ];

      for (final word in keywords) {
        expect(
          ExpenseCategory.inferFromText(vendorName: word),
          ExpenseCategory.food,
          reason: 'Expected vendor "$word" to infer ExpenseCategory.food',
        );
      }

      // Generic corporate vendor name should still infer food from line items.
      expect(
        ExpenseCategory.inferFromText(
          vendorName: 'PT Retail Nusantara Tbk',
          itemDescriptions: const <String>[
            'Iced Caramel Macchiato',
            'Butter Croissant',
          ],
        ),
        ExpenseCategory.food,
      );
    });
  });

  group('Evidence normalization & editable currency formatting', () {
    test('normalizes newlines and repeated whitespace into compact single-line quotes',
        () {
      expect(
        normalizeEvidence('BAKMI GM\r\n  SENOPATI   JAKARTA\n\nJL. RAYA'),
        'BAKMI GM · SENOPATI JAKARTA · JL. RAYA',
      );
      expect(
        normalizeEvidence('SUBTOTAL\t\t135.000'),
        'SUBTOTAL 135.000',
      );
      expect(normalizeEvidence('   \n  \r\n  '), isNull);
    });

    test('formats and parses editable IDR and non-IDR amounts cleanly', () {
      expect(
        CurrencyFormatter.formatEditableAmount(36000, currency: 'IDR'),
        '36.000',
      );
      expect(
        CurrencyFormatter.parseEditableAmount('36.000', currency: 'IDR'),
        36000,
      );
      expect(
        CurrencyFormatter.parseEditableAmount('1.250.000,50', currency: 'IDR'),
        1250000.5,
      );
      expect(
        CurrencyFormatter.parseEditableAmount('36000', currency: 'IDR'),
        36000,
      );
      expect(
        CurrencyFormatter.formatEditableAmount(1250.5, currency: 'USD'),
        '1,250.50',
      );
      expect(
        CurrencyFormatter.parseEditableAmount('1,250.50', currency: 'USD'),
        1250.5,
      );
    });
  });

  group('Confidence badge tier logic & ReviewExtractionScreen QA', () {
    test('classifies >=80% as high and <80% as low confidence needing attention',
        () {
      const highField = ExtractedField<double>(
        value: 36000,
        confidence: 0.80,
        status: ExtractionFieldStatus.extracted,
      );
      const lowField = ExtractedField<double>(
        value: 36000,
        confidence: 0.50,
        status: ExtractionFieldStatus.extracted,
      );
      const abstainedField = ExtractedField<double>(
        value: null,
        confidence: 0.30,
        status: ExtractionFieldStatus.abstained,
        reasons: <String>['Blurred digit'],
      );

      expect(highField.confidenceTier, ConfidenceTier.high);
      expect(highField.needsAttention, isFalse);

      expect(lowField.confidenceTier, ConfidenceTier.low);
      expect(lowField.isLowConfidenceExtracted, isTrue);
      expect(lowField.needsAttention, isTrue);

      expect(abstainedField.needsAttention, isTrue);
    });

    testWidgets(
        'renders amber warning icon for 50% extracted total, normalized evidence, Rp 36.000 formatting, and Dark Mode / 375pt without overflow',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(375, 667);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      SharedPreferences.setMockInitialValues(<String, Object>{
        ExpenseStorage.storageKey: '[]',
      });
      final controller = ExpenseController(storage: ExpenseStorage());
      await controller.load();

      final extraction = ExtractionResult.fromJson(<String, dynamic>{
        'doc_id': 'qa-cafe-receipt',
        'status': 'ok',
        'validated': <String, dynamic>{
          'vendor_name': <String, dynamic>{
            'value': 'Caffè Artisan',
            'confidence': 0.92,
            'status': 'extracted',
            'evidence': 'CAFFE ARTISAN\n  KEMANG RAYA',
          },
          'vendor_address': <String, dynamic>{
            'value': null,
            'confidence': 0.9,
            'status': 'absent',
          },
          'vendor_tax_id': <String, dynamic>{
            'value': null,
            'confidence': 0.9,
            'status': 'absent',
          },
          'buyer_name': <String, dynamic>{
            'value': null,
            'confidence': 0.9,
            'status': 'absent',
          },
          'document_number': <String, dynamic>{
            'value': null,
            'confidence': 0.9,
            'status': 'absent',
          },
          'document_date': <String, dynamic>{
            'value': '2026-12-26',
            'confidence': 0.90,
            'status': 'extracted',
          },
          'due_date': <String, dynamic>{
            'value': null,
            'confidence': 0.9,
            'status': 'absent',
          },
          'currency': <String, dynamic>{
            'value': 'IDR',
            'confidence': 0.99,
            'status': 'extracted',
          },
          'payment_method': <String, dynamic>{
            'value': 'QRIS',
            'confidence': 0.85,
            'status': 'extracted',
          },
          'subtotal': <String, dynamic>{
            'value': null,
            'confidence': 0.9,
            'status': 'absent',
          },
          'tax': <String, dynamic>{
            'value': null,
            'confidence': 0.9,
            'status': 'absent',
          },
          'discount': <String, dynamic>{
            'value': null,
            'confidence': 0.9,
            'status': 'absent',
          },
          'total': <String, dynamic>{
            'value': '36000',
            'confidence': 0.50,
            'status': 'extracted',
            'evidence': 'TOTAL\r\n   Rp 36.000',
          },
          'line_items': <Map<String, dynamic>>[
            <String, dynamic>{
              'description': 'Oat Latte',
              'quantity': '1',
              'unit_price': '36000',
              'amount': '36000',
              'status': 'extracted',
              'confidence': 0.95,
              'evidence': '1x Oat Latte\n36.000',
            },
          ],
        },
      });

      await tester.pumpWidget(
        CupertinoApp(
          theme: const CupertinoThemeData(
            brightness: Brightness.dark,
            primaryColor: CupertinoColors.activeBlue,
          ),
          localizationsDelegates: GlobalCupertinoLocalizations.delegates,
          supportedLocales: const <Locale>[
            Locale('en', 'US'),
            Locale('id', 'ID'),
          ],
          home: ReviewExtractionScreen(
            extraction: extraction,
            controller: controller,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Low-confidence 50% total shows warning triangle (not checkmark)
      expect(find.text('50%'), findsOneWidget);
      expect(
        find.byIcon(CupertinoIcons.exclamationmark_triangle_fill),
        findsOneWidget,
      );
      expect(
        find.textContaining('Low extraction confidence (50%)'),
        findsOneWidget,
      );

      // Multi-line evidence normalized onto compact single line
      expect(
        find.text('Evidence: "CAFFE ARTISAN · KEMANG RAYA"'),
        findsOneWidget,
      );
      expect(
        find.text('Evidence: "TOTAL · Rp 36.000"'),
        findsOneWidget,
      );

      // Category inferred as Food & Dining for Caffè Artisan / Oat Latte
      expect(find.text('Food & Dining'), findsOneWidget);

      // Editable total formatted as 36.000 alongside Rp symbol and saves as 36000.0
      expect(find.text('36.000'), findsOneWidget);
      expect(find.text('Rp'), findsOneWidget);

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(controller.expenses, hasLength(1));
      expect(controller.expenses.single.total, 36000);
      expect(controller.expenses.single.category, ExpenseCategory.food);
    });

    testWidgets('HomeTabsScreen renders cleanly in Dark Mode on 375pt iPhone SE',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(375, 667);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      SharedPreferences.setMockInitialValues(<String, Object>{});
      final controller = ExpenseController(storage: ExpenseStorage());
      await controller.load();

      await tester.pumpWidget(
        CupertinoApp(
          theme: const CupertinoThemeData(
            brightness: Brightness.dark,
            primaryColor: CupertinoColors.activeBlue,
          ),
          localizationsDelegates: GlobalCupertinoLocalizations.delegates,
          supportedLocales: const <Locale>[
            Locale('en', 'US'),
            Locale('id', 'ID'),
          ],
          home: HomeTabsScreen(controller: controller),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Expenses'), findsWidgets);
      await tester.tap(find.text('Insights'));
      await tester.pumpAndSettle();
      expect(find.text('SPENDING BY CATEGORY'), findsOneWidget);
    });
  });
}
