import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:split_the_check/models/bill_models.dart';
import 'package:split_the_check/services/live_receipt_scanner.dart';
import 'package:split_the_check/services/receipt_text_parser.dart';

/// Rows of [left, right] text as lines: a name and its price per row.
List<TextLine> receipt(List<List<String>> rows) => [
  for (final (i, row) in rows.indexed) ...[
    TextLine(row[0], 0.05, 0.05 + i * 0.03, 0.6, 0.07 + i * 0.03),
    if (row.length > 1)
      TextLine(row[1], 0.75, 0.054 + i * 0.03, 0.95, 0.074 + i * 0.03),
  ],
];

ParsedBill parse(List<TextLine> lines, {String currency = 'USD'}) =>
    ReceiptTextParser(
      fallbackCurrency: currency,
      random: Random(1),
    ).parse(lines);

double sum(Iterable<double> values) => values.fold(0.0, (a, b) => a + b);

/// Whether the bill's items, subtotal, charges and total agree.
bool addsUp(ParsedBill bill) => ReceiptTextParser.score(bill) >= 1000;

/// Every saved receipt the phone has read (test/fixtures).
Map<String, List<TextLine>> savedReceipts([
  String folder = 'test/fixtures',
]) => {
  for (final file in Directory(folder).listSync().whereType<File>())
    file.uri.pathSegments.last: [
      for (final row in file.readAsLinesSync())
        if (row.split('\t') case [final box, final text])
          switch (box.split(' ').map(double.parse).toList()) {
            [final l, final t, final r, final b] => TextLine(text, l, t, r, b),
            [final l, final t, final r, final b, final s] => TextLine(
              text,
              l,
              t,
              r,
              b,
              slope: s,
            ),
            _ => throw FormatException(row),
          },
    ],
};

String currencyOf(String file) => file.startsWith('saudi') ? 'SAR' : 'EGP';

/// What matters in a reading: each item's price, and the sums.
String summary(ParsedBill bill) => [
  ...bill.items.map((i) => i.totalPrice.toStringAsFixed(2)),
  'sub ${bill.subtotal}',
  'tax ${sum(bill.taxes.map((c) => c.amount)).toStringAsFixed(2)}',
  'service ${sum(bill.serviceCharges.map((c) => c.amount)).toStringAsFixed(2)}',
  'total ${bill.grandTotal}',
].join(' | ');

/// The same lines as the camera sees them: boxes [k] times as tall.
List<TextLine> tall(List<TextLine> lines, double k) => [
  for (final l in lines)
    TextLine(
      l.text,
      l.left,
      l.centerY - (l.bottom - l.top) * k / 2,
      l.right,
      l.centerY + (l.bottom - l.top) * k / 2,
      slope: l.slope,
    ),
];

/// The same lines nudged a little, as from frame to frame.
List<TextLine> jittered(List<TextLine> lines, int seed) {
  final random = Random(seed);
  double nudge() => (random.nextDouble() - 0.5) * 0.002;
  return [
    for (final l in lines)
      TextLine(
        l.text,
        l.left + nudge(),
        l.top + nudge(),
        l.right + nudge(),
        l.bottom + nudge(),
        slope: l.slope,
      ),
  ];
}

