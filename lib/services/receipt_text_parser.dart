import 'dart:math';

import 'package:flutter/foundation.dart' show listEquals;

import '../models/bill_models.dart';

part 'receipt_table.dart';

/// One line of text found on a receipt photo, with its box in image
/// coordinates from 0 to 1 (top-left origin).
class TextLine {
  const TextLine(
    this.text,
    this.left,
    this.top,
    this.right,
    this.bottom, {
    this.slope,
  });

  final String text;
  final double left;
  final double top;
  final double right;
  final double bottom;

  /// How far the text drops for each unit it runs across, in the same
  /// 0–1 coordinates, measured from its first and last letters: 0 when
  /// level, above 0 when it slopes down to the right. Null when unknown.
  final double? slope;

  double get centerY => (top + bottom) / 2;
  double get centerX => (left + right) / 2;
  double get width => right - left;

  static TextLine? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final text = raw['text'];
    double? n(String key) => (raw[key] as num?)?.toDouble();
    final (l, t, r, b) = (n('left'), n('top'), n('right'), n('bottom'));
    if (text is! String || l == null || t == null || r == null || b == null) {
      return null;
    }
    return TextLine(text, l, t, r, b, slope: n('slope'));
  }
}

/// Turns the text lines Apple Vision reads from a receipt into a bill, using
/// the layout most receipts share: items with a price at one end of the row,
/// then a subtotal, taxes and charges, then the total, then payment lines.
///
/// Reads English and Arabic receipts: Western and Arabic-Indic digits, the
/// price on the right (left-to-right receipts) or on the left (Arabic), and
/// Gulf, Levant, Egyptian and North African currencies, including the
/// three-decimal dinars and rials.
///
/// It is a best effort: odd layouts,
/// faded print or handwriting can be misread, which the app's receipt check
/// and item editing are there to catch.
class ReceiptTextParser {
  ReceiptTextParser({this.fallbackCurrency = 'USD', Random? random})
    : _random = random ?? Random();

  /// Used when the receipt shows no currency, or an ambiguous one (`$`,
  /// "ريال", "دينار").
  final String fallbackCurrency;
  final Random _random;

  /// Reads the receipt several ways and keeps the reading that adds up.
  ///
  /// No one way of reading suits every receipt and every photo: how the
  /// text is split into rows (level, tilted, the camera's tall boxes), and
  /// whether a row's price is at its end or its start. So the usual way is
  /// tried first, and kept when its items, subtotal, charges and total
  /// agree. When they don't, the other ways are tried, and the one that
  /// agrees best is kept ([score]); on a tie the earlier, usual one wins.
  /// A receipt states its own sums, so a reading that matches them is
  /// almost certainly right, and one that doesn't is never preferred over
  /// the usual reading without doing better.
  ///
  /// A [thorough] reading also searches for the tilt when none of the usual
  /// ways gives a sure answer ([isSure]). It takes longer: for a photo, not
  /// for the camera's frames, which come several times a second.
  ParsedBill parse(List<TextLine> lines, {bool thorough = false}) {
    final seed = _random.nextInt(1 << 32);
    final arabicDigits = usesArabicDigits(lines.map((l) => l.text).join());
    ParsedBill? best;
    var bestScore = double.negativeInfinity;
    final groupings = <List<String>>[];
    final seen = <String>{};

    // Keeps [bill] if it beats the best so far; true once it adds up.
    // A [risky] reading counts only when it adds up.
    bool consider(ParsedBill bill, {bool risky = false}) {
      var value = score(bill);
      if (risky && value < trusted) return false;
      // One item equal to the total proves little: a reading that lost all
      // the others says the same. It stands only if no other does better.
      final lone = bill.items.length == 1 && value >= trusted;
      if (lone) value = 120;
      if (value > bestScore + 1e-9) {
        best = bill;
        bestScore = value;
      }
      return best == bill && !lone && isSure(bill);
    }

    // A table states its own sums on every row, so it is tried first.
    final currency = detectCurrency(lines.map((l) => l.text).join('\n'));
    final readings = _rowReadings(lines).toList();
    final searched = thorough ? _searchedReadings(lines).toList() : null;
    final tables = <ParsedBill>[];
    final tried = <String>{};
    for (final lined in [...readings, ...?searched?.take(12)]) {
      for (final table in _ReceiptTable.of(
        lined,
        decimals: _threeDecimalCurrencies.contains(currency) ? 3 : 2,
      )) {
        if (!tried.add(table.rows.join('\n'))) continue;
        final read = _read(table.rows, false, seed, currency: currency);
        for (final bill in [read, ?_allIncluded(read)]) {
          _proofs[bill] = table.proofs;
          if (table.proofs > 1 && bill.items.length > 1 && isSure(bill)) {
            return bill;
          }
          tables.add(bill);
        }
      }
    }

    for (final lined in readings) {
      final rows = _joinRows(lined);
      if (!seen.add(rows.join('\n'))) continue; // Same as an earlier way.
      groupings.add(rows);
      for (final startFirst in const [false, true]) {
        final bill = _read(rows, arabicDigits, seed, startFirst: startFirst);
        // The first reading that adds up and looks clean stands, unless
        // another that does so too leaves fewer names and prices alone:
        // then this one has slid prices onto the names next to theirs.
        if (consider(bill)) {
          if (!thorough) return bill;
          for (final lined in searched!.map(_joinRows)) {
            if (lined.length >= rows.length) continue;
            for (final startFirst in const [false, true]) {
              final other = _read(
                lined,
                arabicDigits,
                seed,
                startFirst: startFirst,
              );
              if (isSure(other)) return other;
            }
          }
          return bill;
        }
        if (_allIncluded(bill) case final included?
            when bill.items.length > 1 && consider(included, risky: true)) {
          return best!;
        }
        // Tax already in the prices ("VAT incl. 8.33"), not added on top.
        if (bill.taxes.isNotEmpty &&
            consider(_taxIncluded(bill), risky: true)) {
          return best!;
        }
      }
    }
    for (final bill in tables) {
      if (consider(bill)) return bill;
    }
    if (thorough) {
      for (final (i, rows) in searched!.map(_joinRows).indexed) {
        if (!seen.add(rows.join('\n'))) continue;
        for (final startFirst in const [false, true]) {
          final bill = _read(rows, arabicDigits, seed, startFirst: startFirst);
          if (consider(bill, risky: i > 0)) return bill;
        }
      }
    }
    // Last, prices printed without decimals ("Shawarma  85"): risky, as
    // any number on a row could be one, so taken only if it adds up.
    for (final rows in groupings) {
      for (final startFirst in const [false, true]) {
        final bill = _read(
          rows,
          arabicDigits,
          seed,
          startFirst: startFirst,
          wholeNumbers: true,
        );
        if (consider(bill, risky: true)) return bill;
        if (bill.taxes.isNotEmpty &&
            consider(_taxIncluded(bill), risky: true)) {
          return best!;
        }
      }
    }
    return best ?? _read(const [], arabicDigits, seed);
  }

  /// [bill] with its taxes taken as already in the prices: the tax lines
  /// are left out, so they aren't charged twice.
  static ParsedBill _taxIncluded(ParsedBill bill) => ParsedBill(
    items: bill.items,
    subtotal: bill.subtotal,
    discounts: bill.discounts,
    taxes: const [],
    serviceCharges: bill.serviceCharges,
    otherCharges: bill.otherCharges,
    grandTotal: bill.grandTotal,
    currency: bill.currency,
    source: bill.source,
  );

  /// [bill] with every charge already in the prices, when its items alone
  /// come to the total. Null when they don't, or there is no charge.
  static ParsedBill? _allIncluded(ParsedBill bill) {
    final charges = [
      ...bill.taxes,
      ...bill.serviceCharges,
      ...bill.otherCharges,
    ];
    final total = bill.grandTotal;
    if (charges.isEmpty || total == null) return null;
    final items =
        bill.items.fold(0.0, (a, i) => a + i.totalPrice) -
        bill.discounts.fold(0.0, (a, c) => a + c.amount);
    if ((items - total).abs() > 0.005) return null;
    return ParsedBill(
      items: bill.items,
      discounts: bill.discounts,
      taxes: const [],
      serviceCharges: const [],
      otherCharges: const [],
      grandTotal: total,
      currency: bill.currency,
      source: bill.source,
    );
  }

