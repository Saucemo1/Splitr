import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../services/bill_processor.dart';
import '../services/live_receipt_scanner.dart';
import '../services/on_device_scanner.dart';
import '../services/receipt_text_parser.dart';

/// What the viewfinder ended with: a photo, the camera being off limits, or
/// nothing (closed).
class LiveScanResult {
  const LiveScanResult.photo(Uint8List this.photo) : cameraUnavailable = false;
  const LiveScanResult.cameraUnavailable()
    : photo = null,
      cameraUnavailable = true;

  final Uint8List? photo;
  final bool cameraUnavailable;
}

/// What the viewfinder tells the user, if anything.
enum LiveScanHint { aim, tooDark, tooBright, holdSteady }

/// A live camera that takes the receipt photo by itself; the user only
/// aims. The total floats over the camera as soon as it's read, so the user
/// can see it was read right.
///
/// The photo is taken the moment the items in view add up to the total and
/// the phone isn't moving, or after the phone has been still for a moment
/// when they don't add up (a long receipt, or a misread). The photo is then
/// scanned as usual.
///
/// It says nothing unless something keeps the photo from being taken: then
/// it asks to aim at the total, to hold the phone steady, or for better
/// light, from the gyroscope and the camera's exposure.
class LiveScanScreen extends StatefulWidget {
  const LiveScanScreen({
    super.key,
    this.scanner = const LiveReceiptScanner(),
    this.clock,
  });

  final LiveReceiptScanner scanner;

  /// Supplied by tests.
  final DateTime Function()? clock;

  /// How long the phone must be still when the items don't add up.
  static const holdWhenNotMatching = Duration(milliseconds: 1600);

  /// When no total can be read live (an odd layout, faded print), the
  /// photo is taken anyway this long after opening, once the receipt has
  /// been still for [fallbackStill]; the full scan then reads it.
  static const fallbackAfter = Duration(seconds: 5);
  static const fallbackStill = Duration(seconds: 2);

  /// How long without a photo before a hint shows.
  static const hintAfter = Duration(seconds: 3);

  /// Turning slower than this (radians a second) is still enough for a
  /// sharp photo; a steady hand trembles at about 0.05–0.15.
  static const stillBelow = 0.3;

  /// Turning faster than this most of the time is shaking.
  static const shakingAbove = 0.6;

  /// Exposure values (ISO 100) outside which the light is the likely
  /// problem: under 3 is darker than a dim restaurant (about 20 lux), over
  /// 14 is direct sunlight with glare.
  static const darkBelow = 3.0;
  static const brightAbove = 14.0;

  @override
  State<LiveScanScreen> createState() => _LiveScanScreenState();
}

class _LiveScanScreenState extends State<LiveScanScreen> {
  late final DateTime Function() _now = widget.clock ?? DateTime.now;
  late final _tracker = LiveTotalTracker(
    parser: ReceiptTextParser(
      fallbackCurrency: OnDeviceScanner.localCurrency(),
    ),
    clock: _now,
  );
  late final DateTime _openedAt = _now();
  StreamSubscription<LiveScanEvent>? _events;

  /// Moves things on between camera reports, which stop coming while
  /// nothing in view changes.
  late final Timer _ticker;

  /// The last 2 seconds of gyroscope and light readings.
  final _conditions = <(DateTime, ScanConditions)>[];
  DateTime? _stillSince;
  bool _capturing = false;

  /// Set once the screen starts closing, so it stops acting.
  bool _closing = false;
  int _failures = 0;
  DateTime? _retryAfter;

  @override
  void initState() {
    super.initState();
    _openedAt;
    _events = widget.scanner.events.listen((event) {
      if (!mounted) return;
      if (_closing) return;
      if (event.unavailable) {
        _close(const LiveScanResult.cameraUnavailable());
        return;
      }
      final lines = event.lines;
      final conditions = event.conditions;
      if (lines != null) _tracker.add(lines);
      if (conditions != null) _addConditions(conditions);
      _tick();
    });
    _ticker = Timer.periodic(const Duration(milliseconds: 100), (_) => _tick());
  }

  @override
  void dispose() {
    _events?.cancel();
    _ticker.cancel();
    super.dispose();
  }

  void _addConditions(ScanConditions conditions) {
    final now = _now();
    _conditions
      ..add((now, conditions))
      ..removeWhere((c) => now.difference(c.$1) > const Duration(seconds: 2));
    if (conditions.motion < LiveScanScreen.stillBelow) {
      _stillSince ??= now;
    } else {
      _stillSince = null;
    }
  }

  /// Whether the phone is still: the text isn't moving, and the gyroscope
  /// (where there is one) agrees.
  bool get _still =>
      _tracker.isStill && (_conditions.isEmpty || _stillSince != null);

  Duration get _stillFor {
    final text = _tracker.steadyFor;
    final since = _stillSince;
    if (_conditions.isEmpty || since == null) return text;
    final gyro = _now().difference(since);
    return gyro < text ? gyro : text;
  }

  Duration get _gyroStillFor {
    final since = _stillSince;
    if (_conditions.isEmpty) return const Duration(days: 1);
    return since == null ? Duration.zero : _now().difference(since);
  }

