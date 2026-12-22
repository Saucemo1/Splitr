part of 'receipt_text_parser.dart';

/// A receipt printed as a table: a column each for name, price, quantity
/// and total, in either direction. Rewrites its rows the way the parser
/// reads best ("3 x رغيف  210.00"), with what each row's own arithmetic
/// (price × quantity = total) shows to be the total and the quantity.
class _ReceiptTable {
  _ReceiptTable._(this.rows, this.proofs);

  /// Items first, then charges, then totals.
  final List<String> rows;

  /// How many rows had a price, a quantity and a total that agree.
  final int proofs;

  static final _heading = RegExp(
    'صنف|سعر|كميه|عدد|اجمالي|القيمه|المنتج|الوحده|'
    r'\b(item|qty|gty|qnt|quantity|price|total|amount|value|u\.?p|description)\b',
  );

  /// Table readings of [lines] grouped in rows: none when it is no table.
  static Iterable<_ReceiptTable> of(
    List<List<TextLine>> lines, {
    required int decimals,
  }) {
    final rows = [
      for (final row in lines)
        if (row.isNotEmpty) _Row(row),
    ];
    var start = 0;
    var headed = false;
    for (final (i, row) in rows.indexed) {
      final words = row.texts.map((t) => _fold(t.text)).join('  ');
      final hits = _heading.allMatches(words).map((m) => m.group(0)).toSet();
      if (hits.length >= 2 && row.numbers.every((n) => !n.cents)) {
        (start, headed) = (i + 1, true);
        break;
      }
    }
    final found = [
      for (final right in const [false, true])
        ?_build(rows, start, headed, right: right, decimals: decimals),
    ];
    return found..sort((a, b) => b.proofs.compareTo(a.proofs));
  }

  static String _fold(String text) =>
      ReceiptTextParser._forMatching(ReceiptTextParser.fixKnownWords(text))
          .replaceAll('ة', 'ه');

  static bool _isSummary(String text) {
    final words = ReceiptTextParser._forMatching(
      ReceiptTextParser.fixKnownWords(text),
    );
    return ReceiptTextParser._subtotal.hasMatch(words) ||
        ReceiptTextParser._total.hasMatch(words) ||
        ReceiptTextParser._tax.hasMatch(words) ||
        ReceiptTextParser._service.hasMatch(words) ||
        ReceiptTextParser._delivery.hasMatch(words) ||
        ReceiptTextParser._discount.hasMatch(words) ||
        ReceiptTextParser._payment.hasMatch(words);
  }

