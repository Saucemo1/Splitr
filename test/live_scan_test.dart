import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:split_the_check/screens/live_scan_screen.dart';
import 'package:split_the_check/services/live_receipt_scanner.dart';
import 'package:split_the_check/services/receipt_text_parser.dart';

/// Vision-style lines from rows of [name, price].
List<TextLine> frame(List<List<String>> rows) => [
  for (final (i, row) in rows.indexed) ...[
    TextLine(row[0], 0.05, 0.05 + i * 0.05, 0.6, 0.08 + i * 0.05),
    TextLine(row[1], 0.75, 0.05 + i * 0.05, 0.95, 0.08 + i * 0.05),
  ],
];

final whole = frame([
  ['Burger', '12.00'],
  ['Fries', '6.00'],
  ['Subtotal', '18.00'],
  ['Tax', '1.80'],
  ['Total', '19.80'],
]);

final onlyTheEnd = frame([
  ['Fries', '6.00'],
  ['Subtotal', '18.00'],
  ['Tax', '1.80'],
  ['Total', '19.80'],
]);

class FakeScanner extends LiveReceiptScanner {
  FakeScanner({this.photo});

  final controller = StreamController<LiveScanEvent>.broadcast();
  final Uint8List? photo;

  @override
  Stream<LiveScanEvent> get events => controller.stream;

  @override
  Future<Uint8List?> capture() async => photo;

  @override
  Widget preview() => const ColoredBox(color: Colors.black);
}

void main() {
  final parser = ReceiptTextParser(random: Random(1));

  group('a live reading', () {
    test('matches when the items, subtotal and total agree', () {
      final reading = LiveReading.from(parser.parse(whole));
      expect(reading.total, 19.8);
      expect(reading.itemsTotal, 18.0);
      expect(reading.matches, isTrue);
    });

    test("doesn't match when some items are out of view", () {
      final reading = LiveReading.from(parser.parse(onlyTheEnd));
      expect(reading.total, 19.8);
      expect(reading.itemsTotal, 6.0);
      expect(reading.matches, isFalse);
    });

    test('has no total when the total is out of view', () {
      final reading = LiveReading.from(
        parser.parse(
          frame([
            ['Burger', '12.00'],
            ['Fries', '6.00'],
          ]),
        ),
      );
      expect(reading.total, isNull);
      expect(reading.matches, isFalse);
    });
  });

  group('the live total', () {
    late DateTime now;
    late LiveTotalTracker tracker;

    setUp(() {
      now = DateTime(2026, 12, 20, 12);
      tracker = LiveTotalTracker(parser: parser, clock: () => now);
    });

    test('shows once two frames in a row agree', () {
      expect(tracker.add(whole), isFalse);
      expect(tracker.reading, isNull);
      expect(tracker.add(whole), isTrue);
      expect(tracker.reading?.total, 19.8);
      expect(tracker.reading?.matches, isTrue);
    });

    test('a single odd frame does not replace it', () {
      tracker
        ..add(whole)
        ..add(whole);
      final misread = frame([
        ['Total', '18.80'],
      ]);
      expect(tracker.add(misread), isFalse);
      expect(tracker.reading?.total, 19.8);
    });

    test('stays up for a moment after the total leaves the frame', () {
      tracker
        ..add(whole)
        ..add(whole);
      final noTotal = frame([
        ['Burger', '12.00'],
      ]);
      now = now.add(const Duration(seconds: 1));
      tracker.add(noTotal);
      expect(tracker.reading?.total, 19.8);

      now = now.add(const Duration(seconds: 2));
      expect(tracker.add(noTotal), isTrue);
      expect(tracker.reading, isNull);
    });
  });

  group('the viewfinder', () {
    Future<void> open(WidgetTester tester, FakeScanner scanner) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                await Navigator.of(context).push<LiveScanResult>(
                  MaterialPageRoute(
                    builder: (_) => LiveScanScreen(scanner: scanner),
                  ),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    testWidgets('asks to aim at the total, then shows it floating', (
      tester,
    ) async {
      final scanner = FakeScanner();
      await open(tester, scanner);
      expect(
        find.text("Point the camera at the receipt's total"),
        findsOneWidget,
      );

      scanner.controller
        ..add(LiveScanEvent.lines(whole))
        ..add(LiveScanEvent.lines(whole));
      await tester.pumpAndSettle();
      expect(find.text(r'Total: $19.80'), findsOneWidget);
      expect(find.text('Matches the items'), findsOneWidget);
    });

    testWidgets('says what the items in view add up to', (tester) async {
      final scanner = FakeScanner();
      await open(tester, scanner);
      scanner.controller
        ..add(LiveScanEvent.lines(onlyTheEnd))
        ..add(LiveScanEvent.lines(onlyTheEnd));
      await tester.pumpAndSettle();
      expect(find.text(r'Total: $19.80'), findsOneWidget);
      expect(find.text(r'Items add up to $6.00'), findsOneWidget);
    });

    testWidgets('Capture returns the photo', (tester) async {
      final photo = Uint8List.fromList([1, 2, 3]);
      final scanner = FakeScanner(photo: photo);
      LiveScanResult? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await Navigator.of(context).push<LiveScanResult>(
                  MaterialPageRoute(
                    builder: (_) => LiveScanScreen(scanner: scanner),
                  ),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Capture'));
      await tester.pumpAndSettle();
      expect(result?.photo, photo);
      expect(find.text('open'), findsOneWidget);
    });

    testWidgets('closes when the camera is off limits', (tester) async {
      final scanner = FakeScanner();
      await open(tester, scanner);
      scanner.controller.add(const LiveScanEvent.unavailable());
      await tester.pumpAndSettle();
      expect(find.text('open'), findsOneWidget);
    });
  });
}
