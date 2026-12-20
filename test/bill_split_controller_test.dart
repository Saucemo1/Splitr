import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:split_the_check/controllers/bill_split_controller.dart';
import 'package:split_the_check/models/bill_models.dart';
import 'package:split_the_check/services/split_share_text.dart';
import 'package:split_the_check/widgets/upload_panel.dart';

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

      c.tapPerson('burger', idOf(c, 'Alice'));
      expect(owed(c, 'Alice'), 10);
      expect(owed(c, 'Bob'), 0);

      c.tapPerson('burger', idOf(c, 'Alice'));
      expect(owed(c, 'Alice'), 0);
    });

    test('select all shares an item equally', () async {
      final c = await scannedController();
      c
        ..addPerson('Alice')
        ..addPerson('Bob');
      c.selectAll('burger');
      expect(owed(c, 'Alice'), 5);
      expect(owed(c, 'Bob'), 5);

      c.clearAssignment('burger');
      expect(owed(c, 'Alice'), 0);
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
        expect(owed(c, 'Alice'), 10);
        expect(owed(c, 'Bob'), 5);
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
      c.selectAll('burger');

      c.deleteItem('burger');

      expect(c.effectiveItems.map((i) => i.id), ['beer']);
      expect(c.effectiveTotals.grandTotal, 15);
      expect(owed(c, 'Alice'), 0);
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
    test('counts what nobody has been given yet', () async {
      final c = await scannedController();
      c.addPerson('Alice');
      expect(c.unassignedItemCount, 2);
      expect(c.remainingToAssign, 25);

      c.selectAll('burger');
      expect(c.unassignedItemCount, 1);
      expect(c.remainingToAssign, 15);
      expect(c.isUnassigned('beer'), isTrue);

      c.selectAll('beer');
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
      c.selectAll('burger');
      final text = buildGroupShareText(
        splits: c.splitCalculations,
        currency: 'USD',
        billTotal: c.effectiveTotals.grandTotal,
        notAssigned: c.remainingToAssign,
      );
      expect(text, contains('Our bill: \$25.00'));
      expect(text, contains('Alice: \$5.00'));
      expect(text, contains('Bob: \$5.00'));
      expect(text, contains('Burger'));
      expect(text, contains('Not assigned yet: \$15.00'));
    });
  });
}