  static _ReceiptTable? _build(
    List<_Row> rows,
    int start,
    bool headed, {
    required bool right,
    required int decimals,
  }) {
    double edge(_Number n) => right ? n.right : n.left;
    _Number outer(List<_Number> n) => right ? n.last : n.first;

    // Where the totals stand, so a row whose own total was not read is
    // noticed.
    final edges = [
      for (final row in rows.skip(start))
        if (row.numbers.length >= 2) edge(outer(row.numbers)),
    ]..sort();
    final column = edges.isEmpty ? null : edges[edges.length ~/ 2];

    // A plain list, a name and a price a row, has its prices in one column.
    final priced = [
      for (final row in rows)
        if (row.numbers.isNotEmpty &&
            row.name.isNotEmpty &&
            outer(row.numbers).cents)
          edge(outer(row.numbers)),
    ]..sort();
    final prices = priced.length < 4 ? null : priced[priced.length ~/ 2];

    // "بيبسي 2": every name ends with its count.
    final tail = RegExp(r'^(.*\D)\s(\d{1,2})$');
    final named = [
      for (final row in rows.skip(start))
        if (row.numbers.isNotEmpty &&
            row.name.isNotEmpty &&
            outer(row.numbers).cents &&
            !row.texts.any((t) => _isSummary(t.text)))
          row.name,
    ];
    final tailed = named.length >= 3 && named.every(tail.hasMatch);

    // Where the quantities stand: the whole number of every row whose price
    // and quantity multiply to its total.
    final countsAt = <double>[
      for (final row in rows.skip(start))
        if (row.numbers.length == 3)
          for (final a in row.numbers)
            for (final b in row.numbers)
              if (a != b &&
                  a != outer(row.numbers) &&
                  b != outer(row.numbers) &&
                  a.value == a.value.roundToDouble() &&
                  (a.value < b.value || b.cents) &&
                  (a.value * b.value - outer(row.numbers).value).abs() < 0.011)
                a.left,
    ]..sort();
    final countAt = countsAt.isEmpty ? null : countsAt[countsAt.length ~/ 2];

    final items = <String>[];
    var sum = 0.0;
    var proofs = tailed ? named.length : 0;
    String? waiting; // A name whose numbers are on the next row.
    var end = rows.length;
    for (var i = start; i < rows.length; i++) {
      final row = rows[i];
      var name = row.name;
      final last = tailed ? tail.firstMatch(name) : null;
      if (last != null) name = last.group(1)!.trim();
      final numbers = [
        for (final n in row.numbers)
          if (!n.times) n,
      ];
      final counts = [
        for (final n in row.numbers)
          if (n.times) n.value,
        ...row.countsInName,
        if (last != null) double.parse(last.group(2)!),
      ];
      final read = numbers.isEmpty
          ? null
          : _amounts(
              numbers,
              counts,
              outer(numbers),
              column,
              edge,
              countAt: countAt,
              signed: row.numbers.any((n) => n.times),
            );
      final summary = row.texts.any((t) => _isSummary(t.text));
      if (summary && (read == null || !read.proved)) {
        if (items.isEmpty && !headed) continue;
        end = i;
        break;
      }
      if (read == null) {
        waiting = name.isEmpty ? null : name;
        continue;
      }
      if (name.isEmpty) {
        if (items.length > 1 && (read.total - sum).abs() < 0.011) {
          end = i; // The sum of the column, printed without a label.
          break;
        }
        if (waiting == null && !headed) continue;
      }
      final noise = ReceiptTextParser._noise.hasMatch(
        ReceiptTextParser._forMatching(row.all),
      );
      final listed =
          prices != null &&
          outer(numbers).cents &&
          (edge(outer(numbers)) - prices).abs() < 0.06;
      if (!read.proved && (noise || (!headed && items.isEmpty && !listed))) {
        waiting = null;
        continue;
      }
      if (!headed && !read.proved && !outer(numbers).cents) continue;
      if (read.proved) proofs++;
      sum += read.total;
      final label = name.isEmpty ? (waiting ?? '') : name;
      waiting = null;
      if (read.total <= 0) continue;
      final amount = read.total.toStringAsFixed(decimals);
      items.add(
        read.count == null || label.isEmpty
            ? '$label  $amount'
            : '${read.count} x ${_withoutCount(label, read.count!)}  $amount',
      );
    }
    if (items.isEmpty || (!headed && proofs == 0 && items.length < 3)) {
      return null;
    }
    return _ReceiptTable._([
      ...items,
      ..._summary(rows, end, sum, items.length, decimals),
    ], proofs);
  }

  /// "رغيف 3 x" without the quantity, once that is known.
  static String _withoutCount(String name, int count) => name
      .replaceFirst(RegExp('^$count\\s*[xX×*]?\\s+'), '')
      .replaceFirst(RegExp('\\s+(?:$count\\s*[xX×*]|[xX×*]\\s*$count)\$'), '');

