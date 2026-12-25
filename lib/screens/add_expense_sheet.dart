import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

import '../models/expense.dart';
import '../state/expense_controller.dart';
import '../widgets/currency_formatter.dart';

class AddExpenseSheet extends StatefulWidget {
  const AddExpenseSheet({
    super.key,
    required this.controller,
    this.existingExpense,
  });

  final ExpenseController controller;
  final Expense? existingExpense;

  @override
  State<AddExpenseSheet> createState() => _AddExpenseSheetState();
}

class _AddExpenseSheetState extends State<AddExpenseSheet> {
  static const List<String> _paymentMethods = <String>[
    'QRIS',
    'Cash',
    'Debit',
    'Credit',
  ];

  late final TextEditingController _vendorController;
  late final TextEditingController _amountController;
  late final TextEditingController _notesController;

  late ExpenseCategory _selectedCategory;
  late DateTime _selectedDate;
  String? _selectedPaymentMethod;

  String? _vendorError;
  String? _amountError;
  bool _isSaving = false;

  bool get _isEditing => widget.existingExpense != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingExpense;
    _vendorController = TextEditingController(text: existing?.vendorName ?? '');
    _amountController = TextEditingController(
      text: existing != null ? _formatInitialAmount(existing.total) : '',
    );
    _notesController = TextEditingController(text: existing?.notes ?? '');
    _selectedCategory = existing?.category ?? ExpenseCategory.food;
    _selectedDate = existing?.documentDate ?? DateTime.now();
    _selectedPaymentMethod = existing?.paymentMethod;
  }

  String _formatInitialAmount(double amount) {
    return CurrencyFormatter.formatEditableAmount(
      amount,
      currency: widget.existingExpense?.currency ?? 'IDR',
    );
  }

  @override
  void dispose() {
    _vendorController.dispose();
    _amountController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  double? _parseAmount(String raw) {
    return CurrencyFormatter.parseEditableAmount(
      raw,
      currency: widget.existingExpense?.currency ?? 'IDR',
    );
  }

  bool _validate() {
    final vendor = _vendorController.text.trim();
    final parsedAmount = _parseAmount(_amountController.text);

    String? nextVendorError;
    String? nextAmountError;

    if (vendor.isEmpty) {
      nextVendorError = 'Please enter a vendor or merchant name.';
    }
    if (parsedAmount == null || parsedAmount <= 0) {
      nextAmountError = 'Please enter an amount greater than 0.';
    }

    setState(() {
      _vendorError = nextVendorError;
      _amountError = nextAmountError;
    });

    return nextVendorError == null && nextAmountError == null;
  }

  Future<void> _save() async {
    if (_isSaving || !_validate()) return;

    setState(() {
      _isSaving = true;
    });

    final vendor = _vendorController.text.trim();
    final amount = _parseAmount(_amountController.text)!;
    final notes = _notesController.text.trim();
    final existing = widget.existingExpense;

    final expense = existing != null
        ? existing.copyWith(
            vendorName: vendor,
            total: amount,
            documentDate: _selectedDate,
            category: _selectedCategory,
            paymentMethod: _selectedPaymentMethod,
            clearPaymentMethod: _selectedPaymentMethod == null,
            notes: notes.isEmpty ? null : notes,
            clearNotes: notes.isEmpty,
          )
        : Expense(
            id: 'exp-${DateTime.now().microsecondsSinceEpoch}',
            vendorName: vendor,
            total: amount,
            currency: 'IDR',
            documentDate: _selectedDate,
            category: _selectedCategory,
            paymentMethod: _selectedPaymentMethod,
            notes: notes.isEmpty ? null : notes,
          );

    if (_isEditing) {
      await widget.controller.updateExpense(expense);
    } else {
      await widget.controller.addExpense(expense);
    }

    if (mounted) {
      Navigator.of(context).pop(true);
    }
  }

  Future<void> _confirmAndDelete() async {
    final existing = widget.existingExpense;
    if (existing == null) return;

    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (dialogContext) => CupertinoAlertDialog(
        title: const Text('Delete Expense'),
        content: Text(
          'Remove "${existing.vendorName}" (${CurrencyFormatter.format(existing.total, currency: existing.currency)})?',
        ),
        actions: <CupertinoDialogAction>[
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      await widget.controller.deleteExpense(existing.id);
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    }
  }

  Future<void> _showCategoryPicker() async {
    var tempIndex = ExpenseCategory.values.indexOf(_selectedCategory);
    if (tempIndex < 0) tempIndex = 0;

    await showCupertinoModalPopup<void>(
      context: context,
      builder: (popupContext) {
        return Container(
          height: 290,
          color: CupertinoColors.systemBackground.resolveFrom(popupContext),
          child: SafeArea(
            top: false,
            child: Column(
              children: <Widget>[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color:
                            CupertinoColors.separator.resolveFrom(popupContext),
                        width: 0.5,
                      ),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      CupertinoButton(
                        onPressed: () => Navigator.of(popupContext).pop(),
                        child: const Text('Cancel'),
                      ),
                      const Text(
                        'Category',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      CupertinoButton(
                        onPressed: () {
                          setState(() {
                            _selectedCategory =
                                ExpenseCategory.values[tempIndex];
                          });
                          Navigator.of(popupContext).pop();
                        },
                        child: const Text(
                          'Done',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: CupertinoPicker(
                    scrollController: FixedExtentScrollController(
                      initialItem: tempIndex,
                    ),
                    itemExtent: 42,
                    onSelectedItemChanged: (index) {
                      tempIndex = index;
                    },
                    children: ExpenseCategory.values.map((cat) {
                      return Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          Icon(cat.icon, color: cat.color, size: 18),
                          const SizedBox(width: 8),
                          Text(cat.label),
                        ],
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _showDatePicker() async {
    var tempDate = _selectedDate;
    final now = DateTime.now();
    final maxDate = DateTime(now.year + 1, 12, 31);

    await showCupertinoModalPopup<void>(
      context: context,
      builder: (popupContext) {
        return Container(
          height: 300,
          color: CupertinoColors.systemBackground.resolveFrom(popupContext),
          child: SafeArea(
            top: false,
            child: Column(
              children: <Widget>[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color:
                            CupertinoColors.separator.resolveFrom(popupContext),
                        width: 0.5,
                      ),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      CupertinoButton(
                        onPressed: () => Navigator.of(popupContext).pop(),
                        child: const Text('Cancel'),
                      ),
                      const Text(
                        'Date',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      CupertinoButton(
                        onPressed: () {
                          setState(() {
                            _selectedDate = tempDate;
                          });
                          Navigator.of(popupContext).pop();
                        },
                        child: const Text(
                          'Done',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: CupertinoDatePicker(
                    mode: CupertinoDatePickerMode.date,
                    initialDateTime: _selectedDate,
                    minimumDate: DateTime(2020, 1, 1),
                    maximumDate: maxDate,
                    onDateTimeChanged: (date) {
                      tempDate = DateTime(
                        date.year,
                        date.month,
                        date.day,
                        _selectedDate.hour,
                        _selectedDate.minute,
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildValidationError(String message) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, left: 4),
      child: Text(
        message,
        style: const TextStyle(
          color: CupertinoColors.destructiveRed,
          fontSize: 13,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final groupedBg =
        CupertinoColors.systemGroupedBackground.resolveFrom(context);
    final secondaryBg =
        CupertinoColors.secondarySystemGroupedBackground.resolveFrom(context);
    final secondaryLabel =
        CupertinoColors.secondaryLabel.resolveFrom(context);

    return CupertinoPageScaffold(
      backgroundColor: groupedBg,
      navigationBar: CupertinoNavigationBar(
        leading: CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        middle: Text(_isEditing ? 'Edit Expense' : 'New Expense'),
        trailing: CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: _isSaving ? null : _save,
          child: _isSaving
              ? const CupertinoActivityIndicator()
              : const Text(
                  'Save',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
        ),
      ),
      child: SafeArea(
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.only(bottom: 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              CupertinoListSection.insetGrouped(
                header: const Text('DETAILS'),
                footer: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    if (_vendorError != null)
                      _buildValidationError(_vendorError!),
                    if (_amountError != null)
                      _buildValidationError(_amountError!),
                  ],
                ),
                children: <Widget>[
                  CupertinoFormRow(
                    prefix: const Text('Merchant'),
                    child: CupertinoTextField.borderless(
                      controller: _vendorController,
                      placeholder: 'e.g. Kopi Kenangan',
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      textAlign: TextAlign.end,
                      onChanged: (_) {
                        if (_vendorError != null) {
                          setState(() => _vendorError = null);
                        }
                      },
                    ),
                  ),
                  CupertinoFormRow(
                    prefix: const Text('Amount (Rp)'),
                    child: CupertinoTextField.borderless(
                      controller: _amountController,
                      placeholder: '0',
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: <TextInputFormatter>[
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                      ],
                      textInputAction: TextInputAction.done,
                      textAlign: TextAlign.end,
                      onChanged: (_) {
                        if (_amountError != null) {
                          setState(() => _amountError = null);
                        }
                      },
                    ),
                  ),
                ],
              ),
              CupertinoListSection.insetGrouped(
                header: const Text('CLASSIFICATION'),
                children: <Widget>[
                  CupertinoListTile.notched(
                    onTap: _showCategoryPicker,
                    title: const Text('Category'),
                    leading: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: _selectedCategory.color.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        _selectedCategory.icon,
                        color: _selectedCategory.color,
                        size: 16,
                      ),
                    ),
                    additionalInfo: Text(_selectedCategory.label),
                    trailing: const CupertinoListTileChevron(),
                  ),
                  CupertinoListTile.notched(
                    onTap: _showDatePicker,
                    title: const Text('Date'),
                    leading: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: CupertinoColors.systemIndigo
                            .withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        CupertinoIcons.calendar,
                        color: CupertinoColors.systemIndigo,
                        size: 16,
                      ),
                    ),
                    additionalInfo:
                        Text(CurrencyFormatter.formatDate(_selectedDate)),
                    trailing: const CupertinoListTileChevron(),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
                child: Text(
                  'PAYMENT METHOD (OPTIONAL)',
                  style: TextStyle(
                    fontSize: 13,
                    color: secondaryLabel,
                    letterSpacing: -0.08,
                  ),
                ),
              ),
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 20),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: secondaryBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _paymentMethods.map((method) {
                    final isSelected = _selectedPaymentMethod == method;
                    return GestureDetector(
                      onTap: () {
                        setState(() {
                          _selectedPaymentMethod = isSelected ? null : method;
                        });
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? CupertinoColors.activeBlue
                              : CupertinoColors.tertiarySystemFill
                                  .resolveFrom(context),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          method,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: isSelected
                                ? CupertinoColors.white
                                : CupertinoColors.label.resolveFrom(context),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
              CupertinoListSection.insetGrouped(
                header: const Text('NOTES'),
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: CupertinoTextField.borderless(
                      controller: _notesController,
                      placeholder: 'Optional memo or receipt note',
                      maxLines: 3,
                      minLines: 2,
                      textCapitalization: TextCapitalization.sentences,
                    ),
                  ),
                ],
              ),
              if (_isEditing)
                CupertinoListSection.insetGrouped(
                  children: <Widget>[
                    CupertinoListTile(
                      onTap: _confirmAndDelete,
                      title: const Center(
                        child: Text(
                          'Delete Expense',
                          style: TextStyle(
                            color: CupertinoColors.destructiveRed,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
