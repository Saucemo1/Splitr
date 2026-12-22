import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:split_the_check/models/bill_models.dart';
import 'package:split_the_check/services/on_device_scanner.dart';
import 'package:split_the_check/services/receipt_text_parser.dart';
import 'package:split_the_check/services/scan_failure.dart';

final jpeg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3, 4]);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('on-device scanner', () {
    const channel = MethodChannel('splitr/text_recognition');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    OnDeviceScanner scanner() => OnDeviceScanner(
      channel: channel,
      parser: ReceiptTextParser(fallbackCurrency: 'USD', random: Random(1)),
    );

    test('turns the lines Vision found into a bill', () async {
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'recognizeText');
        final sent = call.arguments as Map;
        expect(sent['image'], jpeg);
        return {
          'turn': 0,
          'lines': [
            {
              'text': 'Soup',
              'left': 0.1,
              'top': 0.1,
              'right': 0.4,
              'bottom': 0.13,
            },
            {
              'text': '6.50',
              'left': 0.8,
              'top': 0.1,
              'right': 0.95,
              'bottom': 0.13,
            },
            {
              'text': 'TOTAL',
              'left': 0.1,
              'top': 0.2,
              'right': 0.4,
              'bottom': 0.23,
            },
            {
              'text': '6.50',
              'left': 0.8,
              'top': 0.2,
              'right': 0.95,
              'bottom': 0.23,
            },
          ],
        };
      });
      final bill = await scanner().scan(jpeg);
      expect(bill.items.single.description, 'Soup');
      expect(bill.grandTotal, 6.5);
      expect(bill.source, ScanSource.onDevice);
    });

    /// What the phone answers: each row a name and its price.
    Map<String, Object> answer(List<(String, String)> rows, {int turn = 0}) => {
      'turn': turn,
      'lines': [
        for (final (i, (name, price)) in rows.indexed)
          for (final (text, left, right) in [
            (name, 0.1, 0.5),
            (price, 0.8, 0.95),
          ])
            {
              'text': text,
              'left': left,
              'top': 0.1 + i * 0.05,
              'right': right,
              'bottom': 0.13 + i * 0.05,
            },
      ],
    };

    /// Answers each way from [answers]; returns the calls made.
    List<Map<Object?, Object?>> answering(
      Map<String, Map<String, Object>?> answers,
    ) {
      final calls = <Map<Object?, Object?>>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        final sent = call.arguments as Map<Object?, Object?>;
        calls.add(sent);
        if (!answers.containsKey(sent['way'])) return answer(const []);
        return answers[sent['way']] ??
            (throw PlatformException(code: 'recognition-failed'));
      });
      return calls;
    }

    const right = [('Soup', '6.50'), ('Tea', '3.00'), ('TOTAL', '9.50')];
    const wrong = [('Soup', '3.00'), ('TOTAL', '9.50')];

    test('a photo that adds up is read once', () async {
      final calls = answering({'photo': answer(right)});
      expect((await scanner().scan(jpeg)).items, hasLength(2));
      expect(calls.map((c) => c['way']), ['photo']);
    });

    test('one that does not is read other ways until it does', () async {
      final calls = answering({
        'photo': answer(wrong, turn: 3),
        'page': answer(wrong),
        'page-arabic': null, // Fails, and is passed over.
        'photo-arabic': answer(right),
      });
      final bill = await scanner().scan(jpeg);
      expect(bill.items.map((i) => i.totalPrice), [6.5, 3]);
      expect(calls.map((c) => c['way']), OnDeviceScanner.ways.take(4));
      // The turn found first is used for the rest.
      expect(calls.map((c) => c['turn']), [0, 3, 3, 3]);
    });

    test('the enlarged part is where the text was', () async {
      final calls = answering({'photo': answer(wrong)});
      await scanner().scan(jpeg);
      final area = calls.last['area']! as List;
      expect(calls.last['way'], 'area-arabic');
      for (final (i, edge) in [0.07, 0.07, 0.98, 0.21].indexed) {
        expect(area[i], closeTo(edge, 1e-9));
      }
    });

    test('when nothing adds up, the closest reading is kept', () async {
      answering({
        'photo': answer(const [('Soup', '1.00'), ('TOTAL', '9.50')]),
        'page': answer(const [
          ('Soup', '6.50'),
          ('Tea', '2.00'),
          ('TOTAL', '9.50'),
        ]),
      });
      final bill = await scanner().scan(jpeg);
      expect(bill.items.map((i) => i.totalPrice), [6.5, 2]);
    });

    test('one item equal to the total gives way to a fuller bill', () async {
      answering({
        'photo': answer(const [('Soup', '9.50'), ('TOTAL', '9.50')]),
        'page': answer(right),
      });
      expect((await scanner().scan(jpeg)).items, hasLength(2));
    });

    test('a slow first reading leaves time for the others', () async {
      // As on a phone where the app was just installed.
      messenger.setMockMethodCallHandler(channel, (call) async {
        final way = (call.arguments as Map)['way'];
        if (way == 'photo') {
          await Future<void>.delayed(const Duration(milliseconds: 400));
        }
        return answer(way == 'page' ? right : wrong);
      });
      final hurried = OnDeviceScanner(
        channel: channel,
        parser: ReceiptTextParser(fallbackCurrency: 'USD', random: Random(1)),
        patience: const Duration(milliseconds: 300),
      );
      expect((await hurried.scan(jpeg)).items, hasLength(2));
    });

    test('a quantity one reading missed comes from another', () async {
      answering({
        'photo': answer(const [
          ('2 x Soup', '6.50'),
          ('3 x Tea', '1.00'),
          ('TOTAL', '9.50'),
        ]),
        'page': answer(right),
      });
      final bill = await scanner().scan(jpeg);
      // Tea keeps its own: the price beside "3 x" was another one.
      expect(bill.items.map((i) => (i.quantity, i.description, i.totalPrice)), [
        (2, 'Soup', 6.5),
        (1, 'Tea', 3.0),
      ]);
    });

    test('no items found is a failure with advice', () async {
      messenger.setMockMethodCallHandler(
        channel,
        (_) async => {'turn': 0, 'lines': <Object>[]},
      );
      expect(
        () => scanner().scan(jpeg),
        throwsA(
          isA<ScanFailure>().having((f) => f.reason, 'reason', 'no-items'),
        ),
      );
    });

    test('a Vision error is a failure', () async {
      messenger.setMockMethodCallHandler(
        channel,
        (_) async => throw PlatformException(code: 'recognition-failed'),
      );
      expect(
        () => scanner().scan(jpeg),
        throwsA(
          isA<ScanFailure>().having(
            (f) => f.reason,
            'reason',
            'on-device-failed',
          ),
        ),
      );
    });
  });
}
