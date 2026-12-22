import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:split_the_check/models/bill_models.dart';
import 'package:split_the_check/services/receipt_text_parser.dart';

/// Builds Vision-style lines from rows of [left text, right text]: each row
/// becomes two boxes on the same line, like a name and its price.
List<TextLine> receipt(List<List<String>> rows) {
  final lines = <TextLine>[];
  for (final (i, row) in rows.indexed) {
    final top = 0.05 + i * 0.03;
    // A slight tilt: the right column sits a little lower.
    lines.add(TextLine(row[0], 0.05, top, 0.6, top + 0.02));
    if (row.length > 1) {
      lines.add(TextLine(row[1], 0.75, top + 0.004, 0.95, top + 0.024));
    }
  }
  return lines;
}

ParsedBill parse(List<List<String>> rows, {String currency = 'USD'}) =>
    ReceiptTextParser(
      fallbackCurrency: currency,
      random: Random(1),
    ).parse(receipt(rows));

void main() {
  test('reads a typical restaurant receipt', () {
    final bill = parse([
      ['THE CORNER BISTRO'],
      ['123 Main St'],
      ['Table 4   Guests 2'],
      ['03/14/2026 7:42 PM'],
      ['2 Beer', r'$12.00'],
      ['Burger', '15.50'],
      ['Fries', '4.25'],
      ['Subtotal', '31.75'],
      ['Sales Tax 8%', '2.54'],
      ['Total', r'$34.29'],
      ['Visa ****1234', '34.29'],
      ['Tip 18%', '6.17'],
      ['Thank you!'],
    ]);

    expect(bill.items.map((i) => i.description), ['Beer', 'Burger', 'Fries']);
    expect(bill.items.map((i) => i.totalPrice), [12.0, 15.5, 4.25]);
    expect(bill.items.first.quantity, 2);
    expect(bill.items.first.unitPrice, 6.0);
    expect(bill.subtotal, 31.75);
    expect(bill.taxes.single.amount, 2.54);
    expect(bill.serviceCharges, isEmpty, reason: 'tip lines after the total');
    expect(bill.grandTotal, 34.29);
    expect(bill.currency, 'USD');
    expect(bill.source, ScanSource.onDevice);
  });

  test('reads comma decimals, euro signs and a service charge', () {
    final bill = parse([
      ['Pizza Margherita', '12,50 €'],
      ['Tiramisu', '6,00 €'],
      ['Coperto', '2,00 €'],
      ['Servizio 10%', '2,05 €'],
      ['Totale', '22,55 €'],
    ]);
    expect(bill.items.map((i) => i.totalPrice), [12.5, 6.0, 2.0]);
    expect(bill.serviceCharges.single.amount, 2.05);
    expect(bill.grandTotal, 22.55);
    expect(bill.currency, 'EUR');
  });

  test('reads thousands separators and quantity columns', () {
    final bill = parse([
      ['Wagyu   2   650.00', '1,300.00'],
      ['Sake 3 x', '45.00'],
      ['Total', '1,345.00'],
    ]);
    expect(bill.items.first.description, 'Wagyu');
    expect(bill.items.first.quantity, 2);
    expect(bill.items.first.unitPrice, 650.0);
    expect(bill.items.first.totalPrice, 1300.0);
    expect(bill.grandTotal, 1345.0);
  });

  test('"2 x Beer @ 5.00" gives a quantity and unit price', () {
    final bill = parse([
      ['2 x Beer @ 5.00', '10.00'],
    ]);
    final beer = bill.items.single;
    expect((beer.description, beer.quantity, beer.unitPrice), ('Beer', 2, 5.0));
  });

  test('negative amounts and discount words become discounts', () {
    final bill = parse([
      ['Salad', '9.00'],
      ['Happy hour', '-2.00'],
      ['Loyalty discount', '1.00'],
      ['Coupon', '3.00-'],
      ['Total', '3.00'],
    ]);
    expect(bill.items.map((i) => i.description), ['Salad']);
    expect(bill.discounts.map((d) => d.amount), [2.0, 1.0, 3.0]);
  });

  test('a dash between name and price is not a minus sign', () {
    final bill = parse([
      ['Coca-Cola - large', '3.50'],
    ]);
    expect(bill.items.single.totalPrice, 3.5);
    expect(bill.discounts, isEmpty);
  });

  test('charges after the subtotal are not items', () {
    final bill = parse([
      ['Noodles', '11.00'],
      ['Sub-total', '11.00'],
      ['Delivery fee', '2.99'],
      ['VAT 5%', '0.55'],
      ['Amount due', '14.54'],
    ]);
    expect(bill.items.map((i) => i.description), ['Noodles']);
    expect(bill.otherCharges.single.description, 'Delivery fee');
    expect(bill.taxes.single.amount, 0.55);
    expect(bill.grandTotal, 14.54);
  });

  test('"Total tax" is a tax, "Total incl. VAT" is the total', () {
    final bill = parse([
      ['Soup', '6.00'],
      ['Total tax', '0.60'],
      ['Total incl. VAT', '6.60'],
    ]);
    expect(bill.taxes.single.amount, 0.6);
    expect(bill.grandTotal, 6.6);
  });

  test('a price that wrapped onto its own row joins the name above', () {
    final bill = parse([
      ['Grilled salmon with seasonal vegetables'],
      ['', '24.00'],
    ]);
    expect(
      bill.items.single.description,
      'Grilled salmon with seasonal vegetables',
    );
  });

  test('ignores payment lines, dates and rows without a price', () {
    final bill = parse([
      ['Order #5521', '1.00'],
      ['12/03/2026 18:05'],
      ['Tea', '3.00'],
      ['Cash', '20.00'],
      ['Change', '17.00'],
    ]);
    expect(bill.items.map((i) => i.description), ['Tea']);
  });

  test('a dollar sign uses the local dollar currency, else USD', () {
    final rows = [
      ['Coffee', r'$4.00'],
    ];
    expect(parse(rows, currency: 'CAD').currency, 'CAD');
    expect(parse(rows, currency: 'EUR').currency, 'USD');
    expect(
      parse([
        ['Coffee', '4.00'],
      ], currency: 'GBP').currency,
      'GBP',
    );
  });

  test('a receipt with no prices gives no items', () {
    expect(
      parse([
        ['Hello'],
        ['World'],
      ]).items,
      isEmpty,
    );
  });

  group('a Saudi receipt in Arabic digits, photographed at a 10° tilt', () {
    // Real Vision lines. The name is at the right edge and its price at
    // the left, so a tilt moves them a whole row apart.
    for (final (file, way) in const [
      ('saudi_receipt_tilted_left.tsv', 'left'),
      ('saudi_receipt_tilted_right.tsv', 'right'),
    ]) {
      test('tilted $way', () {
        final lines = [
          for (final row in File('test/fixtures/$file').readAsLinesSync())
            if (row.split('\t') case [final box, final text])
              switch (box.split(' ').map(double.parse).toList()) {
                [final l, final t, final r, final b, ...final slope] =>
                  TextLine(
                    text,
                    l,
                    t,
                    r,
                    b,
                    slope: slope.isEmpty ? null : slope.single,
                  ),
                _ => throw FormatException(row),
              },
        ];
        final bill = ReceiptTextParser(
          fallbackCurrency: 'SAR',
          random: Random(1),
        ).parse(lines);
        expect(bill.items.map((i) => (i.description, i.totalPrice)), [
          ('شاي', 10.0),
          ('شاورما دجاج', 25.5),
          ('فلافل', 8.0),
          ('عصير برتقال', 12.0),
        ]);
        expect(bill.subtotal, 55.5);
        expect(bill.taxes.single.amount, 8.33);
        expect(bill.grandTotal, 63.83);
      });
    }
  });

  test('quantity, unit price, name, then the total on the right', () {
    // Real Vision lines from an Egyptian receipt printed "Qty  U.P  Item
    // Total", with Arabic names. Unit prices are rounded to one decimal
    // (2 × 13.1 = 26.32), some totals drop their trailing zero ("153.5"),
    // and the rows below are "Net Sales", "Service12%" and "Tax".
    final lines = [
      for (final row in File(
        'test/fixtures/egypt_qty_first_receipt_vision.tsv',
      ).readAsLinesSync())
        if (row.split('\t') case [final box, final text])
          switch (box.split(' ').map(double.parse).toList()) {
            [final l, final t, final r, final b] => TextLine(text, l, t, r, b),
            _ => throw FormatException(row),
          },
    ];
    final bill = ReceiptTextParser(
      fallbackCurrency: 'EGP',
      random: Random(1),
    ).parse(lines);
    expect(bill.items.map((i) => (i.quantity, i.totalPrice)), [
      (2, 26.32), (1, 15.79), (1, 8.77), (1, 17.54), (1, 17.54), //
      (1, 153.5), (1, 87.72), (1, 298.2), (2, 508.7),
    ]);
    expect(bill.items[5].description, 'فرد حمام');
    expect(bill.items[8].unitPrice, 254.35);
    for (final item in bill.items) {
      expect(item.description, isNot(matches(RegExp(r'^\d'))));
    }
    expect(bill.subtotal, 1134.22);
    expect(bill.serviceCharges.single.amount, 136.11);
    expect(bill.taxes.single.amount, 177.86);
    expect(bill.grandTotal, 1448.19);
  });

  test('lines in one column stay in their own rows', () {
    // From the camera, whose boxes are tall: "Tax" sits just under
    // "Service12%" and overlapped its row, which became one service
    // charge "Service12% Tax 136.11" of 177.86.
    final bill = ReceiptTextParser(random: Random(1)).parse(const [
      TextLine('Burger', 0.28, 0.40, 0.45, 0.43),
      TextLine('1134.22', 0.55, 0.40, 0.63, 0.43),
      TextLine('Net Sales', 0.28, 0.60, 0.38, 0.635),
      TextLine('1134.22', 0.55, 0.60, 0.63, 0.635),
      TextLine('Service12%', 0.28, 0.650, 0.41, 0.690),
      TextLine('136.11', 0.556, 0.655, 0.633, 0.688),
      TextLine('Tax', 0.28, 0.672, 0.33, 0.705),
      TextLine('177.86', 0.560, 0.677, 0.629, 0.709),
      TextLine('TOTAL DUE 1448.19', 0.28, 0.77, 0.67, 0.80),
    ]);
    expect(bill.serviceCharges.map((c) => (c.description, c.amount)), [
      ('Service12%', 136.11),
    ]);
    expect(bill.taxes.map((c) => c.amount), [177.86]);
    expect(bill.grandTotal, 1448.19);
  });

  test('a one-decimal number in a header is not a price', () {
    final rows = ['Table 4.5', 'Soup  6.5'];
    final bill = ReceiptTextParser(random: Random(1)).parse([
      for (final (i, r) in rows.indexed)
        TextLine(r, 0.05, 0.1 * i, 0.9, 0.1 * i + 0.05),
    ]);
    expect(bill.items, isEmpty);
  });

  test('lines on the same row are joined left to right', () {
    final rows = ReceiptTextParser.groupIntoRows([
      const TextLine('9.00', 0.8, 0.101, 0.95, 0.121),
      const TextLine('Salad', 0.05, 0.1, 0.3, 0.12),
      const TextLine('Soup', 0.05, 0.2, 0.3, 0.22),
    ]);
    expect(rows, ['Salad  9.00', 'Soup']);
  });

  group('an Egyptian receipt whose "الاجمالي" is the amount before VAT', () {
    // Real Vision lines from one photo: a total, unit price, quantity and
    // name per row; "الاجمالي" 1080.00, then VAT 151.20 and the final
    // "المجموع النهائي" 1231.20. Each run of Vision misread it differently:
    // a total read as "00.00", a unit price as "0.00", a dropped quantity,
    // "المجمو ع" split in two.
    List<TextLine> visionLines(String file) => [
      for (final row in File('test/fixtures/$file').readAsLinesSync())
        if (row.split('\t') case [final box, final text])
          switch (box.split(' ').map(double.parse).toList()) {
            [final l, final t, final r, final b] => TextLine(text, l, t, r, b),
            [final l, final t, final r, final b, final slope] => TextLine(
              text,
              l,
              t,
              r,
              b,
              slope: slope,
            ),
            _ => throw FormatException(row),
          },
    ];

    for (final (file, source) in const [
      ('egypt_vat_receipt_vision.tsv', 'macOS, Arabic and English'),
      ('egypt_vat_receipt_vision_auto.tsv', 'macOS, language detection'),
      ('egypt_vat_receipt_vision_sim.tsv', 'iOS simulator'),
      // The same photo turned 6° one way and 3° the other. Before the
      // rows were straightened, prices landed on the row above or below.
      ('egypt_vat_receipt_tilted_left.tsv', 'a photo tilted 6° left'),
      ('egypt_vat_receipt_tilted_right.tsv', 'a photo tilted 3° right'),
    ]) {
      test('Vision output from $source', () {
        final bill = ReceiptTextParser(
          fallbackCurrency: 'EGP',
          random: Random(1),
        ).parse(visionLines(file));

        expect(bill.items.map((i) => i.totalPrice), [
          55.0, 45.0, 40.0, 100.0, 90.0, 180.0, 55.0, //
          120.0, 50.0, 55.0, 120.0, 90.0, 80.0,
        ]);
        expect(bill.items.map((i) => i.quantity), [
          1, 1, 1, 1, 1, 1, 1, 1, 5, 1, 1, 1, 1, //
        ]);
        expect(bill.items[8].unitPrice, 10.0);
        // A "3" that starts the name is not a quantity, and no prices are
        // left in the names. (The turned photos misread a few letters in the
        // names, so only the level ones are checked word for word.)
        if (!file.contains('tilted')) {
          expect(bill.items[1].description, '3 عدد فلافل محشية');
          expect(bill.items[3].description, 'بطاطس فارم-رسط');
          expect(bill.items[11].description, 'كريمة بالحلارة');
          for (final item in bill.items) {
            expect(item.description, isNot(matches(RegExp(r'\d+\.\d{2}'))));
          }
        }

        expect(bill.subtotal, 1080.0);
        expect(bill.taxes.single.amount, 151.2);
        expect(bill.discounts, isEmpty);
        expect(bill.grandTotal, 1231.2);
        expect(bill.currency, 'EGP');
      });
    }

    test('the tilt comes from the lines, in the right direction', () {
      final left = ReceiptTextParser.receiptSkew(
        visionLines('egypt_vat_receipt_tilted_left.tsv'),
      );
      final right = ReceiptTextParser.receiptSkew(
        visionLines('egypt_vat_receipt_tilted_right.tsv'),
      );
      // tan(6°) and tan(3°), scaled by the photo's 451 × 600 shape.
      expect(left, closeTo(-0.079, 0.02));
      expect(right, closeTo(0.039, 0.02));
      // Level photos, and the live camera (which sends no slopes), stay
      // as they are.
      expect(
        ReceiptTextParser.receiptSkew(
          visionLines('egypt_vat_receipt_vision.tsv'),
        ),
        0,
      );
    });

    test('a name printed slightly below its prices stays on their row', () {
      // From the iOS simulator: the name's middle (0.7005) is just below
      // the first price box (0.700), but within the row's other boxes.
      final rows = ReceiptTextParser.groupIntoRows(const [
        TextLine('120.00 1', 0.198, 0.632, 0.364, 0.667),
        TextLine('طاسة بسطرمة جبنة', 0.584, 0.637, 0.889, 0.677),
        TextLine('90.00', 0.031, 0.667, 0.142, 0.700),
        TextLine('90.00', 0.208, 0.673, 0.337, 0.704),
        TextLine('1', 0.336, 0.677, 0.358, 0.703),
        TextLine('كريمة بالحلارة', 0.611, 0.6805, 0.854, 0.7205),
        TextLine('80.00 1', 0.203, 0.713, 0.358, 0.747),
        TextLine('طاسة بطاطس جبنة', 0.580, 0.720, 0.885, 0.763),
      ]);
      expect(rows, [
        '120.00 1  طاسة بسطرمة جبنة',
        '90.00  90.00  1  كريمة بالحلارة',
        '80.00 1  طاسة بطاطس جبنة',
      ]);
    });
  });

  test('a total followed by tax and a larger total is the subtotal', () {
    final bill = parse([
      ['Burger', '12.00'],
      ['Fries', '4.00'],
      ['Total', '16.00'],
      ['VAT 14%', '2.24'],
      ['Grand Total', '18.24'],
      ['Cash', '20.00'],
      ['Change', '1.76'],
    ]);
    expect(bill.subtotal, 16.0);
    expect(bill.taxes.single.amount, 2.24);
    expect(bill.grandTotal, 18.24);
  });

  test('a single total followed by payment lines stays the total', () {
    final bill = parse([
      ['Burger', '12.00'],
      ['Total', '12.00'],
      ['Cash', '20.00'],
      ['Change', '8.00'],
    ]);
    expect(bill.subtotal, isNull);
    expect(bill.grandTotal, 12.0);
  });

  group('an 8 misread as a 0, or a 0 as an 8', () {
    test('an item is fixed when the subtotal and total agree', () {
      final bill = parse([
        ['Burger', '18.00'],
        ['Fries', '10.00'], // Printed 18.00.
        ['Subtotal', '36.00'],
        ['Tax', '3.60'],
        ['Total', '39.60'],
      ]);
      expect(bill.items.map((i) => i.totalPrice), [18.0, 18.0]);
      expect(bill.subtotal, 36.0);
      expect(bill.grandTotal, 39.6);
    });

    test('the subtotal is fixed when the items and total agree', () {
      final bill = parse([
        ['Burger', '12.00'],
        ['Fries', '6.00'],
        ['Subtotal', '10.00'], // Printed 18.00.
        ['Tax', '1.80'],
        ['Total', '19.80'],
      ]);
      expect(bill.subtotal, 18.0);
      expect(bill.grandTotal, 19.8);
    });

    test('the total is fixed when it is the only one off', () {
      final bill = parse([
        ['Burger', '12.00'],
        ['Fries', '6.00'],
        ['Subtotal', '18.00'],
        ['Tax', '2.00'],
        ['Total', '28.00'], // Printed 20.00.
      ]);
      expect(bill.items.map((i) => i.totalPrice), [12.0, 6.0]);
      expect(bill.grandTotal, 20.0);
    });

    test('an item is fixed against the total when there is no subtotal', () {
      final bill = parse([
        ['Coffee', '3.00'],
        ['Cake', '0.50'], // Printed 8.50.
        ['Total', '11.50'],
      ]);
      expect(bill.items.map((i) => i.totalPrice), [3.0, 8.5]);
      expect(bill.grandTotal, 11.5);
    });

    test('nothing is guessed when two items could be the misread one', () {
      final bill = parse([
        ['Tea', '10.00'],
        ['Juice', '10.00'],
        ['Subtotal', '28.00'],
        ['Total', '28.00'],
      ]);
      expect(bill.items.map((i) => i.totalPrice), [10.0, 10.0]);
      expect(bill.subtotal, 28.0);
    });

    test('sums that are off by something else are left alone', () {
      final bill = parse([
        ['Burger', '12.00'],
        ['Fries', '5.00'],
        ['Subtotal', '19.00'],
        ['Total', '19.00'],
      ]);
      expect(bill.items.map((i) => i.totalPrice), [12.0, 5.0]);
      expect(bill.subtotal, 19.0);
      expect(bill.grandTotal, 19.0);
    });

    test('a fixed item with a quantity gets its unit price back', () {
      final bill = parse([
        ['2 x Beer', '10.00'], // Printed 18.00.
        ['Chips', '4.00'],
        ['Subtotal', '22.00'],
        ['Total', '22.00'],
      ]);
      final beer = bill.items.first;
      expect(beer.totalPrice, 18.0);
      expect(beer.quantity, 2);
      expect(beer.unitPrice, 9.0);
    });
  });

  group('Arabic receipts', () {
    /// Rows laid out right to left: the name on the right, the price on the
    /// left, as Vision returns them for an Arabic receipt.
    ParsedBill parseRtl(List<List<String>> rows, {String currency = 'USD'}) {
      final lines = <TextLine>[];
      for (final (i, row) in rows.indexed) {
        final top = 0.05 + i * 0.04;
        lines.add(TextLine(row[0], 0.45, top, 0.95, top + 0.03));
        if (row.length > 1 && row[1].isNotEmpty) {
          lines.add(TextLine(row[1], 0.05, top + 0.003, 0.35, top + 0.033));
        }
      }
      return ReceiptTextParser(
        fallbackCurrency: currency,
        random: Random(1),
      ).parse(lines);
    }

    test('reads a printed receipt with Arabic digits (Vision output)', () {
      final bill = parseRtl([
        ['مطعم الزيتون'],
        ['٢ شاي', '١٠,٠٠'],
        ['شاورما دجاج', '٢٥,٥٠'],
        ['فلافل', '٨,٠٠'],
        ['عصير برتقال', '١٢,٠٠'],
        ['المجموع الفرعي', '٥٥,٥٠'],
        ['ضريبة القيمة المضافة ١٥٪', '٨,٣٣'],
        ['الإجمالي', '٦٣,٨٣ ر.س'],
      ]);
      expect(bill.items.map((i) => i.description), [
        'شاي',
        'شاورما دجاج',
        'فلافل',
        'عصير برتقال',
      ]);
      expect(bill.items.map((i) => i.totalPrice), [10.0, 25.5, 8.0, 12.0]);
      expect(bill.items.first.quantity, 2);
      expect(bill.items.first.unitPrice, 5.0);
      expect(bill.subtotal, 55.5);
      expect(bill.taxes.single.amount, 8.33);
      expect(bill.grandTotal, 63.83);
      expect(bill.currency, 'SAR');
    });

    test('copes with calligraphic and handwriting-style misreads', () {
      // From Vision on the Farisi and Diwan Thuluth renders: mixed decimal
      // signs, a currency stuck to the number, "الجبوع" for "المجموع".
      final bill = parseRtl([
        ['مطعمر الزيتون'],
        ['٢ شاي', '١٠٫٠٠'],
        ['شاورما دجاج', '٢٥,٥٠'],
        ['فلاقل', '٨٫٠٠'],
        ['عصير رتقال', '١٢,٠٠'],
        ['الجبوع الفرعي', '٥٥٫٥٠'],
        ['ضريبة القيمة المضافة ١٥٪', '٨,٣٣'],
        ['الإجمالي', '٦٣,٨٣ر.س'],
      ]);
      expect(bill.items, hasLength(4));
      expect(bill.items.fold(0.0, (sum, i) => sum + i.totalPrice), 55.5);
      expect(bill.subtotal, 55.5);
      expect(bill.grandTotal, 63.83);
    });

    test('a round Arabic five misread as a Latin zero (iOS Vision output)', () {
      // Vision on the simulator read the subtotal "٥٥٫٥٠" as "00,00".
      final bill = parseRtl([
        ['٢ شاي', '١٠,٠٠'],
        ['شاورما دجاج', '٢٥,٥٠'],
        ['فلافل', '٨,٠٠'],
        ['عصير رتقال', '١٢,٠٠'],
        ['المجموع الفرعي', '00,00'],
        ['ضريتة القيمة المضافة ١٥٪', '٨,٣٣'],
        ['الإجمالي', '٦٣٫٨٣ ر.س'],
      ]);
      expect(bill.subtotal, 55.5);
      expect(bill.taxes.single.amount, 8.33);
      expect(bill.grandTotal, 63.83);
    });

    test('a misread total that adds up to nothing is left blank', () {
      final bill = parseRtl([
        ['شاي', '١٠,٠٠'],
        ['الإجمالي', '00,00'],
      ]);
      expect(bill.grandTotal, isNull);
    });

    test('dot misreads in charge names are corrected', () {
      final bill = parseRtl([
        ['شاي', '١٠,٠٠'],
        ['ضريتة القيمة المضافة ١٥٪', '١,٥٠'],
        ['رسوم الحدمة', '١,٠٠'],
        ['حصم', '٢,٠٠'],
        ['الإجمالي', '١٠,٥٠'],
      ]);
      expect(bill.taxes.single.description, 'ضريبة القيمة المضافة 15%');
      expect(bill.serviceCharges.single.description, 'رسوم الخدمة');
      expect(bill.discounts.single.description, 'خصم');
      expect(bill.grandTotal, 10.5);
    });

    test('a tax line with only a misread word is still a tax', () {
      final bill = parseRtl([
        ['شاي', '١٠,٠٠'],
        ['ضريتة', '١,٥٠'],
      ]);
      expect(bill.items.map((i) => i.description), ['شاي']);
      expect(bill.taxes.single.description, 'ضريبة');
    });

    test('item names are left as read', () {
      expect(
        parseRtl([
          ['فلاقل', '٨,٠٠'],
        ]).items.single.description,
        'فلاقل',
      );
    });

    test('a subtotal of zero is ignored', () {
      final bill = parse([
        ['Tea', '3.00'],
        ['Subtotal', '0.00'],
        ['Total', '3.00'],
      ]);
      expect(bill.subtotal, isNull);
      expect(bill.grandTotal, 3.0);
    });

    test('three-decimal dinars, service and payment lines', () {
      final bill = parseRtl([
        ['مشاوي', '٤٫٢٥٠ د.ك'],
        ['سلطة', '١٫٥٠٠'],
        ['رسوم الخدمة', '٠٫٥٧٥'],
        ['خصم', '٠٫٥٠٠'],
        ['الإجمالي شامل الضريبة', '٥٫٨٢٥'],
        ['نقداً', '١٠٫٠٠٠'],
        ['الباقي', '٤٫١٧٥'],
      ]);
      expect(bill.currency, 'KWD');
      expect(bill.items.map((i) => i.totalPrice), [4.25, 1.5]);
      expect(bill.serviceCharges.single.amount, 0.575);
      expect(bill.discounts.single.amount, 0.5);
      expect(bill.grandTotal, 5.825);
    });

    test('Egyptian pounds, Persian digits and "× 2" after the name', () {
      final bill = parseRtl([
        ['كشري × ۲', '۹۰٫۰۰ ج.م'],
        ['التاريخ ١٢/١٨/٢٠٢٦', '١٠,٠٠'],
        ['المطلوب', '۹۰٫۰۰'],
      ]);
      expect(bill.currency, 'EGP');
      final item = bill.items.single;
      expect(
        (item.description, item.quantity, item.totalPrice),
        ('كشري', 2, 90.0),
      );
      expect(bill.grandTotal, 90.0);
    });

    test('"ريال" alone uses the local riyal, else SAR', () {
      final rows = [
        ['قهوة', '١٥٫٠٠ ريال'],
      ];
      expect(parseRtl(rows, currency: 'QAR').currency, 'QAR');
      expect(parseRtl(rows, currency: 'USD').currency, 'SAR');
    });

    test('three decimals are only read for dinar and rial receipts', () {
      expect(
        parse([
          ['Steak', '1,500'],
          ['Salad', '9.00'],
        ]).items.map((i) => i.description),
        ['Salad'],
      );
    });
  });
}
