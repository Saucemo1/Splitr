import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:split_the_check/controllers/bill_split_controller.dart';
import 'package:split_the_check/models/bill_models.dart';
import 'package:split_the_check/screens/bill_splitter/bill_summary_card.dart';

/// Items of 15 + 10 = 25 against the receipt's printed [subtotal].
ParsedBill _bill(double subtotal) => ParsedBill(
  items: [
    BillItem(id: 'beer', description: 'Beer', quantity: 1, totalPrice: 15),
    BillItem(id: 'burger', description: 'Burger', quantity: 1, totalPrice: 10),
  ],
  subtotal: subtotal,
  discounts: const [],
  taxes: const [],
  serviceCharges: const [],
  otherCharges: const [],
  grandTotal: subtotal,
  currency: 'USD',
);

Future<void> _pump(WidgetTester tester, double subtotal) async {
  final controller = BillSplitController(
    scanner: (_) async => throw StateError('not scanned'),
  )..useScannedBill(_bill(subtotal));
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: BillSummaryCard(controller: controller),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('items matching the receipt say so', (tester) async {
    await _pump(tester, 25);
    expect(find.text('Items match the receipt'), findsOneWidget);
  });

  testWidgets('items over the receipt get no line', (tester) async {
    await _pump(tester, 20);
    expect(find.textContaining('more than the receipt'), findsNothing);
    expect(find.textContaining('the receipt'), findsNothing);
  });

  testWidgets('items under the receipt get no line either', (tester) async {
    await _pump(tester, 30);
    expect(find.textContaining('the receipt'), findsNothing);
  });

  group('a receipt that rounds its item prices', () {
    // From a real receipt: nine items printed as 1134.08 in all, under a
    // subtotal of 1134.22.
    const prices = [
      26.32, 15.79, 8.77, 17.54, 17.54, 153.5, 87.72, 298.2, 508.7, //
    ];
    BillItem item(int i, double price) => BillItem(
      id: '$i',
      description: 'Item $i',
      quantity: 1,
      totalPrice: price,
    );
    BillSplitController scanned({double total = 1448.19}) =>
        BillSplitController(
          scanner: (_) async => throw StateError('not scanned'),
        )..useScannedBill(
          ParsedBill(
            items: [for (final (i, p) in prices.indexed) item(i, p)],
            subtotal: 1134.22,
            discounts: const [],
            taxes: [Charge(description: 'Tax', amount: 177.86)],
            serviceCharges: [Charge(description: 'Service', amount: 136.11)],
            otherCharges: const [],
            grandTotal: total,
            currency: 'EGP',
          ),
        );
    double owed(BillSplitController c) =>
        c.splitCalculations.fold(0.0, (s, p) => s + p.totalOwed);

    test('keeps its printed total', () {
      expect(scanned().effectiveTotals.grandTotal, closeTo(1448.19, 1e-6));
      expect(scanned().effectiveTotals.itemsTotal, 1134.22);
    });

    test('the shares add up to the printed total', () {
      for (var count = 1; count <= 7; count++) {
        final c = scanned();
        for (var i = 0; i < count; i++) {
          c.addPerson('P$i');
        }
        expect(c.splitCalculations, hasLength(count));
        expect(owed(c), closeTo(1448.19, 1e-6), reason: '$count people');
      }
    });

    test('a changed price counts from the items again', () {
      final c = scanned()..editItem('0', item(0, 36.32));
      expect(c.effectiveTotals.grandTotal, closeTo(1458.05, 1e-6));
    });

    test('a printed total that does not add up is not trusted', () {
      expect(
        scanned(total: 1500).effectiveTotals.grandTotal,
        closeTo(1448.05, 1e-6),
      );
    });
  });

  test('a missing item is not passed off as rounding', () {
    final c = BillSplitController(
      scanner: (_) async => throw StateError('not scanned'),
    )..useScannedBill(_bill(30));
    expect(c.effectiveTotals.grandTotal, 25);
  });
}
