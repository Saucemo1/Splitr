import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:split_the_check/controllers/bill_split_controller.dart';
import 'package:split_the_check/models/bill_models.dart';
import 'package:split_the_check/screens/bill_splitter/person_face.dart';
import 'package:split_the_check/screens/bill_splitter/undo_snack_bar.dart';
import 'package:split_the_check/screens/bill_splitter_screen.dart';
import 'package:split_the_check/services/recent_names.dart';
import 'package:split_the_check/widgets/edit_item_sheet.dart';

import 'support/sample_bill.dart';

void main() {
  late File receipt;

  setUpAll(() async {
    final dir = await Directory.systemTemp.createTemp('splitr_screen_test');
    receipt = File('${dir.path}/receipt.jpg')
      ..writeAsBytesSync(Uint8List.fromList([1, 2, 3]));
  });

  Future<BillSplitController> pumpScannedScreen(
    WidgetTester tester, {
    RecentNames? recentNames,
  }) async {
    final controller = BillSplitController(scanner: (_) async => sampleBill());
    await tester.runAsync(() => controller.scan(receipt));
    await tester.pumpWidget(
      MaterialApp(
        home: BillSplitterScreen(
          controller: controller,
          recentNames: recentNames ?? MemoryRecentNames(),
        ),
      ),
    );
    return controller;
  }

  // Scrolls the target to the middle, clear of the floating button.
  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await Scrollable.ensureVisible(
      tester.element(finder.first),
      alignment: 0.5,
    );
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pump();
  }

  String idOf(BillSplitController c, String name) =>
      c.people.firstWhere((p) => p.name == name).id;

  Finder circle(String itemId, String personId) =>
      find.byKey(ValueKey('${itemId}_$personId'));
  Finder plus(String itemId) => find.byKey(ValueKey('add_$itemId'));

  Future<void> openPeople(WidgetTester tester) async {
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
  }

  final newName = find.descendant(
    of: find.byKey(const ValueKey('new-person')),
    matching: find.byType(TextField),
  );
  Finder nameOf(String personId) => find.descendant(
    of: find.byKey(ValueKey('person_$personId')),
    matching: find.byType(TextField),
  );

  testWidgets('before scanning, only the Add Bill step is shown', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: BillSplitterScreen(
          controller: BillSplitController(scanner: (_) async => sampleBill()),
        ),
      ),
    );
    expect(find.text('Split a bill'), findsOneWidget);
    expect(find.text('Scan receipt'), findsOneWidget);
    expect(find.text('From photos'), findsOneWidget);
    expect(find.text('Type it in'), findsOneWidget);
    expect(find.text('Add People'), findsNothing);
  });

  group('the new Add Bill step', () {
    Future<void> addItem(WidgetTester tester, String name, String price) async {
      final fields = find.descendant(
        of: find.byType(EditItemSheet),
        matching: find.byType(TextField),
      );
      await tester.enterText(fields.at(0), name);
      await tester.enterText(fields.at(2), price);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
    }

    testWidgets('Type it in starts an empty bill and asks for the first item', (
      tester,
    ) async {
      final controller = BillSplitController(
        scanner: (_) async => throw StateError('no scan expected'),
      );
      await tester.pumpWidget(
        MaterialApp(home: BillSplitterScreen(controller: controller)),
      );
      await tester.tap(find.text('Type it in'));
      await tester.pumpAndSettle();

      expect(controller.parsedBill?.source, ScanSource.manual);
      expect(find.text('Add item'), findsWidgets); // The sheet's title.
      await addItem(tester, 'Falafel', '8.50');

      expect(controller.effectiveItems.map((i) => i.description), ['Falafel']);
      expect(find.text('1 item'), findsOneWidget);
      // A typed-in item shows before anyone is added.
      await tester.scrollUntilVisible(
        find.text('Falafel'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Falafel'), findsOneWidget);
    });

    testWidgets('Add item adds what the scan missed', (tester) async {
      final controller = await pumpScannedScreen(tester);
      controller.addPerson('Alice');
      await tester.pump();
      final before = controller.effectiveItems.length;

      await tester.scrollUntilVisible(
        find.widgetWithText(TextButton, 'Add item'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.widgetWithText(TextButton, 'Add item'));
      await tester.pumpAndSettle();
      await addItem(tester, 'Water', '2');

      expect(controller.effectiveItems, hasLength(before + 1));
      expect(controller.effectiveItems.last.totalPrice, 2);
      // Shared by everyone until someone claims it.
      expect(controller.isShared(controller.effectiveItems.last.id), isTrue);
    });

    testWidgets('a scanned bill shows a summary with its count and total', (
      tester,
    ) async {
      final controller = await pumpScannedScreen(tester);
      // The card names itself: no heading, no "Scanned".
      expect(find.text('Your receipt'), findsNothing);
      expect(find.text('Scanned'), findsNothing);
      expect(
        find.text('${controller.effectiveItems.length} items'),
        findsOneWidget,
      );
      expect(find.text('Scan again'), findsOneWidget);
      expect(find.text('Scan receipt'), findsNothing);
    });

    testWidgets('reading a photo shows it with Cancel, which starts over', (
      tester,
    ) async {
      final pending = Completer<ParsedBill>();
      final controller = BillSplitController(scanner: (_) => pending.future);
      await tester.pumpWidget(
        MaterialApp(home: BillSplitterScreen(controller: controller)),
      );
      unawaited(controller.scan(receipt));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Reading receipt'), findsOneWidget);
      await tester.ensureVisible(find.text('Cancel'));
      await tester.pump();
      await tester.tap(find.text('Cancel'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(controller.isScanning, isFalse);
      expect(find.text('Split a bill'), findsOneWidget);
    });

    testWidgets('one page, so no step bar', (tester) async {
      await pumpScannedScreen(tester);
      expect(find.bySemanticsLabel(RegExp(r'^Step \d')), findsNothing);
    });
  });

  testWidgets('a scanned bill lists its items at once, shared by everyone', (
    tester,
  ) async {
    await pumpScannedScreen(tester);
    expect(find.textContaining('Tap + to add a person'), findsOneWidget);
    expect(find.text('Beer'), findsOneWidget);
    expect(find.text('Burger'), findsOneWidget);
    // Nobody yet, so nothing is "Shared" and nothing can be sent.
    expect(find.text('Shared'), findsNothing);
    expect(find.textContaining('Tap + on an item, or'), findsOneWidget);
  });

  testWidgets('+ on each item adds who had it: three taps for three people', (
    tester,
  ) async {
    final controller = await pumpScannedScreen(tester);
    await tapVisible(tester, plus('beer'));
    await tapVisible(tester, plus('burger'));
    final ids = [for (final p in controller.people) p.id];
    expect(ids, hasLength(2));
    // The first still has only the beer after the second came.
    expect(controller.claimersOf('beer').map((p) => p.id), [ids[0]]);
    expect(controller.claimersOf('burger').map((p) => p.id), [ids[1]]);
    expect(find.byType(TextField), findsNothing); // No name asked.

    // Everyone's circle is on every item: one tap adds, one takes off.
    await tapVisible(tester, circle('burger', ids[0]));
    expect(controller.claimersOf('burger'), hasLength(2));
    await tapVisible(tester, circle('burger', ids[0]));
    expect(controller.claimersOf('burger').map((p) => p.id), [ids[1]]);

    // Off their only item, an unnamed person is gone.
    await tapVisible(tester, circle('burger', ids[1]));
    expect(controller.people.map((p) => p.id), [ids[0]]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('"Shared" sits under the price of an item nobody is on', (
    tester,
  ) async {
    final controller = await pumpScannedScreen(tester);
    controller
      ..addPerson('Alice')
      ..addPerson('Bob')
      ..tapPerson('beer', idOf(controller, 'Alice'));
    await tester.pump();
    final shared = tester.getRect(find.text('Shared'));
    final price = tester.getRect(find.text('10.00').first);
    expect(shared.top, greaterThanOrEqualTo(price.bottom - 1));
    expect(shared.right, moreOrLessEquals(price.right, epsilon: 1));
  });

  testWidgets('unnamed circles are a colour or a tick, named ones letters', (
    tester,
  ) async {
    final controller = await pumpScannedScreen(tester);
    await tapVisible(tester, plus('burger'));
    final id = controller.people.single.id;
    final burger = circle('burger', id);
    Finder tick() =>
        find.descendant(of: burger, matching: find.byIcon(Icons.check));
    expect(tick(), findsOneWidget);
    expect(
      find.descendant(
        of: circle('beer', id),
        matching: find.byIcon(Icons.check),
      ),
      findsNothing,
    );

    controller.renamePerson(id, 'Nour');
    await tester.pump();
    expect(tick(), findsNothing);
    expect(
      find.descendant(of: burger, matching: find.text('No')),
      findsOneWidget,
    );
  });

  testWidgets('from six people an item shows only who had it, and opens', (
    tester,
  ) async {
    final controller = await pumpScannedScreen(tester);
    for (final name in ['Alice', 'Bob', 'Cara', 'Dan', 'Eve']) {
      controller
        ..addPerson(name)
        ..tapPerson('burger', idOf(controller, name));
    }
    await tester.pump();
    expect(find.byKey(const ValueKey('item-people')), findsNWidgets(2));

    controller.addPerson('Finn');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('item-people')), findsNothing);
    expect(find.text('+2'), findsOneWidget); // Three faces and two more.

    await tapVisible(tester, find.text('Burger'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('item-people')), findsOneWidget);
    await tapVisible(tester, circle('burger', idOf(controller, 'Finn')));
    expect(controller.claimersOf('burger'), hasLength(6));

    await tapVisible(tester, find.text('Burger'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('item-people')), findsNothing);
  });

  testWidgets('holding a circle sets units; leftovers show under the price', (
    tester,
  ) async {
    final controller = await pumpScannedScreen(tester);
    for (final name in ['Alice', 'Bob', 'Cara']) {
      controller.addPerson(name);
    }
    await tester.pump();
    final alice = circle('beer', idOf(controller, 'Alice'));
    await tester.ensureVisible(alice);
    await tester.pumpAndSettle();
    await tester.longPress(alice);
    await tester.pumpAndSettle();
    expect(find.text('Assign Units'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();

    controller.setUnits('beer', idOf(controller, 'Alice'), 1);
    await tester.pump();
    expect(find.text('Unassigned: 2 / 3'), findsOneWidget);
    expect(find.descendant(of: alice, matching: find.text('1')), findsOne);
  });

  testWidgets('a + left with no units adds nobody', (tester) async {
    final controller = await pumpScannedScreen(tester);
    for (final name in ['Alice', 'Bob', 'Cara']) {
      controller.addPerson(name);
    }
    controller.setUnits('beer', idOf(controller, 'Alice'), 1);
    await tester.pump();
    await tapVisible(tester, plus('beer'));
    await tester.pumpAndSettle();
    expect(controller.people, hasLength(4));
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(controller.people, hasLength(3));
  });

  group("the floating button's sheet", () {
    testWidgets('names an unnamed person, with letters as you type', (
      tester,
    ) async {
      final names = MemoryRecentNames();
      final controller = await pumpScannedScreen(tester, recentNames: names);
      await tapVisible(tester, plus('burger'));
      final id = controller.people.single.id;

      await openPeople(tester);
      expect(find.text("Who's here?"), findsOneWidget);
      await tester.enterText(nameOf(id), 'Maya Ali');
      await tester.pump();
      expect(find.text('MA'), findsOneWidget);
      // Closing by tapping outside keeps what was typed.
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();
      expect(controller.people.single.name, 'Maya Ali');
      expect(await names.load(), ['Maya Ali']);

      // Clearing the name makes them unnamed again.
      await openPeople(tester);
      await tester.enterText(nameOf(id), '');
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();
      expect(controller.isPlaceholder(id), isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('adds one name after another, then Return on empty closes', (
      tester,
    ) async {
      final controller = await pumpScannedScreen(tester);
      await openPeople(tester);
      await tester.tap(newName);
      for (final name in ['Alice', 'Bob', 'Cara']) {
        await tester.enterText(newName, name);
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pump();
        await tester.pump();
      }
      expect(controller.people.map((p) => p.name), ['Alice', 'Bob', 'Cara']);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.text("Who's here?"), findsNothing);
    });

    testWidgets('Add with no name splits evenly without names', (tester) async {
      final controller = await pumpScannedScreen(tester);
      await openPeople(tester);
      for (var i = 0; i < 4; i++) {
        await tester.tap(find.text('Add'));
        await tester.pump();
        await tester.pump();
      }
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();
      expect(controller.people, hasLength(4));
      expect(controller.isEvenSplit, isTrue);
      expect(find.text('6.25'), findsNWidgets(4));
      expect(find.text('Shared'), findsNWidgets(2));
    });

    testWidgets('a taken name says so, for new and existing people', (
      tester,
    ) async {
      final controller = await pumpScannedScreen(tester);
      controller
        ..addPerson('Alice')
        ..addPerson('Bob');
      await openPeople(tester);
      const taken = 'A person with this name already exists.';
      await tester.enterText(newName, 'alice');
      await tester.tap(find.text('Add'));
      await tester.pump();
      expect(find.text(taken), findsOneWidget);
      await tester.enterText(newName, '');
      await tester.pump();
      expect(find.text(taken), findsNothing);

      await tester.enterText(nameOf(idOf(controller, 'Bob')), 'Alice');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(find.text(taken), findsOneWidget);
      expect(controller.people.map((p) => p.name), ['Alice', 'Bob']);
    });

    testWidgets('saved names add in one tap; holding one edits or forgets', (
      tester,
    ) async {
      final names = MemoryRecentNames(['Noor', 'Alice', 'Sam']);
      final controller = await pumpScannedScreen(tester, recentNames: names);
      controller.addPerson('Alice');
      await openPeople(tester);
      // Alice is already in, so she isn't offered.
      expect(find.bySemanticsLabel('Add Alice'), findsNothing);
      await tester.tap(find.bySemanticsLabel('Add Noor'));
      await tester.pumpAndSettle();
      expect(controller.people.map((p) => p.name), ['Alice', 'Noor']);
      expect(find.bySemanticsLabel('Add Noor'), findsNothing);

      await tester.longPress(find.bySemanticsLabel('Add Sam'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Samir');
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(await names.load(), contains('Samir'));

      await tester.longPress(find.bySemanticsLabel('Add Samir'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove from suggestions'));
      await tester.pumpAndSettle();
      expect(await names.load(), isNot(contains('Samir')));
      expect(find.bySemanticsLabel('Add Samir'), findsNothing);
    });

    testWidgets('stops typing at 30 letters and adding at 20 people', (
      tester,
    ) async {
      final long = 'Alexandria Konstantinopoulou-Smith';
      final controller = await pumpScannedScreen(
        tester,
        recentNames: MemoryRecentNames([long]),
      );
      for (var i = 0; i < 18; i++) {
        controller.addNumbered((n) => 'Person $n');
      }
      await openPeople(tester);
      // A long saved name is cut when added, then no longer offered.
      final chip = find.bySemanticsLabel('Add $long');
      await tester.ensureVisible(chip);
      await tester.pumpAndSettle();
      await tester.tap(chip);
      await tester.pumpAndSettle();
      expect(controller.people.last.name, 'Alexandria Konstantinopoulou-S');
      expect(chip, findsNothing);

      await tester.ensureVisible(newName);
      await tester.enterText(newName, 'Bartholomew Featherstonehaugh-Jones');
      expect(
        tester.widget<TextField>(newName).controller!.text,
        'Bartholomew Featherstonehaugh-',
      );
      await tester.ensureVisible(find.text('Add'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();
      expect(controller.people, hasLength(20));
      expect(newName, findsNothing);
      expect(find.text("That's the limit: 20 people."), findsOneWidget);

      await tester.tapAt(const Offset(20, 5));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Burger'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('item-people')), findsOneWidget);
      expect(plus('burger'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the summary has no naming: a tap opens the share', (
      tester,
    ) async {
      final controller = await pumpScannedScreen(tester);
      await tapVisible(tester, plus('burger'));
      expect(controller.people.single.name, 'Person 1');
      expect(find.text('Add name'), findsNothing);
      final row = find.text('Person 1');
      expect(row, findsOneWidget);
      final before = find.text('Burger').evaluate().length;
      await tapVisible(tester, row);
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('Burger').evaluate().length, greaterThan(before));
    });
  });

  testWidgets('everyone\'s share lists the largest first and adds up', (
    tester,
  ) async {
    final controller = await pumpScannedScreen(tester);
    controller
      ..addPerson('Alice')
      ..addPerson('Bob');
    controller.tapPerson('burger', idOf(controller, 'Bob'));
    await tester.pump();

    expect(find.text("Everyone's share"), findsOneWidget);
    // It always adds up, so no line says so.
    expect(find.textContaining('Adds up to'), findsNothing);
    final bob = tester.getTopLeft(find.text('17.50').last);
    final alice = tester.getTopLeft(find.text('7.50').last);
    expect(bob.dy, lessThan(alice.dy));
  });

  testWidgets('tapping the receipt photo opens it full screen', (tester) async {
    final controller = BillSplitController(scanner: (_) async => sampleBill());
    await tester.runAsync(() => controller.useImage(receipt));
    await tester.pumpWidget(
      MaterialApp(
        home: BillSplitterScreen(
          controller: controller,
          recentNames: MemoryRecentNames(),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('receipt-photo')));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsNothing);
    expect(find.text('Beer'), findsOneWidget);
  });

  group('letters in the circles', () {
    List<Person> people(List<String> names) => [
      for (final (i, name) in names.indexed)
        Person(id: '$i', name: name, color: 'Sky'),
    ];
    List<String> letters(List<String> names) =>
        initialsFor(people(names)).values.toList();

    test('two letters: of one name, or the first of each', () {
      expect(letters(['Maya', 'nour', 'Maya Ali']), ['Ma', 'No', 'MA']);
      expect(letters(['N']), ['N']);
    });

    test('nobody gets the same pair', () {
      expect(letters(['Maya', 'Mazen', 'Mai']), ['Ma', 'Mz', 'Mi']);
      expect(letters(['Al', 'Al B', 'J', 'J']), ['Al', 'AB', 'J', 'J2']);
      expect(letters(['محمد', 'محمود', 'نور']), ['مح', 'مم', 'نو']);
    });

    test('unnamed people have none, until colours run out', () {
      List<String> unnamed(int count) => initialsFor(
        people([for (var i = 1; i <= count; i++) 'Person $i']),
        isUnnamed: (_) => true,
      ).values.toList();
      expect(unnamed(8).toSet(), {''});
      expect(unnamed(9).last, '9');
    });
  });

  testWidgets('Starting a new bill asks first, then clears everything', (
    tester,
  ) async {
    final controller = await pumpScannedScreen(tester);
    controller.addPerson('Alice');
    await tester.pump();

    await tester.ensureVisible(find.text('Start a new bill'));
    await tester.tap(find.text('Start a new bill'));
    await tester.pumpAndSettle();
    expect(controller.parsedBill, isNotNull);

    await tester.tap(find.text('Start over'));
    await tester.pumpAndSettle();

    expect(controller.parsedBill, isNull);
    expect(find.text('Add People'), findsNothing);
  });

  testWidgets('the summary never hides units nobody is paying for', (
    tester,
  ) async {
    final controller = await pumpScannedScreen(tester);
    controller
      ..addPerson('Alice')
      ..addPerson('Bob')
      ..addPerson('Cara');
    controller.setUnits('beer', idOf(controller, 'Alice'), 1);
    await tester.pump();
    expect(find.text('10.00 not assigned yet'), findsWidgets);

    controller.selectAll('beer');
    await tester.pumpAndSettle();
    expect(find.textContaining('not assigned yet'), findsNothing);
    // The first person gets the extra cent.
    expect(find.text('8.34'), findsWidgets);
  });

  testWidgets('the parts of an item that were edited turn orange', (
    tester,
  ) async {
    final controller = await pumpScannedScreen(tester);
    Color? colorOf(String text) =>
        tester.widget<Text>(find.text(text)).style?.color;

    expect(colorOf('Beer'), isNot(Colors.orange));
    expect(colorOf('15.00'), isNot(Colors.orange));

    // A new name: only the name changes colour.
    controller.editItem(
      'beer',
      BillItem(
        id: 'beer',
        description: 'Lager',
        quantity: 3,
        unitPrice: 5,
        totalPrice: 15,
      ),
    );
    await tester.pumpAndSettle();
    expect(colorOf('Lager'), Colors.orange);
    expect(colorOf('3 x 5.00'), isNot(Colors.orange));
    expect(colorOf('15.00'), isNot(Colors.orange));

    // A new price each: the price line and the total too.
    controller.editItem(
      'beer',
      BillItem(
        id: 'beer',
        description: 'Lager',
        quantity: 3,
        unitPrice: 6,
        totalPrice: 18,
      ),
    );
    await tester.pumpAndSettle();
    expect(colorOf('3 x 6.00'), Colors.orange);
    expect(colorOf('18.00'), Colors.orange);

    // Put back as it was read: nothing is orange any more.
    controller.editItem(
      'beer',
      BillItem(
        id: 'beer',
        description: 'Beer',
        quantity: 3,
        unitPrice: 5,
        totalPrice: 15,
      ),
    );
    await tester.pumpAndSettle();
    expect(colorOf('Beer'), isNot(Colors.orange));
    expect(colorOf('15.00'), isNot(Colors.orange));
  });

  group('sliding an item', () {
    late List<String> haptics;

    setUp(() {
      haptics = [];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'HapticFeedback.vibrate') {
              haptics.add(call.arguments as String);
            }
            return null;
          });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

    Future<BillSplitController> pumpWithAlice(WidgetTester tester) async {
      final controller = await pumpScannedScreen(tester);
      controller.addPerson('Alice');
      await tester.pump();
      await tester.ensureVisible(find.text('Burger'));
      await tester.pumpAndSettle();
      return controller;
    }

    testWidgets('shows Edit and Delete; Delete offers Undo', (tester) async {
      final controller = await pumpWithAlice(tester);
      await tester.drag(find.text('Burger'), const Offset(-300, 0));
      await tester.pumpAndSettle();
      expect(find.text('Edit'), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);
      expect(controller.effectiveItems, hasLength(2)); // Nothing yet.

      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(controller.effectiveItems.map((i) => i.id), ['beer']);
      expect(find.text('Deleted Burger'), findsOneWidget);
      expect(haptics, contains('HapticFeedbackType.mediumImpact'));

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(controller.effectiveItems.map((i) => i.id), ['beer', 'burger']);
    });

    testWidgets('a long slide never deletes: it stops at the buttons', (
      tester,
    ) async {
      final controller = await pumpWithAlice(tester);
      final before = tester.getTopLeft(find.text('Burger')).dx;
      await tester.drag(find.text('Burger'), const Offset(-600, 0));
      await tester.pumpAndSettle();
      expect(controller.effectiveItems, hasLength(2));
      final moved = before - tester.getTopLeft(find.text('Burger')).dx;
      expect(moved, closeTo(146, 1));
      expect(
        haptics.where((h) => h == 'HapticFeedbackType.selectionClick'),
        hasLength(1),
      );
    });

    testWidgets('Edit opens the sheet; tapping the card closes it', (
      tester,
    ) async {
      await pumpWithAlice(tester);
      await tester.drag(find.text('Burger'), const Offset(-300, 0));
      await tester.pumpAndSettle();
      // The name has slid off the edge: tap the middle of the card.
      await tester.tapAt(Offset(400, tester.getCenter(find.text('Burger')).dy));
      await tester.pumpAndSettle();
      expect(find.text('Edit'), findsNothing);
      expect(find.text('Edit Item'), findsNothing); // Only closed it.

      await tester.drag(find.text('Burger'), const Offset(-300, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      expect(find.text('Edit Item'), findsOneWidget);
      expect(haptics, contains('HapticFeedbackType.lightImpact'));
    });

    testWidgets('opening one item closes the other', (tester) async {
      await pumpWithAlice(tester);
      await tester.drag(find.text('Burger'), const Offset(-300, 0));
      await tester.pumpAndSettle();
      await tester.drag(find.text('Beer'), const Offset(-300, 0));
      await tester.pumpAndSettle();
      expect(find.text('Edit'), findsOneWidget);
    });
  });

  testWidgets('removing a person from the list offers Undo', (tester) async {
    final controller = await pumpScannedScreen(tester);
    controller
      ..addPerson('Alice')
      ..addPerson('Bob');
    await tester.pump();

    await openPeople(tester);
    await tester.tap(find.byTooltip('Remove Alice'));
    await tester.pumpAndSettle();
    expect(controller.people.map((p) => p.name), ['Bob']);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(controller.people.map((p) => p.name), ['Alice', 'Bob']);
  });

  testWidgets('the undo bar has round ends and fades after 2 seconds', (
    tester,
  ) async {
    final controller = await pumpScannedScreen(tester);
    controller
      ..addPerson('Alice')
      ..addPerson('Bob');
    await tester.pump();
    await openPeople(tester);
    await tester.tap(find.byTooltip('Remove Alice'));
    await tester.pumpAndSettle();

    final bar = find.byType(SnackBar);
    expect(bar, findsOneWidget);
    expect(tester.widget<SnackBar>(bar).shape, undoBarShape);
    final height = tester.getSize(bar).height;
    final material = find.descendant(of: bar, matching: find.byType(Material));
    final shape = tester.widget<Material>(material.first).shape!;
    final rrect = shape.getOuterPath(Offset.zero & const Size(300, 48));
    expect(rrect.contains(const Offset(1, 24)), isTrue); // 80%, not a pill
    expect(height, greaterThan(0));

    await tester.pump(const Duration(milliseconds: 1900));
    expect(bar, findsOneWidget);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
  });
}
