import 'expense.dart';

enum ExtractionFieldStatus {
  extracted,
  absent,
  abstained;

  static ExtractionFieldStatus fromString(String? raw) {
    switch (raw?.toLowerCase().trim()) {
      case 'extracted':
        return ExtractionFieldStatus.extracted;
      case 'abstained':
        return ExtractionFieldStatus.abstained;
      case 'absent':
      default:
        return ExtractionFieldStatus.absent;
    }
  }
}

enum ConfidenceTier {
  high, // >= 80%
  low, // < 80%
}

/// Normalizes multi-line OCR/model evidence quotes onto compact single/two-line text
/// by replacing line breaks with ` · ` and collapsing repeated horizontal spaces.
String? normalizeEvidence(String? raw) {
  if (raw == null) return null;
  final lines = raw
      .split(RegExp(r'\r?\n'))
      .map((line) => line.replaceAll(RegExp(r'[ \t]+'), ' ').trim())
      .where((line) => line.isNotEmpty)
      .toList();
  if (lines.isEmpty) return null;
  return lines.join(' · ');
}

double? _parseDecimal(dynamic raw) {
  if (raw == null) return null;
  if (raw is num) return raw.toDouble();
  if (raw is String) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    return double.tryParse(trimmed.replaceAll(',', ''));
  }
  return null;
}

String? _parseString(dynamic raw) {
  if (raw == null) return null;
  final text = raw.toString().trim();
  return text.isEmpty ? null : text;
}

DateTime? _parseDate(dynamic raw) {
  if (raw == null) return null;
  if (raw is String) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    return DateTime.tryParse(trimmed);
  }
  return null;
}

List<String> _parseStringList(dynamic raw) {
  if (raw is! List) return const <String>[];
  return raw
      .map((item) => item?.toString().trim() ?? '')
      .where((s) => s.isNotEmpty)
      .toList();
}

class ExtractedField<T> {
  const ExtractedField({
    this.value,
    required this.confidence,
    required this.status,
    this.evidence,
    this.page,
    this.reasons = const <String>[],
  });

  final T? value;
  final double confidence;
  final ExtractionFieldStatus status;
  final String? evidence;
  final int? page;
  final List<String> reasons;

  bool get isExtracted => status == ExtractionFieldStatus.extracted;
  bool get isAbstained => status == ExtractionFieldStatus.abstained;
  bool get isAbsent => status == ExtractionFieldStatus.absent;

  static const double highConfidenceThreshold = 0.80;

  ConfidenceTier get confidenceTier => confidence >= highConfidenceThreshold
      ? ConfidenceTier.high
      : ConfidenceTier.low;

  bool get isLowConfidenceExtracted =>
      isExtracted && confidenceTier == ConfidenceTier.low;

  String? get normalizedEvidence => normalizeEvidence(evidence);

  /// Key/flagged attention cue: abstained fields always require review;
  /// extracted fields with confidence < 80% also warrant a quick check.
  bool get needsAttention => isAbstained || isLowConfidenceExtracted;

  String get reasonSummary => reasons.join(' · ');

  factory ExtractedField.absent({
    double confidence = 1.0,
    List<String> reasons = const <String>[],
  }) {
    return ExtractedField<T>(
      value: null,
      confidence: confidence,
      status: ExtractionFieldStatus.absent,
      reasons: reasons,
    );
  }

  static ExtractedField<T> fromJson<T>(
    dynamic raw,
    T? Function(dynamic rawValue) parser,
  ) {
    if (raw is! Map<String, dynamic>) {
      return ExtractedField<T>.absent(confidence: 0.0);
    }
    final status = ExtractionFieldStatus.fromString(raw['status'] as String?);
    final confidence = (_parseDecimal(raw['confidence']) ?? 0.0).clamp(0.0, 1.0);
    final evidence = _parseString(raw['evidence']);
    final page = (raw['page'] as num?)?.toInt();
    final reasons = _parseStringList(raw['reasons']);
    final parsedValue =
        status == ExtractionFieldStatus.extracted ? parser(raw['value']) : null;

    return ExtractedField<T>(
      value: parsedValue,
      confidence: confidence,
      status: status,
      evidence: evidence,
      page: page,
      reasons: reasons,
    );
  }