  /// A row's total and quantity. The outermost number is the total, unless
  /// it stands in another column; the others should multiply to it.
  static ({double total, int? count, bool proved}) _amounts(
    List<_Number> numbers,
    List<double> counts,
    _Number outer,
    double? column,
    double Function(_Number) edge, {
    required double? countAt,
    required bool signed,
  }) {
    int? whole(double n) =>
        n >= 1 && n <= 99 && (n - n.round()).abs() < 1e-6 ? n.round() : null;
    final others = [
      for (final n in numbers)
        if (!identical(n, outer)) n.value,
      ...counts,
    ];
    final total = outer.value;
    for (var a = 0; a < others.length; a++) {
      for (var b = 0; b < others.length; b++) {
        if (a == b) continue;
        final (unit, count) = (others[a], others[b]);
        if (unit <= 0 || count <= 0) continue;
        // The count is the whole number; weights (0.75 kg) count as one.
        if (whole(count) == null && whole(unit) != null) continue;
        final weighed = unit < 1; // 0.63 kg × 49.00, not 49 of them.
        // A unit price can be printed rounded to one decimal.
        final rounded = (unit * 10 - (unit * 10).round()).abs() < 1e-6;
        final slack = rounded && count >= 2 && total != total.roundToDouble()
            ? count * 0.1 + 0.005
            : 0.011;
        if (total > 0 && (unit * count - total).abs() < slack) {
          // Two whole numbers: the smaller is likelier the count, unless
          // one was printed as a count.
          final swap =
              whole(unit) != null &&
              whole(count) != null &&
              unit < count &&
              !counts.contains(count);
          return (
            total: total,
            count: weighed ? 1 : whole(swap ? unit : count) ?? 1,
            proved: true,
          );
        }
      }
    }
    if (total > 0 && numbers.any((n) => n != outer && n.value == total)) {
      return (total: total, count: 1, proved: false);
    }
    // "2 X 34.21 ... 9.58  77.99": with the tax in its own column the row
    // doesn't multiply out, but the count is plain.
    if (counts.length == 1 && total > 0) {
      return (total: total, count: whole(counts.single), proved: signed);
    }
    // The total itself was not read: price × quantity gives it.
    if (column != null &&
        (edge(outer) - column).abs() > 0.08 &&
        others.length == 1) {
      final count = whole(others.single) ?? whole(total);
      if (count != null) {
        return (total: total * others.single, count: count, proved: false);
      }
    }
    if (others.length == 1 && others.single > 0) {
      final other = others.single;
      final at = numbers.firstWhere((n) => n != outer, orElse: () => outer);
      // Which column it stands in tells a quantity from a unit price.
      final isCount =
          whole(other) != null &&
          !at.cents &&
          (countAt == null || (at.left - countAt).abs() < 0.05);
      if (isCount) return (total: total, count: whole(other), proved: false);
      final times = whole(total / other);
      if (times != null) return (total: total, count: times, proved: false);
      if (whole(other) case final count? when !at.cents) {
        return (total: total, count: count, proved: false);
      }
    }
    return (total: total, count: null, proved: false);
  }