  bool get _ready {
    final reading = _tracker.reading;
    if (reading?.total != null && _still) {
      return reading!.matches ||
          _stillFor >= LiveScanScreen.holdWhenNotMatching;
    }
    return _now().difference(_openedAt) >= LiveScanScreen.fallbackAfter &&
        _tracker.textSteadyFor >= LiveScanScreen.fallbackStill &&
        _gyroStillFor >= LiveScanScreen.fallbackStill;
  }

  /// What the screen shows, to redraw only when it changes.
  Object? _shown;

  void _close([LiveScanResult? result]) {
    if (_closing) return; // Only once: a second pop closes the app's screen.
    _closing = true;
    _ticker.cancel();
    Navigator.of(context).pop(result);
  }

  void _tick() {
    if (!mounted || _closing) return;
    final reading = _tracker.reading;
    final shown = (
      reading?.total,
      reading?.matches,
      reading?.itemsTotal,
      reading?.currency,
      _hint,
    );
    if (shown != _shown) {
      _shown = shown;
      setState(() {});
    }
    final retryAfter = _retryAfter;
    if (_ready &&
        !_capturing &&
        (retryAfter == null || _now().isAfter(retryAfter))) {
      _capture();
    }
  }

  Future<void> _capture() async {
    _capturing = true;
    try {
      final photo = await widget.scanner.capture();
      if (!mounted || _closing) return; // Closed while it was taken.
      if (photo != null) {
        HapticFeedback.mediumImpact();
        _close(LiveScanResult.photo(photo));
        return;
      }
    } on PlatformException {
      // Tried again below.
    }
    if (!mounted || _closing) return;
    _capturing = false;
    if (++_failures >= 3) {
      _close();
    } else {
      _retryAfter = _now().add(const Duration(seconds: 1));
    }
  }

  /// What to tell the user: nothing while things are going well.
  LiveScanHint? get _hint {
    final now = _now();
    if (now.difference(_openedAt) < LiveScanScreen.hintAfter) return null;
    final noTotal = _tracker.reading?.total == null;

    final recent = [
      for (final (at, c) in _conditions)
        if (now.difference(at) <= const Duration(milliseconds: 1500)) c,
    ];
    final lights = [for (final c in recent) c.light].whereType<double>();
    if (noTotal && lights.length >= 3) {
      if (lights.every((l) => l < LiveScanScreen.darkBelow)) {
        return LiveScanHint.tooDark;
      }
      if (lights.every((l) => l > LiveScanScreen.brightAbove)) {
        return LiveScanHint.tooBright;
      }
    }

    final shaking = recent
        .where((c) => c.motion > LiveScanScreen.shakingAbove)
        .length;
    if (recent.length >= 3 && shaking * 2 >= recent.length) {
      return LiveScanHint.holdSteady;
    }
    return noTotal ? LiveScanHint.aim : null;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final reading = _tracker.reading;
    final hint = _hint;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          widget.scanner.preview(),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Row(
                    children: [
                      IconButton.filledTonal(
                        tooltip: l10n.liveScanClose,
                        onPressed: _closing ? null : _close,
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    child: reading?.total != null
                        ? LiveTotalCard(
                            key: ValueKey(reading!.total),
                            reading: reading,
                          )
                        : const SizedBox.shrink(),
                  ),
                  const Spacer(),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 250),
                    child: hint == null
                        ? const SizedBox.shrink()
                        : _HintBanner(key: ValueKey(hint), hint: hint),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HintBanner extends StatelessWidget {
  const _HintBanner({super.key, required this.hint});

  final LiveScanHint hint;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final (IconData icon, String text) = switch (hint) {
      LiveScanHint.aim => (Icons.center_focus_weak, l10n.liveScanAim),
      LiveScanHint.tooDark => (Icons.wb_twilight, l10n.liveScanTooDark),
      LiveScanHint.tooBright => (
        Icons.wb_sunny_outlined,
        l10n.liveScanTooBright,
      ),
      LiveScanHint.holdSteady => (
        Icons.back_hand_outlined,
        l10n.liveScanHoldSteady,
      ),
    };
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.white),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                text,
                style: const TextStyle(fontSize: 16, color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The floating card: the total read so far and whether the items agree.
class LiveTotalCard extends StatelessWidget {
  const LiveTotalCard({super.key, required this.reading});

  final LiveReading reading;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    String money(double amount) =>
        BillProcessor.formatCurrency(amount, reading.currency);
    final (IconData icon, Color color, String note) = reading.matches
        ? (Icons.check_circle, Colors.green.shade700, l10n.liveScanMatches)
        : (
            Icons.info_outline,
            Colors.orange.shade800,
            l10n.liveScanItemsAddUp(money(reading.itemsTotal)),
          );

    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        decoration: BoxDecoration(
          color: colors.surface.withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(24),
          boxShadow: const [BoxShadow(blurRadius: 12, color: Colors.black26)],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.liveScanTotal(money(reading.total!)),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w600,
                color: colors.onSurface,
              ),
            ),
            if (reading.matches || reading.itemsTotal > 0) ...[
              const SizedBox(height: 6),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 18, color: color),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      note,
                      style: TextStyle(fontSize: 14, color: color),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