  static ExtractedField<String> stringFromJson(dynamic raw) =>
      fromJson<String>(raw, _parseString);

  static ExtractedField<double> doubleFromJson(dynamic raw) =>
      fromJson<double>(raw, _parseDecimal);

  static ExtractedField<DateTime> dateFromJson(dynamic raw) =>
      fromJson<DateTime>(raw, _parseDate);
}

class ExtractedLineItem {
  const ExtractedLineItem({
    this.description,
    this.quantity,
    this.unitPrice,
    this.amount,
    required this.status,
    required this.confidence,
    this.evidence,
    this.page,
    this.reasons = const <String>[],
    this.flaggedCells = const <String>[],
  });

  final String? description;
  final double? quantity;
  final double? unitPrice;
  final double? amount;
  final ExtractionFieldStatus status;
  final double confidence;
  final String? evidence;
  final int? page;
  final List<String> reasons;
  final List<String> flaggedCells;

  bool get isAbstained => status == ExtractionFieldStatus.abstained;
  bool get hasFlaggedCells => flaggedCells.isNotEmpty;
  bool get needsAttention =>
      isAbstained ||
      hasFlaggedCells ||
      confidence < ExtractedField.highConfidenceThreshold;
  String? get normalizedEvidence => normalizeEvidence(evidence);

  factory ExtractedLineItem.fromJson(Map<String, dynamic> json) {
    return ExtractedLineItem(
      description: _parseString(json['description']),
      quantity: _parseDecimal(json['quantity']),
      unitPrice: _parseDecimal(json['unit_price']),
      amount: _parseDecimal(json['amount']),
      status: ExtractionFieldStatus.fromString(json['status'] as String?),
      confidence: (_parseDecimal(json['confidence']) ?? 0.0).clamp(0.0, 1.0),
      evidence: _parseString(json['evidence']),
      page: (json['page'] as num?)?.toInt(),
      reasons: _parseStringList(json['reasons']),
      flaggedCells: _parseStringList(json['flagged_cells']),
    );
  }

  ExpenseLineItem toExpenseLineItem() {
    final qty = quantity ?? 1.0;
    final itemTotal = amount ?? ((unitPrice ?? 0.0) * qty);
    return ExpenseLineItem(
      name: description ?? 'Item',
      quantity: qty,
      unitPrice: unitPrice,
      total: itemTotal,
    );
  }
}

class ExtractionResult {
  const ExtractionResult({
    required this.docId,
    required this.status,
    this.error,
    required this.vendorName,
    required this.vendorAddress,
    required this.vendorTaxId,
    required this.buyerName,
    required this.documentNumber,
    required this.documentDate,
    required this.dueDate,
    required this.currency,
    required this.paymentMethod,
    required this.subtotal,
    required this.tax,
    required this.discount,
    required this.total,
    this.lineItems = const <ExtractedLineItem>[],
    this.costUsd,
    this.latencyMs,
    this.repairs = 0,
    this.cacheHit = false,
    this.normalizations = const <String>[],
    this.isDemo = false,
  });

  final String docId;
  final String status;
  final String? error;

  final ExtractedField<String> vendorName;
  final ExtractedField<String> vendorAddress;
  final ExtractedField<String> vendorTaxId;
  final ExtractedField<String> buyerName;
  final ExtractedField<String> documentNumber;
  final ExtractedField<DateTime> documentDate;
  final ExtractedField<DateTime> dueDate;
  final ExtractedField<String> currency;
  final ExtractedField<String> paymentMethod;
  final ExtractedField<double> subtotal;
  final ExtractedField<double> tax;
  final ExtractedField<double> discount;
  final ExtractedField<double> total;
  final List<ExtractedLineItem> lineItems;

  final double? costUsd;
  final double? latencyMs;
  final int repairs;
  final bool cacheHit;
  final List<String> normalizations;
  final bool isDemo;

  List<ExtractedField<dynamic>> get priorityFields => <ExtractedField<dynamic>>[
        vendorName,
        total,
        currency,
        documentDate,
        paymentMethod,
      ];

  List<ExtractedField<dynamic>> get allScalarFields => <ExtractedField<dynamic>>[
        vendorName,
        vendorAddress,
        vendorTaxId,
        buyerName,
        documentNumber,
        documentDate,
        dueDate,
        currency,
        paymentMethod,
        subtotal,
        tax,
        discount,
        total,
      ];

