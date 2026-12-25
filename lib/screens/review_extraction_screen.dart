import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

import '../models/expense.dart';
import '../models/extraction_result.dart';
import '../state/expense_controller.dart';
import '../widgets/currency_formatter.dart';

class ReviewExtractionScreen extends StatefulWidget {
  const ReviewExtractionScreen({
    super.key,
    required this.extraction,
    required this.controller,
    this.imageBytes,
  });

  final ExtractionResult extraction;
  final ExpenseController controller;
  final Uint8List? imageBytes;

  @override
  State<ReviewExtractionScreen> createState() => _ReviewExtractionScreenState();
}

class _ReviewExtractionScreenState extends State<ReviewExtractionScreen> {
  static const List<String> _paymentMethods = <String>[
    'QRIS',
    'Cash',
    'Debit',
    'Credit',
  ];

  static const List<String> _currencies = <String>[
    'IDR',
    'USD',
    'SGD',
    'EUR',
  ];

  late final TextEditingController _vendorController;
  late final TextEditingController _totalController;
  late final TextEditingController _notesController;

  late String _selectedCurrency;
  late DateTime _selectedDate;
  late ExpenseCategory _selectedCategory;
  String? _selectedPaymentMethod;
  late List<ExtractedLineItem> _lineItems;

  bool _showDocumentDetails = false;
  bool _isSaving = false;
  String? _vendorError;
  String? _totalError;

  @override
  void initState() {
    super.initState();
    final ext = widget.extraction;

    final rawCurrency = (ext.currency.value ?? 'IDR').toUpperCase();
    _selectedCurrency =
        _currencies.contains(rawCurrency) ? rawCurrency : 'IDR';

    _vendorController = TextEditingController(
      text: ext.vendorName.value ?? '',
    );
    _totalController = TextEditingController(
      text: _formatNumberInput(ext.total.value),
    );
    _notesController = TextEditingController();

    _selectedDate = ext.documentDate.value ?? DateTime.now();

    _lineItems = List<ExtractedLineItem>.from(ext.lineItems);
    _selectedCategory = ExpenseCategory.inferFromText(
      vendorName: ext.vendorName.value,
      itemDescriptions: _lineItems
          .map((item) => item.description)
          .whereType<String>(),
    );
    _selectedPaymentMethod = _normalizePaymentMethod(ext.paymentMethod.value);
  }

  String _formatNumberInput(double? value) {
    if (value == null) return '';
    return CurrencyFormatter.formatEditableAmount(
      value,
      currency: _selectedCurrency,
    );
  }

  String? _normalizePaymentMethod(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final lower = raw.trim().toLowerCase();
    for (final option in _paymentMethods) {
      if (lower == option.toLowerCase() || lower.contains(option.toLowerCase())) {
        return option;
      }
    }
    return raw.trim();
  }

  @override
  void dispose() {
    _vendorController.dispose();
    _totalController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  double? _parseAmount(String raw) {
    return CurrencyFormatter.parseEditableAmount(
      raw,
      currency: _selectedCurrency,
    );
  }

  bool _validate() {
    final vendor = _vendorController.text.trim();
    final total = _parseAmount(_totalController.text);

    String? nextVendorError;
    String? nextTotalError;

    if (vendor.isEmpty) {
      nextVendorError = 'Vendor name is required before saving.';
    }
    if (total == null || total <= 0) {
      nextTotalError = 'Enter a verified total amount greater than 0.';
    }

    setState(() {
      _vendorError = nextVendorError;
      _totalError = nextTotalError;
    });

    return nextVendorError == null && nextTotalError == null;
  }

  Future<void> _saveExpense() async {
    if (_isSaving || !_validate()) return;

    setState(() => _isSaving = true);

    final ext = widget.extraction;
    final vendor = _vendorController.text.trim();
    final total = _parseAmount(_totalController.text)!;
    final notes = _notesController.text.trim();

    final expense = Expense(
      id: 'exp-${DateTime.now().microsecondsSinceEpoch}',
      vendorName: vendor,
      total: total,
      currency: _selectedCurrency,
      documentDate: _selectedDate,
      category: _selectedCategory,
      paymentMethod: _selectedPaymentMethod,
      subtotal: ext.subtotal.value,
      tax: ext.tax.value,
      discount: ext.discount.value,
      lineItems: _lineItems.map((item) => item.toExpenseLineItem()).toList(),
      notes: notes.isEmpty ? null : notes,
      isAiExtracted: true,
    );

    await widget.controller.addExpense(expense);
    if (mounted) {
      Navigator.of(context).pop(true);
    }
  }

  Future<void> _showCategoryPicker() async {
    var tempIndex = ExpenseCategory.values.indexOf(_selectedCategory);
    if (tempIndex < 0) tempIndex = 0;

    await showCupertinoModalPopup<void>(
      context: context,
      builder: (popupContext) {
        return _PickerSheet(
          title: 'Category',
          onDone: () {
            setState(() {
              _selectedCategory = ExpenseCategory.values[tempIndex];
            });
          },
          child: CupertinoPicker(
            scrollController:
                FixedExtentScrollController(initialItem: tempIndex),
            itemExtent: 42,
            onSelectedItemChanged: (index) => tempIndex = index,
            children: ExpenseCategory.values.map((cat) {
              return Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Icon(
                    cat.icon,
                    color: CupertinoDynamicColor.resolve(cat.color, popupContext),
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Text(cat.label),
                ],
              );
            }).toList(),
          ),
        );
      },
    );
  }

