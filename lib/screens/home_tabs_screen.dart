import 'package:cupertino_ui/cupertino_ui.dart';

import '../services/api_settings_storage.dart';
import '../services/invoice_extractor_service.dart';
import '../state/expense_controller.dart';
import 'dashboard_screen.dart';
import 'insights_screen.dart';

class HomeTabsScreen extends StatelessWidget {
  HomeTabsScreen({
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
    return CupertinoTabScaffold(
      tabBar: CupertinoTabBar(
        items: const <BottomNavigationBarItem>[
          BottomNavigationBarItem(
            icon: Icon(CupertinoIcons.creditcard_fill),
            label: 'Expenses',
          ),
          BottomNavigationBarItem(
            icon: Icon(CupertinoIcons.chart_bar_alt_fill),
            label: 'Insights',
          ),
        ],
      ),
      tabBuilder: (context, index) {
        return CupertinoTabView(
          builder: (_) {
            if (index == 0) {
              return DashboardScreen(
                controller: controller,
                settingsStorage: settingsStorage,
                extractorService: extractorService,
              );
            }
            return InsightsScreen(controller: controller);
          },
        );
      },
    );
  }
}