  int get attentionCount {
    final scalarAttention =
        allScalarFields.where((field) => field.needsAttention).length;
    final lineAttention =
        lineItems.where((item) => item.needsAttention).length;
    return scalarAttention + lineAttention;
  }

  int get abstainedCount =>
      allScalarFields.where((field) => field.isAbstained).length +
      lineItems.where((item) => item.isAbstained).length;

  /// Parses either a full `DocRecord` JSON returned by `POST /extract?compact=true`
  /// (where fields live under `validated`) or a direct `DocumentExtraction` map.
  factory ExtractionResult.fromJson(
    Map<String, dynamic> json, {
    bool isDemo = false,
  }) {
    final hasDocRecordShape = json.containsKey('validated') ||
        json.containsKey('doc_id') ||
        json.containsKey('parsed');

    final extractionMap = hasDocRecordShape
        ? (json['validated'] as Map<String, dynamic>?) ??
            (json['parsed'] as Map<String, dynamic>?) ??
            const <String, dynamic>{}
        : json;

    final rawLineItems = extractionMap['line_items'];
    final parsedItems = rawLineItems is List
        ? rawLineItems
            .whereType<Map<String, dynamic>>()
            .map(ExtractedLineItem.fromJson)
            .toList()
        : const <ExtractedLineItem>[];

    return ExtractionResult(
      docId: _parseString(json['doc_id']) ?? 'receipt',
      status: _parseString(json['status']) ?? 'ok',
      error: _parseString(json['error']),
      vendorName: ExtractedField.stringFromJson(extractionMap['vendor_name']),
      vendorAddress: ExtractedField.stringFromJson(
        extractionMap['vendor_address'] ?? extractionMap['address'],
      ),
      vendorTaxId: ExtractedField.stringFromJson(
        extractionMap['vendor_tax_id'] ?? extractionMap['tax_id'],
      ),
      buyerName: ExtractedField.stringFromJson(
        extractionMap['buyer_name'] ?? extractionMap['buyer'],
      ),
      documentNumber:
          ExtractedField.stringFromJson(extractionMap['document_number']),
      documentDate:
          ExtractedField.dateFromJson(extractionMap['document_date']),
      dueDate: ExtractedField.dateFromJson(extractionMap['due_date']),
      currency: ExtractedField.stringFromJson(extractionMap['currency']),
      paymentMethod:
          ExtractedField.stringFromJson(extractionMap['payment_method']),
      subtotal: ExtractedField.doubleFromJson(extractionMap['subtotal']),
      tax: ExtractedField.doubleFromJson(extractionMap['tax']),
      discount: ExtractedField.doubleFromJson(extractionMap['discount']),
      total: ExtractedField.doubleFromJson(extractionMap['total']),
      lineItems: parsedItems,
      costUsd: _parseDecimal(json['cost_usd']),
      latencyMs: _parseDecimal(json['latency_ms']),
      repairs: (json['repairs'] as num?)?.toInt() ?? 0,
      cacheHit: (json['cache_hit'] as bool?) ?? false,
      normalizations: _parseStringList(json['normalizations']),
      isDemo: isDemo,
    );
  }

