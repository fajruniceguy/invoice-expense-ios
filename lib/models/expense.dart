import 'package:cupertino_ui/cupertino_ui.dart';

enum ExpenseCategory {
  food(
    label: 'Food & Dining',
    icon: CupertinoIcons.flame_fill,
    color: CupertinoColors.systemOrange,
  ),
  groceries(
    label: 'Groceries',
    icon: CupertinoIcons.cart_fill,
    color: CupertinoColors.systemGreen,
  ),
  transport(
    label: 'Transport',
    icon: CupertinoIcons.car_fill,
    color: CupertinoColors.systemBlue,
  ),
  shopping(
    label: 'Shopping',
    icon: CupertinoIcons.bag_fill,
    color: CupertinoColors.systemPink,
  ),
  bills(
    label: 'Bills & Utilities',
    icon: CupertinoIcons.bolt_fill,
    color: CupertinoColors.systemYellow,
  ),
  travel(
    label: 'Travel',
    icon: CupertinoIcons.airplane,
    color: CupertinoColors.systemTeal,
  ),
  other(
    label: 'Other',
    icon: CupertinoIcons.ellipsis_circle_fill,
    color: CupertinoColors.systemGrey,
  );

  const ExpenseCategory({
    required this.label,
    required this.icon,
    required this.color,
  });

  final String label;
  final IconData icon;
  final Color color;

  static ExpenseCategory fromName(String? value) {
    if (value == null) return ExpenseCategory.other;
    for (final category in ExpenseCategory.values) {
      if (category.name == value) {
        return category;
      }
    }
    return ExpenseCategory.other;
  }

  /// Lightweight keyword heuristic to pre-select a category from vendor or line items.
  static ExpenseCategory inferFromText({
    String? vendorName,
    Iterable<String> itemDescriptions = const <String>[],
  }) {
    final haystack = <String>[
      ?vendorName,
      ...itemDescriptions,
    ].join(' ').toLowerCase();

    if (haystack.trim().isEmpty) return ExpenseCategory.other;

    bool matchesAny(List<String> keywords) {
      return keywords.any((word) => haystack.contains(word));
    }

    if (matchesAny(const <String>[
      'kopi',
      'coffee',
      'cafe',
      'caffe',
      'café',
      'latte',
      'espresso',
      'americano',
      'cappuccino',
      'mocha',
      'macchiato',
      'matcha',
      'tea',
      'teh',
      'boba',
      'bakery',
      'croissant',
      'pastry',
      'donut',
      'starbucks',
      'fore',
      'tuku',
      'kenangan',
      'janji jiwa',
      'resto',
      'restaurant',
      'warung',
      'sate',
      'bakmi',
      'nasi',
      'ramen',
      'bistro',
      'kitchen',
      'sushi',
      'pizza',
      'burger',
      'dining',
      'eat',
    ])) {
      return ExpenseCategory.food;
    }

    if (matchesAny(const <String>[
      'mart',
      'supermarket',
      'superstore',
      'grocery',
      'groceries',
      'grand lucky',
      'ranch market',
      'hypermart',
      'alfamart',
      'indomaret',
      'superindo',
      'lotte',
      'fresh',
    ])) {
      return ExpenseCategory.groceries;
    }

    if (matchesAny(const <String>[
      'gojek',
      'grab',
      'taxi',
      'bluebird',
      'uber',
      'pertamina',
      'shell',
      'spbu',
      'fuel',
      'bensin',
      'parkir',
      'parking',
      'tol',
      'toll',
      'mrt',
      'lrt',
      'kereta',
      'commuter',
    ])) {
      return ExpenseCategory.transport;
    }

    if (matchesAny(const <String>[
      'pln',
      'pdam',
      'telkom',
      'indihome',
      'biznet',
      'electric',
      'electricity',
      'water',
      'internet',
      'utility',
      'utilities',
      'bill',
      'token',
      'pulsa',
    ])) {
      return ExpenseCategory.bills;
    }

    if (matchesAny(const <String>[
      'hotel',
      'resort',
      'garuda',
      'airlines',
      'airasia',
      'batik air',
      'citilink',
      'flight',
      'tiket',
      'traveloka',
      'booking',
      'villa',
      'airport',
    ])) {
      return ExpenseCategory.travel;
    }

    if (matchesAny(const <String>[
      'uniqlo',
      'zara',
      'h&m',
      'shopee',
      'tokopedia',
      'blibli',
      'lazada',
      'ikea',
      'ace hardware',
      'electronics',
      'mall',
      'store',
      'apparel',
    ])) {
      return ExpenseCategory.shopping;
    }

    return ExpenseCategory.other;
  }
}

class ExpenseLineItem {
  const ExpenseLineItem({
    required this.name,
    this.quantity = 1,
    this.unitPrice,
    required this.total,
  });

  final String name;
  final double quantity;
  final double? unitPrice;
  final double total;

  ExpenseLineItem copyWith({
    String? name,
    double? quantity,
    double? unitPrice,
    bool clearUnitPrice = false,
    double? total,
  }) {
    return ExpenseLineItem(
      name: name ?? this.name,
      quantity: quantity ?? this.quantity,
      unitPrice: clearUnitPrice ? null : (unitPrice ?? this.unitPrice),
      total: total ?? this.total,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'name': name,
      'quantity': quantity,
      'unitPrice': unitPrice,
      'total': total,
    };
  }

