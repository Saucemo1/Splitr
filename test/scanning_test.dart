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
        expect(call.arguments, jpeg);
        return [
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
        ];
      });
      final bill = await scanner().scan(jpeg);
      expect(bill.items.single.description, 'Soup');
      expect(bill.grandTotal, 6.5);
      expect(bill.source, ScanSource.onDevice);
    });

    test('no items found is a failure with advice', () async {
      messenger.setMockMethodCallHandler(channel, (_) async => <Object>[]);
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