  /// The charges and totals after the items, each label with its amount
  /// beside it or, in a box, under it.
  static List<String> _summary(
    List<_Row> rows,
    int start,
    double items,
    int count,
    int decimals,
  ) {
    final pairs = <({String label, double value})>[];
    final loose = <_Number>[];
    final after = [for (final row in rows.skip(start)) row];
    final open = [
      for (final row in after) [...row.numbers],
    ];
    final alone = <(int, _Text)>[];
    for (final (i, row) in after.indexed) {
      final labels = <_Text>[];
      for (final text in row.texts) {
        if (text.after case final value?) {
          pairs.add((label: text.text, value: value));
        } else {
          labels.add(text);
        }
      }
      // The nearest label and number first, with nothing in between.
      final near = [
        for (final l in labels)
          for (final n in open[i])
            (label: l, number: n, gap: max(l.left - n.right, n.left - l.right)),
      ]..sort((a, b) => a.gap.compareTo(b.gap));
      for (final p in near) {
        if (!labels.contains(p.label) || !open[i].contains(p.number)) continue;
        labels.remove(p.label);
        open[i].remove(p.number);
        var value = p.number.value;
        // "349.5  7  اجمالي": the nearest is how many items there were.
        if (_isSummary(p.label.text) && labels.isEmpty && !p.number.cents) {
          for (final n in [...open[i]]) {
            if (n.value <= value) continue;
            value = n.value;
            open[i].remove(n);
          }
        }
        pairs.add((label: p.label.text, value: value));
      }
      alone.addAll([for (final l in labels) (i, l)]);
    }
    for (final (i, label) in alone) {
      if (!_isSummary(label.text)) continue;
      below:
      for (final j in [i + 1, i - 1, i + 2, i + 3]) {
        if (j < 0 || j >= after.length) continue;
        for (final n in open[j]) {
          if (n.left < label.right && n.right > label.left) {
            open[j].remove(n);
            pairs.add((label: label.text, value: n.value));
            break below;
          }
        }
      }
    }
    for (final numbers in open) {
      loose.addAll(numbers);
    }

    final charges = <String>[];
    final unknown = <({String label, double value})>[
      for (final n in loose) (label: '', value: n.value),
    ];
    final totals = <({String label, double value, bool sub})>[];
    var extra = 0.0;
    for (final pair in pairs) {
      final words = ReceiptTextParser._forMatching(
        ReceiptTextParser.fixKnownWords(pair.label),
      );
      final sub = ReceiptTextParser._subtotal.hasMatch(words);
      if (pair.value == 0) continue;
      if (sub || ReceiptTextParser._isTotal(words)) {
        totals.add((label: pair.label, value: pair.value, sub: sub));
      } else if (ReceiptTextParser._payment.hasMatch(words)) {
        continue;
      } else {
        final off = ReceiptTextParser._discount.hasMatch(words);
        final charge =
            ReceiptTextParser._tax.hasMatch(words) ||
            ReceiptTextParser._service.hasMatch(words) ||
            ReceiptTextParser._delivery.hasMatch(words);
        if (!off && !charge) {
          unknown.add(pair);
          continue;
        }
        extra += off ? -pair.value.abs() : pair.value.abs();
        charges.add(
          '${pair.label}  ${pair.value.abs().toStringAsFixed(decimals)}',
        );
      }
    }
    bool near(double a, double b) => (a - b).abs() < 0.011;
    // A total that the items and charges come to settles it, whatever a
    // creased subtotal says.
    final due = [
      for (final t in totals)
        if (!t.sub) t,
    ]..sort((a, b) => b.value.compareTo(a.value));
    List<String> settled(double value, [List<String> more = const []]) => [
      if (charges.isNotEmpty || more.isNotEmpty)
        'Subtotal  ${items.toStringAsFixed(decimals)}',
      ...charges,
      ...more,
      'Total  ${value.toStringAsFixed(decimals)}',
    ];
    if (count > 1) {
      for (final (i, t) in due.indexed) {
        if (near(t.value, items + extra)) {
          // With no charge read, a smaller total that fits is only the sum
          // before one.
          if (i == 0 || extra != 0) return settled(t.value);
          break;
        }
        // A charge whose name was not made out ("خلمة" for "خدمة"), or an
        // unusual one, is exactly what is missing.
        final gap = t.value - items - extra;
        if (gap < 0.01) continue;
        final named = unknown.where((u) => u.label.isNotEmpty).toList();
        final all = named.fold(0.0, (a, u) => a + u.value);
        final fits = named.length > 1 && near(all, gap)
            ? named
            : unknown.where((u) => near(u.value, gap)).take(1);
        if (fits.isNotEmpty) {
          return settled(t.value, [
            for (final u in fits)
              '${u.label.isEmpty ? 'رسوم' : u.label}  '
                  '${u.value.toStringAsFixed(decimals)}',
          ]);
        }
      }
      if (due.isEmpty && unknown.any((u) => near(u.value, items + extra))) {
        return settled(
          unknown.firstWhere((u) => near(u.value, items + extra)).value,
        );
      }
    }
    return [
      ...charges,
      for (final t in totals)
        '${t.label}  ${t.value.toStringAsFixed(decimals)}',
    ];
  }
}

