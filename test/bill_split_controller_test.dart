import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:split_the_check/controllers/bill_split_controller.dart';
import 'package:split_the_check/models/bill_models.dart';
import 'package:split_the_check/services/split_share_text.dart';

import 'support/sample_bill.dart';

late File receipt;

/// A controller with the sample bill already scanned.
Future<BillSplitController> scannedController() async {
  final controller = BillSplitController(
    scanner: (_) async => sampleBill(),
    random: Random(1),
  );
  await controller.scan(receipt);
  return controller;
}

double owed(BillSplitController c, String name) {
  final person = c.people.firstWhere((p) => p.name == name);
  return c.splitCalculations
      .firstWhere((s) => s.personId == person.id)
      .totalOwed;
}

String idOf(BillSplitController c, String name) =>
    c.people.firstWhere((p) => p.name == name).id;

void main() {
  setUpAll(() async {
    final dir = await Directory.systemTemp.createTemp('splitr_test');
    receipt = File('${dir.path}/receipt.jpg')
      ..writeAsBytesSync(Uint8List.fromList([1, 2, 3]));
  });

  group('scanning', () {
    test('a successful scan loads the bill with nothing assigned', () async {
      final c = await scannedController();
      expect(c.uploadState, UploadState.ready);
      expect(c.effectiveItems.map((i) => i.id), ['beer', 'burger']);
      expect(c.costAssignmentFor('burger'), isEmpty);
      expect(c.error, isNull);
    });

    test('a failed scan shows the message without "Exception:"', () async {
      final c = BillSplitController(
        scanner: (_) async => throw Exception('Bill scanning is unavailable.'),
      );
      await c.scan(receipt);
      expect(c.error, 'Bill scanning is unavailable.');
      expect(c.uploadState, UploadState.idle);
      expect(c.parsedBill, isNull);
    });

    test('a photo that cannot be read keeps the bill being split', () async {
      var fail = false;
      final c = BillSplitController(
        scanner: (_) async =>
            fail ? throw Exception('No items found') : sampleBill(),
        random: Random(1),
      );
      await c.useImage(receipt);
      c
        ..addPerson('Alice')
        ..addPerson('Bob');
      c.toggleSelected(idOf(c, 'Alice'));
      c.claim('burger');
      c.clearSelection();
      final aliceOwed = owed(c, 'Alice');

      fail = true;
      final flowers = File('${receipt.parent.path}/flowers.jpg')
        ..writeAsBytesSync(Uint8List.fromList([9]));
      await c.useImage(flowers);

      expect(c.error, 'No items found');
      expect(c.uploadState, UploadState.ready);
      expect(c.imageFile?.path, receipt.path);
      expect(c.costAssignmentFor('burger'), [idOf(c, 'Alice')]);
      expect(owed(c, 'Alice'), aliceOwed);

      // Trying again reads the photo that failed, not the bill's own.
      fail = false;
      await c.retryScan();
      expect(c.error, isNull);
      expect(c.imageFile?.path, flowers.path);
    });

    test('a bill from the live camera keeps its picture', () async {
      final c = BillSplitController(random: Random(1));
      final bill = sampleBill();
      c.useScannedBill(bill);
      c.attachPhoto(receipt, to: bill);
      expect(c.imageFile?.path, receipt.path);

      // A picture that arrives after another bill took over is dropped.
      c.useScannedBill(sampleBill());
      c.attachPhoto(receipt, to: bill);
      expect(c.imageFile, isNull);
    });
  });

  group('people', () {
    test('names must be unique, ignoring case', () async {
      final c = await scannedController();
      expect(c.addPerson('Alice'), isTrue);
      expect(c.addPerson('alice'), isFalse);
      expect(c.addPersonError, isNotNull);
      expect(c.people, hasLength(1));
    });

    test('an empty name adds nobody and clears the error', () async {
      final c = await scannedController();
      c.addPerson('Alice');
      c.addPerson('Alice');
      expect(c.addPerson('   '), isFalse);
      expect(c.addPersonError, isNull);
      expect(c.people, hasLength(1));
    });

    test('each person gets a different colour while colours last', () async {
      final c = await scannedController();
      c
        ..addPerson('Alice')
        ..addPerson('Bob')
        ..addPerson('Cara');
      expect(c.people.map((p) => p.color).toSet(), hasLength(3));
    });

    test('removing a person who has units assigned does not crash', () async {
      final c = await scannedController();
      c
        ..addPerson('Alice')
        ..addPerson('Bob')
        ..addPerson('Cara');
      c.setUnits('beer', idOf(c, 'Bob'), 1);

      c.removePerson(idOf(c, 'Bob'));

      expect(c.people.map((p) => p.name), ['Alice', 'Cara']);
      expect(c.isInUnitMode('beer'), isFalse);
      expect(c.splitCalculations, hasLength(2));
    });
  });

  group('assigning', () {
    test('tapping a person toggles them on an item', () async {
      final c = await scannedController();
      c
        ..addPerson('Alice')
        ..addPerson('Bob');

      // The beer, unclaimed, stays shared: 7.50 each.
      c.tapPerson('burger', idOf(c, 'Alice'));
      expect(owed(c, 'Alice'), 17.5);
      expect(owed(c, 'Bob'), 7.5);

      c.tapPerson('burger', idOf(c, 'Alice')); // Back to shared.
      expect(owed(c, 'Alice'), 12.5);
      expect(c.isShared('burger'), isTrue);
    });

    test('an item nobody claimed is shared by everyone', () async {
      final c = await scannedController();
      c
        ..addPerson('Alice')
        ..addPerson('Bob');
      expect(c.isEvenSplit, isTrue);
      expect(owed(c, 'Alice'), 12.5);
      expect(owed(c, 'Bob'), 12.5);

      c.tapPerson('burger', idOf(c, 'Bob'));
      expect(c.isEvenSplit, isFalse);
      c.selectAll('burger'); // Shared again.
      expect(c.isShared('burger'), isTrue);
      expect(owed(c, 'Alice'), 12.5);
    });

    test('claiming everyone is the same as shared', () async {
      final c = await scannedController();
      c
        ..addPerson('Alice')
        ..addPerson('Bob');
      c.tapPerson('burger', idOf(c, 'Alice'));
      c.tapPerson('burger', idOf(c, 'Bob'));
      expect(c.isShared('burger'), isTrue);
      // So someone added later shares it too.
      c.addPerson('Cara');
      expect(c.claimersOf('burger'), isEmpty);
      expect(owed(c, 'Cara'), closeTo(25 / 3, 0.01));
    });

    test(
      'giving units hands the rest to the last person without any',
      () async {
        final c = await scannedController();
        c
          ..addPerson('Alice')
          ..addPerson('Bob');

        c.setUnits('beer', idOf(c, 'Alice'), 2);

        expect(c.isInUnitMode('beer'), isTrue);
        expect(c.unitsFor('beer', idOf(c, 'Alice')), 2);
        expect(c.unitsFor('beer', idOf(c, 'Bob')), 1);
        // Burger, unclaimed, is shared: 5 each.
        expect(owed(c, 'Alice'), 15);
        expect(owed(c, 'Bob'), 10);
      },
    );

    test('in unit mode, tapping someone with units clears them', () async {
      final c = await scannedController();
      c
        ..addPerson('Alice')
        ..addPerson('Bob');
      c.setUnits('beer', idOf(c, 'Alice'), 2);

      final opensSelector = c.tapPerson('beer', idOf(c, 'Bob'));

      expect(opensSelector, isFalse);
      expect(c.unitsFor('beer', idOf(c, 'Bob')), 0);
      expect(c.isInUnitMode('beer'), isTrue);
    });

    test('units can never exceed the item quantity', () async {
      final c = await scannedController();
      c.addPerson('Alice');
      c.setUnits('beer', idOf(c, 'Alice'), 99);
      expect(c.unitsFor('beer', idOf(c, 'Alice')), 3);
    });
  });

  group('editing', () {
    test('a deleted item disappears from the list and the totals', () async {
      final c = await scannedController();
      c.addPerson('Alice');

      c.deleteItem('burger');

      expect(c.effectiveItems.map((i) => i.id), ['beer']);
      expect(c.effectiveTotals.grandTotal, 15);
      expect(owed(c, 'Alice'), 15);
    });

    test('lowering the quantity below assigned units drops them', () async {
      final c = await scannedController();
      c
        ..addPerson('Alice')
        ..addPerson('Bob');
      c.setUnits('beer', idOf(c, 'Alice'), 2);

      c.editItem(
        'beer',
        BillItem(
          id: 'beer',
          description: 'Beer',
          quantity: 1,
          unitPrice: 5,
          totalPrice: 5,
        ),
      );

      expect(c.isEdited('beer'), isTrue);
      expect(c.isInUnitMode('beer'), isFalse);
      expect(c.effectiveTotals.itemsTotal, 15);
      expect(c.originalScannedItem('beer')!.quantity, 3);
    });
  });

  group('results', () {
    test('the combined total adds up the selected people', () async {
      final c = await scannedController();
      c
        ..addPerson('Alice')
        ..addPerson('Bob');
      c.selectAll('burger');
      c.tapPerson('beer', idOf(c, 'Alice'));

      c.toggleSumSelection(idOf(c, 'Alice'));
      expect(c.summedTotal, 20);
      c.toggleSumSelection(idOf(c, 'Bob'));
      expect(c.summedTotal, 25);
      c.clearSumSelection();
      expect(c.summedTotal, isNull);
    });

    test('reset returns to an empty start', () async {
      final c = await scannedController();
      c.addPerson('Alice');
      c.selectAll('burger');
      c.deleteItem('beer');

      c.reset();

      expect(c.parsedBill, isNull);
      expect(c.people, isEmpty);
      expect(c.splitCalculations, isEmpty);
      expect(c.hasAnyEditedItems, isFalse);
      expect(c.uploadState, UploadState.idle);
    });

    test('the shared message names the person and their total', () async {
      final c = await scannedController();
      c.addPerson('Alice');
      c.selectAll('burger');

      final text = buildShareText(c.splitCalculations.single, 'USD');

      expect(text, contains('Bill Split Details for Alice'));
      expect(text, contains('Burger'));
      expect(text, contains('10.00'));
    });
  });

  group('left to assign', () {
    test('nothing is left once anyone is added: all is shared', () async {
      final c = await scannedController();
      expect(c.unassignedItemCount, 2);
      expect(c.remainingToAssign, 25);

      c.addPerson('Alice');
      expect(c.unassignedItemCount, 0);
      expect(c.remainingToAssign, 0);
    });

    test('an item split by units is unassigned until every unit is', () async {
      final c = await scannedController();
      c.addPerson('Alice');
      c.addPerson('Bob');
      c.addPerson('Cara'); // With two people the rest would auto-fill.
      c.setUnits('beer', idOf(c, 'Alice'), 1);
      expect(c.isUnassigned('beer'), isTrue);
    });
  });

  group('undo', () {
    test('restoring after removing a person brings back their items', () async {
      final c = await scannedController();
      c.addPerson('Alice');
      c.addPerson('Bob');
      c.selectAll('burger');
      final before = owed(c, 'Alice');

      final snapshot = c.snapshot();
      c.removePerson(idOf(c, 'Alice'));
      expect(c.people.map((p) => p.name), ['Bob']);

      expect(c.restore(snapshot), isTrue);
      expect(c.people.map((p) => p.name), ['Alice', 'Bob']);
      expect(owed(c, 'Alice'), before);
    });

    test('restoring after deleting an item brings it back', () async {
      final c = await scannedController();
      c.addPerson('Alice');
      final snapshot = c.snapshot();
      c.deleteItem('beer');
      expect(c.effectiveItems.map((i) => i.id), ['burger']);

      c.restore(snapshot);
      expect(c.effectiveItems.map((i) => i.id), ['beer', 'burger']);
    });

    test('a snapshot from an older bill is ignored', () async {
      final c = await scannedController();
      c.addPerson('Alice');
      final snapshot = c.snapshot();
      c.reset();
      await c.scan(receipt);

      expect(c.restore(snapshot), isFalse);
      expect(c.people, isEmpty);
    });
  });

  group('group share text', () {
    test('lists everyone, their items and anything left over', () async {
      final c = await scannedController();
      c.addPerson('Alice');
      c.addPerson('Bob');
      c.addPerson('Cara');
      // Units of beer left over stay unpaid until given out.
      c.setUnits('beer', idOf(c, 'Cara'), 1);
      final text = buildGroupShareText(
        splits: c.splitCalculations,
        currency: 'USD',
        billTotal: c.effectiveTotals.grandTotal,
        notAssigned: c.remainingToAssign,
      );
      expect(text, contains('Our bill: 25.00 USD'));
      expect(text, contains('Alice: 3.34'));
      expect(text, contains('Cara: 8.33'));
      // Cara had 1 of the 3 beers.
      expect(text, contains('   Beer, Burger'));
      expect(text, isNot(contains('3× Beer')));
      expect(text, contains('Burger'));
      expect(text, contains('Not assigned yet: 10.00'));
    });
    test('a count shows only for units that are one person\'s', () async {
      final c = await scannedController();
      c
        ..addPerson('Alice')
        ..addPerson('Bob');
      // Alice has all 3 beers; the burger is shared by everyone.
      c.toggleSelected(idOf(c, 'Alice'));
      c.claim('beer');
      c.clearSelection();
      String group() => buildGroupShareText(
        splits: c.splitCalculations,
        currency: 'USD',
        billTotal: c.effectiveTotals.grandTotal,
        notAssigned: c.remainingToAssign,
      );
      expect(group(), contains('   3× Beer, Burger'));
      expect(group(), contains('   Burger'));

      // Shared by both, the 3 beers are nobody's 3 beers.
      c.toggleSelected(idOf(c, 'Alice'));
      c.toggleSelected(idOf(c, 'Bob'));
      c.claim('beer');
      expect(group(), isNot(contains('×')));
      final bob = c.splitCalculations.firstWhere((s) => s.personName == 'Bob');
      expect(buildShareText(bob, 'USD'), isNot(contains('3x')));
    });
  });

  group('claiming by person', () {
    test('pick people, then tap what they had; tap again to undo', () async {
      final c = await scannedController();
      c
        ..addPerson('Alice')
        ..addPerson('Bob')
        ..addPerson('Cara');
      expect(c.claim('burger'), isFalse); // Nobody picked.

      c.toggleSelected(idOf(c, 'Alice'));
      c.toggleSelected(idOf(c, 'Bob'));
      expect(c.selectedPeople.map((p) => p.name), ['Alice', 'Bob']);
      expect(c.claim('burger'), isTrue);
      expect(c.claimersOf('burger').map((p) => p.name), ['Alice', 'Bob']);
      expect(owed(c, 'Alice'), 10); // 5 burger + 5 beer.
      expect(owed(c, 'Cara'), 5);

      c.claim('burger'); // Both have it: unclaims.
      expect(c.isShared('burger'), isTrue);
    });

    test('a tap adds the picked person to the others who had it', () async {
      final c = await scannedController();
      c
        ..addPerson('Alice')
        ..addPerson('Bob')
        ..addPerson('Cara');
      c.tapPerson('burger', idOf(c, 'Alice'));
      c.toggleSelected(idOf(c, 'Bob'));
      c.claim('burger');
      expect(c.claimersOf('burger').map((p) => p.name), ['Alice', 'Bob']);
    });

    test('claiming an item split by units replaces the units', () async {
      final c = await scannedController();
      c
        ..addPerson('Alice')
        ..addPerson('Bob')
        ..addPerson('Cara');
      c.setUnits('beer', idOf(c, 'Alice'), 1);
      c.toggleSelected(idOf(c, 'Bob'));
      c.claim('beer');
      expect(c.isInUnitMode('beer'), isFalse);
      expect(c.claimersOf('beer').map((p) => p.name), ['Bob']);
    });

    test('removing a person unpicks them', () async {
      final c = await scannedController();
      c
        ..addPerson('Alice')
        ..addPerson('Bob');
      c.toggleSelected(idOf(c, 'Alice'));
      c.removePerson(idOf(c, 'Alice'));
      expect(c.selectedPeople, isEmpty);
    });

    test('shares always add up to the total, largest first', () async {
      final c = await scannedController();
      c
        ..addPerson('Alice')
        ..addPerson('Bob')
        ..addPerson('Cara');
      c.tapPerson('burger', idOf(c, 'Cara'));
      final shares = c.splitsLargestFirst;
      expect(shares.first.personName, 'Cara');
      final sum = shares.fold<double>(0, (s, x) => s + x.totalOwed);
      expect(sum, closeTo(25, 0.001));
    });
  });

  group('people', () {
    String p(int n) => 'P$n';

    test('the group starts with P1, only when empty', () async {
      final c = await scannedController();
      c.addNumberedIfEmpty(p);
      c.addNumberedIfEmpty(p);
      expect(c.people.map((p) => p.name), ['P1']);
      expect(c.isPlaceholder(c.people.single.id), isTrue);
    });

    test('+ adds the next number, skipping taken ones', () async {
      final c = await scannedController();
      c.addNumberedIfEmpty(p);
      c.addPerson('Sara');
      c.addNumbered(p);
      c.addNumbered(p);
      expect(c.people.map((p) => p.name), ['P1', 'Sara', 'P3', 'P4']);
      expect(owed(c, 'P3'), 6.25);

      // Renaming P3 leaves P4 alone; the next + skips past P4.
      c.renamePerson(idOf(c, 'P3'), 'Noor');
      expect(c.isPlaceholder(idOf(c, 'Noor')), isFalse);
      c.addNumbered(p);
      expect(c.people.last.name, 'P5');
    });

    test('undo brings back a numbered person as numbered', () async {
      final c = await scannedController();
      c.addNumberedIfEmpty(p);
      c.addNumbered(p);
      final snapshot = c.snapshot();
      c.removePerson(idOf(c, 'P2'));
      c.restore(snapshot);
      expect(c.isPlaceholder(idOf(c, 'P2')), isTrue);
    });

    test('renaming checks for a taken name', () async {
      final c = await scannedController();
      c
        ..addPerson('Alice')
        ..addPerson('Bob');
      expect(c.renamePerson(idOf(c, 'Bob'), 'alice'), isFalse);
      expect(c.renamePerson(idOf(c, 'Bob'), 'Bea'), isTrue);
      expect(c.people.map((p) => p.name), ['Alice', 'Bea']);
    });
  });
}
