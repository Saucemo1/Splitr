import 'dart:math';

import '../models/bill_models.dart';

/// One line of text found on a receipt photo, with its box in image
/// coordinates from 0 to 1 (top-left origin).
class TextLine {
  const TextLine(this.text, this.left, this.top, this.right, this.bottom);

  final String text;
  final double left;
  final double top;
  final double right;
  final double bottom;

  double get centerY => (top + bottom) / 2;

  static TextLine? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final text = raw['text'];
    double? n(String key) => (raw[key] as num?)?.toDouble();
    final (l, t, r, b) = (n('left'), n('top'), n('right'), n('bottom'));
    if (text is! String || l == null || t == null || r == null || b == null) {
      return null;
    }
    return TextLine(text, l, t, r, b);
  }
}

/// Turns the text lines Apple Vision reads from a receipt into a bill, using
/// the layout most receipts share: items with a price at the end of the row,
/// then a subtotal, taxes and charges, then the total, then payment lines.
///
/// It is a best effort, not a substitute for the AI scan: odd layouts,
/// faded print or prices without two decimals can be missed, which the
/// app's receipt check and item editing are there to catch.
class ReceiptTextParser {
  ReceiptTextParser({this.fallbackCurrency = 'USD', Random? random})
    : _random = random ?? Random();

  /// Used when the receipt shows no currency, or only `$`.
  final String fallbackCurrency;
  final Random _random;

  ParsedBill parse(List<TextLine> lines) {
    final rows = groupIntoRows(lines);
    final seed = _random.nextInt(1 << 32);

    final items = <BillItem>[];
    final discounts = <Charge>[];
    final taxes = <Charge>[];
    final serviceCharges = <Charge>[];
    final otherCharges = <Charge>[];
    double? subtotal;
    double? total;
    var afterSubtotal = false;
    String? pendingLabel; // A name whose price wrapped onto the next row.

    for (final row in rows) {
      final match = _amount.firstMatch(row);
      if (match == null) {
        pendingLabel = _hasLetters(row) && !_isNoise(row) ? row : null;
        continue;
      }

      var label = row.substring(0, match.start).trim();
      if (label.isEmpty && pendingLabel != null) label = pendingLabel;
      pendingLabel = null;

      final amount = _parseAmount(match);
      final words = label.toLowerCase();

      if (_subtotal.hasMatch(words)) {
        subtotal = amount.abs();
        afterSubtotal = true;
      } else if (_total.hasMatch(words) &&
          (!_tax.hasMatch(words) || words.contains('incl'))) {
        total = amount.abs();
        break; // What follows the total is payment, change and tips.
      } else if (_payment.hasMatch(words)) {
        continue;
      } else if (_tax.hasMatch(words)) {
        taxes.add(Charge(description: _clean(label), amount: amount.abs()));
      } else if (_service.hasMatch(words)) {
        serviceCharges.add(
          Charge(description: _clean(label), amount: amount.abs()),
        );
      } else if (amount < 0 || _discount.hasMatch(words)) {
        discounts.add(Charge(description: _clean(label), amount: amount.abs()));
      } else if (!_hasLetters(label) || _isNoise(label)) {
        continue;
      } else if (afterSubtotal) {
        otherCharges.add(Charge(description: _clean(label), amount: amount));
      } else if (amount > 0) {
        items.add(_item(label, amount, 'item-$seed-${items.length}'));
      }
    }

    return ParsedBill(
      items: items,
      subtotal: subtotal,
      discounts: discounts,
      taxes: taxes,
      serviceCharges: serviceCharges,
      otherCharges: otherCharges,
      grandTotal: total,
      currency: detectCurrency(lines.map((l) => l.text).join('\n')),
      source: ScanSource.onDevice,
    );
  }

  /// Joins lines that sit on the same row (a name on the left, its price on
  /// the right) into one string, top to bottom.
  static List<String> groupIntoRows(List<TextLine> lines) {
    final sorted = [...lines]..sort((a, b) => a.centerY.compareTo(b.centerY));
    final rows = <List<TextLine>>[];
    for (final line in sorted) {
      final row = rows.isEmpty ? null : rows.last;
      final anchor = row?.first;
      if (anchor != null &&
          line.centerY >= anchor.top &&
          line.centerY <= anchor.bottom) {
        row!.add(line);
      } else {
        rows.add([line]);
      }
    }
    return [
      for (final row in rows)
        (row..sort((a, b) => a.left.compareTo(b.left)))
            .map((l) => l.text.trim())
            .where((t) => t.isNotEmpty)
            .join('  '),
    ].where((r) => r.isNotEmpty).toList();
  }

  String detectCurrency(String text) {
    if (text.contains('€')) return 'EUR';
    if (text.contains('£')) return 'GBP';
    if (text.contains('₹')) return 'INR';
    final code = RegExp(r'\b(' + _currencyCodes.join('|') + r')\b')
        .firstMatch(text.toUpperCase());
    if (code != null) return code.group(1)!;
    if (text.contains(r'$')) {
      return _dollarCurrencies.contains(fallbackCurrency)
          ? fallbackCurrency
          : 'USD';
    }
    return fallbackCurrency;
  }