  /// The ways to split the text into rows, the usual one first, built
  /// only as they are needed.
  static Iterable<List<List<TextLine>>> _rowReadings(
    List<TextLine> lines,
  ) sync* {
    if (lines.isEmpty) {
      yield const [];
      return;
    }
    final skew = receiptSkew(lines);
    yield skew == 0 ? _rowsByOverlap(lines) : _rowsByMiddle(lines, skew);
    // Each line by its middle alone: the camera's boxes are tall and
    // overlap the rows above and below.
    yield _rowsByMiddle(lines, skew);
    yield _rowsByMiddle(lines, skew, near: 0.4);
    yield _rowsByMiddle(lines, skew, near: 0.9);
    // Bent paper, or a photo taken from the side: the tilt changes across
    // the receipt, so each line is levelled by the tilt around it.
    for (final curved in const [false, true]) {
      final bend = _bend(lines, curved: curved);
      if (bend == null) continue;
      yield _rowsByMiddle(lines, skew, level: bend);
      yield _rowsByMiddle(lines, skew, level: bend, near: 0.4);
      yield _rowsByMiddle(lines, skew, level: bend, near: 0.9);
    }
    // The tilt as measured, unrefined, and none at all.
    final measured = _measuredSkew(lines);
    if (measured != skew) yield _rowsByMiddle(lines, measured);
    if (skew != 0) {
      yield _rowsByOverlap(lines);
      yield _rowsByMiddle(lines, 0);
    }
    // By the spacing between lines, not their height: when the boxes are
    // taller than the rows are apart, every height-based way joins rows.
    final pitch = _linePitch(lines, skew);
    if (pitch != null) {
      yield _rowsByMiddle(lines, skew, within: pitch * 0.45);
    }
    // Lines stacked in one column allowed in a row (a name printed over
    // two lines beside one price).
    yield _rowsByOverlap(lines, allowStacked: true);
  }

  /// Rows for every likely tilt and spread, the ones that line the most
  /// boxes up first. For photos whose lines carry no slope to go by, or a
  /// wrong one (Arabic lines often do).
  static Iterable<List<List<TextLine>>> _searchedReadings(
    List<TextLine> lines,
  ) sync* {
    if (lines.length < 6) return;
    final heights = [for (final l in lines) l.bottom - l.top]..sort();
    final near = heights[heights.length ~/ 4] * 0.3;
    final found = <({double Function(TextLine) level, int lined})>[];
    for (var tilt = -18; tilt <= 18; tilt++) {
      for (var spread = -3; spread <= 3; spread++) {
        final (a, b) = (tilt * 0.02, spread * 0.1);
        double level(TextLine l) {
          final x = l.centerX - 0.5;
          return 0.5 + (l.centerY - 0.5 - a * x) / (1 + b * x);
        }

        final ys = [for (final l in lines) level(l)]..sort();
        var lined = 0;
        for (var i = 1; i < ys.length; i++) {
          if (ys[i] - ys[i - 1] < near) lined++;
        }
        found.add((level: level, lined: lined));
      }
    }
    found.sort((a, b) => b.lined.compareTo(a.lined));
    // A tilt that lines up fewer rows than another has slid some prices
    // past their names, however well the sums agree.
    final most = found.first.lined;
    for (final way in found.where((w) => w.lined == most).take(60)) {
      yield _rowsByMiddle(lines, 0, level: way.level);
    }
  }

  /// How far apart the rows are: the commonest step between the middles of
  /// lines one above the other in a column. Null with too few.
  static double? _linePitch(List<TextLine> lines, double skew) {
    double middle(TextLine l) => l.centerY - skew * (l.centerX - 0.5);
    final steps = <double>[];
    for (final a in lines) {
      double? next;
      for (final b in lines) {
        final step = middle(b) - middle(a);
        if (step > 0.002 && _stacked(a, b) && (next == null || step < next)) {
          next = step;
        }
      }
      if (next != null) steps.add(next);
    }
    if (steps.length < 4) return null;
    steps.sort();
    return steps[steps.length ~/ 2];
  }

  /// Whether [bill] adds up as it was read, with nothing filled in or
  /// swapped to make it. When prices slide onto the names next to them the
  /// sums can still agree, but a price is left without a name.
  static bool isSure(ParsedBill bill) =>
      score(bill) >= trusted && !(_repaired[bill] ?? false);

  /// A score this high means the reading adds up with nothing odd in it.
  static const trusted = 1000.0;

  /// How well a reading agrees with itself: its items with its subtotal,
  /// its subtotal and charges with its total, and no prices left inside
  /// names (a sign two rows were joined). Higher is better; [trusted] or
  /// more means it all adds up.
  static double score(ParsedBill bill) {
    double sum(Iterable<double> v) => v.fold(0.0, (a, b) => a + b);
    final items = sum(bill.items.map((i) => i.totalPrice));
    final extras =
        sum(
          [
            ...bill.taxes,
            ...bill.serviceCharges,
            ...bill.otherCharges,
          ].map((c) => c.amount),
        ) -
        sum(bill.discounts.map((c) => c.amount));
    final subtotal = bill.subtotal;
    final total = bill.grandTotal;
    // Receipts that round each line miss their subtotal by a few cents.
    final rounding = 0.02 * bill.items.length + 0.005;
    var value = 0.0;
    double miss(double a, double b) =>
        min((a - b).abs() / max(b.abs(), 1), 1.0);

    if (bill.items.isEmpty) return -500;
    final subtotalAgrees =
        subtotal == null || (items - subtotal).abs() <= rounding;
    final totalAgrees =
        total != null && ((subtotal ?? items) + extras - total).abs() < 0.005;
    if (subtotalAgrees && totalAgrees) value += trusted;
    if (_repaired[bill] ?? false) value -= 10;
    // Never enough to pass for adding up.
    value += 15 * min(_proofs[bill] ?? 0, 20);
    if (total != null) value += 100;
    if (subtotal != null) value += 50;
    if (subtotal != null) value -= 200 * miss(items, subtotal);
    if (total != null) value -= 200 * miss((subtotal ?? items) + extras, total);

    final priceInside = RegExp(r'\d[.,]\d{2}(?!\d)');
    for (final name in [
      for (final i in bill.items) i.description,
      for (final c in [
        ...bill.taxes,
        ...bill.serviceCharges,
        ...bill.otherCharges,
        ...bill.discounts,
      ])
        c.description,
    ]) {
      if (priceInside.hasMatch(normalizeDigits(name))) value -= 30;
    }
    return value;
  }

