import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:split_the_check/controllers/bill_split_controller.dart';
import 'package:split_the_check/models/bill_models.dart';
import 'package:split_the_check/screens/bill_splitter_screen.dart';
import 'package:split_the_check/services/recent_names.dart';

/// Water, [quantity] × 2.00, and a 9.00 burger.
BillSplitController bill(List<String> names, {int quantity = 5}) {
  final c = BillSplitController();
  c.useScannedBill(
    ParsedBill(
      items: [
        BillItem(
          id: 'w',
          description: 'Water',
          quantity: quantity,
          unitPrice: 2,
          totalPrice: quantity * 2,
        ),
        BillItem(id: 'b', description: 'Burger', quantity: 1, totalPrice: 9),
      ],
      subtotal: quantity * 2 + 9,
      discounts: const [],
      taxes: const [],
      serviceCharges: const [],
      otherCharges: const [],
      grandTotal: quantity * 2 + 9,
      currency: 'USD',
    ),
  );
  names.forEach(c.addPerson);
  return c;
}

String idOf(BillSplitController c, String name) =>
    c.people.firstWhere((p) => p.name == name).id;

void give(BillSplitController c, String name, int units) =>
    c.setUnits('w', idOf(c, name), units);

void changeQuantity(BillSplitController c, int quantity) => c.editItem(
  'w',
  c.itemById('w')!.copyWith(quantity: quantity, totalPrice: quantity * 2.0),
);

/// Who has how many waters, leaving out those with none.
Map<String, int> units(BillSplitController c) => {
  for (final p in c.people)
    if (c.unitsFor('w', p.id) > 0) p.name: c.unitsFor('w', p.id),
};

void main() {
  group('5 × 2.00, one person had 3', () {
    test('the only other person gets the 2 left', () {
      final c = bill(['Ann', 'Ben']);
      give(c, 'Ann', 3);
      expect(units(c), {'Ann': 3, 'Ben': 2});
      expect(c.remainingToAssign, 0);
    });

    test('raising them to 4 takes one from the other', () {
      final c = bill(['Ann', 'Ben']);
      give(c, 'Ann', 3);
      give(c, 'Ann', 4);
      expect(units(c), {'Ann': 4, 'Ben': 1});
      give(c, 'Ann', 5);
      expect(units(c), {'Ann': 5});
    });

    test('the other can be set to none and stays there', () {
      final c = bill(['Ann', 'Ben']);
      give(c, 'Ann', 3);
      give(c, 'Ben', 0);
      expect(units(c), {'Ann': 3});
      expect(c.remainingToAssign, 4);
    });

    test('with two others having some, only units left can be given', () {
      final c = bill(['Ann', 'Ben', 'Cal']);
      give(c, 'Ann', 3);
      give(c, 'Ben', 1);
      expect(units(c), {'Ann': 3, 'Ben': 1, 'Cal': 1});
      expect(c.maxUnitsFor('w', idOf(c, 'Ann')), 3);
    });

    test('the rest go to the other person who was ticked', () {
      final c = bill(['Ann', 'Ben', 'Cal']);
      c
        ..tapPerson('w', idOf(c, 'Ann'))
        ..tapPerson('w', idOf(c, 'Ben'));
      give(c, 'Ann', 3);
      expect(units(c), {'Ann': 3, 'Ben': 2});

      // Taken off, Ann doesn't come back from the earlier ticks.
      c.tapPerson('w', idOf(c, 'Ann'));
      c.tapPerson('w', idOf(c, 'Ben'));
      expect(c.isShared('w'), isTrue);
    });
  });

  group('changing the quantity', () {
    test('5 to 8: more can be given', () {
      final c = bill(['Ann', 'Ben', 'Cal']);
      changeQuantity(c, 8);
      give(c, 'Ann', 7);
      expect(units(c), {'Ann': 7});
      give(c, 'Ben', 1);
      give(c, 'Ann', 6); // Used to crash.
      expect(units(c)['Ann'], 6);
    });

    test('5 to 2: the one person who had 3 has both', () {
      final c = bill(['Ann', 'Ben', 'Cal']);
      give(c, 'Ann', 3);
      changeQuantity(c, 2);
      expect(units(c), {'Ann': 2});
      expect(c.remainingToAssign, 0);
    });

    test('5 to 2: two people who had it share it, nobody else pays', () {
      final c = bill(['Ann', 'Ben', 'Cal']);
      give(c, 'Ann', 3);
      give(c, 'Cal', 0);
      give(c, 'Ben', 2);
      changeQuantity(c, 2);
      expect(c.claimersOf('w').map((p) => p.name), ['Ann', 'Ben']);
      expect(c.splitCalculations.map((s) => s.totalOwed), [5, 5, 3]);
    });
  });

  test('random moves never lose money, invent units or crash', () {
    for (var seed = 0; seed < 1500; seed++) {
      final r = Random(seed);
      final c = bill(
        ['Ann', 'Ben', 'Cal'].sublist(0, 1 + r.nextInt(3)),
        quantity: 1 + r.nextInt(8),
      );
      BillSnapshot? undo;
      final log = <String>[];
      for (var move = 0; move < 14; move++) {
        final who = c.people.isEmpty
            ? null
            : c.people[r.nextInt(c.people.length)];
        final n = r.nextInt(10);
        switch (r.nextInt(7)) {
          case 0 when who != null:
            log.add('tap ${who.name}');
            c.tapPerson('w', who.id);
          case 1 || 2 when who != null:
            log.add('${who.name} had $n');
            c.setUnits('w', who.id, n);
          case 3:
            log.add('quantity ${n + 1}');
            changeQuantity(c, n + 1);
          case 4:
            log.add('+');
            c.addPersonTo('w', (n) => 'Person $n');
          case 5 when who != null && n < 3:
            log.add('remove ${who.name}');
            undo = c.snapshot();
            c.removePerson(who.id);
          case 6 when undo != null:
            log.add('undo');
            c.restore(undo);
            undo = null;
        }
        final reason = 'seed $seed: ${log.join(', ')}';
        final given = c.totalAssignedUnits('w');
        expect(
          given,
          lessThanOrEqualTo(c.itemById('w')!.quantity),
          reason: reason,
        );
        expect(c.isInUnitMode('w'), given > 0, reason: reason);
        if (c.people.isEmpty) continue;
        final owed = c.splitCalculations.fold(0.0, (s, x) => s + x.totalOwed);
        expect(
          owed + c.remainingToAssign,
          closeTo(c.effectiveTotals.grandTotal, 0.011),
          reason: reason,
        );
      }
    }
  });

  testWidgets('the unit sheet says whose units it takes, and holding + '
      'does not add one more on release', (tester) async {
    final c = bill(['Ann', 'Ben']);
    give(c, 'Ann', 3);
    await tester.pumpWidget(
      MaterialApp(
        home: BillSplitterScreen(
          controller: c,
          recentNames: MemoryRecentNames(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final ann = find.byKey(ValueKey('w_${idOf(c, 'Ann')}'));
    await tester.ensureVisible(ann);
    await tester.pumpAndSettle();
    await tester.longPress(ann);
    await tester.pumpAndSettle();

    final plus = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.byIcon(Icons.add),
    );
    final hold = await tester.startGesture(tester.getCenter(plus));
    await tester.pump(const Duration(milliseconds: 600));
    await hold.up();
    await tester.pump();
    expect(find.text('1 taken from Ben'), findsOneWidget);
    await tester.tap(find.text('Assign'));
    await tester.pumpAndSettle();
    expect(units(c), {'Ann': 4, 'Ben': 1});
    expect(tester.takeException(), isNull);
  });
}
