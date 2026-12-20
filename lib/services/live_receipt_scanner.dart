import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/bill_models.dart';
import 'receipt_text_parser.dart';

/// The live camera viewfinder that reads a receipt as the user aims (see
/// LiveReceiptScanner in AppDelegate.swift). iOS 16 and an A12 chip or
/// later; elsewhere [isSupported] is false and the app uses the normal
/// camera.
class LiveReceiptScanner {
  const LiveReceiptScanner();

  static const _methods = MethodChannel('splitr/live_scanner');
  static const _events = EventChannel('splitr/live_scanner/events');

  Future<bool> isSupported() async {
    if (defaultTargetPlatform != TargetPlatform.iOS) return false;
    try {
      return await _methods.invokeMethod<bool>('isSupported') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// What the camera reads, a few times a second, while the viewfinder is
  /// open.
  Stream<LiveScanEvent> get events =>
      _events.receiveBroadcastStream().map((raw) {
        final map = raw is Map ? raw : const {};
        if (map['error'] != null) return const LiveScanEvent.unavailable();
        final lines = (map['lines'] as List?) ?? const [];
        return LiveScanEvent.lines(
          lines.map(TextLine.fromMap).whereType<TextLine>().toList(),
        );
      });

  /// A full-resolution JPEG of what the camera shows.
  Future<Uint8List?> capture() => _methods.invokeMethod<Uint8List>('capture');

  /// The camera itself.
  Widget preview() => const UiKitView(
    viewType: 'splitr/live_scanner_view',
    creationParamsCodec: StandardMessageCodec(),
  );
}

class LiveScanEvent {
  const LiveScanEvent.lines(this.lines) : unavailable = false;
  const LiveScanEvent.unavailable() : lines = const [], unavailable = true;

  final List<TextLine> lines;

  /// The camera is off limits (no permission, or in use elsewhere).
  final bool unavailable;
}

/// What one camera frame says about the receipt: its total and whether the
/// items in view add up to it.
class LiveReading {
  const LiveReading({
    required this.total,
    required this.itemsTotal,
    required this.matches,
    required this.currency,
  });

  factory LiveReading.from(ParsedBill bill) {
    bool near(double a, double b) => (a - b).abs() < 0.005;
    final items = bill.items.fold(0.0, (a, i) => a + i.totalPrice);
    final extras =
        [
          ...bill.taxes,
          ...bill.serviceCharges,
          ...bill.otherCharges,
        ].fold(0.0, (a, c) => a + c.amount) -
        bill.discounts.fold(0.0, (a, c) => a + c.amount);
    final total = bill.grandTotal;
    final subtotal = bill.subtotal;
    final matches =
        total != null &&
        bill.items.isNotEmpty &&
        (subtotal == null || near(items, subtotal)) &&
        near((subtotal ?? items) + extras, total);
    return LiveReading(
      total: total,
      itemsTotal: items,
      matches: matches,
      currency: bill.currency,
    );
  }

  final double? total;
  final double itemsTotal;
  final bool matches;
  final String currency;
}

/// Steadies the readings, which change from frame to frame as the camera
/// moves: a new total shows once two frames in a row agree on it, and a
/// total stays up for a moment after it leaves the frame.
class LiveTotalTracker {
  LiveTotalTracker({
    ReceiptTextParser? parser,
    DateTime Function()? clock,
    this.holdFor = const Duration(seconds: 2),
  }) : _parser = parser ?? ReceiptTextParser(),
       _clock = clock ?? DateTime.now;

  final ReceiptTextParser _parser;
  final DateTime Function() _clock;
  final Duration holdFor;

  LiveReading? _candidate;
  LiveReading? _shown;
  DateTime? _shownAt;

  /// The reading to show, or null for none yet.
  LiveReading? get reading => _shown;

  /// Takes a frame's lines; returns whether [reading] changed.
  bool add(List<TextLine> lines) {
    final before = _shown;
    final now = _clock();
    final frame = lines.isEmpty ? null : LiveReading.from(_parser.parse(lines));

    if (frame?.total == null) {
      _candidate = null;
      final shownAt = _shownAt;
      if (shownAt != null && now.difference(shownAt) > holdFor) {
        _shown = null;
        _shownAt = null;
      }
    } else if (_same(frame!, _candidate) || _same(frame, _shown)) {
      _shown = frame;
      _shownAt = now;
      _candidate = frame;
    } else {
      _candidate = frame;
    }
    return !_same(before, _shown);
  }

  static bool _same(LiveReading? a, LiveReading? b) => a == null || b == null
      ? a == b
      : a.total == b.total &&
            a.matches == b.matches &&
            a.itemsTotal == b.itemsTotal &&
            a.currency == b.currency;
}
