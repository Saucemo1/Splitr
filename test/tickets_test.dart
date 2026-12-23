import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus_platform_interface/share_plus_platform_interface.dart';
import 'package:split_the_check/controllers/bill_split_controller.dart';
import 'package:split_the_check/l10n/app_localizations.dart';
import 'package:split_the_check/models/bill_models.dart';
import 'package:split_the_check/screens/bill_splitter/person_face.dart';
import 'package:split_the_check/screens/bill_splitter/ticket_popup.dart';
import 'package:split_the_check/screens/bill_splitter_screen.dart';
import 'package:split_the_check/services/recent_names.dart';
import 'package:split_the_check/services/ticket_lines.dart';
import 'package:split_the_check/theme/fruits.dart';
import 'package:split_the_check/ui/splitr_logo.dart';

/// Records what is shared, and answers [status].
class _FakeShare extends SharePlatform {
  ShareParams? params;
  ShareResultStatus status = ShareResultStatus.success;

  @override
  Future<ShareResult> share(ShareParams params) async {
    this.params = params;
    return ShareResult('', status);
  }
}

ParsedBill _bill(int count, {Random? random}) {
  final items = [
    for (var i = 0; i < count; i++)
      BillItem(
        id: 'i$i',
        description: 'Dish number ${i + 1}',
        quantity: random == null ? 1 + i % 3 : 1 + random.nextInt(4),
        totalPrice: random == null
            ? 10.0 + i
            : (1 + random.nextInt(20000)) / 100,
      ),
  ];
  final total = items.fold(0.0, (s, i) => s + i.totalPrice);
  final service = (total * 12).round() / 100;
  final tax = (total * 14).round() / 100;
  return ParsedBill(
    items: items,
    discounts: const [],
    taxes: [Charge(description: 'VAT', amount: tax)],
    serviceCharges: [Charge(description: 'Service', amount: service)],
    otherCharges: const [],
    grandTotal: total + tax + service,
    currency: 'EGP',
  );
}

