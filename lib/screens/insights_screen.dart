import 'package:cupertino_ui/cupertino_ui.dart';

import '../models/expense.dart';
import '../state/expense_controller.dart';
import '../widgets/currency_formatter.dart';
import '../widgets/summary_card.dart';

class InsightsScreen extends StatefulWidget {
  const InsightsScreen({
    super.key,
    required this.controller,
  });

  final ExpenseController controller;

  @override
  State<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends State<InsightsScreen> {
  late DateTime _selectedMonth;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedMonth = DateTime(now.year, now.month);
  }

  void _shiftMonth(int delta) {
    setState(() {
      _selectedMonth = DateTime(
        _selectedMonth.year,
        _selectedMonth.month + delta,
      );
    });
  }

  bool get _isCurrentOrFutureMonth {
    final now = DateTime.now();
    return _selectedMonth.year > now.year ||
        (_selectedMonth.year == now.year && _selectedMonth.month >= now.month);
  }

  @override
  Widget build(BuildContext context) {
    final groupedBg =
        CupertinoColors.systemGroupedBackground.resolveFrom(context);

    return CupertinoPageScaffold(
      backgroundColor: groupedBg,
      child: ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) {
          final monthExpenses =
              widget.controller.expensesForMonth(_selectedMonth);
          final totalSpend = widget.controller.totalForMonth(_selectedMonth);
          final averageSpend =
              widget.controller.averageForMonth(_selectedMonth);
          final aiCount =
              widget.controller.aiExtractedCountForMonth(_selectedMonth);
          final manualCount =
              widget.controller.manualCountForMonth(_selectedMonth);
          final breakdown =
              widget.controller.categoryBreakdownForMonth(_selectedMonth);
          final topCategory =
              widget.controller.topCategoryForMonth(_selectedMonth);

          return CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: <Widget>[
              const CupertinoSliverNavigationBar(
                largeTitle: Text('Insights'),
              ),
              SliverToBoxAdapter(
                child: _MonthSelectorBar(
                  month: _selectedMonth,
                  disableNext: _isCurrentOrFutureMonth,
                  onPrevious: () => _shiftMonth(-1),
                  onNext: () => _shiftMonth(1),
                ),
              ),
              SliverToBoxAdapter(
                child: SummaryCard(
                  month: _selectedMonth,
                  totalSpend: totalSpend,
                  transactionCount: monthExpenses.length,
                ),
              ),
              if (monthExpenses.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: _EmptyInsightsState(month: _selectedMonth),
                )
              else
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        _QuickStatsRow(
                          averageSpend: averageSpend,
                          aiCount: aiCount,
                          manualCount: manualCount,
                          topCategory: topCategory,
                        ),
                        const SizedBox(height: 20),
                        Padding(
                          padding: const EdgeInsets.only(left: 4, bottom: 8),
                          child: Text(
                            'SPENDING BY CATEGORY',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.6,
                              color: CupertinoColors.secondaryLabel
                                  .resolveFrom(context),
                            ),
                          ),
                        ),
                        _CategoryBreakdownCard(breakdown: breakdown),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _MonthSelectorBar extends StatelessWidget {
  const _MonthSelectorBar({
    required this.month,
    required this.disableNext,
    required this.onPrevious,
    required this.onNext,
  });

  final DateTime month;
  final bool disableNext;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final secondaryBg =
        CupertinoColors.secondarySystemGroupedBackground.resolveFrom(context);

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: secondaryBg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          CupertinoButton(
            padding: const EdgeInsets.all(8),
            minimumSize: Size.zero,
            onPressed: onPrevious,
            child: const Icon(CupertinoIcons.chevron_left, size: 18),
          ),
          Text(
            CurrencyFormatter.formatMonthYear(month),
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.2,
            ),
          ),
          CupertinoButton(
            padding: const EdgeInsets.all(8),
            minimumSize: Size.zero,
            onPressed: disableNext ? null : onNext,
            child: const Icon(CupertinoIcons.chevron_right, size: 18),
          ),
        ],
      ),
    );
  }
}

