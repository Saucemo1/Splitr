import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:split_the_check/ui/slip_dialog.dart';
import 'package:split_the_check/controllers/bill_split_controller.dart';
import 'package:split_the_check/models/bill_models.dart';
import 'package:split_the_check/screens/bill_splitter_screen.dart';
import 'package:split_the_check/services/recent_names.dart';
import 'package:split_the_check/ui/press_fade.dart';
import 'package:split_the_check/widgets/item_editor.dart';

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
      expect(c.claimersOf('w').map((p) => p.name), ['Ann']);
      expect(c.splitCalculations.map((s) => s.totalOwed), [7, 3, 3]);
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

  test('every quantity to every other, with every way to split it', () {
    for (var from = 1; from <= 7; from++) {
      for (var to = 1; to <= 9; to++) {
        for (var ann = 0; ann <= from; ann++) {
          for (var ben = 0; ben <= from - ann; ben++) {
            for (final ticks in [false, true]) {
              final reason = '$from to $to, Ann $ann, Ben $ben, ticks $ticks';
              final c = bill(['Ann', 'Ben', 'Cal', 'Dee'], quantity: from);
              for (final (name, n) in [('Ann', ann), ('Ben', ben)]) {
                if (n == 0) continue;
                ticks ? c.tapPerson('w', idOf(c, name)) : give(c, name, n);
              }
              final had = c.claimersOf('w').map((p) => p.name).toList();
              final before = units(c);
              changeQuantity(c, to);

              // Nobody is dropped, and nobody new pays.
              expect(c.claimersOf('w').map((p) => p.name), had, reason: reason);
              final given = before.values.fold(0, (a, b) => a + b);
              if (to > 1 && given <= to) {
                expect(units(c), before, reason: reason);
              }
              final owed = c.splitCalculations.fold(
                0.0,
                (s, x) => s + x.totalOwed,
              );
              expect(
                owed + c.remainingToAssign,
                closeTo(to * 2 + 9, 0.011),
                reason: reason,
              );

              // Assigning still works afterwards.
              final cal = idOf(c, 'Cal');
              if (c.isInUnitMode('w')) {
                final n = min(1, c.maxUnitsFor('w', cal));
                c.setUnits('w', cal, n);
                expect(c.unitsFor('w', cal), n, reason: reason);
              } else {
                c.tapPerson('w', cal);
                expect(
                  c.claimersOf('w').map((p) => p.name),
                  containsAll([...had, 'Cal']),
                  reason: reason,
                );
                if (to > 1) {
                  c.setUnits('w', cal, to);
                  expect(units(c), {'Cal': to}, reason: reason);
                }
              }
            }
          }
        }
      }
    }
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
      of: find.byType(SlipDialog),
      matching: find.byIcon(Icons.add),
    );
    final hold = await tester.startGesture(tester.getCenter(plus));
    await tester.pump(const Duration(milliseconds: 600));
    await hold.up();
    await tester.pump();
    expect(find.text('1 taken from Ben'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(units(c), {'Ann': 4, 'Ben': 1});
    expect(tester.takeException(), isNull);
  });

  group('through the edit sheet', () {
    Finder field(int n) => find
        .descendant(
          of: find.byType(ItemEditor),
          matching: find.byType(TextField),
        )
        .at(n);
    String textOf(WidgetTester tester, int n) =>
        tester.widget<TextField>(field(n)).controller!.text;

    Future<void> pump(WidgetTester tester, BillSplitController c) async {
      await tester.pumpWidget(
        MaterialApp(
          home: BillSplitterScreen(
            controller: c,
            recentNames: MemoryRecentNames(),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> openEdit(WidgetTester tester) async {
      final card = find.byKey(const Key('item_w'));
      await tester.ensureVisible(card);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: card, matching: find.byType(PressFade)).first,
      );
      await tester.pumpAndSettle();
      expect(find.byType(ItemEditor), findsOneWidget);
    }

    /// Types as a person does: a key at a time.
    Future<void> type(WidgetTester tester, int n, String text) async {
      await tester.enterText(field(n), '');
      await tester.pump();
      for (var i = 1; i <= text.length; i++) {
        await tester.enterText(field(n), text.substring(0, i));
        await tester.pump();
      }
    }

    Future<void> save(WidgetTester tester) async {
      final button = find.descendant(
        of: find.byType(ItemEditor),
        matching: find.text('Done'),
      );
      await tester.ensureVisible(button.last);
      await tester.pumpAndSettle();
      await tester.tap(button.last);
      await tester.pumpAndSettle();
      expect(find.byType(ItemEditor), findsNothing);
      expect(tester.takeException(), isNull);
    }

    testWidgets('typing 12 over 5 keeps who had what', (tester) async {
      final c = bill(['Ann', 'Ben']);
      give(c, 'Ann', 3);
      await pump(tester, c);
      await openEdit(tester);
      await type(tester, 1, '12');
      // Nothing changes on the bill until it's saved.
      expect(c.itemById('w')!.quantity, 5);
      await save(tester);
      expect(c.itemById('w')!.quantity, 12);
      expect(c.itemById('w')!.totalPrice, 24);
      expect(units(c), {'Ann': 3, 'Ben': 2});
      expect(find.text('Unassigned: 7 / 12'), findsOneWidget);
    });

    testWidgets('it opens with the numbers as last edited', (tester) async {
      final c = bill(['Ann', 'Ben']);
      await pump(tester, c);
      await openEdit(tester);
      await type(tester, 1, '2');
      await save(tester);
      await openEdit(tester);
      expect(textOf(tester, 1), '2');
      // Fixing only the name leaves the quantity as edited.
      await type(tester, 0, 'Still water');
      await save(tester);
      final item = c.itemById('w')!;
      expect(
        (item.description, item.quantity, item.totalPrice),
        ('Still water', 2, 4),
      );
    });

    testWidgets('closing without saving changes nothing', (tester) async {
      final c = bill(['Ann', 'Ben']);
      give(c, 'Ann', 3);
      await pump(tester, c);
      await openEdit(tester);
      await type(tester, 1, '1');
      await tester.tap(
        find.descendant(
          of: find.byType(ItemEditor),
          matching: find.text('Cancel'),
        ),
      );
      await tester.pumpAndSettle();
      expect(c.itemById('w')!.quantity, 5);
      expect(units(c), {'Ann': 3, 'Ben': 2});
    });

    testWidgets('people can be tapped on and off after any edit', (
      tester,
    ) async {
      final c = bill(['Ann', 'Ben', 'Cal']);
      give(c, 'Ann', 3);
      await pump(tester, c);
      Finder circle(String name) => find.byKey(ValueKey('w_${idOf(c, name)}'));
      Future<void> tapOn(String name) async {
        await tester.ensureVisible(circle(name));
        await tester.pumpAndSettle();
        await tester.tap(circle(name));
        await tester.pumpAndSettle();
      }

      await openEdit(tester);
      await type(tester, 1, '1');
      await save(tester);
      expect(c.claimersOf('w').map((p) => p.name), ['Ann']);
      await tapOn('Ben'); // Straight on, no unit sheet for a single item.
      expect(find.byType(SlipDialog), findsNothing);
      expect(c.claimersOf('w').map((p) => p.name), ['Ann', 'Ben']);
      await tapOn('Ann');
      expect(c.claimersOf('w').map((p) => p.name), ['Ben']);

      await openEdit(tester);
      await type(tester, 1, '10');
      await save(tester);
      expect(c.claimersOf('w').map((p) => p.name), ['Ben']);
      expect(c.remainingToAssign, 0);
      await tester.ensureVisible(circle('Ben'));
      await tester.pumpAndSettle();
      await tester.longPress(circle('Ben'));
      await tester.pumpAndSettle();
      expect(find.textContaining('How many did'), findsOneWidget);
    });

    for (final (from, to) in [(1, 4), (5, 2), (5, 12)]) {
      testWidgets('a person ticked first, then $from became $to: holding '
          'them opens their units', (tester) async {
        final c = bill(['Ann', 'Ben'], quantity: from);
        await pump(tester, c);
        // Frame by frame, as on a phone.
        Future<void> settle() =>
            tester.pumpAndSettle(const Duration(microseconds: 8333));
        await tester.tap(find.byKey(ValueKey('w_${idOf(c, 'Ann')}')));
        await settle();
        expect(c.claimersOf('w').map((p) => p.name), ['Ann']);
        await tester.tap(find.text('Water').first);
        await settle();
        await type(tester, 1, '$to');
        await tester.tap(find.text('Done'));
        await settle();
        expect(c.itemById('w')!.quantity, to);
        expect(c.claimersOf('w').map((p) => p.name), ['Ann']);

        await tester.longPress(find.byKey(ValueKey('w_${idOf(c, 'Ann')}')));
        await settle();
        expect(find.textContaining('How many did'), findsOneWidget);
        await tester.tap(
          find.descendant(
            of: find.byType(SlipDialog),
            matching: find.text('Cancel'),
          ),
        );
        await settle();
        await tester.tap(find.byKey(const ValueKey('add_w')));
        await settle();
        expect(c.people, hasLength(3));
      });
    }

    testWidgets('a name fix keeps an uneven total to the cent', (tester) async {
      final c = bill(['Ann'], quantity: 3)
        ..editItem(
          'w',
          BillItem(
            id: 'w',
            description: 'Water',
            quantity: 3,
            totalPrice: 26.32,
          ),
        );
      await pump(tester, c);
      await openEdit(tester);
      await type(tester, 0, 'Sparkling');
      await save(tester);
      expect(c.itemById('w')!.totalPrice, 26.32);
    });
  });
}