class _Number {
  _Number(
    this.value,
    this.left,
    this.right, {
    this.cents = false,
    this.times = false,
  });

  final double value;
  final double left;
  final double right;

  /// Printed with decimals.
  final bool cents;

  /// Printed as a count: "x2", "3 ×".
  final bool times;
}

class _Text {
  _Text(this.text, this.left, this.right, {this.after});

  final String text;
  final double left;
  final double right;

  /// The amount printed in the same piece of text ("الاجمالي : 200.00").
  final double? after;
}

/// One row, its numbers told apart from its words.
class _Row {
  _Row(List<TextLine> lines) {
    for (final line in [...lines]..sort((a, b) => a.left.compareTo(b.left))) {
      _add(line);
    }
    numbers.sort((a, b) => a.left.compareTo(b.left));
  }

  final texts = <_Text>[];
  final numbers = <_Number>[];
  final countsInName = <double>[];

  static const _currency =
      r'(?:ج\s?\.?\s?م\.?|ر\s?\.\s?س\.?|د\s?\.\s?إ\.?|جنيه|جنية|ريال|درهم|L\.?E\.?|EGP|SAR|AED|USD|[$€£])';
  static const _digits =
      r'-?\d{1,3}(?:,\d{3})+(?:\.\d{1,3})?|-?\d{1,6}(?:[.,]\d{1,3})?';
  static final _number = RegExp(
    // Up to two letters of a currency read badly ("AE 39").
    '^[^\\d\\p{L}-]*(?:$_currency|[A-Z]{1,2}\\s)?\\s*($_digits)\\s*$_currency?[^\\d\\p{L}%]*\$',
    unicode: true,
    caseSensitive: false,
  );
  static final _count = RegExp(
    r'^(?:[xX×*]\s*(\d{1,2})|(\d{1,2})\s*[xX×*])\.?$',
  );
  static final _numbersOnly = RegExp('^(?:(?:$_digits)\\s+)+(?:$_digits)\$');
  static final _labelled = RegExp(
    '^(.*?)(?:\\s*:\\s*|\\s+)($_digits)\\s*$_currency?\\s*\$',
    caseSensitive: false,
  );
  static final _countInName = RegExp(
    r'(?:^|\s)(?:(\d{1,2})\s*[xX×*]|[xX×*]\s*(\d{1,2}))(?=\s|$)|^(\d{1,2})\s+(?=\D)',
  );

  static double _value(String digits) {
    final minus = digits.startsWith('-');
    var text = digits.replaceFirst('-', '');
    if (RegExp(r'^\d{1,3}(?:,\d{3})+(?:\.\d+)?$').hasMatch(text)) {
      text = text.replaceAll(',', '');
    }
    final value = double.parse(text.replaceAll(',', '.'));
    return minus ? -value : value;
  }

