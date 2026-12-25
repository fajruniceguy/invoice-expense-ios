import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:device_preview_plus/device_preview_plus.dart';
import 'package:flutter/foundation.dart';

import 'screens/home_tabs_screen.dart';
import 'services/api_settings_storage.dart';
import 'services/expense_storage.dart';
import 'services/invoice_extractor_service.dart';
import 'state/expense_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final controller = ExpenseController(storage: ExpenseStorage());
  await controller.load();

  runApp(
    DevicePreview(
      enabled: !kReleaseMode,
      builder: (context) => ExpenseTrackerApp(controller: controller),
    ),
  );
}

class ExpenseTrackerApp extends StatelessWidget {
  ExpenseTrackerApp({
    super.key,
    required this.controller,
    ApiSettingsStorage? settingsStorage,
    InvoiceExtractorService? extractorService,
  })  : settingsStorage = settingsStorage ?? ApiSettingsStorage(),
        extractorService = extractorService ?? InvoiceExtractorService();

  final ExpenseController controller;
  final ApiSettingsStorage settingsStorage;
  final InvoiceExtractorService extractorService;

  @override
  Widget build(BuildContext context) {
    return CupertinoApp(
      debugShowCheckedModeBanner: false,
      locale: DevicePreview.locale(context),
      builder: DevicePreview.appBuilder,
      title: 'Expense Tracker',
      localizationsDelegates: GlobalCupertinoLocalizations.delegates,
      supportedLocales: const <Locale>[
        Locale('en', 'US'),
        Locale('id', 'ID'),
      ],
      theme: const CupertinoThemeData(
        primaryColor: CupertinoColors.activeBlue,
      ),
      home: HomeTabsScreen(
        controller: controller,
        settingsStorage: settingsStorage,
        extractorService: extractorService,
      ),
    );
  }
}