  static BillItem _item(String label, double total, String id) {
    var description = label;
    var quantity = 1;
    double? unitPrice;

    // "Beer  2  5.00" (columns) or "2 x Beer @ 5.00".
    final columns = RegExp(
      r'^(.*[A-Za-z].*?)\s+(\d{1,2})\s+[$€£]?\s*(\d+[.,]\d{2})$',
    ).firstMatch(description);
    if (columns != null) {
      description = columns.group(1)!;
      quantity = int.parse(columns.group(2)!);
      unitPrice = _toDouble(columns.group(3)!);
    } else {
      final at = RegExp(r'\s*@\s*[$€£]?\s*(\d+[.,]\d{2})\s*$')
          .firstMatch(description);
      if (at != null) {
        unitPrice = _toDouble(at.group(1)!);
        description = description.substring(0, at.start);
      }
      final leading = RegExp(r'^(\d{1,2})\s*[xX×]?\s+(.*[A-Za-z].*)$')
          .firstMatch(description);
      if (leading != null) {
        quantity = int.parse(leading.group(1)!);
        description = leading.group(2)!;
      }
    }

    if (quantity < 1) quantity = 1;
    if (quantity > 1) unitPrice ??= ((total / quantity) * 100).round() / 100;
    return BillItem(
      id: id,
      description: _clean(description),
      quantity: quantity,
      unitPrice: quantity > 1 ? unitPrice : null,
      totalPrice: total,
    );
  }

  static double _parseAmount(RegExpMatch match) {
    final value = _toDouble(
      '${match.namedGroup('whole')}.${match.namedGroup('cents')}',
    );
    final negative =
        match.namedGroup('minus') != null || match.namedGroup('trail') != null;
    return negative ? -value : value;
  }

  static double _toDouble(String text) {
    final digits = text.replaceAll(RegExp(r"[^\d.,]"), '');
    final lastSep = digits.lastIndexOf(RegExp(r'[.,]'));
    if (lastSep < 0) return double.parse(digits);
    final whole = digits.substring(0, lastSep).replaceAll(RegExp(r'[.,]'), '');
    return double.parse('$whole.${digits.substring(lastSep + 1)}');
  }

  static String _clean(String text) => text
      .replaceAll(RegExp(r'[.·…_]{2,}'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp(r'^[\s\-:*#]+|[\s\-:*#]+$'), '')
      .trim();

  static bool _hasLetters(String text) =>
      RegExp(r'[A-Za-zÀ-ÿ]{2,}').hasMatch(text);

  static bool _isNoise(String text) => _noise.hasMatch(text.toLowerCase());

  static const _currencyCodes = [
    'USD', 'EUR', 'GBP', 'CAD', 'AUD', 'NZD', 'CHF', 'AED', 'SAR', 'QAR', //
    'EGP', 'INR', 'SGD', 'HKD', 'MXN', 'SEK', 'NOK', 'DKK', 'TRY', 'ZAR',
  ];
  static const _dollarCurrencies = [
    'USD', 'CAD', 'AUD', 'NZD', 'SGD', 'HKD', 'MXN', //
  ];

  /// A price at the end of a row: `12.50`, `$12.50`, `1,234.56`, `12,50 €`,
  /// `-3.00`, `3.00-`, `12.50 A` (a tax code).
  static final _amount = RegExp(
    r'(?<minus>[-−])?(?:[$€£₹]\s*|(?:' +
        _currencyCodes.join('|') +
        r')\s+)?(?<![\d.,])(?<whole>\d{1,3}(?:[.,]\d{3})+|\d+)[.,](?<cents>\d{2})(?![\d.,])\s*(?:[$€£₹]|' +
        _currencyCodes.join('|') +
        r')?\s*(?<trail>-)?\s*(?:[A-Z*]{1,2})?\s*$',
  );

  static final _subtotal = RegExp(
    r'sub\s*-?\s*total|net\s+total|sous[\s-]?total|zwischensumme|subtotale',
  );
  static final _total = RegExp(
    r'\b(grand\s+total|total|amount\s+due|balance\s+due|total\s+due|to\s+pay|summe|gesamt|totale|importe)\b',
  );
  static final _tax = RegExp(
    r'\b(tax|taxes|vat|gst|hst|pst|qst|mwst|ust|iva|tva)\b',
  );
  static final _service = RegExp(
    r'\b(service|svc|serv\.?\s*chg|gratuity|tip|tips|servizio|servicio|servi[cç]o|bedienung|trinkgeld|pourboire|propina|mancia)\b',
  );
  static final _discount = RegExp(
    r'\b(discount|disc|promo|coupon|voucher|reduction|rabatt|happy\s+hour)\b',
  );
  static final _payment = RegExp(
    r'\b(cash|change|card|visa|master\s*card|amex|debit|credit|tendered|paid|payment|rounding|apple\s+pay|auth|approval)\b',
  );
  static final _noise = RegExp(
    r'\b(table|guests?|covers?|server|cashier|order|check|chk|invoice|receipt|tel|phone|www|thank)\b|\d{1,2}[/.-]\d{1,2}[/.-]\d{2,4}|\d{1,2}:\d{2}',
  );
}
