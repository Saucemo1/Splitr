import 'dart:math';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../models/bill_models.dart';
import 'receipt_text_parser.dart';
import 'scan_failure.dart';

/// Reads receipts on the phone with Apple Vision (see AppDelegate.swift):
/// free, offline and private.
class OnDeviceScanner {
  OnDeviceScanner({
    MethodChannel? channel,
    ReceiptTextParser? parser,
    this.patience = const Duration(seconds: 12),
  }) : _channel = channel ?? const MethodChannel('splitr/text_recognition'),
       _parser = parser ?? ReceiptTextParser(fallbackCurrency: localCurrency());

  final MethodChannel _channel;
  final ReceiptTextParser _parser;

  /// The ways to read a photo, in the order they are tried (see
  /// ReceiptTextRecognizer in AppDelegate.swift). Straightened and enlarged
  /// comes right after the plain photo: it rescues the most receipts.
  static const ways = [
    'photo',
    'page',
    'page-arabic',
    'photo-arabic',
    'area',
    'area-arabic',
  ];

  /// No new way is started this long after the first one finished. The first
  /// is not counted: right after an install or update, the iPhone gets its
  /// text reader ready first, which took 22 seconds on an iPhone 16 Pro.
  final Duration patience;

  /// Reads the photo, and reads it again another way until the items,
  /// charges and total agree, as the live camera does from frame to frame.
  /// When no way adds up, the bill that comes closest is kept.
  Future<ParsedBill> scan(Uint8List imageBytes) async {
    final watch = Stopwatch();
    final readings = <ParsedBill>[];
    ParsedBill? best;
    var bestScore = double.negativeInfinity;
    var turn = 0;
    List<double>? area;
    for (final way in ways) {
      if (watch.elapsed > patience) break;
      if (way.startsWith('area') && area == null) continue;
      final Map<Object?, Object?> answer;
      try {
        answer = await _recognize(imageBytes, way, turn, area);
      } on ScanFailure {
        // The photo itself can't be read. A later way failing is no loss.
        if (way == ways.first) rethrow;
        continue;
      }
      final lines = ((answer['lines'] as List?) ?? const [])
          .map(TextLine.fromMap)
          .whereType<TextLine>()
          .toList();
      if (way == ways.first) {
        turn = (answer['turn'] as int?) ?? 0;
        area = _textArea(lines);
        watch.start();
      }
      if (lines.isEmpty) continue;
      final bill = _parser.parse(lines, thorough: true);
      readings.add(bill);
      final score = _score(bill);
      if (score > bestScore) (best, bestScore) = (bill, score);
      // Sums that agree only after a guess may hide prices on the wrong
      // names, so those keep the search going too.
      if (score >= ReceiptTextParser.trusted &&
          ReceiptTextParser.isSure(bill)) {
        break;
      }
    }
    if (best == null || best.items.isEmpty) {
      throw const ScanFailure(
        "Couldn't find any items on that receipt. Try a flat, well-lit "
        'photo with the prices in view.',
        reason: 'no-items',
      );
    }
    return _withQuantities(best, readings);
  }

  /// [bill], with quantities it missed taken from the other [readings] of
  /// the same photo: only from one with as many items, where the item in the
  /// same place has the same price.
  static ParsedBill _withQuantities(
    ParsedBill bill,
    List<ParsedBill> readings,
  ) {
    for (final (index, item) in bill.items.indexed) {
      if (item.quantity > 1) continue;
      for (final other in readings) {
        if (other.items.length != bill.items.length) continue;
        final same = other.items[index];
        if (same.quantity < 2 ||
            (same.totalPrice - item.totalPrice).abs() > 0.005) {
          continue;
        }
        bill.items[index] = item.copyWith(
          quantity: same.quantity,
          unitPrice: same.unitPrice,
          // The name that came without its "35.00×3".
          description: same.description,
        );
        break;
      }
    }
    return bill;
  }

  /// The parser's own score, except that one item equal to the total
  /// proves little: a reading that lost every other item says the same. It
  /// is kept only if no other way finds a bill that adds up.
  static double _score(ParsedBill bill) {
    final score = ReceiptTextParser.score(bill);
    return score >= ReceiptTextParser.trusted && bill.items.length == 1
        ? 100
        : score;
  }

  /// The part of the photo with text, with a little room around it. Null
  /// when there is too little text to go by.
  static List<double>? _textArea(List<TextLine> lines) {
    if (lines.length < 3) return null;
    const room = 0.03;
    return [
      max(0.0, lines.map((l) => l.left).reduce(min) - room),
      max(0.0, lines.map((l) => l.top).reduce(min) - room),
      min(1.0, lines.map((l) => l.right).reduce(max) + room),
      min(1.0, lines.map((l) => l.bottom).reduce(max) + room),
    ];
  }

  Future<Map<Object?, Object?>> _recognize(
    Uint8List image,
    String way,
    int turn,
    List<double>? area,
  ) async {
    try {
      return await _channel.invokeMapMethod<Object?, Object?>('recognizeText', {
            'image': image,
            'way': way,
            'turn': turn,
            'area': area,
          }) ??
          const {};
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
