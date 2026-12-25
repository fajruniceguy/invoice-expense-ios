import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

import '../models/expense.dart';
import '../models/extraction_result.dart';
import '../services/api_settings_storage.dart';
import '../services/invoice_extractor_service.dart';
import '../state/expense_controller.dart';
import '../widgets/currency_formatter.dart';
import '../widgets/expense_tile.dart';
import '../widgets/summary_card.dart';
import 'add_expense_sheet.dart';
import 'api_settings_sheet.dart';
import 'review_extraction_screen.dart';

class DashboardScreen extends StatefulWidget {
  DashboardScreen({
    super.key,
    required this.controller,
    ApiSettingsStorage? settingsStorage,
    InvoiceExtractorService? extractorService,
    ImagePicker? imagePicker,
  })  : settingsStorage = settingsStorage ?? ApiSettingsStorage(),
        extractorService = extractorService ?? InvoiceExtractorService(),
        imagePicker = imagePicker ?? ImagePicker();

  final ExpenseController controller;
  final ApiSettingsStorage settingsStorage;
  final InvoiceExtractorService extractorService;
  final ImagePicker imagePicker;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  ExpenseCategory? _selectedCategory;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openExpenseSheet(
    BuildContext context, {
    Expense? existingExpense,
  }) async {
    await Navigator.of(context).push<bool>(
      CupertinoPageRoute<bool>(
        fullscreenDialog: true,
        builder: (_) => AddExpenseSheet(
          controller: widget.controller,
          existingExpense: existingExpense,
        ),
      ),
    );
  }

  Future<void> _openApiSettings(BuildContext context) async {
    final current = await widget.settingsStorage.load();
    if (!context.mounted) return;
    await Navigator.of(context).push<ApiSettings>(
      CupertinoPageRoute<ApiSettings>(
        fullscreenDialog: true,
        builder: (_) => ApiSettingsSheet(
          storage: widget.settingsStorage,
          extractorService: widget.extractorService,
          initialSettings: current,
        ),
      ),
    );
  }

