import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:split_the_check/controllers/bill_split_controller.dart';
import 'package:split_the_check/models/bill_models.dart';
import 'package:split_the_check/screens/bill_splitter_screen.dart';
import 'package:split_the_check/widgets/edit_item_sheet.dart';

import 'support/sample_bill.dart';

void main() {
  late File receipt;

  setUpAll(() async {
    final dir = await Directory.systemTemp.createTemp('splitr_screen_test');
    receipt = File('${dir.path}/receipt.jpg')
      ..writeAsBytesSync(Uint8List.fromList([1, 2, 3]));
  });

  Future<BillSplitController> pumpScannedScreen(WidgetTester tester) async {
    final controller = BillSplitController(scanner: (_) async => sampleBill());
    await tester.runAsync(() => controller.scan(receipt));
    await tester.pumpWidget(
      MaterialApp(home: BillSplitterScreen(controller: controller)),
    );
    return controller;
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
      expect(find.text('Your receipt'), findsOneWidget);
      expect(find.text('1 item'), findsOneWidget);
      expect(find.text('Typed in'), findsOneWidget);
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
      expect(
        controller.isUnassigned(controller.effectiveItems.last.id),
        isTrue,
      );
    });

    testWidgets('a scanned bill shows a summary with its count and total', (
      tester,
    ) async {
      final controller = await pumpScannedScreen(tester);
      expect(find.text('Your receipt'), findsOneWidget);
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

    testWidgets('the step bar says how far along the bill is', (tester) async {
      final controller = await pumpScannedScreen(tester);
      expect(find.bySemanticsLabel('Step 2 of 4'), findsOneWidget);
      controller.addPerson('Alice');
      await tester.pump();
      expect(find.bySemanticsLabel('Step 3 of 4'), findsOneWidget);
    });
  });

  testWidgets('a scanned bill asks for people, then lists its items', (
    tester,
  ) async {
    final controller = await pumpScannedScreen(tester);
    expect(find.text('Add people to start assigning items.'), findsOneWidget);
    expect(find.text('Beer'), findsNothing);

    controller.addPerson('Alice');
    await tester.pump();

    expect(find.text('Beer'), findsOneWidget);
    expect(find.text('Burger'), findsOneWidget);
  });

  testWidgets('typing a name and pressing Done adds the person', (
    tester,
  ) async {
    final controller = await pumpScannedScreen(tester);

    await tester.enterText(find.byType(TextField), 'Alice');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();

    expect(controller.people.map((p) => p.name), ['Alice']);
    expect(find.text('Add people to start assigning items.'), findsNothing);
  });

  testWidgets('a duplicate name shows an error under the field', (
    tester,
  ) async {
    await pumpScannedScreen(tester);

    for (var i = 0; i < 2; i++) {
      await tester.enterText(find.byType(TextField), 'Alice');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
    }

    expect(find.text('A person with this name already exists.'), findsOne);
  });

  testWidgets('assigning an item shows that person in the results', (
    tester,
  ) async {
    final controller = await pumpScannedScreen(tester);
    controller.addPerson('Alice');
    controller.selectAll('burger');
    await tester.pump();

    expect(find.text('Split Results'), findsOneWidget);
    expect(find.text('View Summary'), findsOneWidget);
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

  testWidgets('the bottom bar shows what is left, then that all is covered', (
    tester,
  ) async {
    final controller = await pumpScannedScreen(tester);
    expect(find.textContaining('not assigned yet'), findsNothing);

    controller.addPerson('Alice');
    await tester.pump();
    expect(find.text('\$25.00 not assigned yet'), findsOneWidget);

    controller.selectAll('beer');
    controller.selectAll('burger');
    await tester.pumpAndSettle();
    expect(find.text('Everything is covered'), findsOneWidget);
  });

  testWidgets('swiping an item away offers Undo, which brings it back', (
    tester,
  ) async {
    final controller = await pumpScannedScreen(tester);
    controller.addPerson('Alice');
    await tester.pump();

    await tester.ensureVisible(find.text('Burger'));
    await tester.drag(find.text('Burger'), const Offset(600, 0));
    await tester.pumpAndSettle();
    expect(controller.effectiveItems.map((i) => i.id), ['beer']);
    expect(find.text('Deleted Burger'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(controller.effectiveItems.map((i) => i.id), ['beer', 'burger']);
  });

  group('swiping an item', () {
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

    Future<TestGesture> startSwipe(WidgetTester tester) async {
      final controller = await pumpScannedScreen(tester);
      controller.addPerson('Alice');
      await tester.pump();
      await tester.ensureVisible(find.text('Burger'));
      await tester.pumpAndSettle();
      return tester.startGesture(tester.getCenter(find.text('Burger')));
    }

    /// Moves like a finger: in small steps, a frame each.
    Future<void> slide(WidgetTester tester, TestGesture g, double dx) async {
      final steps = (dx.abs() / 10).ceil();
      for (var i = 0; i < steps; i++) {
        await g.moveBy(Offset(dx / steps, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
    }

    testWidgets('says what letting go will do, and ticks when it will', (
      tester,
    ) async {
      final gesture = await startSwipe(tester);
      await slide(tester, gesture, 60);
      expect(find.text('Delete'), findsOneWidget);
      expect(haptics, isEmpty); // Not far enough yet.

      await slide(tester, gesture, 300);
      expect(haptics, ['HapticFeedbackType.selectionClick']);

      await slide(tester, gesture, -320); // Pulled back.
      expect(haptics, hasLength(2));

      await gesture.up();
      await tester.pumpAndSettle();
      expect(find.text('Burger'), findsOneWidget); // Nothing happened.
    });

    testWidgets('deleting taps firmly; editing opens the sheet', (
      tester,
    ) async {
      final gesture = await startSwipe(tester);
      await slide(tester, gesture, 400);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(haptics, contains('HapticFeedbackType.mediumImpact'));
      expect(find.text('Deleted Burger'), findsOneWidget);

      haptics.clear();
      await tester.ensureVisible(find.text('Beer'));
      await tester.pumpAndSettle();
      await tester.drag(find.text('Beer'), const Offset(-300, 0));
      await tester.pumpAndSettle();
      expect(find.text('Edit Item'), findsOneWidget);
      expect(haptics, contains('HapticFeedbackType.lightImpact'));
    });

    testWidgets('the colour behind has the card\'s rounded corners', (
      tester,
    ) async {
      await startSwipe(tester).then((g) => g.up());
      final clip = tester.widget<ClipRRect>(
        find
            .ancestor(of: find.text('Burger'), matching: find.byType(ClipRRect))
            .first,
      );
      expect(clip.borderRadius, BorderRadius.circular(28));
    });
  });

  testWidgets('removing a person offers Undo', (tester) async {
    final controller = await pumpScannedScreen(tester);
    controller.addPerson('Alice');
    await tester.pump();

    await tester.ensureVisible(find.bySemanticsLabel('Remove Alice'));
    await tester.tap(find.bySemanticsLabel('Remove Alice'));
    await tester.pumpAndSettle();
    expect(controller.people, isEmpty);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(controller.people.map((p) => p.name), ['Alice']);
  });
}