  Future<void> _showCurrencyPicker() async {
    var tempIndex = _currencies.indexOf(_selectedCurrency);
    if (tempIndex < 0) tempIndex = 0;

    await showCupertinoModalPopup<void>(
      context: context,
      builder: (popupContext) {
        return _PickerSheet(
          title: 'Currency',
          onDone: () {
            final nextCurrency = _currencies[tempIndex];
            final currentValue = _parseAmount(_totalController.text);
            setState(() {
              _selectedCurrency = nextCurrency;
              if (currentValue != null) {
                _totalController.text =
                    CurrencyFormatter.formatEditableAmount(
                  currentValue,
                  currency: nextCurrency,
                );
              }
            });
          },
          child: CupertinoPicker(
            scrollController:
                FixedExtentScrollController(initialItem: tempIndex),
            itemExtent: 40,
            onSelectedItemChanged: (index) => tempIndex = index,
            children: _currencies
                .map((code) => Center(child: Text(code)))
                .toList(),
          ),
        );
      },
    );
  }

  Future<void> _showDatePicker() async {
    var tempDate = _selectedDate;
    final now = DateTime.now();

    await showCupertinoModalPopup<void>(
      context: context,
      builder: (popupContext) {
        return _PickerSheet(
          title: 'Document Date',
          onDone: () {
            setState(() => _selectedDate = tempDate);
          },
          child: CupertinoDatePicker(
            mode: CupertinoDatePickerMode.date,
            initialDateTime: _selectedDate,
            minimumDate: DateTime(2020, 1, 1),
            maximumDate: DateTime(now.year + 1, 12, 31),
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
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final ext = widget.extraction;
    final groupedBg =
        CupertinoColors.systemGroupedBackground.resolveFrom(context);
    final secondaryBg =
        CupertinoColors.secondarySystemGroupedBackground.resolveFrom(context);
    final secondaryLabel =
        CupertinoColors.secondaryLabel.resolveFrom(context);
    final labelColor = CupertinoColors.label.resolveFrom(context);
    final activeBlue = CupertinoColors.activeBlue.resolveFrom(context);
    final attentionCount = ext.attentionCount;
    final currencySymbol = CurrencyFormatter.symbolFor(_selectedCurrency);

    return CupertinoPageScaffold(
      backgroundColor: groupedBg,
      navigationBar: CupertinoNavigationBar(
        leading: CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Discard'),
        ),
        middle: const Text('Review Extraction'),
        trailing: CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: _isSaving ? null : _saveExpense,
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
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _AttentionSummaryBanner(
                attentionCount: attentionCount,
                abstainedCount: ext.abstainedCount,
                isDemo: ext.isDemo,
                latencyMs: ext.latencyMs,
                costUsd: ext.costUsd,
                imageBytes: widget.imageBytes,
              ),
              const SizedBox(height: 18),
              const _SectionHeading(
                title: 'PRIORITY FIELDS',
                subtitle: 'Verify extracted values & resolve highlighted items',
              ),
              const SizedBox(height: 8),
              _AuditedFieldCard<String>(
                label: 'Vendor Name',
                field: ext.vendorName,
                errorText: _vendorError,
                child: CupertinoTextField.borderless(
                  controller: _vendorController,
                  placeholder: 'Enter merchant name',
                  textCapitalization: TextCapitalization.words,
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: labelColor,
                  ),
                  onChanged: (_) {
                    if (_vendorError != null) {
                      setState(() => _vendorError = null);
                    }
                  },
                ),
              ),
              const SizedBox(height: 10),
              _AuditedFieldCard<double>(
                label: 'Total Amount',
                field: ext.total,
                errorText: _totalError,
                child: Row(
                  children: <Widget>[
                    CupertinoButton(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      color: CupertinoColors.tertiarySystemFill
                          .resolveFrom(context),
                      borderRadius: BorderRadius.circular(8),
                      minimumSize: Size.zero,
                      onPressed: _showCurrencyPicker,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            _selectedCurrency,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: labelColor,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            CupertinoIcons.chevron_down,
                            size: 12,
                            color: secondaryLabel,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      currencySymbol,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: secondaryLabel,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: CupertinoTextField.borderless(
                        controller: _totalController,
                        placeholder: '0',
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: <TextInputFormatter>[
                          FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                        ],
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: labelColor,
                        ),
                        onChanged: (_) {
                          if (_totalError != null) {
                            setState(() => _totalError = null);
                          }
                        },
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              _AuditedFieldCard<DateTime>(
                label: 'Document Date',
                field: ext.documentDate,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _showDatePicker,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        Flexible(
                          child: Text(
                            CurrencyFormatter.formatDate(_selectedDate),
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w500,
                              color: labelColor,
                            ),
                          ),
                        ),
                        Icon(
                          CupertinoIcons.calendar,
                          size: 18,
                          color: activeBlue,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: secondaryBg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        Text(
                          'Category',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: secondaryLabel,
                          ),
                        ),
                        Text(
                          'Auto-inferred',
                          style: TextStyle(
                            fontSize: 12,
                            color: secondaryLabel,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _showCategoryPicker,
                      child: Row(
                        children: <Widget>[
                          Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              color: CupertinoDynamicColor.resolve(
                                _selectedCategory.color,
                                context,
                              ).withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(
                              _selectedCategory.icon,
                              color: CupertinoDynamicColor.resolve(
                                _selectedCategory.color,
                                context,
                              ),
                              size: 16,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _selectedCategory.label,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: labelColor,
                              ),
                            ),
                          ),
                          const CupertinoListTileChevron(),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              _AuditedFieldCard<String>(
                label: 'Payment Method',
                field: ext.paymentMethod,
                child: Padding(
                  padding: const EdgeInsets.only(top: 6),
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
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? activeBlue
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
                                  : labelColor,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),
              const SizedBox(height: 22),
              _SectionHeading(
                title: 'LINE ITEMS (${_lineItems.length})',
                subtitle: 'Remove spurious fee or discount rows before saving',
              ),
              const SizedBox(height: 8),
              if (_lineItems.isEmpty)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: secondaryBg,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    'No line items retained. You can still save the expense total above.',
                    style: TextStyle(fontSize: 14, color: secondaryLabel),
                  ),
                )
              else
                Column(
                  children: List<Widget>.generate(_lineItems.length, (index) {
                    final item = _lineItems[index];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _LineItemReviewTile(
                        item: item,
                        currency: _selectedCurrency,
                        onDelete: () {
                          setState(() {
                            _lineItems.removeAt(index);
                          });
                        },
                      ),
                    );
                  }),
                ),
              const SizedBox(height: 16),
              Container(
                decoration: BoxDecoration(
                  color: secondaryBg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  children: <Widget>[
                    CupertinoButton(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      onPressed: () {
                        setState(() {
                          _showDocumentDetails = !_showDocumentDetails;
                        });
                      },
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: <Widget>[
                          Text(
                            'Document Details',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: labelColor,
                            ),
                          ),
                          Icon(
                            _showDocumentDetails
                                ? CupertinoIcons.chevron_up
                                : CupertinoIcons.chevron_down,
                            size: 18,
                            color: secondaryLabel,
                          ),
                        ],
                      ),
                    ),
                    if (_showDocumentDetails) ...<Widget>[
                      Container(
                        height: 0.5,
                        color: CupertinoColors.separator.resolveFrom(context),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          children: <Widget>[
                            _DetailReadoutRow(
                              label: 'Subtotal',
                              field: ext.subtotal,
                              formattedValue: ext.subtotal.value != null
                                  ? CurrencyFormatter.format(
                                      ext.subtotal.value!,
                                      currency: _selectedCurrency,
                                    )
                                  : null,
                            ),
                            _DetailReadoutRow(
                              label: 'Tax',
                              field: ext.tax,
                              formattedValue: ext.tax.value != null
                                  ? CurrencyFormatter.format(
                                      ext.tax.value!,
                                      currency: _selectedCurrency,
                                    )
                                  : null,
                            ),
                            _DetailReadoutRow(
                              label: 'Discount',
                              field: ext.discount,
                              formattedValue: ext.discount.value != null
                                  ? CurrencyFormatter.format(
                                      ext.discount.value!,
                                      currency: _selectedCurrency,
                                    )
                                  : null,
                            ),
                            _DetailReadoutRow(
                              label: 'Document #',
                              field: ext.documentNumber,
                              formattedValue: ext.documentNumber.value,
                            ),
                            _DetailReadoutRow(
                              label: 'Vendor Tax ID',
                              field: ext.vendorTaxId,
                              formattedValue: ext.vendorTaxId.value,
                            ),
                            _DetailReadoutRow(
                              label: 'Buyer',
                              field: ext.buyerName,
                              formattedValue: ext.buyerName.value,
                            ),
                            _DetailReadoutRow(
                              label: 'Address',
                              field: ext.vendorAddress,
                              formattedValue: ext.vendorAddress.value,
                            ),
                            _DetailReadoutRow(
                              label: 'Due Date',
                              field: ext.dueDate,
                              formattedValue: ext.dueDate.value != null
                                  ? CurrencyFormatter.formatDate(
                                      ext.dueDate.value!,
                                    )
                                  : null,
                              isLast: true,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: secondaryBg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Notes (Optional)',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: secondaryLabel,
                      ),
                    ),
                    const SizedBox(height: 6),
                    CupertinoTextField.borderless(
                      controller: _notesController,
                      placeholder: 'Add reimbursement note or context',
                      maxLines: 3,
                      minLines: 2,
                      padding: EdgeInsets.zero,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              CupertinoButton.filled(
                onPressed: _isSaving ? null : _saveExpense,
                child: _isSaving
                    ? const CupertinoActivityIndicator(
                        color: CupertinoColors.white,
                      )
                    : const Text(
                        'Save Expense',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AttentionSummaryBanner extends StatelessWidget {
  const _AttentionSummaryBanner({
    required this.attentionCount,
    required this.abstainedCount,
    required this.isDemo,
    this.latencyMs,
    this.costUsd,
    this.imageBytes,
  });

  final int attentionCount;
  final int abstainedCount;
  final bool isDemo;
  final double? latencyMs;
  final double? costUsd;
  final Uint8List? imageBytes;

  @override
  Widget build(BuildContext context) {
    final needsReview = attentionCount > 0;
    final accent = needsReview
        ? CupertinoColors.systemOrange.resolveFrom(context)
        : CupertinoColors.systemGreen.resolveFrom(context);
    final secondaryLabel =
        CupertinoColors.secondaryLabel.resolveFrom(context);

    final title = needsReview
        ? '$attentionCount ${attentionCount == 1 ? 'field needs' : 'fields need'} review'
        : 'All key fields verified';
    final subtitle = needsReview
        ? '${abstainedCount > 0 ? '$abstainedCount abstained · ' : ''}Check amber highlights & validator reasons below'
        : 'Grounded with verbatim document evidence';

    final metaParts = <String>[
      if (isDemo) 'Demo Sample',
      if (latencyMs != null) '${(latencyMs! / 1000).toStringAsFixed(1)}s',
      if (costUsd != null && costUsd! > 0) '\$${costUsd!.toStringAsFixed(4)}',
    ];

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent.withValues(alpha: 0.45)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (imageBytes != null)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.memory(
                  imageBytes!,
                  width: 44,
                  height: 54,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Icon(
                    needsReview
                        ? CupertinoIcons.exclamationmark_shield_fill
                        : CupertinoIcons.checkmark_shield_fill,
                    color: accent,
                    size: 26,
                  ),
                ),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.only(right: 10, top: 2),
              child: Icon(
                needsReview
                    ? CupertinoIcons.exclamationmark_shield_fill
                    : CupertinoIcons.checkmark_shield_fill,
                color: accent,
                size: 24,
              ),
            ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: CupertinoColors.label.resolveFrom(context),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 13,
                    color: secondaryLabel,
                  ),
                ),
                if (metaParts.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 6),
                  Text(
                    metaParts.join(' · '),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: secondaryLabel,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({
    required this.title,
    required this.subtitle,
  });

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final secondaryLabel =
        CupertinoColors.secondaryLabel.resolveFrom(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            title,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
              color: secondaryLabel,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: TextStyle(fontSize: 12, color: secondaryLabel),
          ),
        ],
      ),
    );
  }
}

class _AuditedFieldCard<T> extends StatelessWidget {
  const _AuditedFieldCard({
    required this.label,
    required this.field,
    required this.child,
    this.errorText,
  });

  final String label;
  final ExtractedField<T> field;
  final Widget child;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final secondaryBg =
        CupertinoColors.secondarySystemGroupedBackground.resolveFrom(context);
    final secondaryLabel =
        CupertinoColors.secondaryLabel.resolveFrom(context);
    final amber = CupertinoColors.systemOrange.resolveFrom(context);
    final destructive = CupertinoColors.destructiveRed.resolveFrom(context);

    final isAbstained = field.isAbstained;
    final isLowConfidence = field.isLowConfidenceExtracted;
    final highlightAmber = isAbstained || isLowConfidence;
    final normalizedEvidence = field.normalizedEvidence;

    final borderColor = errorText != null
        ? destructive
        : isAbstained
            ? amber.withValues(alpha: 0.85)
            : isLowConfidence
                ? amber.withValues(alpha: 0.65)
                : CupertinoColors.separator
                    .resolveFrom(context)
                    .withValues(alpha: 0.3);

    final cardColor = isAbstained
        ? amber.withValues(alpha: 0.08)
        : isLowConfidence
            ? amber.withValues(alpha: 0.04)
            : secondaryBg;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: borderColor,
          width: highlightAmber || errorText != null ? 1.4 : 0.6,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: secondaryLabel,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _FieldStatusBadge(field: field),
            ],
          ),
          const SizedBox(height: 4),
          child,
          if (errorText != null) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              errorText!,
              style: TextStyle(
                color: destructive,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
          if (isAbstained && field.reasonSummary.isNotEmpty) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              field.reasonSummary,
              style: TextStyle(
                color: amber,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
          if (isLowConfidence) ...<Widget>[
            const SizedBox(height: 4),
            Text(
              'Low extraction confidence (${(field.confidence * 100).round()}%) — please verify against receipt.',
              style: TextStyle(
                color: amber,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
          if (field.isExtracted &&
              normalizedEvidence != null &&
              normalizedEvidence.isNotEmpty) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              'Evidence: "$normalizedEvidence"',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 11,
                color: secondaryLabel,
              ),
            ),
          ],
          if (field.isAbsent) ...<Widget>[
            const SizedBox(height: 4),
            Text(
              'Not found on document',
              style: TextStyle(
                fontSize: 12,
                fontStyle: FontStyle.italic,
                color: secondaryLabel,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _FieldStatusBadge<T> extends StatelessWidget {
  const _FieldStatusBadge({required this.field});

  final ExtractedField<T> field;

  @override
  Widget build(BuildContext context) {
    final amber = CupertinoColors.systemOrange.resolveFrom(context);
    final green = CupertinoColors.systemGreen.resolveFrom(context);

    if (field.isAbstained) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: amber.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              CupertinoIcons.exclamationmark_circle_fill,
              size: 12,
              color: amber,
            ),
            const SizedBox(width: 4),
            Text(
              'Needs Review',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: amber,
              ),
            ),
          ],
        ),
      );
    }

    if (field.isExtracted) {
      final pct = (field.confidence * 100).round();
      final isHigh = field.confidenceTier == ConfidenceTier.high;
      final badgeColor = isHigh ? green : amber;
      final badgeIcon = isHigh
          ? CupertinoIcons.checkmark_circle_fill
          : CupertinoIcons.exclamationmark_triangle_fill;

      return Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            badgeIcon,
            size: 14,
            color: badgeColor,
          ),
          const SizedBox(width: 4),
          Text(
            '$pct%',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: badgeColor,
            ),
          ),
        ],
      );
    }

    return Text(
      'Absent',
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        color: CupertinoColors.tertiaryLabel.resolveFrom(context),
      ),
    );
  }
}

class _LineItemReviewTile extends StatelessWidget {
  const _LineItemReviewTile({
    required this.item,
    required this.currency,
    required this.onDelete,
  });

  final ExtractedLineItem item;
  final String currency;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final secondaryBg =
        CupertinoColors.secondarySystemGroupedBackground.resolveFrom(context);
    final secondaryLabel =
        CupertinoColors.secondaryLabel.resolveFrom(context);
    final labelColor = CupertinoColors.label.resolveFrom(context);
    final amber = CupertinoColors.systemOrange.resolveFrom(context);
    final destructive = CupertinoColors.destructiveRed.resolveFrom(context);

    final needsAttention = item.needsAttention;
    final qty = item.quantity ?? 1;
    final qtyLabel =
        (qty - qty.truncateToDouble()).abs() < 0.001
            ? '${qty.toInt()}x'
            : '${qty}x';
    final amountValue = item.amount ?? ((item.unitPrice ?? 0) * qty);
    final normalizedEvidence = item.normalizedEvidence;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: needsAttention ? amber.withValues(alpha: 0.08) : secondaryBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: needsAttention
              ? amber.withValues(alpha: 0.75)
              : CupertinoColors.separator
                  .resolveFrom(context)
                  .withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        item.description ?? 'Unnamed item',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: labelColor,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 120),
                      child: Text(
                        CurrencyFormatter.format(
                          amountValue,
                          currency: currency,
                        ),
                        textAlign: TextAlign.end,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: labelColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '$qtyLabel · ${(item.confidence * 100).round()}% confidence',
                  style: TextStyle(fontSize: 12, color: secondaryLabel),
                ),
                if (needsAttention && item.reasons.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 4),
                  Text(
                    item.reasons.join(' · '),
                    style: TextStyle(
                      fontSize: 12,
                      color: amber,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
                if (normalizedEvidence != null &&
                    normalizedEvidence.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 4),
                  Text(
                    'Evidence: "$normalizedEvidence"',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11,
                      color: secondaryLabel,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          CupertinoButton(
            padding: const EdgeInsets.all(4),
            minimumSize: Size.zero,
            onPressed: onDelete,
            child: Icon(
              CupertinoIcons.minus_circle_fill,
              color: destructive,
              size: 22,
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailReadoutRow<T> extends StatelessWidget {
  const _DetailReadoutRow({
    required this.label,
    required this.field,
    required this.formattedValue,
    this.isLast = false,
  });

  final String label;
  final ExtractedField<T> field;
  final String? formattedValue;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final secondaryLabel =
        CupertinoColors.secondaryLabel.resolveFrom(context);
    final amber = CupertinoColors.systemOrange.resolveFrom(context);
    final normalizedEvidence = field.normalizedEvidence;

    final display = formattedValue ??
        (field.isAbstained ? 'Abstained — needs review' : 'Not found on document');

    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              SizedBox(
                width: 105,
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: secondaryLabel,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  display,
                  textAlign: TextAlign.end,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: formattedValue != null
                        ? FontWeight.w500
                        : FontWeight.w400,
                    color: field.isAbstained
                        ? amber
                        : formattedValue == null
                            ? secondaryLabel
                            : CupertinoColors.label.resolveFrom(context),
                  ),
                ),
              ),
            ],
          ),
          if (field.isExtracted &&
              normalizedEvidence != null &&
              normalizedEvidence.isNotEmpty) ...<Widget>[
            const SizedBox(height: 2),
            Text(
              'Evidence: "$normalizedEvidence"',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 11,
                color: secondaryLabel,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PickerSheet extends StatelessWidget {
  const _PickerSheet({
    required this.title,
    required this.onDone,
    required this.child,
  });

  final String title;
  final VoidCallback onDone;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 290,
      color: CupertinoColors.systemBackground.resolveFrom(context),
      child: SafeArea(
        top: false,
        child: Column(
          children: <Widget>[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: CupertinoColors.separator.resolveFrom(context),
                    width: 0.5,
                  ),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  CupertinoButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  CupertinoButton(
                    onPressed: () {
                      onDone();
                      Navigator.of(context).pop();
                    },
                    child: const Text(
                      'Done',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(child: child),
          ],
        ),
      ),
    );
  }
}