  /// One reading of the receipt from its rows.
  ParsedBill _read(
    List<String> rawRows,
    bool arabicDigits,
    int seed, {
    bool startFirst = false,
    bool wholeNumbers = false,
    String? currency,
  }) {
    var rows = [for (final r in rawRows) withoutRules(normalizeDigits(r))];
    currency ??= detectCurrency(rows.join('\n'));
    final amounts = _AmountPatterns.forDecimals(
      _threeDecimalCurrencies.contains(currency) ? 3 : 2,
      startFirst: startFirst,
      wholeNumbers: wholeNumbers,
    );
    (rawRows, rows) = _joinWrapped(rawRows, rows, amounts);

    final items = <BillItem>[];
    final discounts = <Charge>[];
    final taxes = <Charge>[];
    final serviceCharges = <Charge>[];
    final otherCharges = <Charge>[];
    double? subtotal;
    double? total;
    var afterSubtotal = false;
    String? pendingLabel; // A name whose price wrapped onto the next row.
    // Prices whose names weren't read (faint print, or the name printed
    // elsewhere): items before the subtotal, charges after it.
    final unnamed = <({double amount, int at, String label})>[];
    final unnamedCharges = <double>[];
    // For each item, what the "unit × quantity" in its row could be.
    final multiplied = <List<_Multiplied>>[];

    double sum(Iterable<double> values) => values.fold(0.0, (a, b) => a + b);

    /// On a receipt printed in Arabic digits, Vision reads both the round
    /// five (٥) and the zero (٠) as a Latin "0" now and then. A subtotal or
    /// total with such zeros is checked against the items: the reading that
    /// adds up is kept, and none is kept if nothing does.
    double? checked(String rawRow, double amount, double expected) {
      if (!arabicDigits || !rawRow.contains('0')) return amount.abs();
      final zeros = [
        for (var i = 0; i < rawRow.length; i++)
          if (rawRow[i] == '0') i,
      ];
      if (zeros.length > 6) return null;
      for (var mask = 0; mask < 1 << zeros.length; mask++) {
        final chars = rawRow.split('');
        for (final (bit, index) in zeros.indexed) {
          if (mask & (1 << bit) != 0) chars[index] = '5';
        }
        final reading = amounts.find(normalizeDigits(chars.join()));
        if (reading != null &&
            (reading.amount.abs() - expected).abs() < 0.005) {
          return reading.amount.abs();
        }
      }
      return null;
    }

    for (final (index, row) in rows.indexed) {
      final found = amounts.find(row);
      if (found == null) {
        pendingLabel = _hasLetters(row) && !_isNoise(row) ? row : null;
        continue;
      }

      var label = found.label;
      if (label.isEmpty && pendingLabel != null) label = pendingLabel;
      pendingLabel = null;

      final amount = found.amount;
      final words = _forMatching(fixKnownWords(label));

      if (_subtotal.hasMatch(words)) {
        // A zero is a misread (or a blank line), never a real subtotal.
        final value = checked(
          rawRows[index],
          amount,
          sum(items.map((i) => i.totalPrice)),
        );
        if (value != null && value != 0) subtotal = value;
        afterSubtotal = true;
      } else if (_isTotal(words) &&
          subtotal == null &&
          amount > 0 &&
          _largerTotalFollows(rows, index, amounts, amount)) {
        // Many receipts, Egyptian ones especially, call the amount before
        // VAT "الاجمالي" and print the real total ("المجموع النهائي")
        // after the taxes: the first "total" is then a subtotal.
        final value = checked(
          rawRows[index],
          amount,
          sum(items.map((i) => i.totalPrice)),
        );
        if (value != null) subtotal = value;
        afterSubtotal = true;
      } else if (_isTotal(words)) {
        if (amount == 0 && !arabicDigits) continue;
        final expected =
            (subtotal ?? sum(items.map((i) => i.totalPrice))) -
            sum(discounts.map((c) => c.amount)) +
            sum(
              [
                ...taxes,
                ...serviceCharges,
                ...otherCharges,
              ].map((c) => c.amount),
            );
        final value = checked(rawRows[index], amount, expected);
        if (value != null && value != 0) total = value;
        break; // What follows the total is payment, change and tips.
      } else if (_payment.hasMatch(words)) {
        continue;
      } else if (_tax.hasMatch(words)) {
        taxes.add(
          Charge(description: _chargeName(label), amount: amount.abs()),
        );
      } else if (_service.hasMatch(words)) {
        serviceCharges.add(
          Charge(description: _chargeName(label), amount: amount.abs()),
        );
      } else if (_delivery.hasMatch(words)) {
        otherCharges.add(
          Charge(description: _chargeName(label), amount: amount.abs()),
        );
      } else if (amount < 0 || _discount.hasMatch(words)) {
        discounts.add(
          Charge(description: _chargeName(label), amount: amount.abs()),
        );
      } else if (!_hasLetters(label)) {
        // A price with no name: its name may have printed elsewhere
        // (among the column headings, say). Kept aside, in case it is
        // exactly what the items are short of.
        if (amount > 0) {
          if (!afterSubtotal) {
            unnamed.add((amount: amount, at: items.length, label: label));
          } else {
            unnamedCharges.add(amount);
          }
        }
        continue;
      } else if (_noise.hasMatch(_forMatching(label)) ||
          (wholeNumbers && _isHeadcount(label))) {
        continue;
      } else if (afterSubtotal) {
        otherCharges.add(
          Charge(description: _chargeName(label), amount: amount),
        );
      } else {
        // A zero total can still be an item whose total Vision misread
        // ("00.00" for "100.00") when its unit price and quantity are there.
        final item = _item(
          label,
          amount,
          'item-$seed-${items.length}',
          priceAtEnd: found.atEnd,
        );
        if (item.totalPrice > 0) {
          items.add(item);
          multiplied.add(_multiplied(label));
        }
      }
    }

    final arabic = RegExp('[\u0621-\u064A]').hasMatch(rows.join());
    double extras() =>
        sum(
          [...taxes, ...serviceCharges, ...otherCharges].map((c) => c.amount),
        ) -
        sum(discounts.map((c) => c.amount));
    // A price that lost its first digit ("35.00" for 135.00), next to a
    // "45.00×3" that says so: put right when that is exactly what the
    // items are short of, and only one item could be.
    final owed = subtotal ?? (total == null ? null : total - extras());
    if (owed != null) {
      final short = owed - sum(items.map((i) => i.totalPrice));
      final fits = [
        for (final (index, readings) in multiplied.indexed)
          if (short.abs() > 0.005)
            for (final m in readings)
              if ((m.total - items[index].totalPrice - short).abs() < 0.005)
                (index, m),
      ];
      if (fits.map((f) => f.$1).toSet().length == 1) {
        final (index, m) = fits.first;
        items[index] = BillItem(
          id: items[index].id,
          description: items[index].description,
          quantity: m.count,
          unitPrice: m.count > 1 ? m.unit : null,
          totalPrice: m.total,
        );
      }
    }
    // The items short by exactly what some unnamed prices come to: those
    // are the items. Only when one set of them fits, never a guess.
    var fixed = false;
    final itemsShort = subtotal ?? (total == null ? null : total - extras());
    if (itemsShort != null && unnamed.isNotEmpty) {
      final count = items.length + unnamed.length;
      final chosen = _onlySet(
        [for (final u in unnamed) u.amount],
        itemsShort - sum(items.map((i) => i.totalPrice)),
        // With a subtotal, the per-line rounding a receipt may have.
        subtotal != null ? 0.02 * count + 0.005 : 0.005,
      );
      if (chosen != null) {
        fixed = true;
        for (final index in chosen.reversed) {
          final u = unnamed[index];
          final quantity = _quantityOf(u.label, u.amount);
          items.insert(
            u.at,
            BillItem(
              id: 'item-$seed-${items.length}',
              description: arabic ? 'صنف' : 'Item',
              quantity: quantity,
              unitPrice: quantity > 1
                  ? ((u.amount / quantity) * 1000).round() / 1000
                  : null,
              totalPrice: u.amount,
            ),
          );
        }
      }
    }
    // The total short by what some unnamed amounts after the subtotal come
    // to: those are charges whose names weren't read (a faint "Tax").
    if (total != null && unnamedCharges.isNotEmpty) {
      final base = subtotal ?? sum(items.map((i) => i.totalPrice));
      final chosen = _onlySet(unnamedCharges, total - base - extras(), 0.005);
      if (chosen != null) {
        fixed = true;
        for (final index in chosen) {
          otherCharges.add(
            Charge(
              description: arabic ? 'رسوم' : 'Charge',
              amount: unnamedCharges[index],
            ),
          );
        }
      }
    }

    // Items and subtotal agree, and the total is one lookalike digit away
    // from what they and the charges come to (926.68 for 925.68). A charge
    // that is the percentage it says ("VAT 14%") proves the sum.
    if (subtotal case final base?
        when total != null &&
            (sum(items.map((i) => i.totalPrice)) - base).abs() < 0.005 &&
            _oneDigitMisread(total, base + extras())) {
      total = ((base + extras()) * 1000).round() / 1000;
      fixed |= ![...taxes, ...serviceCharges].any((c) {
        final rate = RegExp(r'(\d+(?:[.,]\d+)?)\s*%').firstMatch(c.description);
        return rate != null &&
            (base * _toDouble(rate.group(1)!) / 100 - c.amount).abs() < 0.011;
      });
    }
    final before = [subtotal, total, ...items.map((i) => i.totalPrice)];
    final repaired = _repairZerosAndEights(
      items: items,
      subtotal: subtotal,
      total: total,
      charges: [...taxes, ...serviceCharges, ...otherCharges],
      discounts: discounts,
      decimals: _threeDecimalCurrencies.contains(currency) ? 3 : 2,
    );
    subtotal = repaired.subtotal;
    total = repaired.total;
    final after = [subtotal, total, ...items.map((i) => i.totalPrice)];

    final bill = ParsedBill(
      items: items,
      subtotal: subtotal,
      discounts: discounts,
      taxes: taxes,
      serviceCharges: serviceCharges,
      otherCharges: otherCharges,
      grandTotal: total,
      currency: currency,
      source: ScanSource.onDevice,
    );
    if (fixed || !listEquals(before, after)) _repaired[bill] = true;
    return bill;
  }

  /// A row that starts with its quantity: "4 FRIED KOFTE".
  static final _counted = RegExp('^\\d{1,2}\\s*[xX×]?\\s+(?=\\S*$_letter)');

  /// Whether [row] is one of the receipt's sums, not an item.
  static bool _isSum(String row) {
    final words = _forMatching(fixKnownWords(row));
    return [
      _subtotal,
      _total,
      _tax,
      _service,
      _delivery,
      _discount,
      _payment,
    ].any((p) => p.hasMatch(words));
  }

  /// Whether most items on the receipt start with their quantity, so a row
  /// that doesn't is the rest of the one above.
  static bool _startsWithCounts(List<String> rows, _AmountPatterns amounts) {
    var counted = 0, priced = 0;
    for (final row in rows) {
      if (_subtotal.hasMatch(_forMatching(row))) break;
      final label = amounts.find(row)?.label;
      if (label == null || !_hasLetters(label) || _isSum(label)) continue;
      priced++;
      if (_counted.hasMatch(label)) counted++;
    }
    return counted >= 3 && counted >= priced * 0.6;
  }

