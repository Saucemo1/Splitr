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
  Stream<LiveScanEvent> get events => _events.receiveBroadcastStream().map((
    raw,
  ) {
    final map = raw is Map ? raw : const {};
    if (map['error'] != null) return const LiveScanEvent.unavailable();
    final conditions = map['conditions'];
    if (conditions is Map) {
      return LiveScanEvent.conditions(
        ScanConditions(motion: (conditions['motion'] as num?)?.toDouble() ?? 0),
      );
    }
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
  const LiveScanEvent.lines(List<TextLine> this.lines)
    : conditions = null,
      unavailable = false;
  const LiveScanEvent.conditions(ScanConditions this.conditions)
    : lines = null,
      unavailable = false;
  const LiveScanEvent.unavailable()
    : lines = null,
      conditions = null,
      unavailable = true;

  /// The text in view, when it changed.
  final List<TextLine>? lines;

  /// How the phone is held, four times a second.
  final ScanConditions? conditions;

  /// The camera is off limits (no permission, or in use elsewhere).
  final bool unavailable;
}

/// From the gyroscope (see ScanConditions in AppDelegate.swift).
class ScanConditions {
  const ScanConditions({required this.motion});

  /// The fastest the phone turned in the last quarter second, in radians a
  /// second.
  final double motion;
}

/// What one camera frame says about the receipt: its total and whether the
/// items in view add up to it.
class LiveReading {
  const LiveReading({
    required this.total,
    required this.itemsTotal,
    required this.matches,
    required this.currency,
    this.bill,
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
    // Some receipts round each line, so their items miss the printed
    // subtotal by a few cents (1134.08 against 1134.22 on nine lines).
    // Two cents a line is allowed; a missed item is more than that.
    final rounding = 0.02 * bill.items.length + 0.005;
    final matches =
        total != null &&
        bill.items.isNotEmpty &&
        (subtotal == null || (items - subtotal).abs() <= rounding) &&
        near((subtotal ?? items) + extras, total);
    return LiveReading(
      total: total,
      itemsTotal: items,
      matches: matches,
      currency: bill.currency,
      bill: bill,
    );
  }

  final double? total;
  final double itemsTotal;
  final bool matches;
  final String currency;

  /// The whole bill read from the frame: items, quantities, prices,
  /// charges and total.
  final ParsedBill? bill;
}

/// Steadies the readings, which change from frame to frame as the camera
/// moves: a new total shows once two frames in a row agree on it, and a
/// total stays up for a moment after it leaves the frame.
///
/// Also tells how long the phone has been held still on the total
/// ([steadyFor]), from how far the text moves between frames, so the photo
/// can be taken by itself before a shaky hand blurs it.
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
  List<TextLine> _previous = const [];
  DateTime? _steadySince;
  DateTime? _textStillSince;
  DateTime? _lastFrameAt;
  bool _lastOnTotal = false;
  bool _lastHadText = false;

  /// The camera only reports when what it sees changes: this long with no
  /// report means nothing in view is moving.
  static const quietFor = Duration(milliseconds: 400);

  /// When the camera went quiet, if it has been quiet for [quietFor].
  DateTime? get _quietSince {
    final last = _lastFrameAt;
    if (last == null || _clock().difference(last) < quietFor) return null;
    return last;
  }

  /// The reading to show, or null for none yet.
  LiveReading? get reading => _shown;

  /// The latest frame whose items, subtotal and total all agree.
  LiveReading? get lastMatch => _lastMatch;
  LiveReading? _lastMatch;

  /// The latest frame with a total, matching or not.
  LiveReading? get lastWithTotal => _lastWithTotal;
  LiveReading? _lastWithTotal;

  /// The latest frame with any items.
  LiveReading? get lastWithItems => _lastWithItems;
  LiveReading? _lastWithItems;

  /// Whether the total is in view and the text has stopped moving: the
  /// last frames showed it still, or the camera has gone quiet since.
  bool get isStill =>
      _steadySince != null || (_lastOnTotal && _quietSince != null);

  /// How long the total has been in view with the text still.
  Duration get steadyFor =>
      _since(_steadySince ?? (_lastOnTotal ? _quietSince : null));

  /// How long a receipt (some lines of text) has been in view without
  /// moving, total or not.
  Duration get textSteadyFor =>
      _since(_textStillSince ?? (_lastHadText ? _quietSince : null));

  Duration _since(DateTime? since) =>
      since == null ? Duration.zero : _clock().difference(since);

  /// How far the text may move between frames, as a share of the view,
  /// for the phone to count as still.
  static const stillWithin = 0.012;

  /// Takes a frame's lines; returns whether [reading] changed.
  bool add(List<TextLine> lines) {
    final before = _shown;
    final now = _clock();
    final frame = lines.isEmpty ? null : LiveReading.from(_parser.parse(lines));
    if (frame != null) {
      if (frame.matches) _lastMatch = frame;
      if (frame.total != null) _lastWithTotal = frame;
      if (frame.bill?.items.isNotEmpty ?? false) _lastWithItems = frame;
    }
    final still = _isStill(_previous, lines);
    _previous = lines;
    _lastFrameAt = now;
    _lastHadText = lines.length >= 5;
    if (still && lines.length >= 5) {
      _textStillSince ??= now;
    } else {
      _textStillSince = null;
    }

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
    // The items in view can come and go as the camera refocuses; only the
    // total has to stay the same.
    final onTotal = frame?.total != null && frame!.total == _shown?.total;
    _lastOnTotal = onTotal;
    if (onTotal && still) {
      _steadySince ??= now;
    } else {
      _steadySince = null;
    }
    return !_same(before, _shown);
  }

  /// Whether the text that shows in both frames stayed put.
  static bool _isStill(List<TextLine> before, List<TextLine> after) {
    final centres = <String, (double, double)>{};
    final repeated = <String>{};
    for (final line in before) {
      final key = line.text.trim();
      if (!centres.containsKey(key)) {
        centres[key] = ((line.left + line.right) / 2, line.centerY);
      } else {
        repeated.add(key);
      }
    }
    var compared = 0;
    var moved = 0.0;
    for (final line in after) {
      final key = line.text.trim();
      final was = centres[key];
      if (was == null || repeated.contains(key)) continue;
      final dx = ((line.left + line.right) / 2 - was.$1).abs();
      final dy = (line.centerY - was.$2).abs();
      moved += dx > dy ? dx : dy;
      compared++;
    }
    return compared >= 3 && moved / compared <= stillWithin;
  }

  static bool _same(LiveReading? a, LiveReading? b) => a == null || b == null
      ? a == b
      : a.total == b.total &&
            a.matches == b.matches &&
            a.itemsTotal == b.itemsTotal &&
            a.currency == b.currency;
}
