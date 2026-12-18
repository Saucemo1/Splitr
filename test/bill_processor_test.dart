import 'package:flutter_test/flutter_test.dart';
import 'package:split_the_check/models/bill_models.dart';
import 'package:split_the_check/services/bill_processor.dart';

BillItem item(String id, double total, {int qty = 1}) =>
    BillItem(id: id, description: id, quantity: qty, totalPrice: total);

ParsedBill bill(
  List<BillItem> items, {
  double? grandTotal,
  List<Charge> taxes = const [],
  List<Charge> discounts = const [],
}) => ParsedBill(
  items: items,
  discounts: discounts,
  taxes: taxes,
  serviceCharges: const [],
  otherCharges: const [],
  grandTotal: grandTotal,
  currency: 'USD',
);

final alice = Person(id: 'a', name: 'Alice', color: 'red');
final bob = Person(id: 'b', name: 'Bob', color: 'blue');

double owed(List<SplitCalculation> s, String id) =>
    s.firstWhere((x) => x.personId == id).totalOwed;

void main() {
  test('unassigned items are not charged to people who did not order them', () {
    final s = BillProcessor.calculateSplits(
      bill([item('burger', 10), item('steak', 20)], grandTotal: 30),
      [alice, bob],
      {
        'burger': ['a'],
        'steak': <String>[],
      },
    );
    expect(
      owed(s, 'a'),
      closeTo(10, 0.001),
      reason: 'Alice only had the burger',
    );
  });

  test('nothing assigned yet: nobody owes anything', () {
    final s = BillProcessor.calculateSplits(
      bill([item('burger', 10), item('steak', 20)], grandTotal: 30),
      [alice, bob],
      {},
    );
    expect(owed(s, 'a') + owed(s, 'b'), closeTo(0, 0.001));
  });

  test('tax is shared in proportion to items', () {
    final s = BillProcessor.calculateSplits(
      bill(
        [item('burger', 10), item('steak', 30)],
        grandTotal: 44,
        taxes: [Charge(description: 'tax', amount: 4)],
      ),
      [alice, bob],
      {
        'burger': ['a'],
        'steak': ['b'],
      },
    );
    expect(owed(s, 'a'), closeTo(11, 0.001));
    expect(owed(s, 'b'), closeTo(33, 0.001));
  });

  test('quantity split: 2 of 3 beers', () {
    final s = BillProcessor.calculateSplits(
      bill([item('beer', 15, qty: 3)], grandTotal: 15),
      [alice, bob],
      {
        'beer': {'a': 2, 'b': 1},
      },
    );
    expect(owed(s, 'a'), closeTo(10, 0.001));
    expect(owed(s, 'b'), closeTo(5, 0.001));
  });

  test('assignments for a removed person are ignored instead of crashing', () {
    final s = BillProcessor.calculateSplits(
      bill([item('burger', 10), item('beer', 15, qty: 3)], grandTotal: 25),
      [bob],
      {
        'burger': ['a', 'b'],
        'beer': {'a': 2, 'b': 1},
      },
    );
    expect(owed(s, 'b'), closeTo(15, 0.001), reason: 'whole burger + 1 beer');
  });

  test('partly assigned bill: tax follows only the assigned items', () {
    final s = BillProcessor.calculateSplits(
      bill(
        [item('burger', 10), item('steak', 30)],
        grandTotal: 44,
        taxes: [Charge(description: 'tax', amount: 4)],
      ),
      [alice, bob],
      {
        'burger': ['a'],
      },
    );
    expect(owed(s, 'a'), closeTo(11, 0.001));
    expect(owed(s, 'b'), closeTo(0, 0.001));
  });

  test('discount reduces shares proportionally', () {
    final s = BillProcessor.calculateSplits(
      bill(
        [item('burger', 10), item('steak', 30)],
        grandTotal: 36,
        discounts: [Charge(description: 'promo', amount: 4)],
      ),
      [alice, bob],
      {
        'burger': ['a'],
        'steak': ['b'],
      },
    );
    expect(owed(s, 'a'), closeTo(9, 0.001));
    expect(owed(s, 'b'), closeTo(27, 0.001));
  });

  test('rounding: 3-way split of 10.00 adds up to 10.00 in cents', () {
    final carol = Person(id: 'c', name: 'Carol', color: 'green');
    final s = BillProcessor.calculateSplits(
      bill([item('pizza', 10)], grandTotal: 10),
      [alice, bob, carol],
      {
        'pizza': ['a', 'b', 'c'],
      },
    );
    final cents = s
        .map((x) => (x.totalOwed * 100).round())
        .reduce((p, q) => p + q);
    expect(cents, 1000);
  });
}