  /// The rows with names printed over two lines joined to their price:
  /// "4 FRIED KOFTE @" above "140.00  560.00", and "1 BEEF" above
  /// "CASSEROLE  1950.00" on a receipt whose items start with a quantity.
  static (List<String>, List<String>) _joinWrapped(
    List<String> rawRows,
    List<String> rows,
    _AmountPatterns amounts,
  ) {
    final counts = _startsWithCounts(rows, amounts);
    final raw = <String>[], joined = <String>[];
    for (var i = 0; i < rows.length; i++) {
      final row = rows[i];
      final count = _counted.firstMatch(row);
      final next = i + 1 < rows.length ? amounts.find(rows[i + 1]) : null;
      if (count != null &&
          next != null &&
          next.atEnd &&
          next.amount > 0 &&
          amounts.find(row) == null &&
          !_isNoise(row) &&
          !_isSum(row)) {
        final unit =
            RegExp('^$_money\\s*\\d+[.,]\\d{2,3}\$').hasMatch(next.label)
            ? _toDouble(next.label)
            : null;
        final n = int.parse(RegExp(r'^\d+').stringMatch(row)!);
        final wrapped = unit != null
            ? (n * unit - next.amount).abs() < 0.005
            : counts &&
                  _hasLetters(next.label) &&
                  !_counted.hasMatch(next.label) &&
                  !_isNoise(next.label) &&
                  !_isSum(next.label);
        if (wrapped) {
          raw.add('${rawRows[i]} ${rawRows[i + 1]}');
          joined.add('$row ${rows[i + 1]}');
          i++;
          continue;
        }
      }
      raw.add(rawRows[i]);
      joined.add(row);
    }
    return (raw, joined);
  }

  /// Whether [read] is [real] with one digit taken for another that looks
  /// like it in small or faint print.
  static bool _oneDigitMisread(double read, double real) {
    const alike = {'56', '08', '38', '68', '17', '35', '89', '06', '58'};
    final (a, b) = (read.toStringAsFixed(3), real.toStringAsFixed(3));
    if (a.length != b.length) return false;
    final off = [
      for (var i = 0; i < a.length; i++)
        if (a[i] != b[i]) ([a[i], b[i]]..sort()).join(),
    ];
    return off.length == 1 && alike.contains(off.single);
  }

  /// The one set of [values] (by index, in order) whose sum is within
  /// [tolerance] of [target]; null when none is, or more than one.
  static List<int>? _onlySet(
    List<double> values,
    double target,
    double tolerance,
  ) {
    if (target <= 0 || values.length > 10) return null;
    List<int>? found;
    for (var mask = 1; mask < 1 << values.length; mask++) {
      var total = 0.0;
      for (var i = 0; i < values.length; i++) {
        if (mask & (1 << i) != 0) total += values[i];
      }
      if ((total - target).abs() > tolerance) continue;
      if (found != null) return null; // Two ways to fill it: guess none.
      found = [
        for (var i = 0; i < values.length; i++)
          if (mask & (1 << i) != 0) i,
      ];
    }
    return found;
  }

  /// The quantity in a row's leftover numbers ("2.00  13.1" for 26.32):
  /// a whole count whose unit price makes the total, else 1.
  static int _quantityOf(String label, double total) {
    final numbers = [
      for (final m in RegExp(r'\d+(?:[.,]\d+)?').allMatches(label))
        _toDouble(m.group(0)!),
    ];
    for (final count in numbers) {
      if (count < 2 || count > 99 || count != count.roundToDouble()) continue;
      for (final unit in numbers) {
        if (unit == count && numbers.where((n) => n == count).length < 2) {
          continue;
        }
        if ((count * unit - total).abs() <= count * 0.1 + 0.005) {
          return count.round();
        }
      }
    }
    return 1;
  }

  /// Readings whose sums agree only after a fix: a 0 and 8 swap, or an
  /// unnamed price taken as the missing item. A fix can also make a wrong
  /// reading agree (an item lost, another's 100 read as 180), so these are
  /// kept only when no reading agrees without one.
  static final _repaired = Expando<bool>();

  /// How many rows of a table multiplied out (price × quantity = total).
  static final _proofs = Expando<int>();

  /// Joins lines that sit on the same row (a name and its price) into one
  /// string, left to right, top to bottom.
  static List<String> groupIntoRows(List<TextLine> lines) =>
      _joinRows(_rowReadings(lines).first);

  static List<String> _joinRows(List<List<TextLine>> rows) {
    return [
      for (final row in rows)
        (row..sort((a, b) => a.left.compareTo(b.left)))
            .map((l) => _Row._unsmudged(l.text.trim()))
            .where((t) => t.isNotEmpty)
            .join('  '),
    ].where((r) => r.isNotEmpty).toList();
  }

  /// Rows of a tilted photo: each line's middle as if the photo were
  /// level, and lines whose middles are within half a line of the row's
  /// joined. On a tilted photo the price at one end of a row can sit a
  /// whole line higher or lower than the name at the other end: worst on
  /// Arabic receipts, whose names and prices are at opposite edges.
  static List<List<TextLine>> _rowsByMiddle(
    List<TextLine> lines,
    double skew, {
    double near = 0.6,
    double? within,
    double Function(TextLine)? level,
  }) {
    final middle =
        level ?? (TextLine l) => l.centerY - skew * (l.centerX - 0.5);
    // A line's own height, without the extra a tilt adds to a wide box.
    final heights = [
      for (final l in lines)
        max(l.bottom - l.top - l.width * skew.abs(), (l.bottom - l.top) * 0.3),
    ]..sort();
    final gap = within ?? heights[heights.length ~/ 2] * near;
    final sorted = [...lines]..sort((a, b) => middle(a).compareTo(middle(b)));
    final rows = <List<TextLine>>[];
    var rowMiddle = 0.0;
    for (final line in sorted) {
      final y = middle(line);
      if (rows.isNotEmpty &&
          y - rowMiddle <= gap &&
          !rows.last.any((l) => _stacked(l, line))) {
        final row = rows.last..add(line);
        rowMiddle += (y - rowMiddle) / row.length;
      } else {
        rows.add([line]);
        rowMiddle = y;
      }
    }
    return rows;
  }

  /// Rows of a level photo: lines whose boxes overlap the row's.
  static List<List<TextLine>> _rowsByOverlap(
    List<TextLine> lines, {
    bool allowStacked = false,
  }) {
    final sorted = [...lines]..sort((a, b) => a.centerY.compareTo(b.centerY));
    final rows = <List<TextLine>>[];
    // On a tilted photo a row's boxes step down across the page, so the
    // line's middle is compared with the whole row so far, not only its
    // first box. It must still overlap the first box, so rows don't creep
    // into the next one. And a row never has two lines in one column:
    // the camera's boxes are tall, and "Tax" under "Service 12%" would
    // otherwise join its row.
    bool fits(List<TextLine> row, TextLine line) {
      final anchor = row.first;
      final rowBottom = row.map((l) => l.bottom).reduce(max);
      return line.centerY >= anchor.top &&
          line.centerY <= rowBottom &&
          line.top < anchor.bottom &&
          (allowStacked || !row.any((l) => _stacked(l, line)));
    }

    for (final line in sorted) {
      // The row just started may be the one below this line's own (a
      // stacked line opened it), so the one before is tried as well.
      final candidates = [
        for (final row in rows.reversed.take(2))
          if (fits(row, line)) row,
      ];
      if (candidates.isEmpty) {
        rows.add([line]);
      } else {
        double gap(List<TextLine> row) =>
            (row.first.centerY - line.centerY).abs();
        candidates.reduce((a, b) => gap(a) <= gap(b) ? a : b).add(line);
      }
    }
    return rows;
  }

  /// Whether two lines share a column: one above the other, not side by
  /// side.
  static bool _stacked(TextLine a, TextLine b) {
    final overlap = min(a.right, b.right) - max(a.left, b.left);
    return overlap > 0.3 * min(a.width, b.width);
  }