void main() {
  final en = lookupAppLocalizations(const Locale('en'));
  // One for the whole file: SharePlus keeps the first it's given.
  final share = _FakeShare();
  SharePlatform.instance = share;
  setUp(
    () => share
      ..params = null
      ..status = ShareResultStatus.success,
  );

  BillSplitController splitBetween(int people, ParsedBill bill) {
    final c = BillSplitController()..useScannedBill(bill);
    for (var i = 0; i < people; i++) {
      c.addNumbered(fruitNames(en));
    }
    return c;
  }

  Future<void> pump(WidgetTester tester, BillSplitController c) async {
    tester.view
      ..physicalSize = const Size(402, 874)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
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

  test('the lines of every ticket add up to what it says', () {
    int cents(double amount) => (amount * 100).round();
    for (var seed = 0; seed < 60; seed++) {
      final random = Random(seed);
      final c = splitBetween(
        1 + random.nextInt(7),
        _bill(1 + random.nextInt(12), random: random),
      );
      for (var i = 0; i < 25; i++) {
        final item = c.billItems[random.nextInt(c.billItems.length)];
        final person = c.people[random.nextInt(c.people.length)];
        switch (random.nextInt(4)) {
          case 0:
            c.setCrossedOut(item.id, !c.isCrossedOut(item.id));
          case 1:
            c.setUnits(
              item.id,
              person.id,
              random.nextInt(c.maxUnitsFor(item.id, person.id) + 1),
            );
          default:
            c.tapPerson(item.id, person.id);
        }
        if (c.people.isEmpty) break;
        for (final split in c.splitCalculations) {
          final lines = ticketLines(
            split,
            'EGP',
            sharersOf: c.sharersOf,
            l10n: en,
          );
          if (lines.isEmpty) continue;
          expect(
            lines.fold(0, (s, l) => s + cents(l.amount)),
            cents(split.totalOwed),
            reason: 'seed $seed, step $i',
          );
        }
      }
    }
  });

  test('lines say how many, or the full price and who shared it', () {
    final c = splitBetween(3, _bill(3));
    final first = c.people.first.id;
    c.setUnits('i1', first, 1); // 2 × 5.50
    final lines = ticketLines(
      c.splitCalculations.firstWhere((s) => s.personId == first),
      'EGP',
      sharersOf: c.sharersOf,
      l10n: en,
    );
    TicketLine line(int item) =>
        lines.firstWhere((l) => l.label == 'Dish number $item');
    expect(line(1).detail, '10.00 shared by');
    expect(line(1).sharers, c.people);
    expect(line(2).detail, '1 of 2 · 5.50 each');
    expect(line(2).sharers, isEmpty);
    expect(line(3).detail, '12.00 shared by');

    // Their own face comes first.
    final last = c.people.last;
    final theirs = ticketLines(
      c.splitCalculations.firstWhere((s) => s.personId == last.id),
      'EGP',
      sharersOf: c.sharersOf,
      l10n: en,
    );
    expect(theirs.first.sharers.first, last);
    expect(theirs.first.sharers, hasLength(3));

    // All of them are theirs.
    c.setUnits('i1', first, 2);
    expect(
      ticketLines(
        c.splitCalculations.firstWhere((s) => s.personId == first),
        'EGP',
        sharersOf: c.sharersOf,
        l10n: en,
      ).firstWhere((l) => l.label == 'Dish number 2').detail,
      '2 × 5.50',
    );
  });

  testWidgets('a ticket shows three faces, then a number for the rest', (
    tester,
  ) async {
    final c = splitBetween(7, _bill(1));
    await pump(tester, c);
    final ticket = find.byKey(ValueKey('ticket_${c.people.first.id}'));
    await tester.ensureVisible(ticket);
    await tester.pumpAndSettle();
    await tester.tap(ticket);
    await tester.pumpAndSettle();
    final row = find.widgetWithText(TicketRow, 'Dish number 1');
    expect(
      find.descendant(of: row, matching: find.byType(PersonFace)),
      findsNWidgets(3),
    );
    expect(find.descendant(of: row, matching: find.text('+4')), findsOne);
    expect(tester.takeException(), isNull);
  });

  testWidgets('pulling a ticket off opens it; a small pull does not', (
    tester,
  ) async {
    final c = splitBetween(2, _bill(2));
    await pump(tester, c);
    final ticket = find.byKey(ValueKey('ticket_${c.people.first.id}'));
    await tester.ensureVisible(ticket);
    await tester.pumpAndSettle();
    await tester.drag(ticket, const Offset(60, 0));
    await tester.pumpAndSettle();
    expect(find.byType(TicketPaper), findsNothing);
    await tester.drag(ticket, const Offset(-160, 0));
    await tester.pumpAndSettle();
    expect(find.byType(TicketPaper), findsOneWidget);
  });

  testWidgets('a long ticket scrolls, with Send always in view', (
    tester,
  ) async {
    final c = splitBetween(3, _bill(50));
    await pump(tester, c);
    final ticket = find.byKey(ValueKey('ticket_${c.people.first.id}'));
    await tester.ensureVisible(ticket);
    await tester.pumpAndSettle();
    await tester.tap(ticket);
    await tester.pumpAndSettle();
    expect(find.byType(SplitrLogo), findsOneWidget);
    expect(find.text('Send').hitTestable(), findsOneWidget);
    final last = find.descendant(
      of: find.byType(TicketPaper),
      matching: find.text('Dish number 50'),
    );
    expect(last.hitTestable(), findsNothing);
    for (var i = 0; i < 12; i++) {
      await tester.drag(
        find.byKey(const ValueKey('ticket-lines')),
        const Offset(0, -500),
      );
      await tester.pumpAndSettle();
    }
    expect(last.hitTestable(), findsOneWidget);
    expect(find.text('Send').hitTestable(), findsOneWidget);
  });

  testWidgets('what gets sent is a picture with every line, and a link', (
    tester,
  ) async {
    final heights = <int, int>{};
    for (final count in [5, 50]) {
      final c = splitBetween(3, _bill(count));
      await tester.pumpWidget(const SizedBox());
      await pump(tester, c);
      final id = c.people.first.id;
      final ticket = find.byKey(ValueKey('ticket_$id'));
      await tester.ensureVisible(ticket);
      await tester.pumpAndSettle();
      await tester.tap(ticket);
      await tester.pumpAndSettle();
      share.params = null;
      // Drawing a picture is real work, outside the test's clock.
      await tester.runAsync(() async {
        await tester.tap(find.text('Send'));
        for (var i = 0; i < 100 && share.params == null; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
        final bytes = await share.params!.files!.single.readAsBytes();
        final codec = await ui.instantiateImageCodec(bytes);
        heights[count] = (await codec.getNextFrame()).image.height;
      });
      await tester.pumpAndSettle();
      expect(
        share.params!.text,
        'Generated by Splitr https://apps.apple.com/app/id6752111525',
      );
      expect(c.isSent(id), isTrue);

      // A change to their share means it needs sending again.
      c.setCrossedOut('i0', true);
      expect(c.isSent(id), isFalse);
    }
    // 45 more lines, all of them in the picture: far taller than a screen.
    expect(heights[50]! - heights[5]!, greaterThan(45 * 30 * 3));
    expect(tester.takeException(), isNull);
  });

  testWidgets('backing out of the share sheet does not count as sent', (
    tester,
  ) async {
    share.status = ShareResultStatus.dismissed;
    final c = splitBetween(2, _bill(2));
    await pump(tester, c);
    final id = c.people.first.id;
    final ticket = find.byKey(ValueKey('ticket_$id'));
    await tester.ensureVisible(ticket);
    await tester.pumpAndSettle();
    await tester.tap(ticket);
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.text('Send'));
      for (var i = 0; i < 100 && share.params == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    });
    await tester.pumpAndSettle();
    expect(share.params, isNotNull);
    expect(c.isSent(id), isFalse);
  });

  testWidgets('the group ticket lists everyone', (tester) async {
    final c = splitBetween(12, _bill(4));
    await pump(tester, c);
    final button = find.text('Share with the group');
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    for (final name in ['Blueberry', 'Fig', 'Blueberry 2', 'Peach 2']) {
      expect(
        find.descendant(
          of: find.byType(TicketPaper),
          matching: find.text(name),
        ),
        findsOneWidget,
      );
    }
    await tester.runAsync(() async {
      await tester.tap(button.last);
      for (var i = 0; i < 100 && share.params == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    });
    await tester.pumpAndSettle();
    expect(share.params!.files, hasLength(1));
    expect(
      share.params!.text,
      'Generated by Splitr https://apps.apple.com/app/id6752111525',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('an Arabic picture is all in Arabic', (tester) async {
    late Widget picture;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Builder(
          builder: (context) {
            picture = pictureOf(
              context,
              const TicketPaper(
                scrolls: false,
                title: 'سارة',
                amount: '10.00',
                lines: [],
              ),
            );
            return const SizedBox();
          },
        ),
      ),
    );
    // On its own, outside the app, as it is when it's drawn.
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: SingleChildScrollView(child: picture),
      ),
    );
    await tester.pump();
    expect(find.text('تم الإنشاء بواسطة Splitr'), findsOneWidget);
    expect(find.text('Generated by Splitr'), findsNothing);
  });
}
