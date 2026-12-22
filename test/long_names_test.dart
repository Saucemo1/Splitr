import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:split_the_check/controllers/bill_split_controller.dart';
import 'package:split_the_check/l10n/app_localizations.dart';
import 'package:split_the_check/models/bill_models.dart';
import 'package:split_the_check/screens/bill_splitter/ticket_popup.dart';
import 'package:split_the_check/screens/bill_splitter_screen.dart';
import 'package:split_the_check/services/recent_names.dart';
import 'package:split_the_check/ui/press_fade.dart';
import 'package:split_the_check/widgets/item_editor.dart';
import 'package:split_the_check/widgets/unit_selector.dart';

String _name(String words) => (words * 30).substring(0, 300);

ParsedBill _bill(String first, String second) => ParsedBill(
  items: [
    BillItem(
      id: 'a',
      description: first,
      quantity: 3,
      unitPrice: 5,
      totalPrice: 15,
    ),
    BillItem(id: 'b', description: second, quantity: 1, totalPrice: 10),
  ],
  discounts: const [],
  taxes: const [],
  serviceCharges: const [],
  otherCharges: const [],
  grandTotal: 25,
  currency: 'EGP',
);

void main() {
  final cases = {
    'English': (const Locale('en'), _name('Grilled pigeon with freekeh '), 1.0),
    'Arabic': (const Locale('ar'), _name('حمام محشي بالفريك '), 1.0),
    'one unbroken word': (const Locale('en'), 'W' * 300, 1.0),
    'large text': (const Locale('en'), _name('Grilled pigeon '), 2.0),
  };

  for (final MapEntry(key: label, value: (locale, name, scale))
      in cases.entries) {
    testWidgets('300-letter item names fit everywhere: $label', (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      expect(name.length, 300);

      final c = BillSplitController(
        scanner: (_) async => throw StateError('not scanned'),
      )..useScannedBill(_bill(name, name));
      String person(int n) =>
          locale.languageCode == 'ar' ? 'شخص $n' : 'Person $n';
      c
        ..addPersonTo('a', person)
        ..addPersonTo('b', person);
      await tester.pumpWidget(
        MaterialApp(
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: BillSplitterScreen(
            controller: c,
            recentNames: MemoryRecentNames(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text(name), findsWidgets);

      // Who's here?
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tapAt(const Offset(180, 20));
      await tester.pumpAndSettle();

      // Units.
      final face = find.byKey(ValueKey('a_${c.people.first.id}'));
      await Scrollable.ensureVisible(tester.element(face), alignment: 0.4);
      await tester.pumpAndSettle();
      await tester.longPress(face);
      await tester.pumpAndSettle();
      expect(find.byType(UnitSelector), findsOneWidget);
      expect(tester.takeException(), isNull);
      // With large text the slip scrolls down to Cancel.
      final cancel = find.descendant(
        of: find.byType(UnitSelector),
        matching: find.byType(TextButton),
      );
      await tester.ensureVisible(cancel);
      await tester.pumpAndSettle();
      await tester.tap(cancel);
      await tester.pumpAndSettle();
      expect(find.byType(UnitSelector), findsNothing);

      // The ticket, opened.
      final ticket = find.byKey(ValueKey('ticket_${c.people.first.id}'));
      await Scrollable.ensureVisible(tester.element(ticket), alignment: 0.3);
      await tester.pumpAndSettle();
      await tester.tap(ticket);
      await tester.pumpAndSettle();
      expect(find.byType(TicketPaper), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();

      // Written over.
      final line = find.descendant(
        of: find.byKey(const ValueKey('item_a')),
        matching: find.byType(PressFade),
      );
      await Scrollable.ensureVisible(tester.element(line.first));
      await tester.pumpAndSettle();
      await tester.tap(line.first);
      await tester.pumpAndSettle();
      expect(find.byType(ItemEditor), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a 300-letter name survives an edit of the quantity', (
    tester,
  ) async {
    final name = _name('Grilled pigeon with freekeh ').trim();
    BillItem? saved;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ItemEditor(
            item: _bill(name, name).items.first,
            originalItem: _bill(name, name).items.first,
            currency: 'EGP',
            onSave: (i) => saved = i,
            onCancel: () {},
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField).at(1), '4');
    await tester.pump();
    await tester.tap(find.text('Done'));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(saved?.quantity, 4);
    expect(saved?.description, name);
  });
}
