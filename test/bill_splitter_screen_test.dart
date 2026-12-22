import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:split_the_check/controllers/bill_split_controller.dart';
import 'package:split_the_check/models/bill_models.dart';
import 'package:split_the_check/screens/bill_splitter/live_bar.dart';
import 'package:split_the_check/screens/bill_splitter/person_face.dart';
import 'package:split_the_check/screens/bill_splitter/ticket_popup.dart';
import 'package:split_the_check/screens/bill_splitter/undo_snack_bar.dart';
import 'package:split_the_check/screens/bill_splitter_screen.dart';
import 'package:split_the_check/services/recent_names.dart';
import 'package:split_the_check/theme/fruits.dart';
import 'package:split_the_check/widgets/item_editor.dart';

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
    expect(find.text('Who had what?'), findsOneWidget);
    expect(find.text('Scan receipt'), findsOneWidget);
    expect(find.text('From photos'), findsOneWidget);
    expect(find.text('Type it in'), findsOneWidget);
    expect(find.text('Add People'), findsNothing);
  });

  group('the new Add Bill step', () {
    Future<void> addItem(WidgetTester tester, String name, String price) async {
      final fields = find.descendant(
        of: find.byType(ItemEditor),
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
      await tester.pumpAndSettle(); // The paper comes out.
      await tester.ensureVisible(find.text('Type it in'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Type it in'));
      await tester.pumpAndSettle();

      expect(controller.parsedBill?.source, ScanSource.manual);
      expect(find.byType(ItemEditor), findsOneWidget);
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

    testWidgets('an item added by hand prints on, not the receipt again', (
      tester,
    ) async {
      final controller = await pumpScannedScreen(tester);
      final first = controller.effectiveItems.first.id;
      final addButton = find.widgetWithText(TextButton, 'Add item');
      double top(String id) =>
          tester.getTopLeft(find.byKey(ValueKey('item_$id'))).dy;

      for (final name in ['Water', 'Tea']) {
        await tester.ensureVisible(addButton);
        await tester.pumpAndSettle();
        await tester.tap(addButton);
        await tester.pumpAndSettle();
        final fields = find.descendant(
          of: find.byType(ItemEditor),
          matching: find.byType(TextField),
        );
        await tester.enterText(fields.at(0), name);
        await tester.enterText(fields.at(2), '2');
        await tester.pumpAndSettle();
        final still = top(first);
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        // The receipt stays put while only the new line comes out.
        final added = controller.effectiveItems.last.id;
        final during = top(added);
        expect(top(first), closeTo(still, 0.01));
        await tester.pump(const Duration(milliseconds: 500));
        expect(top(added), greaterThan(during));
        await tester.pumpAndSettle();
      }
      expect(controller.effectiveItems.last.description, 'Tea');
    });

    testWidgets('Add item adds what the scan missed', (tester) async {
      final controller = await pumpScannedScreen(tester);
      controller.addPerson('Alice');
      await tester.pumpAndSettle();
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
      expect(find.text('Scan again'), findsNothing);
      expect(find.text('From photos'), findsNothing);
      expect(find.text('Home'), findsOneWidget);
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
      expect(find.text('Who had what?'), findsOneWidget);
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
    expect(find.text('Tap + to add who had it'), findsOneWidget);
    expect(find.text('Beer'), findsOneWidget);
    expect(find.text('Burger'), findsOneWidget);
    // Nobody yet, so nothing is "Shared" and nothing can be sent.
    expect(find.text('Shared'), findsNothing);
    expect(find.text('Tap + on a line to start'), findsOneWidget);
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

  testWidgets('unnamed circles hold a fruit, named ones letters', (
    tester,
  ) async {
    final controller = await pumpScannedScreen(tester);
    await tapVisible(tester, plus('burger'));
    final id = controller.people.single.id;
    expect(controller.people.single.name, 'Blueberry');
    final burger = circle('burger', id);
    Finder fruit() =>
        find.descendant(of: burger, matching: find.byType(FruitIcon));
    expect(tester.widget<FruitIcon>(fruit()).fruit, Fruit.blueberry);

    controller.renamePerson(id, 'Nour');
    await tester.pump();
    expect(fruit(), findsNothing);
    expect(
      find.descendant(of: burger, matching: find.text('No')),
      findsOneWidget,
    );
  });

  testWidgets('from six people a line shows only who had it, and opens', (
    tester,
  ) async {
    final controller = await pumpScannedScreen(tester);
    for (final name in ['Alice', 'Bob', 'Cara', 'Dan', 'Eve']) {
      controller.addPerson(name);
    }
    controller.tapPerson('burger', idOf(controller, 'Alice'));
    await tester.pump();
    expect(find.text('Everyone'), findsNothing);
    expect(circle('burger', idOf(controller, 'Bob')), findsOneWidget);

    controller.addPerson('Finn');
    await tester.pumpAndSettle();
    final finn = circle('burger', idOf(controller, 'Finn'));
    expect(finn, findsNothing);
    expect(circle('burger', idOf(controller, 'Alice')), findsOneWidget);
    expect(plus('burger'), findsOneWidget);

    final everyone = find.byKey(const ValueKey('everyone_burger'));
    await tapVisible(tester, everyone);
    await tester.pumpAndSettle();
    await tapVisible(tester, finn);
    expect(controller.claimersOf('burger'), hasLength(2));

    await tapVisible(tester, everyone);
    await tester.pumpAndSettle();
    expect(finn, findsOneWidget); // Finn had it now.
    expect(circle('burger', idOf(controller, 'Bob')), findsNothing);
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
      expect(find.text('6.25'), findsNWidgets(8));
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
      await tapVisible(tester, find.byKey(const ValueKey('everyone_burger')));
      await tester.pumpAndSettle();
      expect(plus('burger'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a ticket has no naming: a tap opens it', (tester) async {
      final controller = await pumpScannedScreen(tester);
      await tapVisible(tester, plus('burger'));
      final id = controller.people.single.id;
      expect(find.text('Add name'), findsNothing);
      await tapVisible(tester, find.byKey(ValueKey('ticket_$id')));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.byType(TicketPaper), findsOneWidget);
      expect(find.text('Send'), findsOneWidget);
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
    await tester.pumpAndSettle();

    expect(find.text("Everyone's share"), findsOneWidget);
    // It always adds up, so no line says so.
    expect(find.textContaining('Adds up to'), findsNothing);
    final bob = tester.getTopLeft(
      find.byKey(ValueKey('ticket_${idOf(controller, 'Bob')}')),
    );
    final alice = tester.getTopLeft(
      find.byKey(ValueKey('ticket_${idOf(controller, 'Alice')}')),
    );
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

    await tester.pumpAndSettle();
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
        Person(id: '$i', name: name, color: 'blueberry'),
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

    test('unnamed people have none, until fruits run out', () {
      List<String> unnamed(int count) => initialsFor([
        for (var i = 0; i < count; i++)
          Person(id: '$i', name: '$i', color: Fruit.values[i % 10].name),
      ], isUnnamed: (_) => true).values.toList();
      expect(unnamed(10).toSet(), {''});
      expect(unnamed(11).last, '#2');
    });
  });

  testWidgets('Starting a new bill asks first, then clears everything', (
    tester,
  ) async {
    final controller = await pumpScannedScreen(tester);
    controller.addPerson('Alice');
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Start a new bill'));
    await tester.pumpAndSettle();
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
    final orange = Colors.orange.shade800;
    Color? colorOf(String text) => tester
        .widget<Text>(
          find
              .descendant(
                of: find.byKey(const ValueKey('item_beer')),
                matching: find.text(text),
              )
              .first,
        )
        .style
        ?.color;

    expect(colorOf('Beer'), isNot(orange));
    expect(colorOf('15.00'), isNot(orange));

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
    expect(colorOf('Lager'), orange);
    expect(colorOf('3 × 5.00'), isNot(orange));
    expect(colorOf('15.00'), isNot(orange));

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
    expect(colorOf('3 × 6.00'), orange);
    expect(colorOf('18.00'), orange);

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
    expect(colorOf('Beer'), isNot(orange));
    expect(colorOf('15.00'), isNot(orange));
  });

  group('crossing an item out', () {
    testWidgets('a swipe either way does it, and again puts it back', (
      tester,
    ) async {
      final controller = await pumpScannedScreen(tester);
      controller
        ..addPerson('Alice')
        ..addPerson('Bob')
        ..tapPerson('burger', idOf(controller, 'Bob'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Burger').first);
      await tester.pumpAndSettle();

      final burger = find.byKey(const ValueKey('item_burger'));
      for (final way in [-1.0, 1.0]) {
        await tester.drag(burger, Offset(way * 400, 0));
        await tester.pumpAndSettle();
        expect(controller.effectiveItems.map((i) => i.id), ['beer']);
        expect(controller.effectiveTotals.grandTotal, 15);
        // It stays on the bill, with a way back.
        expect(burger, findsOneWidget);
        expect(find.text('Put back'), findsOneWidget);
        expect(circle('burger', idOf(controller, 'Bob')), findsNothing);

        await tester.drag(burger, Offset(way * 400, 0));
        await tester.pumpAndSettle();
        expect(controller.effectiveItems, hasLength(2));
        expect(controller.claimersOf('burger').map((p) => p.name), ['Bob']);
        expect(controller.effectiveTotals.grandTotal, 25);
      }
    });

    testWidgets('a short swipe or a scroll changes nothing', (tester) async {
      final controller = await pumpScannedScreen(tester);
      await tester.pumpAndSettle();
      final burger = find.byKey(const ValueKey('item_burger'));
      await tester.timedDrag(
        burger,
        const Offset(-120, 0),
        const Duration(seconds: 1),
      );
      await tester.pumpAndSettle();
      await tester.drag(burger, const Offset(10, -200));
      await tester.pumpAndSettle();
      expect(controller.effectiveItems, hasLength(2));
      expect(find.text('Put back'), findsNothing);
    });

    testWidgets('its quantity stays readable, and Put back restores units', (
      tester,
    ) async {
      final controller = await pumpScannedScreen(tester);
      controller
        ..addPerson('Alice')
        ..addPerson('Bob')
        ..setUnits('beer', idOf(controller, 'Alice'), 2)
        ..setUnits('beer', idOf(controller, 'Bob'), 1);
      await tester.pumpAndSettle();
      await tester.drag(
        find.byKey(const ValueKey('item_beer')),
        const Offset(400, 0),
      );
      await tester.pumpAndSettle();
      expect(find.text('3 × 5.00'), findsOneWidget);
      await tapVisible(tester, find.text('Put back'));
      await tester.pumpAndSettle();
      expect(controller.unitsFor('beer', idOf(controller, 'Alice')), 2);
      expect(controller.unitsFor('beer', idOf(controller, 'Bob')), 1);
    });
  });

  testWidgets('tapping a name or price writes over it on the receipt', (
    tester,
  ) async {
    final controller = await pumpScannedScreen(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Burger'));
    await tester.pumpAndSettle();
    final fields = find.descendant(
      of: find.byType(ItemEditor),
      matching: find.byType(TextField),
    );
    await tester.enterText(fields.at(2), '12');
    await tester.tap(find.byTooltip('One more'));
    await tester.pump();
    expect(find.text('24.00'), findsOneWidget);

    // Moving on to another line saves this one first.
    await tapVisible(tester, find.text('Beer'));
    await tester.pumpAndSettle();
    expect(controller.itemById('burger')!.totalPrice, 24);
    expect(find.byType(ItemEditor), findsOneWidget);
    await tapVisible(tester, find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.byType(ItemEditor), findsNothing);
    expect(controller.itemById('beer')!.totalPrice, 15);
  });

  testWidgets('Home asks before clearing a bill, but not an empty one', (
    tester,
  ) async {
    final controller = await pumpScannedScreen(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keep this bill'));
    await tester.pumpAndSettle();
    expect(controller.parsedBill, isNotNull);
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start over'));
    await tester.pumpAndSettle();
    expect(find.text('Scan receipt'), findsOneWidget);

    await tester.ensureVisible(find.text('Type it in'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Type it in'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    expect(find.text('Scan receipt'), findsOneWidget);
    expect(find.byType(ItemEditor), findsNothing);
  });

  testWidgets('the bottom bar slides instead of squeezing the amounts', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(375, 812)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = await pumpScannedScreen(tester);
    ScrollPosition bar() => tester
        .state<ScrollableState>(
          find.descendant(
            of: find.byKey(const ValueKey('shares')),
            matching: find.byType(Scrollable),
          ),
        )
        .position;
    controller
      ..addPerson('Alice')
      ..addPerson('Bob');
    await tester.pumpAndSettle();
    expect(bar().maxScrollExtent, 0);
    for (var i = 0; i < 8; i++) {
      controller.addPerson('Guest $i');
    }
    await tester.pumpAndSettle();
    expect(bar().maxScrollExtent, greaterThan(100));

    // Whoever pays more has the longer part, in exact proportion.
    final parts = ShareStripPainter.lengths([60, 30, 10, 0], 200);
    expect(parts, [120, 60, 20, 0]);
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
