import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:split_the_check/models/bill_models.dart';
import 'package:split_the_check/services/backend_scanner.dart';
import 'package:split_the_check/services/bill_json.dart';
import 'package:split_the_check/services/on_device_scanner.dart';
import 'package:split_the_check/services/receipt_text_parser.dart';
import 'package:split_the_check/services/scan_failure.dart';
import 'package:split_the_check/services/smart_scanner.dart';

import 'support/sample_bill.dart';

final jpeg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3, 4]);

Map<String, dynamic> backendResponse() => {
  'bill': {
    'items': [
      {'description': 'Beer', 'quantity': 3, 'unitPrice': 5, 'totalPrice': 15},
      {'description': 'Burger', 'quantity': 1, 'totalPrice': 10},
    ],
    'subtotal': 25,
    'discounts': <Object>[],
    'taxes': [
      {'description': 'Tax', 'amount': 2},
    ],
    'serviceCharges': <Object>[],
    'otherCharges': <Object>[],
    'grandTotal': null,
    'currency': 'EUR',
  },
  'aiCredits': 7,
  'charged': true,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('bill JSON from the backend', () {
    test('becomes a bill with ids and a worked-out total', () {
      final bill = parsedBillFromScanJson(
        backendResponse()['bill'] as Map<String, dynamic>,
        random: Random(1),
      );
      expect(bill.items.map((i) => i.description), ['Beer', 'Burger']);
      expect(bill.items.map((i) => i.id).toSet(), hasLength(2));
      expect(bill.grandTotal, 27);
      expect(bill.currency, 'EUR');
      expect(bill.source, ScanSource.ai);
    });

    test('a missing subtotal stays missing', () {
      final json = backendResponse()['bill'] as Map<String, dynamic>
        ..['subtotal'] = null;
      expect(parsedBillFromScanJson(json).subtotal, isNull);
    });
  });

  group('backend scanner', () {
    test(
      'sends the image as base64 with its type, and reads the reply',
      () async {
        late Map<String, Object> sent;
        final scanner = BackendScanner((data) async {
          sent = data;
          return backendResponse();
        });

        final bill = await scanner.scan(jpeg);

        expect(sent['image'], '/9j/4AECAwQ=');
        expect(sent['mimeType'], 'image/jpeg');
        expect(bill.items, hasLength(2));
        expect(scanner.lastStatus?.credits, 7);
        expect(scanner.lastStatus?.charged, isTrue);
      },
    );

    test('a reply without a bill is a failure', () async {
      final scanner = BackendScanner((_) async => {'nope': 1});
      expect(
        () => scanner.scan(jpeg),
        throwsA(
          isA<ScanFailure>().having((f) => f.reason, 'reason', 'bad-response'),
        ),
      );
    });

    test('backend errors keep their message and reason', () {
      final failure = scanFailureFromFunctionsError(
        code: 'resource-exhausted',
        message: "You've reached today's AI scan limit.",
        details: {'reason': 'daily-limit'},
      );
      expect(failure.reason, 'daily-limit');
      expect(failure.message, "You've reached today's AI scan limit.");
    });

    test('transport errors get a plain message', () {
      expect(
        scanFailureFromFunctionsError(code: 'unavailable').reason,
        'network',
      );
      expect(
        scanFailureFromFunctionsError(
          code: 'internal',
          message: 'boom',
        ).message,
        'Something went wrong. Please try again.',
      );
    });

    test('image types are recognised from their first bytes', () {
      Uint8List b(List<int> bytes) => Uint8List.fromList(bytes);
      expect(imageMimeType(b([0x89, 0x50, 0x4E, 0x47, 0, 0])), 'image/png');
      expect(
        imageMimeType(
          b([0x52, 0x49, 0x46, 0x46, 0, 0, 0, 0, 0x57, 0x45, 0x42, 0x50]),
        ),
        'image/webp',
      );
      expect(
        imageMimeType(b([0, 0, 0, 0x18, ...'ftypheic'.codeUnits])),
        'image/heic',
      );
      expect(imageMimeType(jpeg), 'image/jpeg');
    });
  });

  group('smart scanner', () {
    Future<ParsedBill> onDevice(Uint8List _) async =>
        sampleBill().readOnDevice();

    test('uses the AI scan when it works', () async {
      final scanner = SmartScanner(
        ai: (_) async => sampleBill(),
        onDevice: (_) => fail('should not read on the phone'),
      );
      expect((await scanner(jpeg)).source, ScanSource.ai);
    });

    test('reads on the phone, with the reason, when AI is refused', () async {
      final scanner = SmartScanner(
        ai: (_) async =>
            throw const ScanFailure('limit', reason: 'daily-limit'),
        onDevice: onDevice,
      );
      final bill = await scanner(jpeg);
      expect(bill.source, ScanSource.onDevice);
      expect(bill.scanNote, contains("today's AI scans"));
    });

    test(
      'reads on the phone, without a note, when there is no backend',
      () async {
        final bill = await SmartScanner(onDevice: onDevice)(jpeg);
        expect(bill.source, ScanSource.onDevice);
        expect(bill.scanNote, isNull);
      },
    );

    test('an unexpected AI error still falls back', () async {
      final scanner = SmartScanner(
        ai: (_) async => throw StateError('bug'),
        onDevice: onDevice,
      );
      expect((await scanner(jpeg)).source, ScanSource.onDevice);
    });

    test('when both fail, the on-device message is shown', () async {
      final scanner = SmartScanner(
        ai: (_) async => throw const ScanFailure('x', reason: 'network'),
        onDevice: (_) async =>
            throw const ScanFailure('No items found', reason: 'no-items'),
      );
      expect(
        () => scanner(jpeg),
        throwsA(
          isA<ScanFailure>().having(
            (f) => f.message,
            'message',
            'No items found',
          ),
        ),
      );
    });
  });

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
