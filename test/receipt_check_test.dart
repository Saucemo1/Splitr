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

  testWidgets('items under the receipt still warn of a missing item', (
    tester,
  ) async {
    await _pump(tester, 30);
    expect(find.textContaining('less than the receipt'), findsOneWidget);
  });
}