  void _add(TextLine line) {
    var text = ReceiptTextParser.withoutRules(
      ReceiptTextParser.normalizeDigits(line.text),
    );
    if (text.isEmpty) return;
    if (text.startsWith(RegExp(r'\.\d'))) text = '0$text';
    // "2", "X", "34.21": the number before the sign is a count.
    final sign = RegExp(r'^[xX×](?:\s+|$)|\s[xX×]$').firstMatch(text);
    if (sign != null &&
        numbers.isNotEmpty &&
        texts.isEmpty &&
        !numbers.last.cents) {
      final n = numbers.removeLast();
      numbers.add(_Number(n.value, n.left, n.right, times: true));
      text = text.replaceRange(sign.start, sign.end, '');
      if (text.isEmpty) return;
    }
    if (_count.firstMatch(text) case final m?) {
      numbers.add(
        _Number(
          double.parse(m.group(1) ?? m.group(2)!),
          line.left,
          line.right,
          times: true,
        ),
      );
      return;
    }
    if (_number.firstMatch(_unsmudged(text)) case final m?) {
      final digits = m.group(1)!;
      numbers.add(
        _Number(
          _value(digits),
          line.left,
          line.right,
          cents: digits.contains(RegExp('[.,]')),
        ),
      );
      return;
    }
    if (_numbersOnly.hasMatch(text)) {
      final all = text.split(RegExp(r'\s+'));
      final each = (line.right - line.left) / all.length;
      for (final (i, digits) in all.indexed) {
        numbers.add(
          _Number(
            _value(digits),
            line.left + each * i,
            line.left + each * (i + 1),
            cents: digits.contains(RegExp('[.,]')),
          ),
        );
      }
      return;
    }
    if (!ReceiptTextParser._hasLetters(text)) return;
    // A currency on its own ("64.00  جنيه") names nothing.
    if (RegExp('^(?:$_currency|جنيا)\$', caseSensitive: false).hasMatch(text)) {
      return;
    }
    final arabic = RegExp('[\u0621-\u064A]').hasMatch(text);
    // An amount read together with the words beside it.
    if (_labelled.firstMatch(text) case final m?
        when ReceiptTextParser._hasLetters(m.group(1)!)) {
      final digits = m.group(2)!;
      final colon = text
          .substring(m.group(1)!.length)
          .trimLeft()
          .startsWith(':');
      final cents = digits.contains(RegExp(r'[.,]\d'));
      if (_ReceiptTable._isSummary(m.group(1)!) && (colon || cents)) {
        texts.add(
          _Text(m.group(1)!, line.left, line.right, after: _value(digits)),
        );
        return;
      }
      if (cents) {
        // Arabic ends at the left.
        final x = arabic ? line.left : line.right;
        numbers.add(_Number(_value(digits), x, x, cents: true));
        texts.add(_Text(m.group(1)!, line.left, line.right));
        return;
      }
    }
    // A price or weight read together with the name after it.
    final before = RegExp(r'^(\d{1,4}[.,]\d{2,3})\s+(?=\D)').firstMatch(text);
    if (before != null &&
        ReceiptTextParser._hasLetters(text.substring(before.end))) {
      final x = arabic ? line.right : line.left;
      numbers.add(_Number(_value(before.group(1)!), x, x, cents: true));
      text = text.substring(before.end);
    }
    for (final m in _countInName.allMatches(text)) {
      countsInName.add(double.parse((m.group(1) ?? m.group(2) ?? m.group(3))!));
    }
    texts.add(_Text(text, line.left, line.right));
  }

  /// "381. GOLE" and "486-18LE" as the amounts they are: letters that look
  /// like zeros before a currency, a dash for the dot.
  static String _unsmudged(String text) {
    final m = RegExp(
      r'^(\d[\dGOQD]*)\s*[.,-]\s*(\d[\dGOQD]|[GOQD]{1,2}|[GOQD]\d)\s*(?:L?\.?E\.?)$',
    ).firstMatch(text);
    if (m == null) return text;
    String zeros(String t) => t.replaceAll(RegExp('[GOQD]'), '0');
    return '${zeros(m.group(1)!)}.${zeros(m.group(2)!).padRight(2, '0')} LE';
  }

  String get all => texts.map((t) => t.text).join(' ');

  /// The words, in reading order.
  String get name {
    final words = [
      for (final t in texts)
        if (ReceiptTextParser._hasLetters(t.text) &&
            // A tax code after the price ("F1", "T1").
            !(RegExp(r'^[A-Z]\d?$').hasMatch(t.text) &&
                numbers.any((n) => n.left < t.left)))
          t.text,
    ];
    final arabic = RegExp('[\u0621-\u064A]').hasMatch(words.join());
    return (arabic ? words.reversed : words).join(' ');
  }
}