  factory ExpenseLineItem.fromJson(Map<String, dynamic> json) {
    return ExpenseLineItem(
      name: (json['name'] as String?) ?? '',
      quantity: (json['quantity'] as num?)?.toDouble() ?? 1.0,
      unitPrice: (json['unitPrice'] as num?)?.toDouble(),
      total: (json['total'] as num?)?.toDouble() ?? 0.0,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ExpenseLineItem &&
        other.name == name &&
        other.quantity == quantity &&
        other.unitPrice == unitPrice &&
        other.total == total;
  }

  @override
  int get hashCode => Object.hash(name, quantity, unitPrice, total);
}

class Expense {
  const Expense({
    required this.id,
    required this.vendorName,
    required this.total,
    this.currency = 'IDR',
    required this.documentDate,
    required this.category,
    this.paymentMethod,
    this.subtotal,
    this.tax,
    this.discount,
    this.lineItems = const <ExpenseLineItem>[],
    this.notes,
    this.isAiExtracted = false,
  });

  final String id;
  final String vendorName;
  final double total;
  final String currency;
  final DateTime documentDate;
  final ExpenseCategory category;
  final String? paymentMethod;
  final double? subtotal;
  final double? tax;
  final double? discount;
  final List<ExpenseLineItem> lineItems;
  final String? notes;
  final bool isAiExtracted;

  Expense copyWith({
    String? id,
    String? vendorName,
    double? total,
    String? currency,
    DateTime? documentDate,
    ExpenseCategory? category,
    String? paymentMethod,
    bool clearPaymentMethod = false,
    double? subtotal,
    bool clearSubtotal = false,
    double? tax,
    bool clearTax = false,
    double? discount,
    bool clearDiscount = false,
    List<ExpenseLineItem>? lineItems,
    String? notes,
    bool clearNotes = false,
    bool? isAiExtracted,
  }) {
    return Expense(
      id: id ?? this.id,
      vendorName: vendorName ?? this.vendorName,
      total: total ?? this.total,
      currency: currency ?? this.currency,
      documentDate: documentDate ?? this.documentDate,
      category: category ?? this.category,
      paymentMethod:
          clearPaymentMethod ? null : (paymentMethod ?? this.paymentMethod),
      subtotal: clearSubtotal ? null : (subtotal ?? this.subtotal),
      tax: clearTax ? null : (tax ?? this.tax),
      discount: clearDiscount ? null : (discount ?? this.discount),
      lineItems: lineItems ?? this.lineItems,
      notes: clearNotes ? null : (notes ?? this.notes),
      isAiExtracted: isAiExtracted ?? this.isAiExtracted,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'vendorName': vendorName,
      'total': total,
      'currency': currency,
      'documentDate': documentDate.toIso8601String(),
      'category': category.name,
      'paymentMethod': paymentMethod,
      'subtotal': subtotal,
      'tax': tax,
      'discount': discount,
      'lineItems': lineItems.map((item) => item.toJson()).toList(),
      'notes': notes,
      'isAiExtracted': isAiExtracted,
    };
  }

  factory Expense.fromJson(Map<String, dynamic> json) {
    final rawItems = json['lineItems'];
    final parsedItems = rawItems is List
        ? rawItems
            .whereType<Map<String, dynamic>>()
            .map(ExpenseLineItem.fromJson)
            .toList()
        : const <ExpenseLineItem>[];

    final rawDate = json['documentDate'] as String?;
    final parsedDate = rawDate != null ? DateTime.tryParse(rawDate) : null;

    return Expense(
      id: (json['id'] as String?) ?? '',
      vendorName: (json['vendorName'] as String?) ?? '',
      total: (json['total'] as num?)?.toDouble() ?? 0.0,
      currency: (json['currency'] as String?) ?? 'IDR',
      documentDate: parsedDate ?? DateTime.now(),
      category: ExpenseCategory.fromName(json['category'] as String?),
      paymentMethod: json['paymentMethod'] as String?,
      subtotal: (json['subtotal'] as num?)?.toDouble(),
      tax: (json['tax'] as num?)?.toDouble(),
      discount: (json['discount'] as num?)?.toDouble(),
      lineItems: parsedItems,
      notes: json['notes'] as String?,
      isAiExtracted: (json['isAiExtracted'] as bool?) ?? false,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! Expense) return false;
    if (other.lineItems.length != lineItems.length) return false;
    for (var i = 0; i < lineItems.length; i++) {
      if (other.lineItems[i] != lineItems[i]) return false;
    }
    return other.id == id &&
        other.vendorName == vendorName &&
        other.total == total &&
        other.currency == currency &&
        other.documentDate == documentDate &&
        other.category == category &&
        other.paymentMethod == paymentMethod &&
        other.subtotal == subtotal &&
        other.tax == tax &&
        other.discount == discount &&
        other.notes == notes &&
        other.isAiExtracted == isAiExtracted;
  }

  @override
  int get hashCode => Object.hash(
        id,
        vendorName,
        total,
        currency,
        documentDate,
        category,
        paymentMethod,
        subtotal,
        tax,
        discount,
        Object.hashAll(lineItems),
        notes,
        isAiExtracted,
      );
}