  /// The receipt's tilt, as how far a row drops per unit across (in the
  /// photo's 0–1 coordinates). Taken from the lines' own slopes (the one
  /// most of the text agrees on), then fine-tuned to where the most boxes
  /// line up into rows. The search stays near the measured tilt: evenly
  /// spaced rows also "line up" when every price is one row off, and that
  /// is the mistake this is here to prevent. 0 when the lines carry no
  /// slopes (the live camera) or the photo is level.
  static double receiptSkew(List<TextLine> lines) {
    final measured = _measuredSkew(lines);
    if (measured == 0) return 0;

    // A line's own height, from the shorter boxes: a tilt makes wide
    // boxes taller than their text.
    final heights = [for (final l in lines) l.bottom - l.top]..sort();
    final near = heights[heights.length ~/ 4] * 0.4;
    int lined(double skew) {
      final ys = [for (final l in lines) l.centerY - skew * (l.centerX - 0.5)]
        ..sort();
      var pairs = 0;
      for (var i = 0; i < ys.length; i++) {
        for (var j = i + 1; j < ys.length && ys[j] - ys[i] < near; j++) {
          pairs++;
        }
      }
      return pairs;
    }

    var best = measured, bestPairs = lined(measured);
    for (var step = 1; step <= 6; step++) {
      for (final skew in [measured + step * 0.005, measured - step * 0.005]) {
        final pairs = lined(skew);
        if (pairs > bestPairs) (best, bestPairs) = (skew, pairs);
      }
    }
    return best;
  }

