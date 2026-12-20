import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../models/bill_models.dart';
import 'receipt_text_parser.dart';
import 'scan_failure.dart';

/// Reads receipts on the phone with Apple Vision (see AppDelegate.swift):
/// free, offline and private, but less accurate than the AI scan.
class OnDeviceScanner {
  OnDeviceScanner({MethodChannel? channel, ReceiptTextParser? parser})
    : _channel = channel ?? const MethodChannel('splitr/text_recognition'),
      _parser = parser ?? ReceiptTextParser(fallbackCurrency: localCurrency());

  final MethodChannel _channel;
  final ReceiptTextParser _parser;

  Future<ParsedBill> scan(Uint8List imageBytes) async {
    final List<Object?> raw;
    try {
      raw =
          await _channel.invokeListMethod<Object?>(
            'recognizeText',
            imageBytes,
          ) ??
          const [];
    } on MissingPluginException {
      throw const ScanFailure(
        "Scanning on the phone isn't available on this device.",
        reason: 'unsupported',
      );
    } on PlatformException {
      throw const ScanFailure(
        "Couldn't read that receipt. Try a sharper, well-lit photo.",
        reason: 'on-device-failed',
      );
    }

    final lines = raw.map(TextLine.fromMap).whereType<TextLine>().toList();
    final bill = _parser.parse(lines);
    if (bill.items.isEmpty) {
      throw const ScanFailure(
        "Couldn't find any items on that receipt. Try a flat, well-lit "
        'photo with the prices in view.',
        reason: 'no-items',
      );
    }
    return bill;
  }

  /// The currency of the phone's region, for receipts that show none.
  static String localCurrency() {
    try {
      final locale = PlatformDispatcher.instance.locale.toLanguageTag();
      final name = NumberFormat.simpleCurrency(
        locale: locale.replaceAll('-', '_'),
      ).currencyName;
      return name == null || name.isEmpty ? 'USD' : name;
    } catch (_) {
      return 'USD';
    }
  }
}