void main() {
  group('every saved receipt', () {
    final receipts = savedReceipts();

    for (final MapEntry(key: file, value: lines) in receipts.entries) {
      test('$file adds up, and reads the same however it is seen', () {
        final plain = parse(lines, currency: currencyOf(file));
        expect(addsUp(plain), isTrue, reason: summary(plain));
        final expected = summary(plain);
        for (final (name, seen) in [
          ('shuffled', [...lines]..shuffle(Random(3))),
          ('in reverse', lines.reversed.toList()),
          ('with tall boxes', tall(lines, 1.7)),
          ('with very tall boxes', tall(lines, 2.2)),
          ('nudged', jittered(lines, 7)),
          ('nudged again', jittered(lines, 8)),
        ]) {
          final bill = parse(seen, currency: currencyOf(file));
          expect(summary(bill), expected, reason: name);
        }
      });
    }
  });

  group('frames recorded from the live camera', () {
    // DataScanner returns whole columns as one block; the app splits them
    // into lines, evenly, so rows of different columns only nearly align.
    final frames = savedReceipts('test/fixtures/live');

    for (final name in ['columns', 'cells', 'joined_labels']) {
      test('$name: the camera can finish', () {
        final bill = parse(frames['egypt_$name.tsv']!, currency: 'EGP');
        final reading = LiveReading.from(bill);
        expect(reading.matches, isTrue, reason: summary(bill));
        expect(bill.items.map((i) => i.totalPrice), [
          26.32, 15.79, 8.77, 17.54, 17.54, 153.5, 87.72, 298.2, 508.7, //
        ]);
        expect(bill.grandTotal, 1448.19);
        for (final item in bill.items) {
          expect(item.description, isNot(matches(RegExp(r'\d[.,]\d'))));
        }
      });
    }

    test('service and tax keep their own amounts', () {
      for (final name in ['columns', 'cells']) {
        final bill = parse(frames['egypt_$name.tsv']!, currency: 'EGP');
        expect(bill.serviceCharges.single.amount, 136.11, reason: name);
        expect(bill.taxes.single.amount, 177.86, reason: name);
      }
    });

    test('a blurred frame with misread amounts does not finish', () {
      final bill = parse(frames['egypt_blurred.tsv']!, currency: 'EGP');
      expect(LiveReading.from(bill).matches, isFalse);
    });
  });

  group('when the usual reading does not add up', () {
    test('a price at the start wins over a quantity at the end', () {
      // A right-to-left receipt read left to right: price, name, quantity.
      final bill = parse(
        receipt([
          ['٢٠,٠٠  شاي  ٢,٠٠'],
          ['٣٥,٥٠  شاورما  ١,٠٠'],
          ['٥٥,٥٠  الإجمالي'],
        ]),
        currency: 'SAR',
      );
      expect(bill.items.map((i) => i.totalPrice), [20.0, 35.5]);
      expect(bill.grandTotal, 55.5);
    });

    test('tax already in the prices is not charged again', () {
      final bill = parse(
        receipt([
          ['Burger', '50.00'],
          ['Cola', '30.00'],
          ['VAT 15% included', '10.43'],
          ['Total', '80.00'],
        ]),
      );
      expect(bill.items.map((i) => i.totalPrice), [50.0, 30.0]);
      expect(bill.taxes, isEmpty);
      expect(bill.grandTotal, 80.0);
    });

    test('tax added on top is still a tax', () {
      final bill = parse(
        receipt([
          ['Burger', '50.00'],
          ['Cola', '30.00'],
          ['VAT 15%', '12.00'],
          ['Total', '92.00'],
        ]),
      );
      expect(bill.taxes.single.amount, 12.0);
    });

    test('prices without decimals are read when they add up', () {
      final bill = parse(
        receipt([
          ['Table 9   12/20/2026  21:40'],
          ['Shawarma', '85'],
          ['2 Cola', '40'],
          ['Fries', '1,250'],
          ['Service 12%', '165'],
          ['Total', '1,540'],
        ]),
        currency: 'EGP',
      );
      expect(bill.items.map((i) => i.totalPrice), [85.0, 40.0, 1250.0]);
      expect(bill.items[1].quantity, 2);
      expect(bill.serviceCharges.single.amount, 165.0);
      expect(bill.grandTotal, 1540.0);
    });

    test('whole numbers that do not add up are not taken as prices', () {
      final bill = parse(
        receipt([
          ['Shawarma', '85'],
          ['Cola', '20'],
          ['Total', '300'],
        ]),
        currency: 'EGP',
      );
      expect(bill.items, isEmpty);
    });

    test('prices whose names were not read fill the gap exactly', () {
      // The phone read neither "مياه معدنية" and "طحينة" nor the faint
      // "Tax": their rows came through as bare numbers.
      final bill = parse(
        savedReceipts()['egypt_faint_tax_receipt_vision.tsv']!,
        currency: 'EGP',
      );
      expect(bill.items, hasLength(9));
      expect(bill.items[0].description, 'صنف');
      expect(bill.items[0].quantity, 2);
      expect(bill.items[0].totalPrice, 26.32);
      expect(bill.items[1].totalPrice, 15.79);
      expect(bill.serviceCharges.single.amount, 136.11);
      expect(bill.otherCharges.map((c) => (c.description, c.amount)), [
        ('رسوم', 177.86),
      ]);
      expect(bill.grandTotal, 1448.19);
      expect(addsUp(bill), isTrue);
    });

    test('unnamed prices are not guessed when two sets would fit', () {
      final bill = parse(
        receipt([
          ['Burger', '10.00'],
          ['5.00'],
          ['5.00'],
          ['Subtotal', '15.00'],
          ['Total', '15.00'],
        ]),
      );
      expect(bill.items.map((i) => i.totalPrice), [10.0]);
    });

    test('a printed box around the total is not part of it', () {
      for (final total in [
        ['TOTAL DUE', '| 1448.19 |'],
        ['TOTAL DUE |', '1448.19|'],
        ['[TOTAL DUE', '1448.19]'],
        ['TOTAL DUE', '1448.19 l'],
        ['I TOTAL DUE', '1448.19 I'],
      ]) {
        final bill = parse(
          receipt([
            ['Lamb', '1134.22'],
            ['Net Sales', '1134.22'],
            ['Service12%', '136.11'],
            ['Tax', '177.86'],
            total,
          ]),
        );
        expect(bill.grandTotal, 1448.19, reason: total.join(' '));
        expect(addsUp(bill), isTrue, reason: total.join(' '));
      }
    });

    test('nothing adding up keeps the closest reading', () {
      // An item the camera missed: the bill still comes back, short, and
      // the app says so.
      final bill = parse(
        receipt([
          ['Burger', '12.00'],
          ['Subtotal', '18.00'],
          ['Total', '18.00'],
        ]),
      );
      expect(bill.items.map((i) => i.totalPrice), [12.0]);
      expect(bill.subtotal, 18.0);
      expect(addsUp(bill), isFalse);
    });

    test('no text, or only noise, gives an empty bill', () {
      expect(parse(const []).items, isEmpty);
      final noise = parse(
        receipt([
          ['Thank you'],
          ['www.example.com'],
          ['12/20/2026 9:41'],
        ]),
      );
      expect(noise.items, isEmpty);
      expect(noise.grandTotal, isNull);
    });
  });

  test('a long receipt reads quickly enough for the camera', () {
    final lines = receipt([
      for (var i = 0; i < 40; i++) ['Item $i', '${i + 1}.25'],
      [
        'Subtotal',
        List.generate(
          40,
          (i) => i + 1.25,
        ).reduce((a, b) => a + b).toStringAsFixed(2),
      ],
      ['Total', '999.99'], // Doesn't add up: every way is tried.
    ]);
    final parser = ReceiptTextParser(random: Random(1));
    parser.parse(lines);
    final watch = Stopwatch()..start();
    for (var i = 0; i < 10; i++) {
      parser.parse(lines);
    }
    // The camera reads about four frames a second.
    expect(watch.elapsedMilliseconds / 10, lessThan(60));
  });
}
