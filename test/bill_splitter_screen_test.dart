import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:split_the_check/controllers/bill_split_controller.dart';
import 'package:split_the_check/models/bill_models.dart';
import 'package:split_the_check/screens/bill_splitter/face_tile.dart';
import 'package:split_the_check/screens/bill_splitter/people_section.dart';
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

  /// The bill is scanned before the screen opens, so the group starts
  /// empty (no "Me"), which keeps these tests about one thing each.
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

  // Scrolls the target to the middle, clear of the pinned faces bar.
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

  /// Holding + opens the sheet for typing a name.
  Future<void> openNameField(WidgetTester tester) async {
    await tester.longPress(find.bySemanticsLabel('Add'));
    await tester.pumpAndSettle();
  }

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
    expect(find.text("Who's splitting?"), findsOneWidget);
    expect(find.text('Beer'), findsOneWidget);
    expect(find.text('Burger'), findsOneWidget);
    expect(find.text('Shared'), findsNWidgets(2));
  });

  testWidgets('a bill scanned on the open screen starts the group with P1', (
    tester,
  ) async {
    final controller = BillSplitController(scanner: (_) async => sampleBill());
    await tester.pumpWidget(
      MaterialApp(
        home: BillSplitterScreen(
          controller: controller,
          recentNames: MemoryRecentNames(),
        ),
      ),
    );
    await tester.runAsync(() => controller.scan(receipt));
    await tester.pump();
    await tester.pump();
    expect(controller.people.map((p) => p.name), ['P1']);
  });

  testWidgets('typing a name and pressing Done adds the person', (
    tester,
  ) async {
    final controller = await pumpScannedScreen(tester);
    expect(find.byType(TextField), findsNothing);

    await openNameField(tester);
    await tester.enterText(find.byType(TextField), 'Alice');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();

    expect(controller.people.map((p) => p.name), ['Alice']);
  });

  testWidgets('saved names are dotted faces after +, and remembered', (
    tester,
  ) async {
    final names = MemoryRecentNames(['Noor', 'Alice']);
    final controller = await pumpScannedScreen(tester, recentNames: names);
    controller.addPerson('Alice');
    await tester.pump();

    // Alice is already in, so only Noor is offered.
    expect(find.bySemanticsLabel('Add Alice'), findsNothing);
    await tester.tap(find.bySemanticsLabel('Add Noor'));
    await tester.pump();
    expect(controller.people.map((p) => p.name), ['Alice', 'Noor']);
    expect(find.bySemanticsLabel('Add Noor'), findsNothing);

    await openNameField(tester);
    await tester.enterText(find.byType(TextField), 'Sam');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(await names.load(), ['Sam', 'Noor', 'Alice']);
  });

  testWidgets('holding a saved name edits it or stops suggesting it', (
    tester,
  ) async {
    final names = MemoryRecentNames(['Noor', 'Sam']);
    await pumpScannedScreen(tester, recentNames: names);
    await tester.pump();

    await tester.longPress(find.bySemanticsLabel('Add Noor'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Nour');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(await names.load(), ['Nour', 'Sam']);
    expect(find.bySemanticsLabel('Add Nour'), findsOneWidget);

    await tester.longPress(find.bySemanticsLabel('Add Sam'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove from suggestions'));
    await tester.pumpAndSettle();
    expect(await names.load(), ['Nour']);
    expect(find.bySemanticsLabel('Add Sam'), findsNothing);
  });

  testWidgets('tapping + adds P2, P3 and splits evenly at once', (
    tester,
  ) async {
    final controller = await pumpScannedScreen(tester);
    controller.addNumberedIfEmpty((n) => 'P$n');
    await tester.pump();
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.bySemanticsLabel('Add'));
      await tester.pump();
    }
    expect(controller.people.map((p) => p.name), ['P1', 'P2', 'P3', 'P4']);
    expect(find.text('6.25'), findsWidgets);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('holding a face names it, and the name is saved', (tester) async {
    final names = MemoryRecentNames();
    final controller = await pumpScannedScreen(tester, recentNames: names);
    controller
      ..addNumberedIfEmpty((n) => 'P$n')
      ..addNumbered((n) => 'P$n');
    await tester.pump();

    await tester.longPress(find.text('P2').first);
    await tester.pumpAndSettle();
    expect(find.text('Name P2'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Sara');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(controller.people.map((p) => p.name), ['P1', 'Sara']);
    expect(controller.isPlaceholder(idOf(controller, 'Sara')), isFalse);
    expect(await names.load(), ['Sara']);
  });

  testWidgets('the field stays open between names while typing', (
    tester,
  ) async {
    final controller = await pumpScannedScreen(tester);
    await openNameField(tester);
    for (final name in ['Alice', 'Bob', 'Cara']) {
      await tester.enterText(find.byType(TextField), name);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      await tester.pump();
    }
    expect(controller.people.map((p) => p.name), ['Alice', 'Bob', 'Cara']);
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('a duplicate name shows an error under the field', (
    tester,
  ) async {
    await pumpScannedScreen(tester);
    await openNameField(tester);

    for (var i = 0; i < 2; i++) {
      await tester.enterText(find.byType(TextField), 'Alice');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
    }

    expect(find.text('A person with this name already exists.'), findsOne);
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

  testWidgets('pick a face, tap an item: it is theirs; tap again: shared', (
    tester,
  ) async {
    final controller = await pumpScannedScreen(tester);
    controller
      ..addPerson('Alice')
      ..addPerson('Bob');
    await tester.pump();
    // Each face shows its share.
    expect(find.text('12.50'), findsWidgets);

    await tester.tap(find.bySemanticsLabel('Alice, 12.50'));
    await tester.pump();
    expect(find.textContaining('Tap what Alice had'), findsOneWidget);
    expect(find.textContaining('again to finish'), findsNothing);
    expect(find.text('Done'), findsNothing);

    await tapVisible(tester, find.text('Burger'));
    expect(controller.claimersOf('burger').map((p) => p.name), ['Alice']);

    // Scrolled down to the items, the card stays pinned with live shares,
    // its title line and names folded away.
    await tester.ensureVisible(find.text('Start a new bill'));
    await tester.pumpAndSettle();
    expect(find.byType(PinnedPeopleCard), findsOneWidget);
    for (final folded in ["Who's splitting?", 'Alice']) {
      expect(
        find.descendant(
          of: find.byType(PinnedPeopleCard),
          matching: find.text(folded),
        ),
        findsNothing,
      );
    }
    expect(
      find.descendant(
        of: find.byType(PinnedPeopleCard),
        matching: find.text('17.50'),
      ),
      findsOneWidget,
    );

    await tapVisible(tester, find.text('Burger'));
    expect(controller.isShared('burger'), isTrue);

    // Tapping the picked face again finishes, from the pinned bar too.
    await tester.ensureVisible(find.text('Start a new bill'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(PinnedPeopleCard),
        matching: find.bySemanticsLabel(RegExp('^Alice')),
      ),
    );
    await tester.pump();
    expect(controller.selectedPeople, isEmpty);
    expect(find.textContaining('Tap what Alice had'), findsNothing);
  });

  testWidgets('while the card is pinned, the one in the page never shows', (
    tester,
  ) async {
    final controller = await pumpScannedScreen(tester);
    controller.addPerson('Alice');
    await tester.pump();

    double pageCard() => tester
        .widget<Opacity>(
          find
              .ancestor(
                of: find.byType(PeopleSection),
                matching: find.byType(Opacity),
              )
              .first,
        )
        .opacity;

    // Down and back up in small steps, through every stage of the fold.
    final page = tester
        .state<ScrollableState>(
          find
              .byWidgetPredicate(
                (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
              )
              .first,
        )
        .position;
    var pinnedSteps = 0;
    final end = page.maxScrollExtent;
    for (final at in [
      for (var y = 0.0; y <= end; y += 4) y,
      for (var y = end; y >= 0; y -= 4) y,
    ]) {
      page.jumpTo(at);
      await tester.pump();
      await tester.pump();
      final pinned = find.byType(PinnedPeopleCard).evaluate().isNotEmpty;
      if (pinned) pinnedSteps++;
      expect(pageCard(), pinned ? 0 : 1);
    }
    expect(pinnedSteps, greaterThan(0));
    expect(find.byType(PinnedPeopleCard), findsNothing);
  });

  testWidgets('"Shared" is only a label: it never opens the item', (
    tester,
  ) async {
    final controller = await pumpScannedScreen(tester);
    controller
      ..addPerson('Alice')
      ..addPerson('Bob');
    await tester.pump();
    final shared = find.text('Shared').last;

    await tapVisible(tester, shared);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('item-people')), findsNothing);

    // With someone picked it claims the item, like the rest of the card.
    await tester.tap(find.bySemanticsLabel(RegExp('^Alice')).first);
    await tester.pump();
    await tapVisible(tester, shared);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('item-people')), findsNothing);
    expect(controller.claimersOf('burger').map((p) => p.name), ['Alice']);
  });

  testWidgets('with nobody picked, tapping an item opens it with every name', (
    tester,
  ) async {
    final controller = await pumpScannedScreen(tester);
    for (final name in ['Alice', 'Bob', 'Cara', 'Dan', 'Eve', 'Finn']) {
      controller.addPerson(name);
    }
    for (final name in ['Alice', 'Bob', 'Cara', 'Dan', 'Eve']) {
      controller.tapPerson('burger', idOf(controller, name));
    }
    await tester.pump();

    // Three faces, then how many more.
    expect(find.text('+2'), findsOneWidget);
    expect(find.byKey(const ValueKey('item-people')), findsNothing);

    await tapVisible(tester, find.text('Burger'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('item-people')), findsOneWidget);
    // No "Who had it" heading or list of names: the chips show who.
    expect(find.text('Who had it'), findsNothing);
    expect(find.text('Alice, Bob, Cara, Dan, Eve'), findsNothing);

    // The faces open it too, even while someone is picked.
    await tapVisible(tester, find.text('Burger'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('item-people')), findsNothing);
    controller.toggleSelected(idOf(controller, 'Finn'));
    await tester.pump();
    await tapVisible(tester, find.text('+2'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('item-people')), findsOneWidget);
    expect(controller.claimersOf('burger'), hasLength(5));
  });

  testWidgets('the pinned card keeps the faces where they were slid to', (
    tester,
  ) async {
    final controller = await pumpScannedScreen(tester);
    // More faces than fit across the card.
    for (var i = 0; i < 24; i++) {
      controller.addNumbered((n) => 'P$n');
    }
    await tester.pump();

    ScrollPosition stripIn(Finder card) => tester
        .state<ScrollableState>(
          find.descendant(of: card, matching: find.byType(Scrollable)).first,
        )
        .position;
    final inPlace = find.byType(PeopleSection);

    await tester.drag(
      find.bySemanticsLabel(RegExp('^P3,')),
      const Offset(-150, 0),
    );
    await tester.pumpAndSettle();
    final slid = stripIn(inPlace).pixels;
    expect(slid, greaterThan(0));

    await tester.ensureVisible(find.text('Start a new bill'));
    await tester.pumpAndSettle();
    final pinned = find.byType(PinnedPeopleCard);
    expect(stripIn(pinned).pixels, closeTo(slid, 1));

    // Sliding the pinned faces moves the card in place too.
    await tester.drag(
      find.descendant(
        of: pinned,
        matching: find.bySemanticsLabel(RegExp('^P5,')),
      ),
      const Offset(-60, 0),
    );
    await tester.pumpAndSettle();
    expect(stripIn(inPlace).pixels, closeTo(stripIn(pinned).pixels, 1));
    expect(stripIn(pinned).pixels, greaterThan(slid));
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
    expect(find.text("Who's splitting?"), findsOneWidget);
  });

  test('faces get two letters only when first letters clash', () {
    Person p(String id, String name) =>
        Person(id: id, name: name, color: 'red');
    final labels = initialsFor([
      p('1', 'Sam'),
      p('2', 'Sara'),
      p('3', 'Noor'),
      p('4', 'Person 2'),
      p('5', 'Person 3'),
    ]);
    expect(labels, {'1': 'Sa', '2': 'Sr', '3': 'N', '4': 'P2', '5': 'P3'});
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

  testWidgets('the faces never hide units nobody is paying for', (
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

    await tester.tap(find.text('2 people'));
    await tester.pumpAndSettle();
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
    await tester.tap(find.text('2 people'));
    await tester.pumpAndSettle();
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

  testWidgets('a person can be renamed from the list', (tester) async {
    final controller = await pumpScannedScreen(tester);
    controller
      ..addPerson('Me')
      ..addPerson('Bob');
    await tester.pump();

    await tester.tap(find.text('2 people'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Rename').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Mustafa');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(controller.people.map((p) => p.name), ['Mustafa', 'Bob']);
  });
}
