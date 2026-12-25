import 'dart:convert';
import 'dart:typed_data';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:portfolio_ios/models/expense.dart';
import 'package:portfolio_ios/models/extraction_result.dart';
import 'package:portfolio_ios/screens/dashboard_screen.dart';
import 'package:portfolio_ios/screens/home_tabs_screen.dart';
import 'package:portfolio_ios/screens/review_extraction_screen.dart';
import 'package:portfolio_ios/services/api_settings_storage.dart';
import 'package:portfolio_ios/services/expense_storage.dart';
import 'package:portfolio_ios/services/invoice_extractor_service.dart';
import 'package:portfolio_ios/state/expense_controller.dart';
import 'package:portfolio_ios/widgets/currency_formatter.dart';

void main() {
  group('ExtractionResult JSON parsing', () {
    test('parses DocRecord compact=true with extracted, abstained, absent, and line_items',
        () {
      final payload = <String, dynamic>{
        'doc_id': 'upload-abc123',
        'status': 'ok',
        'error': null,
        'repairs': 1,
        'cost_usd': '0.0025',
        'latency_ms': 4120.5,
        'cache_hit': false,
        'validated': <String, dynamic>{
          'vendor_name': <String, dynamic>{
            'value': 'Sate Khas Senayan',
            'confidence': 0.96,
            'status': 'extracted',
            'evidence': 'SATE KHAS SENAYAN - MENTENG',
            'page': 1,
            'reasons': <String>[],
          },
          'vendor_address': <String, dynamic>{
            'value': null,
            'confidence': 0.85,
            'status': 'absent',
            'evidence': null,
            'page': null,
            'reasons': <String>[],
          },
          'vendor_tax_id': <String, dynamic>{
            'value': null,
            'confidence': 0.9,
            'status': 'absent',
            'reasons': <String>[],
          },
          'buyer_name': <String, dynamic>{
            'value': null,
            'confidence': 0.9,
            'status': 'absent',
            'reasons': <String>[],
          },
          'document_number': <String, dynamic>{
            'value': 'TRX-991',
            'confidence': 0.93,
            'status': 'extracted',
            'evidence': 'No. TRX-991',
            'page': 1,
            'reasons': <String>[],
          },
          'document_date': <String, dynamic>{
            'value': '2026-12-25',
            'confidence': 0.95,
            'status': 'extracted',
            'evidence': '25/12/2026',
            'page': 1,
            'reasons': <String>[],
          },
          'due_date': <String, dynamic>{
            'value': null,
            'confidence': 0.99,
            'status': 'absent',
            'reasons': <String>[],
          },
          'currency': <String, dynamic>{
            'value': 'IDR',
            'confidence': 0.98,
            'status': 'extracted',
            'evidence': 'Rp 185.000',
            'page': 1,
            'reasons': <String>[],
          },
          'payment_method': <String, dynamic>{
            'value': 'QRIS',
            'confidence': 0.89,
            'status': 'extracted',
            'evidence': 'PAID BY QRIS',
            'page': 1,
            'reasons': <String>[],
          },
          'subtotal': <String, dynamic>{
            'value': '165000',
            'confidence': 0.94,
            'status': 'extracted',
            'evidence': 'SUBTOTAL 165.000',
            'page': 1,
            'reasons': <String>[],
          },
          'tax': <String, dynamic>{
            'value': 20000,
            'confidence': 0.92,
            'status': 'extracted',
            'evidence': 'PB1 20.000',
            'page': 1,
            'reasons': <String>[],
          },
          'discount': <String, dynamic>{
            'value': null,
            'confidence': 0.95,
            'status': 'absent',
            'reasons': <String>[],
          },
          'total': <String, dynamic>{
            'value': null,
            'confidence': 0.44,
            'status': 'abstained',
            'evidence': 'TOTAL 185.000?',
            'page': 1,
            'reasons': <String>['Blurred total digit near fold'],
          },
          'line_items': <Map<String, dynamic>>[
            <String, dynamic>{
              'description': 'Sate Ayam Ponorogo',
              'quantity': '2',
              'unit_price': '65000',
              'amount': '130000',
              'status': 'extracted',
              'confidence': 0.97,
              'evidence': '2 Sate Ayam 130.000',
              'page': 1,
              'reasons': <String>[],
              'flagged_cells': <String>[],
            },
            <String, dynamic>{
              'description': 'Service Promo Fee',
              'quantity': 1,
              'unit_price': 5000,
              'amount': 5000,
              'status': 'abstained',
              'confidence': 0.40,
              'evidence': 'PROMO FEE 5.000',
              'page': 1,
              'reasons': <String>['Unclear promo surcharge'],
              'flagged_cells': <String>['amount'],
            },
          ],
        },
      };

      final parsed = ExtractionResult.fromJson(payload);

      expect(parsed.docId, 'upload-abc123');
      expect(parsed.costUsd, 0.0025);
      expect(parsed.latencyMs, 4120.5);

      expect(parsed.vendorName.status, ExtractionFieldStatus.extracted);
      expect(parsed.vendorName.value, 'Sate Khas Senayan');
      expect(parsed.vendorName.evidence, 'SATE KHAS SENAYAN - MENTENG');

      expect(parsed.total.status, ExtractionFieldStatus.abstained);
      expect(parsed.total.value, isNull);
      expect(parsed.total.reasons, contains('Blurred total digit near fold'));

      expect(parsed.dueDate.status, ExtractionFieldStatus.absent);
      expect(parsed.dueDate.value, isNull);

      expect(parsed.subtotal.value, 165000);
      expect(parsed.tax.value, 20000);
      expect(parsed.documentDate.value, DateTime(2026, 12, 25));

      expect(parsed.lineItems, hasLength(2));
      expect(parsed.lineItems.first.toExpenseLineItem().total, 130000);
      expect(parsed.lineItems.last.isAbstained, isTrue);
      expect(parsed.lineItems.last.flaggedCells, contains('amount'));
      expect(parsed.attentionCount, 2);
      expect(parsed.abstainedCount, 2);
    });

    test('demoSample provides realistic N2 review fixture', () {
      final demo = ExtractionResult.demoSample();
      expect(demo.isDemo, isTrue);
      expect(demo.vendorName.isExtracted, isTrue);
      expect(demo.total.isAbstained, isTrue);
      expect(demo.paymentMethod.isAbstained, isTrue);
      expect(demo.dueDate.isAbsent, isTrue);
      expect(demo.lineItems, hasLength(3));
      expect(demo.abstainedCount, greaterThanOrEqualTo(2));
    });
  });

  group('InvoiceExtractorService HTTP contract', () {
    test('sends multipart files to /extract?compact=true with bearer token',
        () async {
      late Uri capturedUri;
      late String? capturedAuth;

      final mockClient = MockClient((request) async {
        capturedUri = request.url;
        capturedAuth = request.headers['Authorization'];
        return http.Response(
          jsonEncode(<String, dynamic>{
            'doc_id': 'test-doc',
            'status': 'ok',
            'validated': <String, dynamic>{
              'vendor_name': <String, dynamic>{
                'value': 'Kopi Tuku',
                'confidence': 0.99,
                'status': 'extracted',
                'evidence': 'TOKO KOPI TUKU',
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
                'value': '2026-12-25',
                'confidence': 0.95,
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
                'confidence': 0.94,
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
                'value': '28000',
                'confidence': 0.98,
                'status': 'extracted',
              },
              'line_items': <dynamic>[],
            },
          }),
          200,
        );
      });

      final service = InvoiceExtractorService(client: mockClient);
      final result = await service.extractInvoice(
        bytes: Uint8List.fromList(<int>[1, 2, 3]),
        filename: 'tuku.jpg',
        settings: const ApiSettings(
          baseUrl: 'http://localhost:8000/',
          bearerToken: 'secret-123',
        ),
      );

      expect(capturedUri.toString(), 'http://localhost:8000/extract?compact=true');
      expect(capturedAuth, 'Bearer secret-123');
      expect(result.vendorName.value, 'Kopi Tuku');
      expect(result.total.value, 28000);
    });

    test('maps 401 unauthorized server error JSON cleanly', () async {
      final mockClient = MockClient((_) async {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'error': <String, dynamic>{
              'code': 'unauthorized',
              'message': "send the API token as 'Authorization: Bearer <token>'",
            },
          }),
          401,
        );
      });

      final service = InvoiceExtractorService(client: mockClient);
      expect(
        () => service.checkHealth(const ApiSettings()),
        throwsA(
          isA<InvoiceExtractionException>()
              .having((e) => e.statusCode, 'statusCode', 401)
              .having((e) => e.code, 'code', 'unauthorized'),
        ),
      );
    });
  });

  group('Search, category filtering, and Insights analytics', () {
    test('filters by search query (vendor or notes) and category', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final controller = ExpenseController(storage: ExpenseStorage());
      await controller.load();

      // Seeded: Kopi Kenangan (food), Grand Lucky Superstore (groceries), Gojek Ride (transport)
      expect(controller.filteredExpenses(query: 'kopi'), hasLength(1));
      expect(controller.filteredExpenses(query: 'scbd'), hasLength(1));
      expect(
        controller.filteredExpenses(category: ExpenseCategory.groceries),
        hasLength(1),
      );
      expect(
        controller.filteredExpenses(
          query: 'kopi',
          category: ExpenseCategory.transport,
        ),
        isEmpty,
      );
    });

    test('computes sorted Insights category breakdown, averages, and AI counts',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        ExpenseStorage.storageKey: '[]',
      });
      final controller = ExpenseController(storage: ExpenseStorage());
      await controller.load();

      final month = DateTime(2026, 12, 15);
      await controller.addExpense(
        Expense(
          id: '1',
          vendorName: 'Bakmi GM',
          total: 150000,
          documentDate: month,
          category: ExpenseCategory.food,
          isAiExtracted: true,
        ),
      );
      await controller.addExpense(
        Expense(
          id: '2',
          vendorName: 'Grand Lucky',
          total: 300000,
          documentDate: month,
          category: ExpenseCategory.groceries,
          isAiExtracted: false,
        ),
      );
      await controller.addExpense(
        Expense(
          id: '3',
          vendorName: 'Kopi Kenangan',
          total: 50000,
          documentDate: month,
          category: ExpenseCategory.food,
          isAiExtracted: true,
        ),
      );

      final breakdown = controller.categoryBreakdownForMonth(month);
      expect(breakdown, hasLength(2));
      expect(breakdown.first.category, ExpenseCategory.groceries);
      expect(breakdown.first.total, 300000);
      expect(breakdown.first.percentage, closeTo(0.60, 0.001));
      expect(breakdown.last.category, ExpenseCategory.food);
      expect(breakdown.last.total, 200000);
      expect(breakdown.last.count, 2);
      expect(breakdown.last.percentage, closeTo(0.40, 0.001));

      expect(controller.averageForMonth(month), closeTo(166666.67, 0.01));
      expect(controller.aiExtractedCountForMonth(month), 2);
      expect(controller.manualCountForMonth(month), 1);
      expect(controller.topCategoryForMonth(month), ExpenseCategory.groceries);
    });
  });

  group('ReviewExtractionScreen & HomeTabsScreen widget tests', () {
    testWidgets(
        'Demo scan opens N2 Review UI, flags abstained fields, deletes spurious line item, and saves AI expense',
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

      // Open Scan Receipt sheet -> Demo
      await tester.tap(find.text('Scan Receipt'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Try Sample AI Receipt (Demo)'));
      await tester.pumpAndSettle();

      expect(find.byType(ReviewExtractionScreen), findsOneWidget);
      expect(find.text('Review Extraction'), findsOneWidget);
      expect(find.textContaining('Needs Review'), findsWidgets);
      expect(
        find.textContaining('Evidence: "BAKMI GM - SENOPATI JAKARTA"'),
        findsOneWidget,
      );
      expect(
        find.text('Member Promo Voucher Fee (Remove if N/A)'),
        findsOneWidget,
      );

      // Delete the spurious 3rd line item
      await tester.ensureVisible(
        find.byIcon(CupertinoIcons.minus_circle_fill).last,
      );
      await tester.tap(find.byIcon(CupertinoIcons.minus_circle_fill).last);
      await tester.pumpAndSettle();

      expect(
        find.text('Member Promo Voucher Fee (Remove if N/A)'),
        findsNothing,
      );

      // Enter the abstained Total Amount so validation passes
      await tester.ensureVisible(
        find.widgetWithText(CupertinoTextField, '0'),
      );
      await tester.enterText(
        find.widgetWithText(CupertinoTextField, '0'),
        '148500',
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.text('Bakmi GM Senopati'), findsOneWidget);
      expect(find.text('AI'), findsOneWidget);
      expect(controller.expenses.single.isAiExtracted, isTrue);
      expect(controller.expenses.single.lineItems, hasLength(2));
      expect(
        find.text(CurrencyFormatter.format(148500)),
        findsAtLeastNWidgets(1),
      );
    });

    testWidgets('HomeTabsScreen filters expenses and switches to Insights tab',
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
          home: HomeTabsScreen(controller: controller),
        ),
      );
      await tester.pumpAndSettle();

      // Search filters transactions
      await tester.enterText(find.byType(CupertinoSearchTextField), 'Grand');
      await tester.pumpAndSettle();
      expect(find.text('Grand Lucky Superstore'), findsOneWidget);
      expect(find.text('Kopi Kenangan'), findsNothing);

      // Switch to Insights tab
      await tester.tap(find.text('Insights'));
      await tester.pumpAndSettle();

      expect(find.text('SPENDING BY CATEGORY'), findsOneWidget);
      expect(find.text('AVG / TX'), findsOneWidget);
      expect(find.text('AI VS MANUAL'), findsOneWidget);
    });
  });
}