  /// The tilt most of the text's own slopes agree on (their median,
  /// weighted by width); 0 when too few lines carry one, or it is slight.
  static double _measuredSkew(List<TextLine> lines) {
    final sloped = [
      for (final l in lines)
        if (l.slope case final s? when s.abs() < 0.6) (s, l.width),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    if (sloped.length < 3) return 0;
    final half = sloped.fold(0.0, (sum, s) => sum + s.$2) / 2;
    var seen = 0.0, measured = 0.0;
    for (final (slope, width) in sloped) {
      seen += width;
      if (seen >= half) {
        measured = slope;
        break;
      }
    }
    return measured.abs() < 0.01 ? 0 : measured;
  }

  /// Where each line's row crosses the middle of the photo, when the tilt
  /// isn't the same all over: rows fan out when the photo is taken from the
  /// side (the tilt changes down the page), and bow when the paper bends
  /// ([curved]: it changes across the page as well).
  ///
  /// The tilt is fitted to the lines' own slopes, wider lines counting for
  /// more, leaving out the ones far off the rest. Null when too few lines
  /// carry a slope.
  static double Function(TextLine)? _bend(
    List<TextLine> lines, {
    required bool curved,
  }) {
    var used = [
      for (final l in lines)
        if (l.slope case final s? when s.abs() < 0.6)
          (y: l.centerY - 0.5, x: l.centerX - 0.5, slope: s, weight: l.width),
    ];
    final terms = curved ? 3 : 2;
    var fit = const <double>[];
    for (var round = 0; round < 3; round++) {
      if (used.length < terms + 3) return null;
      // Weighted least squares: slope = a + b·y (+ c·x), with a slight pull
      // of b and c towards 0, so a few lines close together can't swing it.
      final m = [for (var i = 0; i < terms; i++) List.filled(terms + 1, 0.0)];
      for (final l in used) {
        final row = [1.0, l.y, if (curved) l.x];
        for (var i = 0; i < terms; i++) {
          for (var j = 0; j < terms; j++) {
            m[i][j] += l.weight * row[i] * row[j];
          }
          m[i][terms] += l.weight * row[i] * l.slope;
        }
      }
      for (var i = 1; i < terms; i++) {
        m[i][i] += 0.002;
      }
      final solved = _solve(m);
      if (solved == null) return null;
      fit = solved;
      double off(({double y, double x, double slope, double weight}) l) =>
          (l.slope - fit[0] - fit[1] * l.y - (curved ? fit[2] * l.x : 0)).abs();
      final offs = used.map(off).toList()..sort();
      final limit = max(offs[offs.length ~/ 2] * 3, 0.01);
      used = [
        for (final l in used)
          if (off(l) <= limit) l,
      ];
    }
    final [a, b, ...rest] = fit;
    final c = rest.isEmpty ? 0.0 : rest.first;
    return (l) {
      final x = l.centerX - 0.5;
      final spread = 1 + b * x;
      if (spread < 0.2) return l.centerY;
      return 0.5 + (l.centerY - 0.5 - a * x - c * x * x / 2) / spread;
    };
  }

  /// Solves a small set of linear equations (each row its factors, then its
  /// answer); null when they have no single solution.
  static List<double>? _solve(List<List<double>> m) {
    final n = m.length;
    for (var i = 0; i < n; i++) {
      var pivot = i;
      for (var j = i + 1; j < n; j++) {
        if (m[j][i].abs() > m[pivot][i].abs()) pivot = j;
      }
      if (m[pivot][i].abs() < 1e-9) return null;
      final swapped = m[i];
      m[i] = m[pivot];
      m[pivot] = swapped;
      for (var j = 0; j < n; j++) {
        if (j == i) continue;
        final factor = m[j][i] / m[i][i];
        for (var k = i; k <= n; k++) {
          m[j][k] -= factor * m[i][k];
        }
      }
    }
    return [for (var i = 0; i < n; i++) m[i][n] / m[i][i]];
  }

  /// Whether the receipt prints its numbers in Arabic-Indic digits (٠–٩)
  /// rather than 0–9.
  static bool usesArabicDigits(String text) {
    var arabic = 0, latin = 0;
    for (final rune in text.runes) {
      if ((rune >= 0x0660 && rune <= 0x0669) ||
          (rune >= 0x06F0 && rune <= 0x06F9)) {
        arabic++;
      } else if (rune >= 0x30 && rune <= 0x39) {
        latin++;
      }
    }
    return arabic > latin * 2;
  }

  /// Arabic-Indic and Persian digits to 0–9, the Arabic decimal and
  /// thousands signs to `.` and `,`, and drops direction marks.
  /// [text] without the printed lines and boxes read as characters: a box
  /// around "TOTAL DUE  1448.19" comes through as "|" or "[" at its edges
  /// and between the words and the number, or as a lone "l" or "I".
  static String withoutRules(String text) => text
      .replaceAll(RegExp('[|¦│┃║\\[\\]{}_]+'), ' ')
      .replaceAll(RegExp(r'(?<=\d)\s+[lI]\s*$'), '')
      .replaceAll(RegExp(r'^\s*[lI]\s+(?=\S)'), '')
      .replaceAll(RegExp(r'\s{2,}'), '  ')
      .trim();

  static String normalizeDigits(String text) {
    final out = StringBuffer();
    for (final rune in text.runes) {
      if (rune >= 0x0660 && rune <= 0x0669) {
        out.writeCharCode(0x30 + rune - 0x0660);
      } else if (rune >= 0x06F0 && rune <= 0x06F9) {
        out.writeCharCode(0x30 + rune - 0x06F0);
      } else if (rune == 0x066B) {
        out.write('.');
      } else if (rune == 0x066C || rune == 0x060C) {
        out.write(',');
      } else if (rune == 0x066A) {
        out.write('%');
      } else if (rune == 0x200E || rune == 0x200F || rune == 0x061C) {
        // Left-to-right, right-to-left and Arabic letter marks.
      } else {
        out.writeCharCode(rune);
      }
    }
    return out.toString();
  }

  String detectCurrency(String text) {
    final upper = normalizeDigits(text).toUpperCase();
    for (final (pattern, code) in _arabicCurrencies) {
      if (pattern.hasMatch(upper)) return code;
    }
    // A code printed with the prices ("14,281.01EGP") says more than a
    // sign: an "@" is often read as "€".
    final codes = _currencyCodes.join('|');
    final priced = RegExp(
      '\\d[.,]\\d{2,3}[ \\t]*($codes)\\b|\\b($codes)[ \\t]*\\d+(?:[.,]\\d{3})*[.,]\\d{2}',
    ).firstMatch(upper);
    if (priced != null) return priced.group(1) ?? priced.group(2)!;
    if (upper.contains('€')) return 'EUR';
    if (upper.contains('£')) return 'GBP';
    if (upper.contains('₹')) return 'INR';
    final code = RegExp('\\b($codes)\\b').firstMatch(upper);
    if (code != null) return code.group(1)!;
    String prefer(List<String> family, String otherwise) =>
        family.contains(fallbackCurrency) ? fallbackCurrency : otherwise;
    if (upper.contains('ريال') || upper.contains('﷼')) {
      return prefer(const ['SAR', 'QAR', 'OMR', 'YER'], 'SAR');
    }
    if (upper.contains('دينار')) {
      return prefer(const [
        'KWD',
        'BHD',
        'JOD',
        'IQD',
        'LYD',
        'TND',
        'DZD',
      ], 'KWD');
    }
    if (upper.contains('درهم')) return prefer(const ['MAD'], 'AED');
    if (upper.contains('جنيه')) return 'EGP';
    if (upper.contains(r'$')) return prefer(_dollarCurrencies, 'USD');
    return fallbackCurrency;
  }

  /// A total row ("Total", "الاجمالي", "المجموع النهائي"), not a tax line
  /// that happens to say "total".
  static bool _isTotal(String words) =>
      _total.hasMatch(words) &&
      (!_tax.hasMatch(words) || _inclusive.hasMatch(words));

  /// Whether a later total row, before any payment line, shows a larger
  /// amount than [amount]: then the row at [index] is the subtotal.
  static bool _largerTotalFollows(
    List<String> rows,
    int index,
    _AmountPatterns amounts,
    double amount,
  ) {
    for (final row in rows.skip(index + 1)) {
      final found = amounts.find(row);
      if (found == null) continue;
      final words = _forMatching(fixKnownWords(found.label));
      if (_payment.hasMatch(words)) return false;
      if (_isTotal(words) && found.amount > amount + 0.005) return true;
    }
    return false;
  }

  /// Vision often reads an 8 on thermal print as a 0, and now and then a 0
  /// as an 8. When the items, subtotal and total don't add up, this looks
  /// for the one amount whose 0s and 8s, swapped, make them add up, and
  /// fixes it: an item (in place in [items]), the subtotal or the total.
  /// Nothing changes when no swap, or more than one, makes the sums agree.
  static ({double? subtotal, double? total}) _repairZerosAndEights({
    required List<BillItem> items,
    required double? subtotal,
    required double? total,
    required List<Charge> charges,
    required List<Charge> discounts,
    required int decimals,
  }) {
    bool near(double a, double b) => (a - b).abs() < 0.005;
    double itemsSum() => items.fold(0.0, (a, i) => a + i.totalPrice);
    final extras =
        charges.fold(0.0, (a, c) => a + c.amount) -
        discounts.fold(0.0, (a, c) => a + c.amount);

    // The one item whose swapped total makes the items come to [target].
    bool fixOneItem(double target) {
      final others = itemsSum();
      (int, double)? fix;
      for (final (index, item) in items.indexed) {
        for (final reading in _zeroEightReadings(item.totalPrice, decimals)) {
          if (!near(others - item.totalPrice + reading, target)) continue;
          if (fix != null) return false; // Two ways to fix it: guess none.
          fix = (index, reading);
        }
      }
      if (fix == null) return false;
      final (index, reading) = fix;
      final item = items[index];
      items[index] = BillItem(
        id: item.id,
        description: item.description,
        quantity: item.quantity,
        unitPrice: item.quantity > 1
            ? ((reading / item.quantity) * 1000).round() / 1000
            : null,
        totalPrice: reading,
        assignedQuantity: item.assignedQuantity,
      );
      return true;
    }

    // [value], or its swapped reading that equals [target].
    double swapTo(double value, double target) =>
        _zeroEightReadings(value, decimals).any((r) => near(r, target))
        ? target
        : value;

    if (subtotal != null && !near(itemsSum(), subtotal)) {
      final totalBacksItems = total != null && near(itemsSum() + extras, total);
      final totalBacksSubtotal =
          total != null && near(subtotal + extras, total);
      // The total says which of the two to trust; without it, an item is
      // tried first, since there are more of them to misread.
      if (totalBacksItems || !fixOneItem(subtotal)) {
        if (!totalBacksSubtotal) subtotal = swapTo(subtotal, itemsSum());
      }
    }

    if (total != null && items.isNotEmpty) {
      final base = subtotal ?? itemsSum();
      if (!near(base + extras, total)) {
        total = swapTo(total, base + extras);
        if (!near(base + extras, total) && subtotal == null) {
          fixOneItem(total - extras);
        }
      }
    }

    return (subtotal: subtotal, total: total);
  }

  /// The amounts [value] could be with any of its 0s and 8s swapped
  /// (108.00 → 100.00, 188.00, 800.00, …), not counting [value] itself.
  static List<double> _zeroEightReadings(double value, int decimals) {
    final text = value.abs().toStringAsFixed(decimals);
    final spots = [
      for (var i = 0; i < text.length; i++)
        if (text[i] == '0' || text[i] == '8') i,
    ];
    if (spots.isEmpty || spots.length > 6) return const [];
    final readings = <double>[];
    for (var mask = 1; mask < 1 << spots.length; mask++) {
      final chars = text.split('');
      for (final (bit, index) in spots.indexed) {
        if (mask & (1 << bit) != 0) {
          chars[index] = chars[index] == '0' ? '8' : '0';
        }
      }
      readings.add(double.parse(chars.join()));
    }
    return readings;
  }

  static BillItem _item(
    String label,
    double total,
    String id, {
    bool priceAtEnd = false,
  }) {
    // "(فول بالزيت (35.00×3" beside 105.00: unit price and quantity printed
    // with the name. Taken only when they come to the total.
    for (final m in _multiplied(label)) {
      if ((m.total - total).abs() > 0.005) continue;
      final name = _withoutSums(label);
      if (!_hasLetters(name)) break;
      return BillItem(
        id: id,
        description: name,
        quantity: m.count,
        unitPrice: m.count > 1 ? m.unit : null,
        totalPrice: total,
      );
    }
    var description = _sums.hasMatch(label) && _hasLetters(_withoutSums(label))
        ? _withoutSums(label)
        : label;
    var quantity = 1;
    double? unitPrice;

    // "2 WATER @ 40.00" beside 80.00, also when the "@" was read as "8" or
    // "€": sure when the quantity and unit price come to the total.
    final each = RegExp(
      '^(\\d{1,2})\\s*[xX×]?\\s+(.*$_letter.*?)\\s+(?:[@€©®08]\\s+)?$_money\\s*(\\d+[.,]\\d{2,3})\$',
    ).firstMatch(description);
    if (each != null) {
      final count = int.parse(each.group(1)!);
      final unit = _toDouble(each.group(3)!);
      if (count > 1 && (count * unit - total).abs() < 0.005) {
        return BillItem(
          id: id,
          description: _clean(
            each.group(2)!.replaceFirst(RegExp(r'\s*[@€©®]\s*$'), ''),
          ),
          quantity: count,
          unitPrice: unit,
          totalPrice: total,
        );
      }
    }

    // Quantity, unit price and name, then the total on the right:
    // "2.00  13.1  مياه معدنيه  26.32". The unit price may be rounded to
    // one decimal, so quantity × unit price only has to come within a
    // tenth per unit of the total.
    if (priceAtEnd) {
      final qtyFirst = RegExp(
        '^(\\d{1,2})[.,]00?\\s+$_money\\s*(\\d+(?:[.,]\\d{1,3})?)\\s+(.*$_letter.*)\$',
      ).firstMatch(description);
      if (qtyFirst != null) {
        final count = int.parse(qtyFirst.group(1)!);
        final unit = _toDouble(qtyFirst.group(2)!);
        if (count > 0 &&
            unit > 0 &&
            (count * unit - total).abs() <= count * 0.1 + 0.005) {
          return BillItem(
            id: id,
            description: _clean(qtyFirst.group(3)!),
            quantity: count,
            unitPrice: count > 1
                ? ((total / count) * 1000).round() / 1000
                : null,
            totalPrice: total,
          );
        }
      }
    }

    // The quantity landed on another row ("87.7  رز" for 87.72): the
    // number is the unit price of one, not part of the name.
    if (priceAtEnd) {
      final unitFirst = RegExp('^$_money\\s*(\\d+[.,]\\d)\\s+(.*$_letter.*)\$')
          .firstMatch(description);
      if (unitFirst != null &&
          (_toDouble(unitFirst.group(1)!) - total).abs() < 0.1) {
        return BillItem(
          id: id,
          description: _clean(unitFirst.group(2)!),
          quantity: 1,
          totalPrice: total,
        );
      }
    }

    // Arabic receipts with total, unit price and quantity columns, read
    // left to right: the total is already taken, the label is
    // "10.00 5  عيش شامي" (unit price, quantity, name). Vision sometimes
    // drops the quantity, and a number can start the name ("3 عدد فلافل").
    final arabicColumns = RegExp(
      '^$_money\\s*(\\d+[.,]\\d{2,3})\\s+(?:(\\d{1,3})\\s+)?(.*$_letter.*)\$',
    ).firstMatch(description);
    if (arabicColumns != null) {
      final unit = _toDouble(arabicColumns.group(1)!);
      final column = int.tryParse(arabicColumns.group(2) ?? '');
      description = arabicColumns.group(3)!;
      // A zero total ("00.00" for "100.00") is rebuilt from the unit price.
      if (total <= 0 && unit > 0) total = unit * (column ?? 1);
      bool near(double a, double b) => (a - b).abs() < 0.005;
      final times = unit > 0 ? total / unit : 0.0;
      if (column != null && column > 0 && near(unit * column, total)) {
        quantity = column;
      } else if (near(unit, total)) {
        // The number was part of the name, not a quantity.
        if (column != null) description = '$column $description';
      } else if (times >= 2 &&
          times <= 99 &&
          near(times, times.roundToDouble())) {
        // The quantity is missing, but unit price × n gives the total.
        quantity = times.round();
      } else if (column != null && column > 0) {
        // Something is misread; the printed total wins.
        quantity = column;
      }
      unitPrice = near(unit * quantity, total)
          ? unit
          : ((total / quantity) * 1000).round() / 1000;
      return BillItem(
        id: id,
        description: _clean(description),
        quantity: quantity,
        unitPrice: quantity > 1 ? unitPrice : null,
        totalPrice: total,
      );
    }

    // "Beer  2  5.00" (columns), "2 x Beer @ 5.00", "شاي × 2".
    final columns = RegExp(
      '^(.*$_letter.*?)\\s+(\\d{1,2})\\s+$_money\\s*(\\d+[.,]\\d{2,3})\$',
    ).firstMatch(description);
    if (columns != null) {
      description = columns.group(1)!;
      quantity = int.parse(columns.group(2)!);
      unitPrice = _toDouble(columns.group(3)!);
    } else {
      final at = RegExp('\\s*@\\s*$_money\\s*(\\d+[.,]\\d{2,3})\\s*\$')
          .firstMatch(description);
      if (at != null) {
        unitPrice = _toDouble(at.group(1)!);
        description = description.substring(0, at.start);
      }
      final leading = RegExp('^(\\d{1,2})\\s*[xX×]?\\s+(.*$_letter.*)\$')
          .firstMatch(description);
      final trailing = RegExp('^(.*$_letter.*?)\\s*[xX×]\\s*(\\d{1,2})\$')
          .firstMatch(description);
      if (leading != null) {
        quantity = int.parse(leading.group(1)!);
        description = leading.group(2)!;
      } else if (trailing != null) {
        description = trailing.group(1)!;
        quantity = int.parse(trailing.group(2)!);
      }
    }

    if (quantity < 1) quantity = 1;
    if (quantity > 1) unitPrice ??= ((total / quantity) * 1000).round() / 1000;
    return BillItem(
      id: id,
      description: _clean(description),
      quantity: quantity,
      unitPrice: quantity > 1 ? unitPrice : null,
      totalPrice: total,
    );
  }

  /// A sum printed with a name: digits and signs held by a bracket
  /// ("(35.00×3", "13.00*2)"), however badly read.
  static final _sums = RegExp(
    r'\((?=[^()]*\d[^()]*\d)[\d\s.,•·*xX×+\-]+\)?|(?<![^\s)])[\d.,•·*xX×+\-][\d\s.,•·*xX×+\-V]*\)|'
    r'(?<=\s)\d[\d\s.,•·]*[*xX×][\d\s.,•·*]*(?=\s|$)|(?<=\([^()]*\s)\d[\d.,\s]{3,}\s*$',
  );

  /// [label] without its sums, and without the brackets left open by them.
  static String _withoutSums(String label) {
    var name = label.replaceAll(_sums, ' ');
    if ('('.allMatches(name).length != ')'.allMatches(name).length) {
      name = name.replaceAll(RegExp('[()]'), ' ');
    }
    return _clean(name);
  }

  /// What the sum printed with a name could say. Small print loses its
  /// dots and signs ("3500*3" or "350003" for 35.00×3), and either number
  /// may come first, so every way to read it is given; the caller keeps the
  /// one the prices prove.
  static List<_Multiplied> _multiplied(String label) {
    final found = <_Multiplied>[];
    void add(String unit, String count) {
      final n = int.tryParse(count);
      final digits = int.tryParse(unit);
      if (n == null || digits == null || n < 1 || n > 99) return;
      // Two decimals, or three when a dot was read as another zero.
      for (final value in {
        digits / 100,
        if (unit.endsWith('0')) digits / 1000,
      }) {
        if (value < 0.25) continue;
        final total = (value * n * 1000).round() / 1000;
        found.add((unit: value, count: n, total: total));
      }
    }

    String digitsOf(String text) => text.replaceAll(RegExp(r'\D'), '');
    for (final match in _sums.allMatches(label)) {
      final text = match.group(0)!;
      final parts = text
          .split(RegExp('[*xX×]'))
          .map(digitsOf)
          .where((p) => p.isNotEmpty)
          .toList();
      // "8 .. *7": the cents were too faint to read, only their dots are
      // left, and they show which number is the price.
      final faint = RegExp(
        r'(\d{1,3})\s*[.•·]{1,3}\s*[.•·]*\s*[*xX×•]\s*(\d{1,2})\)?\s*$',
      ).firstMatch(text);
      if (faint != null) {
        final unit = double.parse(faint.group(1)!);
        final count = int.parse(faint.group(2)!);
        if (unit > 0 && count > 0) {
          found.add((unit: unit, count: count, total: unit * count));
        }
      }
      if (parts.length == 2) {
        for (final (unit, count) in [
          (parts[0], parts[1]),
          (parts[1], parts[0]),
        ]) {
          if (unit.length >= 3 && count.length <= 2) add(unit, count);
        }
      } else if (parts.length == 1 && parts.single.length >= 4) {
        final all = parts.single;
        add(all.substring(0, all.length - 1), all.substring(all.length - 1));
        add(all.substring(1), all.substring(0, 1));
      }
    }
    return found;
  }

  static double _toDouble(String text) {
    final digits = text.replaceAll(RegExp(r'[^\d.,]'), '');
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

  /// Lower case, with Arabic letter variants folded together (أ إ آ → ا,
  /// ى → ي) and tatweel and vowel marks removed, so keywords match however
  /// the receipt spells them.
  static String _chargeName(String label) => _clean(fixKnownWords(label));

  /// Corrects receipt words that Vision misread by their dots, the most
  /// common Arabic recognition error (ب ت ث ن ي, ج ح خ, ف ق, ... look the
  /// same without them): "ضريتة" → "ضريبة", "حصم" → "خصم". Only whole
  /// words that match a known receipt word letter for letter, dots aside,
  /// are changed. Item names are left as read.
  static String fixKnownWords(String text) => text
      .split(' ')
      .map((word) => _knownWordsBySkeleton[_skeleton(word)] ?? word)
      .join(' ');

  static final _knownWordsBySkeleton = {
    for (final word in const [
      'ضريبة', 'الضريبة', 'القيمة', 'المضافة', 'خدمة', 'الخدمة', 'رسوم', //
      'خصم', 'الخصم', 'تخفيض', 'المجموع', 'الفرعي', 'الإجمالي', 'إجمالي',
      'الصافي', 'المطلوب', 'المستحق', 'بقشيش', 'إكرامية', 'شامل', 'التوصيل',
      'توصيل', 'نقدا', 'الباقي', 'المدفوع', 'النهائي',
    ])
      _skeleton(word): word,
  };

  /// The word without its dots and letter variants, so words that differ
  /// only there compare equal.
  static String _skeleton(String word) {
    const groups = {
      'ب': 'ٮ', 'ت': 'ٮ', 'ث': 'ٮ', 'ن': 'ٮ', 'ي': 'ٮ', 'ى': 'ٮ', 'ئ': 'ٮ', //
      'ج': 'ح', 'خ': 'ح', 'ذ': 'د', 'ز': 'ر', 'ش': 'س', 'ض': 'ص',
      'ظ': 'ط', 'غ': 'ع', 'ق': 'ف', 'ة': 'ه', 'أ': 'ا', 'إ': 'ا', 'آ': 'ا',
    };
    return word
        .replaceAll(RegExp('[\u0640\u064B-\u0652]'), '')
        .split('')
        .map((c) => groups[c] ?? c)
        .join();
  }

  static String _forMatching(String text) => text
      .toLowerCase()
      .replaceAll(RegExp('[أإآ]'), 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll(RegExp('[\u0640\u064B-\u0652]'), '');

  static bool _hasLetters(String text) => RegExp('$_letter{2,}').hasMatch(text);

  static bool _isNoise(String text) =>
      _noise.hasMatch(_forMatching(text)) || _isHeadcount(text);

  /// "Guests: 4", "Covers 4". With a real price it is something bought: the
  /// cover charge, bread on Egyptian receipts.
  static bool _isHeadcount(String text) =>
      RegExp(r'\b(guests?|covers?)\b').hasMatch(_forMatching(text));

  /// A Latin or Arabic letter.
  static const _letter = '[A-Za-zÀ-ÿ\u0621-\u064A]';

  /// An optional currency sign before a unit price.
  static const _money = r'[$€£]?';

  static const _currencyCodes = [
    'USD', 'EUR', 'GBP', 'CAD', 'AUD', 'NZD', 'CHF', 'AED', 'SAR', 'QAR', //
    'KWD', 'BHD', 'OMR', 'JOD', 'EGP', 'INR', 'SGD', 'HKD', 'MXN', 'SEK',
    'NOK', 'DKK', 'TRY', 'ZAR', 'MAD', 'TND', 'LBP', 'IQD',
  ];
  static const _dollarCurrencies = [
    'USD', 'CAD', 'AUD', 'NZD', 'SGD', 'HKD', 'MXN', //
  ];
  static const _threeDecimalCurrencies = [
    'KWD', 'BHD', 'OMR', 'JOD', 'TND', 'IQD', 'LYD', //
  ];

  /// Arabic currency abbreviations, e.g. "ر.س" or "د.إ".
  static final _arabicCurrencies = [
    for (final (letters, code) in const [
      ('رس', 'SAR'),
      ('دإ', 'AED'),
      ('دا', 'AED'),
      ('جم', 'EGP'),
      ('دك', 'KWD'),
      ('رق', 'QAR'),
      ('رع', 'OMR'),
      ('دب', 'BHD'),
      ('دأ', 'JOD'),
      ('لل', 'LBP'),
      ('لس', 'SYP'),
      ('دج', 'DZD'),
      ('دم', 'MAD'),
      ('دت', 'TND'),
      ('دع', 'IQD'),
      ('دل', 'LYD'),
    ])
      (
        RegExp(
          '(?<![\u0621-\u064A])${letters[0]}\\s?\\.\\s?${letters[1]}(?![\u0621-\u064A])',
        ),
        code,
      ),
  ];

  // Keywords. Arabic ones are written in the folded form _forMatching gives,
  // and without \b, which doesn't work for Arabic letters.
  static final _subtotal = RegExp(
    r'sub\s*-?\s*total|^taxable\b|net\s+total|net\s+sales|^net\s*:?$|sous[\s-]?total|zwischensumme|subtotale|'
    'فرعي|قبل الضريبه|قبل الضريبة',
  );
  static final _total = RegExp(
    r'\b(grand\s+total|total|amount\s+due|balance\s+due|please\s+pay|gross\s+amount|ukupno|toplam|total\s+due|to\s+pay|summe|gesamt|totale|importe)\b|'
    // "المجمو ع": Vision sometimes splits the word before its last letter.
    // "الاجما", "المجموخ": the end of the word lost or misread.
    'اجمالي|الاجما|جمالي|المجمو|الجموع|النهائي|الصافي|مطلوب|المستحق',
  );
  static final _inclusive = RegExp('incl|شامل|يشمل|متضمن');
  static final _tax = RegExp(
    r'\b(tax|taxes|vat|gst|hst|pst|qst|mwst|ust|iva|tva)\b|'
    'ضريبه|ضريبة|الضريبه|الضريبة|القيمه المضافه|القيمة المضافة',
  );
  static final _service = RegExp(
    // "Service12%": the rate can be stuck to the word.
    r'\b(service|svc|serv\.?\s*chg|gratuity|tip|tips|servizio|servicio|servi[cç]o|bedienung|trinkgeld|pourboire|propina|mancia)(?![a-z])|'
    'خدمه|خدمة|بقشيش|اكراميه|اكرامية',
  );
  static final _delivery = RegExp(r'^extra\s*:?$|\bdeliv[ea]ry\b|توصيل');
  static final _discount = RegExp(
    r'\b(discount|disc|promo|coupon|voucher|reduction|rabatt|happy\s+hour)\b|'
    'خصم|الخصم|تخفيض',
  );
  static final _payment = RegExp(
    r'\b(cash|change|card|visa|master\s*card|amex|debit|credit|tendered|paid|payment|rounding|apple\s+pay|auth|approval)\b|'
    'نقدا|نقدي|نقد|الباقي|المتبقي|(?:^|\\s)مدي(?:\\s|\$)|فيزا|ماستر|بطاقه|بطاقة|شبكه|شبكة|المدفوع|مدفوع|الدفع',
  );
  static final _noise = RegExp(
    r'\b(table|server|cashier|order|check|chk|invoice|receipt|tel|phone|www|thank)\b|\d{1,2}[/.-]\d{1,2}[/.-]\d{2,4}|\d{1,2}:\d{2}|'
    'طاوله|طاولة|فاتوره|فاتورة|رقم|التاريخ|الوقت|الكاشير|هاتف|جوال|شكرا|العنوان|سجل تجاري',
  );
}

/// A unit price, how many, and what they come to.
typedef _Multiplied = ({double unit, int count, double total});

/// A price found at one end of a row, and the text beside it.
/// A row's price and the rest of the row; [atEnd] when the price was
/// the row's last number (left-to-right columns).
typedef _FoundAmount = ({double amount, String label, bool atEnd});

/// Regexes for a price at the end of a row (`Beer  12.50`) or, as Arabic
/// receipts are laid out, at the start once the row is read left to right
/// (`12.50  شاي`). Prices have 2 decimals, or 2–3 for dinars and rials.
class _AmountPatterns {
  _AmountPatterns._(
    int decimals, {
    required this.startFirst,
    required this.wholeNumbers,
  }) {
    final cents = decimals == 3 ? r'\d{2,3}' : r'\d{2}';
    final codes = ReceiptTextParser._currencyCodes.join('|');
    // A currency sign, code or Arabic abbreviation (ر.س, د.إ, ريال, ...).
    final currency =
        '(?:[\$€£₹﷼]|(?:$codes)|[\u0621-\u064A]\\s?\\.\\s?[\u0621-\u064A]\\.?|ريال|درهم|دينار|جنيه)';
    // Whole numbers: no decimals, and no "/" or ":" (dates and times).
    final number = wholeNumbers
        ? '(?<![\\d.,/:])(?<whole>\\d{1,3}(?:[.,]\\d{3})+|\\d+)(?:[.,](?<cents>$cents))?(?![\\d.,/:%])'
        : '(?<![\\d.,])(?<whole>\\d{1,3}(?:[.,]\\d{3})+|\\d+)[.,](?<cents>$cents)(?![\\d.,])';
    final price =
        '(?<minus>[-−])?(?:$currency\\s*)?$number\\s*(?:$currency)?\\s*(?<trail>-)?';
    _atEnd = RegExp('$price\\s*(?:[A-Z*]{1,2})?\\s*\$');
    _atStart = RegExp('^\\s*$price(?=\\s|\$)');
    // Some receipts drop a trailing zero ("153.5" for 153.50). Only taken
    // at the end of a row that also has a name and another number, so a
    // stray "4.5" in a header isn't read as a price.
    _oneDecimalAtEnd = RegExp(
      '(?<![\\d.,])(?<whole>\\d+)[.,](?<cents>\\d)(?![\\d.,])\\s*\$',
    );
  }

  static final _cache = <(int, bool, bool), _AmountPatterns>{};

  /// With [startFirst], a price at the start of a row is taken over one at
  /// its end (`12.50  شاي  1.00` on a right-to-left receipt).
  /// With [wholeNumbers], prices without decimals count too.
  static _AmountPatterns forDecimals(
    int decimals, {
    bool startFirst = false,
    bool wholeNumbers = false,
  }) => _cache.putIfAbsent(
    (decimals, startFirst, wholeNumbers),
    () => _AmountPatterns._(
      decimals,
      startFirst: startFirst,
      wholeNumbers: wholeNumbers,
    ),
  );

  final bool startFirst;
  final bool wholeNumbers;

  late final RegExp _atEnd;
  late final RegExp _atStart;
  late final RegExp _oneDecimalAtEnd;

  _FoundAmount? find(String row) {
    if (startFirst) {
      final start = _atStart.firstMatch(row);
      if (start != null) {
        return (
          amount: _value(start),
          label: row.substring(start.end).trim(),
          atEnd: false,
        );
      }
    }
    final end = _atEnd.firstMatch(row);
    if (end != null) {
      return (
        amount: _value(end),
        label: row.substring(0, end.start).trim(),
        atEnd: true,
      );
    }
    final short = _oneDecimalAtEnd.firstMatch(row);
    if (short != null) {
      final label = row.substring(0, short.start).trim();
      if (ReceiptTextParser._hasLetters(label) &&
          RegExp(r'\d[.,]\d').hasMatch(label)) {
        return (
          amount: ReceiptTextParser._toDouble(
            '${short.namedGroup('whole')}.${short.namedGroup('cents')}0',
          ),
          label: label,
          atEnd: true,
        );
      }
    }
    final start = _atStart.firstMatch(row);
    if (start != null) {
      return (
        amount: _value(start),
        label: row.substring(start.end).trim(),
        atEnd: false,
      );
    }
    return null;
  }

  static double _value(RegExpMatch match) {
    final value = ReceiptTextParser._toDouble(
      '${match.namedGroup('whole')}.${match.namedGroup('cents') ?? '0'}',
    );
    final negative =
        match.namedGroup('minus') != null || match.namedGroup('trail') != null;
    return negative ? -value : value;
  }
}
