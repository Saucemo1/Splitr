import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:split_the_check/controllers/bill_split_controller.dart';
import 'package:split_the_check/screens/bill_splitter_screen.dart';
import 'package:split_the_check/screens/live_scan_screen.dart';
import 'package:split_the_check/services/live_receipt_scanner.dart';
import 'package:split_the_check/services/receipt_text_parser.dart';

/// Vision-style lines from rows of [name, price], moved by [dx], [dy] as
/// when the phone moves.
List<TextLine> frame(List<List<String>> rows, {double dx = 0, double dy = 0}) =>
    [
      for (final (i, row) in rows.indexed) ...[
        TextLine(
          row[0],
          0.05 + dx,
          0.05 + i * 0.05 + dy,
          0.6 + dx,
          0.08 + i * 0.05 + dy,
        ),
        TextLine(
          row[1],
          0.75 + dx,
          0.05 + i * 0.05 + dy,
          0.95 + dx,
          0.08 + i * 0.05 + dy,
        ),
      ],
    ];

const wholeRows = [
  ['Burger', '12.00'],
  ['Fries', '6.00'],
  ['Subtotal', '18.00'],
  ['Tax', '1.80'],
  ['Total', '19.80'],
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

/// Each capture takes the next answer: a photo, [fails] (an error), or
/// [hangs] (never answers); after the last, the last again.
class FakeScanner extends LiveReceiptScanner {
  FakeScanner({List<Object> answers = const ['photo']})
    : _answers = answers; // ignore: prefer_initializing_formals

  static const fails = 'fails';
  static const hangs = 'hangs';
  static const later = 'later';

  /// An error that isn't the plugin's own.
  static const breaks = 'breaks';

  /// Answers a [later] capture.
  final pending = Completer<Uint8List?>();

  final controller = StreamController<LiveScanEvent>.broadcast();
  final List<Object> _answers;
  int captures = 0;

  @override
  Stream<LiveScanEvent> get events => controller.stream;

  @override
  Future<Uint8List?> capture() {
    final answer =
        _answers[captures < _answers.length ? captures : _answers.length - 1];
    captures++;
    if (answer == fails) {
      return Future.error(PlatformException(code: 'capture-failed'));
    }
    if (answer == breaks) return Future.error(StateError('camera stopped'));
    if (answer == hangs) return Completer<Uint8List?>().future;
    if (answer == later) return pending.future;
    return Future.value(Uint8List.fromList([7]));
  }

  @override
  Future<bool> isSupported() async => true;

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

  group('holding still', () {
    late DateTime now;
    late LiveTotalTracker tracker;

    setUp(() {
      now = DateTime(2026, 12, 20, 12);
      tracker = LiveTotalTracker(parser: parser, clock: () => now);
    });

    void step(List<TextLine> lines) {
      now = now.add(const Duration(milliseconds: 250));
      tracker.add(lines);
    }

    test('counts up while the text stays put on the total', () {
      for (var i = 0; i < 5; i++) {
        step(whole);
      }
      expect(tracker.steadyFor, const Duration(milliseconds: 750));
    });

    test('starts again when the phone moves', () {
      for (var i = 0; i < 4; i++) {
        step(whole);
      }
      step(frame(wholeRows, dy: 0.05));
      expect(tracker.steadyFor, Duration.zero);
      step(frame(wholeRows, dy: 0.05));
      step(frame(wholeRows, dy: 0.05));
      expect(tracker.steadyFor, const Duration(milliseconds: 250));
    });

    test('a slight tremor still counts as still', () {
      for (var i = 0; i < 5; i++) {
        step(frame(wholeRows, dx: i.isEven ? 0 : 0.005));
      }
      expect(tracker.steadyFor, const Duration(milliseconds: 750));
    });

    test('counts a camera that went quiet as still, even after a move', () {
      step(whole);
      step(whole);
      step(frame(wholeRows, dy: 0.03)); // Settling: the last report moved.
      expect(tracker.isStill, isFalse);
      now = now.add(const Duration(milliseconds: 300));
      expect(tracker.isStill, isFalse); // Too soon to tell.
      now = now.add(const Duration(milliseconds: 200));
      expect(tracker.isStill, isTrue); // No report since: nothing moved.
      expect(tracker.steadyFor, const Duration(milliseconds: 500));
    });

    test('is zero with no total in view', () {
      final items = frame([
        ['Burger', '12.00'],
        ['Fries', '6.00'],
        ['Cola', '3.00'],
      ]);
      for (var i = 0; i < 5; i++) {
        step(items);
      }
      expect(tracker.steadyFor, Duration.zero);
    });
  });

  group('the viewfinder', () {
    late DateTime now;
    late FakeScanner scanner;
    late LiveScanResult? Function() result;
    late bool Function() closed;

    Future<void> open(WidgetTester tester, {List<Object>? answers}) async {
      now = DateTime(2026, 12, 20, 12);
      scanner = FakeScanner(answers: answers ?? const ['photo']);
      LiveScanResult? got;
      var done = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () async {
                    got = await Navigator.of(context).push<LiveScanResult>(
                      MaterialPageRoute(
                        builder: (_) =>
                            LiveScanScreen(scanner: scanner, clock: () => now),
                      ),
                    );
                    done = true;
                  },
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      result = () => got;
      closed = () => done;
    }

    /// Moves the clock on, sending a frame and conditions every 250 ms.
    Future<void> run(
      WidgetTester tester,
      Duration duration, {
      List<TextLine>? Function(int i)? lines,
      ScanConditions Function(int i)? conditions,
    }) async {
      for (var i = 0; i * 250 < duration.inMilliseconds; i++) {
        now = now.add(const Duration(milliseconds: 250));
        final l = lines?.call(i);
        final c = conditions?.call(i);
        if (l != null) scanner.controller.add(LiveScanEvent.lines(l));
        if (c != null) scanner.controller.add(LiveScanEvent.conditions(c));
        await tester.pump(const Duration(milliseconds: 250));
      }
    }

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    const calm = ScanConditions(motion: 0.05);

    Future<void> frames(WidgetTester tester, int count) async {
      for (var i = 0; i < count; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    final noItems = frame([
      ['Thank', 'you'],
      ['Come', 'again'],
      ['Visit', 'us'],
    ]);

    final noTotal = frame([
      ['Burger', '12.00'],
      ['Fries', '6.00'],
      ['Cola', '3.00'],
    ]);

    testWidgets('has no button to press', (tester) async {
      await open(tester);
      expect(find.byType(FilledButton), findsNothing);
      expect(find.byType(ElevatedButton), findsNothing);
      expect(find.byIcon(Icons.close), findsOneWidget); // Only to leave.
    });

    testWidgets('says nothing at first, then asks to aim at the receipt', (
      tester,
    ) async {
      await open(tester);
      await run(tester, const Duration(seconds: 2), conditions: (_) => calm);
      expect(find.text("Point the camera at the receipt"), findsNothing);
      await run(
        tester,
        const Duration(milliseconds: 1500),
        conditions: (_) => calm,
      );
      expect(find.text("Point the camera at the receipt"), findsOneWidget);
    });

    testWidgets('when everything matches, builds the bill from what it read', (
      tester,
    ) async {
      await open(tester);
      await run(
        tester,
        const Duration(milliseconds: 250),
        lines: (_) => whole,
        conditions: (_) => calm,
      );
      expect(closed(), isFalse); // One frame isn't enough to trust.
      await run(
        tester,
        const Duration(milliseconds: 250),
        lines: (_) => whole,
        conditions: (_) => calm,
      );
      await settle(tester);
      final bill = result()?.bill;
      expect(bill?.items.map((i) => i.description), ['Burger', 'Fries']);
      expect(bill?.items.map((i) => i.totalPrice), [12.0, 6.0]);
      expect(bill?.subtotal, 18.0);
      expect(bill?.taxes.single.amount, 1.8);
      expect(bill?.grandTotal, 19.8);
      // One picture of the receipt to keep with the bill.
      expect(scanner.captures, 1);
      expect(result()?.photo, [7]);
    });

    testWidgets('a match closes without its picture if the camera stalls', (
      tester,
    ) async {
      await open(tester, answers: [FakeScanner.hangs]);
      await run(
        tester,
        const Duration(milliseconds: 500),
        lines: (_) => whole,
        conditions: (_) => calm,
      );
      expect(closed(), isFalse);
      await tester.pump(LiveScanScreen.matchPhotoTimeout);
      await settle(tester);
      expect(result()?.bill?.grandTotal, 19.8);
      expect(result()?.photo, isNull);
    });

    testWidgets('keeps quantities and unit prices from what it read', (
      tester,
    ) async {
      final withQuantity = frame([
        ['2 x Beer', '10.00'],
        ['Chips', '4.00'],
        ['Subtotal', '14.00'],
        ['Total', '14.00'],
      ]);
      await open(tester);
      await run(
        tester,
        const Duration(milliseconds: 500),
        lines: (_) => withQuantity,
        conditions: (_) => calm,
      );
      await settle(tester);
      final beer = result()?.bill?.items.first;
      expect(beer?.description, 'Beer');
      expect(beer?.quantity, 2);
      expect(beer?.unitPrice, 5.0);
    });

    testWidgets("while the sums don't match, it keeps reading and asks to "
        'fit the whole receipt', (tester) async {
      await open(tester);
      await run(
        tester,
        const Duration(seconds: 2),
        lines: (_) => onlyTheEnd,
        conditions: (_) => calm,
      );
      expect(find.text('Total: 19.80'), findsOneWidget);
      expect(find.text('Items add up to 6.00'), findsOneWidget);
      expect(find.text('Fit the whole receipt in the frame'), findsNothing);
      await run(tester, const Duration(seconds: 2), conditions: (_) => calm);
      expect(find.text('Fit the whole receipt in the frame'), findsOneWidget);
      expect(closed(), isFalse);

      // The whole receipt comes into view: it matches and finishes.
      await run(
        tester,
        const Duration(milliseconds: 500),
        lines: (_) => whole,
        conditions: (_) => calm,
      );
      await settle(tester);
      expect(result()?.bill?.grandTotal, 19.8);
      expect(result()?.bill?.items, hasLength(2));
    });

    testWidgets('waits while the gyroscope says the phone is turning', (
      tester,
    ) async {
      await open(tester);
      await run(
        tester,
        const Duration(seconds: 2),
        lines: (_) => whole,
        conditions: (_) => const ScanConditions(motion: 0.45),
      );
      expect(closed(), isFalse);
      expect(find.text('Hold the phone steady'), findsNothing);
    });

    testWidgets('asks to hold steady only after shaking for a while', (
      tester,
    ) async {
      await open(tester);
      const shaking = ScanConditions(motion: 1.2);
      await run(
        tester,
        const Duration(seconds: 2),
        lines: (i) => frame(wholeRows, dy: i.isEven ? 0 : 0.04),
        conditions: (_) => shaking,
      );
      expect(find.text('Hold the phone steady'), findsNothing);
      await run(
        tester,
        const Duration(seconds: 2),
        lines: (i) => frame(wholeRows, dy: i.isEven ? 0 : 0.04),
        conditions: (_) => shaking,
      );
      expect(find.text('Hold the phone steady'), findsOneWidget);
      expect(closed(), isFalse);

      await run(
        tester,
        const Duration(seconds: 1),
        lines: (_) => whole,
        conditions: (_) => calm,
      );
      await settle(tester);
      expect(result()?.bill?.grandTotal, 19.8);
    });

    testWidgets('finishes when the camera goes quiet after a last move', (
      tester,
    ) async {
      await open(tester);
      await run(
        tester,
        const Duration(milliseconds: 500),
        lines: (_) => whole,
        conditions: (_) => const ScanConditions(motion: 0.8),
      );
      expect(closed(), isFalse); // Still moving.
      await run(
        tester,
        const Duration(milliseconds: 250),
        lines: (_) => frame(wholeRows, dy: 0.03),
        conditions: (_) => calm,
      );
      await run(tester, const Duration(seconds: 1), conditions: (_) => calm);
      await settle(tester);
      expect(result()?.bill?.grandTotal, 19.8);
    });

    testWidgets('never gives up while the sums do not match', (tester) async {
      await open(tester);
      // Half a minute of a receipt with an item out of view, held still.
      await run(
        tester,
        const Duration(seconds: 30),
        lines: (_) => onlyTheEnd,
        conditions: (_) => calm,
      );
      expect(scanner.captures, 0);
      expect(closed(), isFalse);
      expect(find.text('Fit the whole receipt in the frame'), findsOneWidget);
      // Then the whole receipt comes into view: it finishes.
      await run(
        tester,
        const Duration(milliseconds: 750),
        lines: (_) => whole,
        conditions: (_) => calm,
      );
      await settle(tester);
      expect(result()?.bill?.grandTotal, 19.8);
    });

    testWidgets('never settles for items without a total', (tester) async {
      await open(tester);
      await run(
        tester,
        const Duration(seconds: 20),
        lines: (_) => noTotal,
        conditions: (_) => calm,
      );
      expect(closed(), isFalse);
      expect(scanner.captures, 0);
    });

    testWidgets('no photo of a view without prices', (tester) async {
      await open(tester);
      await run(
        tester,
        const Duration(seconds: 12),
        lines: (_) => noItems,
        conditions: (_) => calm,
      );
      expect(scanner.captures, 0);
      expect(closed(), isFalse);
    });

    testWidgets('sweeps the view while it takes the picture', (tester) async {
      await open(tester, answers: const [FakeScanner.later]);
      expect(find.byKey(const ValueKey('reading-sweep')), findsNothing);
      await run(
        tester,
        const Duration(milliseconds: 500),
        lines: (_) => whole,
        conditions: (_) => calm,
      );
      expect(find.byKey(const ValueKey('reading-sweep')), findsOneWidget);
      expect(find.text('Reading the receipt…'), findsOneWidget);
      scanner.pending.complete(Uint8List.fromList([7]));
      await settle(tester);
      expect(result()?.photo, [7]);
    });

    testWidgets('a picture error still closes with the bill', (tester) async {
      await open(tester, answers: const [FakeScanner.breaks]);
      await run(
        tester,
        const Duration(milliseconds: 500),
        lines: (_) => whole,
        conditions: (_) => calm,
      );
      await settle(tester);
      expect(closed(), isTrue);
      expect(result()?.bill?.grandTotal, 19.8);
      expect(result()?.photo, isNull);
    });

    testWidgets('motion reports keep the total up', (tester) async {
      await open(tester);
      await run(
        tester,
        const Duration(milliseconds: 500),
        lines: (_) => onlyTheEnd,
      );
      await run(tester, const Duration(seconds: 1), conditions: (_) => calm);
      expect(find.text('Total: 19.80'), findsOneWidget);
    });

    testWidgets('closing while a photo is taken closes only the camera', (
      tester,
    ) async {
      await open(tester, answers: const [FakeScanner.later]);
      await run(
        tester,
        const Duration(milliseconds: 500),
        lines: (_) => whole,
        conditions: (_) => calm,
      );
      expect(scanner.captures, 1);
      await tester.tap(find.byIcon(Icons.close));
      await frames(tester, 2); // Mid-way through closing...
      scanner.pending.complete(Uint8List.fromList([7])); // ...the photo.
      await frames(tester, 20);
      expect(find.text('open'), findsOneWidget); // The screen behind stays.
      expect(result(), isNull);
    });

    testWidgets('closing as the photo lands closes only the camera', (
      tester,
    ) async {
      await open(tester, answers: const [FakeScanner.later]);
      await run(
        tester,
        const Duration(milliseconds: 500),
        lines: (_) => whole,
        conditions: (_) => calm,
      );
      scanner.pending.complete(Uint8List.fromList([7]));
      await frames(tester, 2); // The camera starts closing...
      await tester.tap(find.byIcon(Icons.close), warnIfMissed: false);
      await frames(tester, 20);
      expect(find.text('open'), findsOneWidget);
      expect(result()?.photo, [7]);
    });

    testWidgets('closes when the camera is off limits', (tester) async {
      await open(tester);
      scanner.controller.add(const LiveScanEvent.unavailable());
      await settle(tester);
      expect(closed(), isTrue);
      expect(result()?.cameraUnavailable, isTrue);
    });
  });

  testWidgets('Camera in the app: a matching receipt comes back as the bill', (
    tester,
  ) async {
    final scanner = FakeScanner();
    final controller = BillSplitController(
      scanner: (_) async => throw StateError('no photo scan expected'),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: BillSplitterScreen(controller: controller, liveScanner: scanner),
      ),
    );
    await tester.pumpAndSettle(); // The paper comes out.
    await tester.tap(find.text('Scan receipt'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(LiveScanScreen), findsOneWidget);

    scanner.controller.add(LiveScanEvent.lines(whole));
    await tester.pump(const Duration(milliseconds: 250));
    scanner.controller.add(LiveScanEvent.lines(whole));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(find.byType(LiveScanScreen), findsNothing);
    expect(controller.parsedBill?.grandTotal, 19.8);
    expect(controller.parsedBill?.items, hasLength(2));
    expect(controller.error, isNull);
    // Straight to the items, with nobody to set up first.
    expect(find.text('Tap + to add who had it'), findsOneWidget);
    expect(controller.people, isEmpty);

    // From the bill, the camera asks first.
    controller.addPerson('Sam');
    final first = controller.parsedBill;
    Future<void> openCamera(String answer) async {
      await tester.tap(find.byTooltip('Scan receipt'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(answer));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await tester.pumpAndSettle();
    await openCamera('Keep this bill');
    expect(find.byType(LiveScanScreen), findsNothing);

    // Closing the camera leaves the bill as it was.
    await openCamera('Start over');
    expect(find.byType(LiveScanScreen), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(controller.parsedBill, same(first));
    expect(controller.people.single.name, 'Sam');

    // A new receipt replaces the bill and its people.
    await openCamera('Start over');
    for (var i = 0; i < 12; i++) {
      if (i < 2) scanner.controller.add(LiveScanEvent.lines(whole));
      await tester.pump(Duration(milliseconds: i == 0 ? 250 : 100));
    }
    expect(find.byType(LiveScanScreen), findsNothing);
    expect(controller.parsedBill, isNot(same(first)));
    expect(controller.parsedBill?.items, hasLength(2));
    expect(controller.people, isEmpty);
  });
}
