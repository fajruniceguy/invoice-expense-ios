import 'package:intl/intl.dart';

class CurrencyFormatter {
  CurrencyFormatter._();

  static String symbolFor(String currency) {
    final normalized = currency.toUpperCase();
    return switch (normalized) {
      'IDR' => 'Rp',
      'USD' => r'$',
      'SGD' => r'S$',
      'EUR' => '€',
      _ => normalized,
    };
  }

  static String format(double amount, {String currency = 'IDR'}) {
    final normalized = currency.toUpperCase();
    if (normalized == 'IDR') {
      final hasFraction = (amount - amount.truncateToDouble()).abs() > 0.001;
      final formatter = NumberFormat.currency(
        locale: 'id_ID',
        symbol: 'Rp ',
        decimalDigits: hasFraction ? 2 : 0,
      );
      return formatter.format(amount);
    }

    final symbol = switch (normalized) {
      'USD' => r'$',
      'SGD' => r'S$',
      'EUR' => '€',
      _ => '$normalized ',
    };

    return NumberFormat.currency(
      locale: 'en_US',
      symbol: symbol,
      decimalDigits: 2,
    ).format(amount);
  }

  /// Formats a numeric amount cleanly for editable text fields
  /// (e.g., `36.000` for IDR, `36.50` for USD).
  static String formatEditableAmount(double amount, {String currency = 'IDR'}) {
    final normalized = currency.toUpperCase();
    final hasFraction = (amount - amount.truncateToDouble()).abs() > 0.001;
    if (normalized == 'IDR') {
      final pattern = hasFraction ? '#,##0.##' : '#,##0';
      return NumberFormat(pattern, 'id_ID').format(amount);
    }
    if (hasFraction) {
      return NumberFormat('#,##0.00', 'en_US').format(amount);
    }
    return NumberFormat('#,##0', 'en_US').format(amount);
  }

  /// Parses an editable amount string back to `double`, stripping thousand separators
  /// cleanly for both IDR (`36.000`, `1.250.000,50`) and non-IDR (`1,250.50`).
  static double? parseEditableAmount(String raw, {String currency = 'IDR'}) {
    final trimmed = raw.trim().replaceAll(' ', '');
    if (trimmed.isEmpty) return null;

    final normalized = currency.toUpperCase();
    if (normalized == 'IDR') {
      final hasDot = trimmed.contains('.');
      final hasComma = trimmed.contains(',');

      if (hasDot && hasComma) {
        // e.g. "1.250.000,50"
        return double.tryParse(trimmed.replaceAll('.', '').replaceAll(',', '.'));
      }
      if (hasDot) {
        // Treat dots as thousand separators when formatted like "36.000" or "1.250.000"
        final parts = trimmed.split('.');
        final looksLikeThousands =
            parts.length > 2 || (parts.length == 2 && parts.last.length == 3);
        final cleaned = looksLikeThousands ? trimmed.replaceAll('.', '') : trimmed;
        return double.tryParse(cleaned);
      }
      if (hasComma) {
        final parts = trimmed.split(',');
        final looksLikeThousands =
            parts.length > 2 || (parts.length == 2 && parts.last.length == 3);
        final cleaned = looksLikeThousands
            ? trimmed.replaceAll(',', '')
            : trimmed.replaceAll(',', '.');
        return double.tryParse(cleaned);
      }
      return double.tryParse(trimmed);
    }

    // Non-IDR: commas are thousand separators, dot is decimal.
    return double.tryParse(trimmed.replaceAll(',', ''));
  }

  static String formatDate(DateTime date) {
    return DateFormat('d MMM yyyy', 'en_US').format(date);
  }

  static String formatShortDate(DateTime date) {
    return DateFormat('d MMM', 'en_US').format(date);
  }

  static String formatMonthYear(DateTime date) {
    return DateFormat('MMMM yyyy', 'en_US').format(date);
  }
}
