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

  group('photos whose prices could slide onto the next name', () {
    // The sums agree either way: only the names tell. Each was read with
    // prices one or two rows off before the tilt search.
    const names = {
      'saudi_side_view.tsv': {
        'شاي': 10.0,
        'شاورما دجاج': 25.5,
        'فلافل': 8.0,
        'عصير برتقال': 12.0,
      },
      'thirty_items_side_view.tsv': {
        'Iced Latte': 4.75,
        'Cappuccino': 4.25,
        'Avocado Toast': 9.5,
        'Turkey Club': 11.75,
        'Greek Salad': 9.75,
      },
      'egypt_from_above.tsv': {
        'Foul plate': 275.0,
        'Pickles': 24.0,
        'Balady Bread': 30.0,
      },
    };
    final photos = savedReceipts('test/fixtures/photo');

    for (final MapEntry(key: file, value: prices) in names.entries) {
      test('$file keeps each price with its name, or says it is unsure', () {
        final bill = ReceiptTextParser(
          fallbackCurrency: currencyOf(file),
          random: Random(1),
        ).parse(photos[file]!, thorough: true);
        if (!ReceiptTextParser.isSure(bill)) return;
        for (final MapEntry(key: name, value: price) in prices.entries) {
          expect(
            bill.items.singleWhere((i) => i.description == name).totalPrice,
            price,
            reason: name,
          );
        }
      });
    }

    test('the side view of the Saudi receipt is read for sure', () {
      final bill = ReceiptTextParser(
        fallbackCurrency: 'SAR',
        random: Random(1),
      ).parse(photos['saudi_side_view.tsv']!, thorough: true);
      expect(ReceiptTextParser.isSure(bill), isTrue);
      expect(bill.items, hasLength(4));
    });
  });

  test('unit price and quantity printed with an Arabic name', () {
    // From a tiny photo (250 pixels wide): dots and signs lost, the 1 of
    // 135.00 lost, and bread listed as "Cover".
    final bill = ReceiptTextParser(fallbackCurrency: 'EGP', random: Random(1))
        .parse(
          savedReceipts('test/fixtures/photo')['egypt_sums_with_names.tsv']!,
          thorough: true,
        );
    expect(ReceiptTextParser.isSure(bill), isTrue, reason: summary(bill));
    expect(bill.subtotal, 812);
    expect(bill.grandTotal, 925.68); // Read as 926.68.
    expect(bill.items.map((i) => (i.quantity, i.totalPrice)), [
      (2, 26.0),
      (1, 56.0), // Its "8.00×7" can't be made out here.
      (3, 105.0),
      (2, 70.0),
      (3, 105.0),
      (1, 25.0),
      (2, 50.0),
      (3, 135.0),
      (3, 75.0),
      (1, 35.0),
      (1, 35.0),
      (1, 95.0),
    ]);
    for (final item in bill.items) {
      expect(item.description, isNot(matches(RegExp(r'[()*\d]'))));
    }
  });

  test('names over two lines, on a receipt that is short of an item', () {
    // Its items come to 1200.00 less than its printed subtotal, so no
    // reading adds up: the right one has to be told by its names and
    // prices. An "@" was read as "€", and the prices are in EGP.
    final bill = ReceiptTextParser(fallbackCurrency: 'USD', random: Random(1))
        .parse(
          savedReceipts('test/fixtures/photo')['egypt_wrapped_names.tsv']!,
          thorough: true,
        );
    expect(bill.items.map((i) => (i.quantity, i.description, i.totalPrice)), [
      (2, 'WATER SMALL', 80.0),
      (1, 'HIX MEZZE PLATTER', 550.0), // As the phone read it.
      (1, 'HUMMUS WITH MINCED MEAT', 395.0),
      (4, 'FRIED ICLI KOFTE', 560.0),
      (1, 'PITA WITH SUJUK', 475.0),
      (1, 'SURPRISE IN CASSEROLE', 1500.0),
      (1, 'ALI NAZIK', 950.0),
      (1, 'BELEN STYLE BEEF CASSEROLE 2', 1950.0),
      (1, 'TRILECE', 325.0),
      (1, 'IBIZA', 325.0),
      (1, 'Mango MAGNOLIA', 320.0),
      (1, 'CARROT SLICE BAKLAVA', 475.0),
      (1, 'PERDE PILAV WITH CHICKEN', 1900.0),
      (2, 'TURKISH TEA CUP', 180.0),
    ]);
    expect(bill.currency, 'EGP');
    expect(bill.subtotal, 11185);
    expect(bill.serviceCharges.single.amount, 1342.2);
    expect(bill.taxes.single.amount, 1753.81);
    expect(bill.grandTotal, 14281.01);
    expect(ReceiptTextParser.isSure(bill), isFalse);
  });

  test('the "@" before a unit price may be read as something else', () {
    for (final at in ['@', '8', '€', '0']) {
      final bill = parse(
        receipt([
          ['2 WATER $at 40.00', '80.00'],
          ['2 COMBO B 15.00', '30.00'],
          ['Total', '110.00 EGP'],
        ]),
      );
      final water = bill.items.first;
      expect(
        (water.quantity, water.description, water.unitPrice),
        (2, 'WATER', 40.0),
        reason: at,
      );
      expect(bill.items.last.description, 'COMBO B', reason: at);
      expect(bill.currency, 'EGP', reason: at);
    }
  });

  test('a count of covers is not an item, a cover charge is', () {
    final bill = parse(
      receipt([
        ['Covers: 4'],
        ['Cover', '20.00'],
        ['Soup', '30.00'],
        ['Total', '50.00'],
      ]),
    );
    expect(bill.items.map((i) => i.description), ['Cover', 'Soup']);
  });

  group('receipts printed as a table', () {
    /// Rows of cells, each at the left edge of its column.
    List<TextLine> table(List<double> columns, List<List<String>> rows) => [
      for (final (i, row) in rows.indexed)
        for (final (c, cell) in row.indexed)
          if (cell.isNotEmpty)
            TextLine(
              cell,
              columns[c],
              0.05 + i * 0.04,
              columns[c] + 0.12,
              0.07 + i * 0.04,
            ),
    ];
    List<(int, String, double)> items(ParsedBill bill) => [
      for (final i in bill.items) (i.quantity, i.description, i.totalPrice),
    ];
    const rightToLeft = [0.05, 0.25, 0.42, 0.65];

    test('right to left, whole prices, a weight and a row of sums', () {
      final bill = parse(
        table(rightToLeft, [
          ['', '', 'طاولة', '18'],
          ['الاجمالى', 'الكمية', 'السعر', 'اسم الصنف'],
          ['15', '1', '15', 'بطاطس'],
          ['180', '0.75', '240', 'كفته'],
          ['37.5', '0.25', '150', 'ممبار'],
          ['20', '2', '10', 'عصير'],
          ['252.5', '4', '', 'إجمالى'],
          ['', '', '25.25', 'خدمة'],
          ['المطلوب سداده'],
          ['277.75'],
        ]),
        currency: 'EGP',
      );
      expect(items(bill), [
        (1, 'بطاطس', 15.0),
        (1, 'كفته', 180.0),
        (1, 'ممبار', 37.5),
        (2, 'عصير', 20.0),
      ]);
      expect(bill.serviceCharges.single.amount, 25.25);
      expect(bill.grandTotal, 277.75);
      expect(ReceiptTextParser.isSure(bill), isTrue);
    });

    test('left to right, with "3 x" after the name and tax included', () {
      final bill = parse(
        table(
          const [0.05, 0.6, 0.85],
          [
            ['الصنف', 'السعر', 'اجمالى'],
            ['رغيف 3 x', '70', '210'],
            ['ليمون 1 x', '25', '25'],
            ['اجمالى', '', '206.14'],
            ['ضريبة', '', '28.86'],
            ['الصافى', '', '235.00'],
          ],
        ),
      );
      expect(items(bill), [(3, 'رغيف', 210.0), (1, 'ليمون', 25.0)]);
      expect(bill.grandTotal, 235);
      expect(bill.taxes, isEmpty); // Already in the prices.
    });

    test('three decimals are not thousands', () {
      final bill = parse(
        table(rightToLeft, [
          ['اجمالي', 'السعر', 'عدد', 'الصنف'],
          ['70.000', '35.000', '2', 'كفته'],
          ['10.000', '5.000', '2', 'جبنه'],
          ['80.00', '', '', 'الاجمالي'],
        ]),
      );
      expect(items(bill), [(2, 'كفته', 70.0), (2, 'جبنه', 10.0)]);
      expect(bill.grandTotal, 80);
    });

    test('a charge whose name was misread is still a charge', () {
      final bill = parse(
        table(rightToLeft, [
          ['الاجمالى', 'الكمية', 'السعر', 'اسم الصنف'],
          ['10.00', '1', '10.00', 'شاي'],
          ['42.00', '2', '21.00', 'قهوة'],
          ['52.00', '', '', 'الاجمالي'],
          ['5.00', '', '', 'خدما'],
          ['57.00', '', '', 'الصافي'],
        ]),
      );
      expect(bill.items, hasLength(2));
      expect(bill.grandTotal, 57);
    });

    test('a long table that misses its total does not pass for right', () {
      final bill = parse(
        table(rightToLeft, [
          ['الاجمالى', 'السعر', 'الكمية', 'الصنف'],
          for (var i = 0; i < 80; i++) ['10.00', '5.00', '2', 'شاي'],
          ['900.00', '', '', 'الاجمالي'],
        ]),
      );
      expect(bill.items, hasLength(80));
      expect(ReceiptTextParser.isSure(bill), isFalse);
    });

    test('a price is never taken for a quantity', () {
      final bill = parse(
        table(rightToLeft, [
          ['الاجمالى', 'السعر', 'الكمية', 'الصنف'],
          ['54.00', '27.00', '2', 'بطاطس'],
          ['5.00', '5.00', '1', 'بيبسي'],
          ['30.63', '49.00', '', 'جبنه'], // Its weight was not read.
          ['89.63', '', '', 'الاجمالي'],
        ]),
      );
      expect(bill.items.map((i) => i.quantity), [2, 1, 1]);
    });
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
