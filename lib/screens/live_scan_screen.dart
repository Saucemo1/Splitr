import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../models/bill_models.dart';
import '../services/bill_processor.dart';
import '../services/live_receipt_scanner.dart';
import '../services/on_device_scanner.dart';
import '../services/receipt_text_parser.dart';

/// What the viewfinder ended with: the bill read live, a photo to scan,
/// the camera being off limits, nothing to use, or nothing at all (closed).
class LiveScanResult {
  const LiveScanResult.bill(ParsedBill this.bill, {this.photo})
    : cameraUnavailable = false,
      captureFailed = false;
  const LiveScanResult.photo(Uint8List this.photo)
    : bill = null,
      cameraUnavailable = false,
      captureFailed = false;
  const LiveScanResult.cameraUnavailable()
    : bill = null,
      photo = null,
      cameraUnavailable = true,
      captureFailed = false;
  const LiveScanResult.captureFailed()
    : bill = null,
      photo = null,
      cameraUnavailable = false,
      captureFailed = true;

  /// The bill read from the camera's live text.
  final ParsedBill? bill;

  /// With [bill], a picture of the receipt to keep with it, when the camera
  /// took one. Alone, a photo for the usual scan, when the live text wasn't
  /// enough.
  final Uint8List? photo;
  final bool cameraUnavailable;

  /// Neither a reading nor a photo could be had.
  final bool captureFailed;
}

/// What the viewfinder tells the user, if anything.
enum LiveScanHint { aim, fitWholeReceipt, holdSteady }

/// A live camera that reads the receipt as the user aims and builds the bill
/// from what it reads; the user only aims.
///
/// It finishes by itself the moment everything matches: the items add up to
/// the subtotal, and the subtotal with the charges to the total, with the
/// phone still. That reading, checked by the receipt's own sums, becomes
/// the bill: no photo is needed.
///
/// While the sums don't match it keeps reading, and after a few seconds
/// asks to fit the whole receipt in the frame. Only as a last resort, still
/// with no match after [lastResortAfter], does it try a photo for the usual
/// scan, and failing that it uses its best reading (the list's own check
/// then shows the difference).
///
/// It says nothing unless something keeps it from finishing: then it asks
/// to aim at the total, to fit the whole receipt, or, when the gyroscope
/// shows shaking, to hold the phone steady.
class LiveScanScreen extends StatefulWidget {
  const LiveScanScreen({
    super.key,
    this.scanner = const LiveReceiptScanner(),
    this.clock,
  });

  final LiveReceiptScanner scanner;

  /// Supplied by tests.
  final DateTime Function()? clock;

  /// With no match by then, and the phone still for [lastResortStill], it
  /// takes what it can get.
  static const lastResortAfter = Duration(seconds: 8);
  static const lastResortStill = Duration(seconds: 2);

  /// How long to wait for the camera to take a photo.
  static const captureTimeout = Duration(seconds: 4);

  /// How long a match waits for its picture before closing without one.
  static const matchPhotoTimeout = Duration(milliseconds: 1500);

  /// How long before a hint shows.
  static const hintAfter = Duration(seconds: 3);

  /// Turning slower than this (radians a second) is still; a steady hand
  /// trembles at about 0.05–0.15.
  static const stillBelow = 0.3;

  /// Turning faster than this most of the time is shaking.
  static const shakingAbove = 0.6;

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

  /// The last 2 seconds of gyroscope readings.
  final _conditions = <(DateTime, ScanConditions)>[];
  DateTime? _stillSince;
  bool _tryingPhoto = false;