  /// Embedded realistic Indonesian receipt payload matching `DocRecord` (`compact=true`),
  /// demonstrating extracted fields with verbatim evidence, an abstained field with
  /// validator reasons, an absent field, and 3 line items (including 1 spurious fee/voucher).
  factory ExtractionResult.demoSample() {
    final now = DateTime.now();
    final todayIso =
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

    return ExtractionResult.fromJson(
      <String, dynamic>{
        'doc_id': 'demo-receipt-senopati',
        'status': 'ok',
        'error': null,
        'repairs': 1,
        'normalizations': <String>['currency: Rp -> IDR'],
        'cost_usd': '0.0014',
        'latency_ms': 1840.0,
        'cache_hit': false,
        'validated': <String, dynamic>{
          'vendor_name': <String, dynamic>{
            'value': 'Bakmi GM Senopati',
            'confidence': 0.97,
            'status': 'extracted',
            'evidence': 'BAKMI GM - SENOPATI JAKARTA',
            'page': 1,
            'reasons': <String>[],
          },
          'vendor_address': <String, dynamic>{
            'value': 'Jl. Senopati No. 48, Jakarta Selatan',
            'confidence': 0.91,
            'status': 'extracted',
            'evidence': 'Jl. Senopati No.48 Kebayoran Baru',
            'page': 1,
            'reasons': <String>[],
          },
          'vendor_tax_id': <String, dynamic>{
            'value': null,
            'confidence': 0.95,
            'status': 'absent',
            'evidence': null,
            'page': null,
            'reasons': <String>['No NPWP printed on thermal receipt'],
          },
          'buyer_name': <String, dynamic>{
            'value': null,
            'confidence': 0.93,
            'status': 'absent',
            'evidence': null,
            'page': null,
            'reasons': <String>[],
          },
          'document_number': <String, dynamic>{
            'value': 'INV-202612-0842',
            'confidence': 0.94,
            'status': 'extracted',
            'evidence': 'Struk #INV-202612-0842',
            'page': 1,
            'reasons': <String>[],
          },
          'document_date': <String, dynamic>{
            'value': todayIso,
            'confidence': 0.96,
            'status': 'extracted',
            'evidence': 'Tgl: $todayIso 12:41',
            'page': 1,
            'reasons': <String>[],
          },
          'due_date': <String, dynamic>{
            'value': null,
            'confidence': 0.98,
            'status': 'absent',
            'evidence': null,
            'page': null,
            'reasons': <String>[],
          },
          'currency': <String, dynamic>{
            'value': 'IDR',
            'confidence': 0.99,
            'status': 'extracted',
            'evidence': 'Rp 148.500',
            'page': 1,
            'reasons': <String>[],
          },
          'payment_method': <String, dynamic>{
            'value': null,
            'confidence': 0.42,
            'status': 'abstained',
            'evidence': 'QR / EDC ***** 8821',
            'page': 1,
            'reasons': <String>[
              'Ambiguous tender label ("QR / EDC"): could be QRIS or Debit card.',
            ],
          },
          'subtotal': <String, dynamic>{
            'value': '135000',
            'confidence': 0.95,
            'status': 'extracted',
            'evidence': 'SUBTOTAL        135.000',
            'page': 1,
            'reasons': <String>[],
          },
          'tax': <String, dynamic>{
            'value': '13500',
            'confidence': 0.94,
            'status': 'extracted',
            'evidence': 'PB1 10%          13.500',
            'page': 1,
            'reasons': <String>[],
          },
          'discount': <String, dynamic>{
            'value': null,
            'confidence': 0.90,
            'status': 'absent',
            'evidence': null,
            'page': null,
            'reasons': <String>[],
          },
          'total': <String, dynamic>{
            'value': null,
            'confidence': 0.51,
            'status': 'abstained',
            'evidence': 'TOTAL 148.500 (print smudge near last digit)',
            'page': 1,
            'reasons': <String>[
              'Line items + tax sum to 153.500 because of promo fee row; verify final total.',
            ],
          },
          'line_items': <Map<String, dynamic>>[
            <String, dynamic>{
              'description': 'Bakmi Spesial GM Pangsit Goreng',
              'quantity': '2',
              'unit_price': '48000',
              'amount': '96000',
              'status': 'extracted',
              'confidence': 0.96,
              'evidence': '2x Bakmi Spesial GM PG   96.000',
              'page': 1,
              'reasons': <String>[],
              'flagged_cells': <String>[],
            },
            <String, dynamic>{
              'description': 'Es Teh Manis Jumbo',
              'quantity': '2',
              'unit_price': '19500',
              'amount': '39000',
              'status': 'extracted',
              'confidence': 0.94,
              'evidence': '2x Es Teh Manis Jumbo    39.000',
              'page': 1,
              'reasons': <String>[],
              'flagged_cells': <String>[],
            },
            <String, dynamic>{
              'description': 'Member Promo Voucher Fee (Remove if N/A)',
              'quantity': '1',
              'unit_price': '5000',
              'amount': '5000',
              'status': 'abstained',
              'confidence': 0.48,
              'evidence': 'PROMO REWARD PTS FEE      5.000',
              'page': 1,
              'reasons': <String>[
                'Looks like loyalty footer text rather than a purchased item.',
              ],
              'flagged_cells': <String>['description', 'amount'],
            },
          ],
        },
      },
      isDemo: true,
    );
  }
}
