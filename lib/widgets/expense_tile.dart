import 'package:cupertino_ui/cupertino_ui.dart';

import '../models/expense.dart';
import 'currency_formatter.dart';

class ExpenseTile extends StatelessWidget {
  const ExpenseTile({
    super.key,
    required this.expense,
    required this.onTap,
    required this.onConfirmDelete,
  });

  final Expense expense;
  final VoidCallback onTap;
  final Future<bool> Function() onConfirmDelete;

  @override
  Widget build(BuildContext context) {
    final category = expense.category;
    final dateLabel = CurrencyFormatter.formatShortDate(expense.documentDate);
    final payment = expense.paymentMethod?.trim();
    final subtitleText = (payment != null && payment.isNotEmpty)
        ? '$dateLabel · $payment'
        : '$dateLabel · ${category.label}';

    return Dismissible(
      key: ValueKey<String>(expense.id),
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) => onConfirmDelete(),
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        color: CupertinoColors.destructiveRed,
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              CupertinoIcons.trash_fill,
              color: CupertinoColors.white,
              size: 18,
            ),
            SizedBox(width: 6),
            Text(
              'Delete',
              style: TextStyle(
                color: CupertinoColors.white,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
      child: CupertinoListTile.notched(
        onTap: onTap,
        leadingSize: 38,
        leading: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: category.color.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            category.icon,
            color: category.color,
            size: 20,
          ),
        ),
        title: Row(
          children: <Widget>[
            Flexible(
              child: Text(
                expense.vendorName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.2,
                ),
              ),
            ),
            if (expense.isAiExtracted) ...<Widget>[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: CupertinoColors.activeBlue.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  'AI',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: CupertinoColors.activeBlue,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
            ],
          ],
        ),
        subtitle: Text(
          subtitleText,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 13,
            color: CupertinoColors.secondaryLabel.resolveFrom(context),
          ),
        ),
        additionalInfo: Text(
          CurrencyFormatter.format(expense.total, currency: expense.currency),
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: CupertinoColors.label.resolveFrom(context),
            letterSpacing: -0.2,
          ),
        ),
        trailing: const CupertinoListTileChevron(),
      ),
    );
  }
}