  /// Set once the screen starts closing, so it stops acting.
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _openedAt;
    _events = widget.scanner.events.listen((event) {
      if (!mounted || _closing) return;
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

  /// How long the gyroscope (where there is one) has read still.
  Duration get _gyroStillFor {
    final since = _stillSince;
    if (_conditions.isEmpty) return const Duration(days: 1);
    return since == null ? Duration.zero : _now().difference(since);
  }

  /// Whether the phone is still: the text isn't moving, and the gyroscope
  /// agrees.
  bool get _still => _tracker.isStill && _gyroStillFor > Duration.zero;

  /// What the screen shows, to redraw only when it changes.
  Object? _shown;

  void _close([LiveScanResult? result]) {
    if (_closing) return; // Only once: a second pop closes the app's screen.
    _closing = true;
    _ticker.cancel();
    if (result?.bill != null || result?.photo != null) {
      HapticFeedback.mediumImpact();
    }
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
    if (_tryingPhoto) return;

    // Everything matches: the checked reading is the bill.
    final match = _tracker.lastMatch?.bill;
    if ((reading?.matches ?? false) && _still && match != null) {
      _finish(match);
      return;
    }

    // The last resort: no match for a while, the phone held still.
    final held =
        _tracker.textSteadyFor >= LiveScanScreen.lastResortStill &&
        _gyroStillFor >= LiveScanScreen.lastResortStill;
    if (_now().difference(_openedAt) >= LiveScanScreen.lastResortAfter &&
        held) {
      _lastResort();
    }
  }

  /// Closes with the matched bill and, if the camera takes one in time, a
  /// picture of the receipt to show with it. The bill never waits on it.
  Future<void> _finish(ParsedBill match) async {
    _tryingPhoto = true;
    Uint8List? photo;
    try {
      photo = await widget.scanner.capture().timeout(
        LiveScanScreen.matchPhotoTimeout,
      );
    } on PlatformException catch (error) {
      debugPrint('Live scan: picture failed: ${error.code} ${error.message}');
    } on TimeoutException {
      debugPrint('Live scan: picture timed out');
    } catch (error) {
      // Anything else still closes the screen, rather than leave it
      // waiting on a camera that has stopped.
      debugPrint('Live scan: picture failed: $error');
    }
    if (!mounted || _closing) return;
    _close(LiveScanResult.bill(match, photo: photo));
  }

  /// Tries a photo for the usual scan; failing that, the best reading.
  Future<void> _lastResort() async {
    _tryingPhoto = true;
    Uint8List? photo;
    try {
      photo = await widget.scanner.capture().timeout(
        LiveScanScreen.captureTimeout,
      );
    } on PlatformException catch (error) {
      debugPrint('Live scan: photo failed: ${error.code} ${error.message}');
    } on TimeoutException {
      debugPrint('Live scan: photo timed out');
    } catch (error) {
      // Anything else still closes the screen, rather than leave it
      // waiting on a camera that has stopped.
      debugPrint('Live scan: photo failed: $error');
    }
    if (!mounted || _closing) return; // Closed while it was tried.
    if (photo != null) return _close(LiveScanResult.photo(photo));
    final best = (_tracker.lastWithTotal ?? _tracker.lastWithItems)?.bill;
    _close(
      best != null && best.items.isNotEmpty
          ? LiveScanResult.bill(best)
          : const LiveScanResult.captureFailed(),
    );
  }

  /// What to tell the user: nothing while things are going well.
  LiveScanHint? get _hint {
    final now = _now();
    if (now.difference(_openedAt) < LiveScanScreen.hintAfter) return null;
    final reading = _tracker.reading;

    final recent = [
      for (final (at, c) in _conditions)
        if (now.difference(at) <= const Duration(milliseconds: 1500)) c,
    ];
    final shaking = recent
        .where((c) => c.motion > LiveScanScreen.shakingAbove)
        .length;
    if (recent.length >= 3 && shaking * 2 >= recent.length) {
      return LiveScanHint.holdSteady;
    }
    if (reading?.total == null) return LiveScanHint.aim;
    return reading!.matches ? null : LiveScanHint.fitWholeReceipt;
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
      LiveScanHint.fitWholeReceipt => (
        Icons.fit_screen_outlined,
        l10n.liveScanFitWhole,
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
