import 'package:cupertino_ui/cupertino_ui.dart';

import '../services/api_settings_storage.dart';
import '../services/invoice_extractor_service.dart';

class ApiSettingsSheet extends StatefulWidget {
  const ApiSettingsSheet({
    super.key,
    required this.storage,
    required this.extractorService,
    required this.initialSettings,
  });

  final ApiSettingsStorage storage;
  final InvoiceExtractorService extractorService;
  final ApiSettings initialSettings;

  @override
  State<ApiSettingsSheet> createState() => _ApiSettingsSheetState();
}

class _ApiSettingsSheetState extends State<ApiSettingsSheet> {
  late final TextEditingController _urlController;
  late final TextEditingController _tokenController;

  bool _obscureToken = true;
  bool _isTesting = false;
  bool _isSaving = false;
  HealthCheckResult? _healthResult;
  String? _healthError;

  @override
  void initState() {
    super.initState();
    _urlController = TextEditingController(
      text: widget.initialSettings.baseUrl,
    );
    _tokenController = TextEditingController(
      text: widget.initialSettings.bearerToken,
    );
  }

  @override
  void dispose() {
    _urlController.dispose();
    _tokenController.dispose();
    super.dispose();
  }

  ApiSettings _draftSettings() {
    return ApiSettings(
      baseUrl: _urlController.text.trim().isEmpty
          ? ApiSettings.defaultBaseUrl
          : _urlController.text.trim(),
      bearerToken: _tokenController.text.trim(),
    );
  }

  Future<void> _testHealth() async {
    if (_isTesting) return;
    setState(() {
      _isTesting = true;
      _healthResult = null;
      _healthError = null;
    });

    try {
      final result = await widget.extractorService.checkHealth(_draftSettings());
      if (!mounted) return;
      setState(() {
        _healthResult = result;
      });
    } on InvoiceExtractionException catch (e) {
      if (!mounted) return;
      setState(() {
        _healthError = e.message;
      });
    } finally {
      if (mounted) {
        setState(() {
          _isTesting = false;
        });
      }
    }
  }

  Future<void> _save() async {
    if (_isSaving) return;
    setState(() => _isSaving = true);
    final updated = _draftSettings();
    await widget.storage.save(updated);
    if (mounted) {
      Navigator.of(context).pop(updated);
    }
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
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        middle: const Text('AI Backend Settings'),
        trailing: CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: _isSaving ? null : _save,
          child: const Text(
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
                header: const Text('EXTRACTION SERVER'),
                footer: const Text(
                  'Default is http://localhost:8000 for Edge/desktop testing. On a physical iPhone, use your machine LAN IP (e.g. http://192.168.x.x:8000).',
                ),
                children: <Widget>[
                  CupertinoFormRow(
                    prefix: const Text('Base URL'),
                    child: CupertinoTextField.borderless(
                      controller: _urlController,
                      placeholder: ApiSettings.defaultBaseUrl,
                      keyboardType: TextInputType.url,
                      autocorrect: false,
                      textAlign: TextAlign.end,
                    ),
                  ),
                  CupertinoFormRow(
                    prefix: const Text('Bearer Token'),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: CupertinoTextField.borderless(
                            controller: _tokenController,
                            placeholder: 'Optional',
                            obscureText: _obscureToken,
                            autocorrect: false,
                            textAlign: TextAlign.end,
                          ),
                        ),
                        CupertinoButton(
                          padding: const EdgeInsets.only(left: 8),
                          minimumSize: Size.zero,
                          onPressed: () {
                            setState(() => _obscureToken = !_obscureToken);
                          },
                          child: Icon(
                            _obscureToken
                                ? CupertinoIcons.eye_fill
                                : CupertinoIcons.eye_slash_fill,
                            size: 18,
                            color: secondaryLabel,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: CupertinoButton.filled(
                        onPressed: _isTesting ? null : _testHealth,
                        child: _isTesting
                            ? const CupertinoActivityIndicator(
                                color: CupertinoColors.white,
                              )
                            : const Text('Test Connection (/health)'),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: CupertinoButton(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  onPressed: () {
                    setState(() {
                      _urlController.text = ApiSettings.defaultBaseUrl;
                    });
                  },
                  child: const Text('Reset URL to localhost:8000'),
                ),
              ),
              if (_healthResult != null)
                Container(
                  margin: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: secondaryBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: CupertinoColors.systemGreen.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const Row(
                        children: <Widget>[
                          Icon(
                            CupertinoIcons.checkmark_seal_fill,
                            color: CupertinoColors.systemGreen,
                            size: 18,
                          ),
                          SizedBox(width: 8),
                          Text(
                            'Connected to Extraction API',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 15,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Model: ${_healthResult!.model}',
                        style: TextStyle(fontSize: 13, color: secondaryLabel),
                      ),
                      if (_healthResult!.spentUsd != null)
                        Text(
                          'Budget spent: \$${_healthResult!.spentUsd}'
                          '${_healthResult!.limitUsd != null ? ' / \$${_healthResult!.limitUsd}' : ''}'
                          ' (${_healthResult!.calls} calls)',
                          style: TextStyle(fontSize: 13, color: secondaryLabel),
                        ),
                    ],
                  ),
                ),
              if (_healthError != null)
                Container(
                  margin: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: secondaryBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: CupertinoColors.destructiveRed
                          .withValues(alpha: 0.45),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const Icon(
                        CupertinoIcons.exclamationmark_triangle_fill,
                        color: CupertinoColors.destructiveRed,
                        size: 18,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _healthError!,
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