class _QuickStatsRow extends StatelessWidget {
  const _QuickStatsRow({
    required this.averageSpend,
    required this.aiCount,
    required this.manualCount,
    required this.topCategory,
  });

  final double averageSpend;
  final int aiCount;
  final int manualCount;
  final ExpenseCategory? topCategory;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(
          child: _StatMiniCard(
            label: 'AVG / TX',
            value: CurrencyFormatter.format(averageSpend),
            icon: CupertinoIcons.chart_bar,
            accent: CupertinoColors.activeBlue,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _StatMiniCard(
            label: 'AI VS MANUAL',
            value: '$aiCount AI · $manualCount Manual',
            icon: CupertinoIcons.sparkles,
            accent: CupertinoColors.systemIndigo,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _StatMiniCard(
            label: 'TOP CATEGORY',
            value: topCategory?.label ?? '—',
            icon: topCategory?.icon ?? CupertinoIcons.tag_fill,
            accent: topCategory?.color ?? CupertinoColors.systemGrey,
          ),
        ),
      ],
    );
  }
}

class _StatMiniCard extends StatelessWidget {
  const _StatMiniCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.accent,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final secondaryBg =
        CupertinoColors.secondarySystemGroupedBackground.resolveFrom(context);
    final secondaryLabel =
        CupertinoColors.secondaryLabel.resolveFrom(context);
    final resolvedAccent = CupertinoDynamicColor.resolve(accent, context);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: secondaryBg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(icon, size: 14, color: resolvedAccent),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.4,
                    color: secondaryLabel,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryBreakdownCard extends StatelessWidget {
  const _CategoryBreakdownCard({required this.breakdown});

  final List<CategorySpend> breakdown;

  @override
  Widget build(BuildContext context) {
    final secondaryBg =
        CupertinoColors.secondarySystemGroupedBackground.resolveFrom(context);
    final secondaryLabel =
        CupertinoColors.secondaryLabel.resolveFrom(context);
    final trackColor = CupertinoColors.tertiarySystemFill.resolveFrom(context);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: secondaryBg,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: List<Widget>.generate(breakdown.length, (index) {
          final item = breakdown[index];
          final percentText = '${(item.percentage * 100).round()}%';
          final txLabel = item.count == 1 ? '1 tx' : '${item.count} tx';
          final isLast = index == breakdown.length - 1;
          final resolvedCategoryColor =
              CupertinoDynamicColor.resolve(item.category.color, context);

          return Padding(
            padding: EdgeInsets.only(bottom: isLast ? 0 : 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: resolvedCategoryColor.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        item.category.icon,
                        size: 16,
                        color: resolvedCategoryColor,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            item.category.label,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            '$txLabel · $percentText of month',
                            style: TextStyle(
                              fontSize: 12,
                              color: secondaryLabel,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      CurrencyFormatter.format(item.total),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    height: 8,
                    color: trackColor,
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: item.percentage.clamp(0.03, 1.0),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 300),
                        decoration: BoxDecoration(
                          color: resolvedCategoryColor,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        }),
      ),
    );
  }
}

class _EmptyInsightsState extends StatelessWidget {
  const _EmptyInsightsState({required this.month});

  final DateTime month;

  @override
  Widget build(BuildContext context) {
    final secondaryLabel =
        CupertinoColors.secondaryLabel.resolveFrom(context);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: CupertinoColors.tertiarySystemFill.resolveFrom(context),
              shape: BoxShape.circle,
            ),
            child: Icon(
              CupertinoIcons.chart_pie,
              size: 30,
              color: secondaryLabel,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'No Spending in ${CurrencyFormatter.formatMonthYear(month)}',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Add or scan an expense for this month to see category breakdowns and AI vs manual insights.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, color: secondaryLabel),
          ),
        ],
      ),
    );
  }
}
