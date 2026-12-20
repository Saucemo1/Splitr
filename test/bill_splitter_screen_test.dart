import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:split_the_check/controllers/bill_split_controller.dart';
import 'package:split_the_check/screens/bill_splitter_screen.dart';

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
    expect(find.text('Add Bill'), findsOneWidget);
    expect(find.text('Add People'), findsNothing);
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