  Future<void> _openScanSheet(BuildContext context) async {
    await showCupertinoModalPopup<void>(
      context: context,
      builder: (sheetContext) => CupertinoActionSheet(
        title: const Text('Scan Receipt with AI'),
        message: const Text(
          'Extract vendor, date, totals, and line items, then verify flagged fields before saving.',
        ),
        actions: <CupertinoActionSheetAction>[
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.of(sheetContext).pop();
              _pickAndExtract(ImageSource.gallery);
            },
            child: const Text('Upload / Choose Receipt Image'),
          ),
          if (!kIsWeb)
            CupertinoActionSheetAction(
              onPressed: () {
                Navigator.of(sheetContext).pop();
                _pickAndExtract(ImageSource.camera);
              },
              child: const Text('Take Photo'),
            ),
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.of(sheetContext).pop();
              _openReviewScreen(ExtractionResult.demoSample());
            },
            child: const Text('Try Sample AI Receipt (Demo)'),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          isDefaultAction: true,
          onPressed: () => Navigator.of(sheetContext).pop(),
          child: const Text('Cancel'),
        ),
      ),
    );
  }

  Future<void> _pickAndExtract(ImageSource source) async {
    try {
      final picked = await widget.imagePicker.pickImage(
        source: source,
        imageQuality: 92,
      );
      if (picked == null || !mounted) return;

      final bytes = await picked.readAsBytes();
      if (!mounted) return;

      final settings = await widget.settingsStorage.load();
      if (!mounted) return;

      await _runExtractionWithOverlay(
        bytes: bytes,
        filename: picked.name,
        settings: settings,
      );
    } catch (e) {
      if (!mounted) return;
      await _showExtractionErrorDialog(
        'Could not read the selected image: $e',
      );
    }
  }

  Future<void> _runExtractionWithOverlay({
    required Uint8List bytes,
    required String filename,
    required ApiSettings settings,
  }) async {
    final stageNotifier =
        ValueNotifier<ExtractionStage>(ExtractionStage.uploading);
    VoidCallback? cancelRequest;
    var overlayOpen = true;

    // Show non-dismissible staged progress modal.
    final dialogFuture = showCupertinoDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return _ExtractionLoadingDialog(
          imageBytes: bytes,
          filename: filename,
          stageListenable: stageNotifier,
          onCancel: () {
            cancelRequest?.call();
            if (overlayOpen && Navigator.of(dialogContext).canPop()) {
              overlayOpen = false;
              Navigator.of(dialogContext).pop();
            }
          },
        );
      },
    );

    try {
      final result = await widget.extractorService.extractInvoice(
        bytes: bytes,
        filename: filename,
        settings: settings,
        onStageChanged: (stage) {
          if (overlayOpen) {
            stageNotifier.value = stage;
          }
        },
        onCancelCallbackReady: (cancel) {
          cancelRequest = cancel;
        },
      );

      if (mounted && overlayOpen) {
        overlayOpen = false;
        Navigator.of(context, rootNavigator: true).pop();
      }
      await dialogFuture;

      if (mounted) {
        await _openReviewScreen(result, imageBytes: bytes);
      }
    } on InvoiceExtractionException catch (e) {
      if (mounted && overlayOpen) {
        overlayOpen = false;
        Navigator.of(context, rootNavigator: true).pop();
      }
      await dialogFuture;

      if (!e.isCancelled && mounted) {
        await _showExtractionErrorDialog(e.message);
      }
    } finally {
      stageNotifier.dispose();
    }
  }

  Future<void> _showExtractionErrorDialog(String message) async {
    await showCupertinoDialog<void>(
      context: context,
      builder: (dialogContext) => CupertinoAlertDialog(
        title: const Text('Extraction Failed'),
        content: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(message),
        ),
        actions: <CupertinoDialogAction>[
          CupertinoDialogAction(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              _openReviewScreen(ExtractionResult.demoSample());
            },
            child: const Text('Try Demo Sample'),
          ),
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<void> _openReviewScreen(
    ExtractionResult result, {
    Uint8List? imageBytes,
  }) async {
    await Navigator.of(context).push<bool>(
      CupertinoPageRoute<bool>(
        fullscreenDialog: true,
        builder: (_) => ReviewExtractionScreen(
          extraction: result,
          controller: widget.controller,
          imageBytes: imageBytes,
        ),
      ),
    );
  }

  Future<bool> _confirmDelete(BuildContext context, Expense expense) async {
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (dialogContext) => CupertinoAlertDialog(
        title: const Text('Delete Expense'),
        content: Text(
          'Delete "${expense.vendorName}" (${CurrencyFormatter.format(expense.total, currency: expense.currency)})?',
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

    if (confirmed == true) {
      await widget.controller.deleteExpense(expense.id);
      return true;
    }
    return false;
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
          final allExpenses = widget.controller.expenses;
          final filteredExpenses = widget.controller.filteredExpenses(
            query: _searchQuery,
            category: _selectedCategory,
          );
          final now = DateTime.now();
          final hasActiveFilter =
              _searchQuery.trim().isNotEmpty || _selectedCategory != null;

          return CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: <Widget>[
              CupertinoSliverNavigationBar(
                largeTitle: const Text('Expenses'),
                leading: CupertinoButton(
                  padding: EdgeInsets.zero,
                  onPressed: () => _openApiSettings(context),
                  child: const Icon(
                    CupertinoIcons.gear_alt,
                    size: 24,
                  ),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    CupertinoButton(
                      padding: const EdgeInsets.only(right: 12),
                      minimumSize: Size.zero,
                      onPressed: () => _openScanSheet(context),
                      child: const Icon(
                        CupertinoIcons.doc_text_viewfinder,
                        size: 25,
                      ),
                    ),
                    CupertinoButton(
                      padding: EdgeInsets.zero,
                      minimumSize: Size.zero,
                      onPressed: () => _openExpenseSheet(context),
                      child: const Icon(
                        CupertinoIcons.add_circled_solid,
                        size: 28,
                      ),
                    ),
                  ],
                ),
              ),
              SliverToBoxAdapter(
                child: SummaryCard(
                  month: now,
                  totalSpend: widget.controller.currentMonthTotal,
                  transactionCount: widget.controller.currentMonthCount,
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                  child: CupertinoSearchTextField(
                    controller: _searchController,
                    placeholder: 'Search merchant or notes',
                    onChanged: (value) {
                      setState(() => _searchQuery = value);
                    },
                    onSuffixTap: () {
                      _searchController.clear();
                      setState(() => _searchQuery = '');
                    },
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: _CategoryFilterBar(
                  selectedCategory: _selectedCategory,
                  onSelected: (category) {
                    setState(() => _selectedCategory = category);
                  },
                ),
              ),
              if (widget.controller.isLoading &&
                  !widget.controller.isInitialized)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: CupertinoActivityIndicator(radius: 14),
                  ),
                )
              else if (allExpenses.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: _EmptyTransactionsState(
                    onAddTap: () => _openExpenseSheet(context),
                    onScanTap: () => _openScanSheet(context),
                  ),
                )
              else if (filteredExpenses.isEmpty && hasActiveFilter)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: _NoFilterMatchesState(
                    onReset: () {
                      _searchController.clear();
                      setState(() {
                        _searchQuery = '';
                        _selectedCategory = null;
                      });
                    },
                  ),
                )
              else
                SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      CupertinoListSection.insetGrouped(
                        header: Text(
                          hasActiveFilter
                              ? 'MATCHING TRANSACTIONS (${filteredExpenses.length})'
                              : 'RECENT TRANSACTIONS',
                        ),
                        footer: const Text(
                          'Tap any transaction to edit or swipe left to delete.',
                        ),
                        children: filteredExpenses.map((expense) {
                          return ExpenseTile(
                            expense: expense,
                            onTap: () => _openExpenseSheet(
                              context,
                              existingExpense: expense,
                            ),
                            onConfirmDelete: () =>
                                _confirmDelete(context, expense),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 96),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _CategoryFilterBar extends StatelessWidget {
  const _CategoryFilterBar({
    required this.selectedCategory,
    required this.onSelected,
  });

  final ExpenseCategory? selectedCategory;
  final ValueChanged<ExpenseCategory?> onSelected;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 46,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        children: <Widget>[
          _FilterChip(
            label: 'All',
            isSelected: selectedCategory == null,
            accentColor: CupertinoColors.activeBlue,
            onTap: () => onSelected(null),
          ),
          ...ExpenseCategory.values.map((category) {
            return Padding(
              padding: const EdgeInsets.only(left: 8),
              child: _FilterChip(
                label: category.label,
                icon: category.icon,
                isSelected: selectedCategory == category,
                accentColor: category.color,
                onTap: () => onSelected(
                  selectedCategory == category ? null : category,
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.isSelected,
    required this.accentColor,
    required this.onTap,
    this.icon,
  });

  final String label;
  final IconData? icon;
  final bool isSelected;
  final Color accentColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final resolvedAccent = CupertinoDynamicColor.resolve(accentColor, context);
    final bg = isSelected
        ? resolvedAccent
        : CupertinoColors.secondarySystemGroupedBackground.resolveFrom(context);
    final fg = isSelected
        ? CupertinoColors.white
        : CupertinoColors.label.resolveFrom(context);

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: isSelected
                ? resolvedAccent
                : CupertinoColors.separator
                    .resolveFrom(context)
                    .withValues(alpha: 0.35),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (icon != null) ...<Widget>[
              Icon(
                icon,
                size: 13,
                color: isSelected ? CupertinoColors.white : resolvedAccent,
              ),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ExtractionLoadingDialog extends StatelessWidget {
  const _ExtractionLoadingDialog({
    required this.imageBytes,
    required this.filename,
    required this.stageListenable,
    required this.onCancel,
  });

  final Uint8List imageBytes;
  final String filename;
  final ValueListenable<ExtractionStage> stageListenable;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final isPdf = filename.toLowerCase().endsWith('.pdf');

    return CupertinoAlertDialog(
      title: const Text('Analyzing Receipt'),
      content: Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: isPdf
                  ? Container(
                      width: 72,
                      height: 88,
                      color: CupertinoColors.tertiarySystemFill
                          .resolveFrom(context),
                      child: const Icon(
                        CupertinoIcons.doc_text_fill,
                        size: 36,
                        color: CupertinoColors.activeBlue,
                      ),
                    )
                  : Image.memory(
                      imageBytes,
                      width: 84,
                      height: 104,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const Icon(
                        CupertinoIcons.doc_richtext,
                        size: 40,
                      ),
                    ),
            ),
            const SizedBox(height: 14),
            const CupertinoActivityIndicator(radius: 12),
            const SizedBox(height: 12),
            ValueListenableBuilder<ExtractionStage>(
              valueListenable: stageListenable,
              builder: (context, stage, _) {
                return Text(
                  stage.label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                );
              },
            ),
          ],
        ),
      ),
      actions: <CupertinoDialogAction>[
        CupertinoDialogAction(
          isDestructiveAction: true,
          onPressed: onCancel,
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}

class _EmptyTransactionsState extends StatelessWidget {
  const _EmptyTransactionsState({
    required this.onAddTap,
    required this.onScanTap,
  });

  final VoidCallback onAddTap;
  final VoidCallback onScanTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              color: CupertinoColors.tertiarySystemFill.resolveFrom(context),
              shape: BoxShape.circle,
            ),
            child: Icon(
              CupertinoIcons.tray,
              size: 32,
              color: CupertinoColors.secondaryLabel.resolveFrom(context),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'No Expenses Yet',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Scan a receipt with AI or add an expense manually to start tracking.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15,
              color: CupertinoColors.secondaryLabel.resolveFrom(context),
            ),
          ),
          const SizedBox(height: 22),
          CupertinoButton.filled(
            onPressed: onScanTap,
            child: const Text('Scan Receipt'),
          ),
          const SizedBox(height: 8),
          CupertinoButton(
            onPressed: onAddTap,
            child: const Text('Add Manually'),
          ),
        ],
      ),
    );
  }
}

class _NoFilterMatchesState extends StatelessWidget {
  const _NoFilterMatchesState({required this.onReset});

  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Icon(
            CupertinoIcons.search,
            size: 36,
            color: CupertinoColors.secondaryLabel.resolveFrom(context),
          ),
          const SizedBox(height: 12),
          const Text(
            'No Matching Expenses',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Try another search term or clear the active category filter.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              color: CupertinoColors.secondaryLabel.resolveFrom(context),
            ),
          ),
          const SizedBox(height: 16),
          CupertinoButton(
            onPressed: onReset,
            child: const Text('Clear Filters'),
          ),
        ],
      ),
    );
  }
}
