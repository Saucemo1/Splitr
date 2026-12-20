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

/// A live camera with the receipt's total floating over it, so the user can
/// see it was read right before taking the photo. The photo is then scanned
/// as usual; the live total is only a check.
///
/// The photo takes itself, so a shaky tap on Capture doesn't blur it: at
/// once when the items in view add up to the total and the text isn't
/// moving, or after a short hold-still countdown when they don't add up.
class LiveScanScreen extends StatefulWidget {
  const LiveScanScreen({
    super.key,
    this.scanner = const LiveReceiptScanner(),
    this.clock,
  });

  final LiveReceiptScanner scanner;

  /// Supplied by tests.
  final DateTime Function()? clock;

  /// How long to hold still before the photo takes itself when the items
  /// don't add up to the total (a long receipt, or a misread).
  static const holdWhenNotMatching = Duration(milliseconds: 1600);

  @override
  State<LiveScanScreen> createState() => _LiveScanScreenState();
}

class _LiveScanScreenState extends State<LiveScanScreen> {
  late final _tracker = LiveTotalTracker(
    parser: ReceiptTextParser(
      fallbackCurrency: OnDeviceScanner.localCurrency(),
    ),
    clock: widget.clock,
  );
  StreamSubscription<LiveScanEvent>? _events;

  /// Moves the hold-still countdown on between camera reports, which stop
  /// coming while nothing in view changes.
  late final Timer _ticker;
  bool _capturing = false;
  bool _autoCaptureFailed = false; // Then only the button takes photos.

  @override
  void initState() {
    super.initState();
    _events = widget.scanner.events.listen((event) {
      if (!mounted) return;
      if (event.unavailable) {
        Navigator.of(context).pop(const LiveScanResult.cameraUnavailable());
      } else {
        _tracker.add(event.lines);
        _tick();
      }
    });
    _ticker = Timer.periodic(const Duration(milliseconds: 100), (_) => _tick());
  }

  void _tick() {
    if (!mounted) return;
    setState(() {});
    if (_holdProgress >= 1 && !_capturing && !_autoCaptureFailed) {
      _capture(auto: true);
    }
  }

  /// How far along the hold-still countdown is, from 0 to 1.
  double get _holdProgress {
    final reading = _tracker.reading;
    if (reading?.total == null || !_tracker.isStill) return 0;
    if (reading!.matches) return 1;
    final progress =
        _tracker.steadyFor.inMilliseconds /
        LiveScanScreen.holdWhenNotMatching.inMilliseconds;
    return progress.clamp(0.0, 1.0);
  }

  @override
  void dispose() {
    _events?.cancel();
    _ticker.cancel();
    super.dispose();
  }

  Future<void> _capture({bool auto = false}) async {
    setState(() => _capturing = true);
    try {
      final photo = await widget.scanner.capture();
      if (!mounted) return;
      if (photo != null) {
        HapticFeedback.mediumImpact();
        Navigator.of(context).pop(LiveScanResult.photo(photo));
        return;
      }
    } on PlatformException {
      // Stay on the camera so the user can try again.
    }
    if (auto) _autoCaptureFailed = true;
    if (mounted) setState(() => _capturing = false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final progress = _holdProgress;
    final holding = progress > 0 && !_capturing;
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
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    child: LiveTotalCard(
                      key: ValueKey(_tracker.reading?.total),
                      reading: _tracker.reading,
                    ),
                  ),
                  const Spacer(),
                  SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: FilledButton.icon(
                      onPressed: _capturing ? null : () => _capture(),
                      icon: _capturing || holding
                          ? SizedBox.square(
                              dimension: 20,
                              child: TweenAnimationBuilder<double>(
                                tween: Tween(end: _capturing ? 1 : progress),
                                duration: const Duration(milliseconds: 250),
                                builder: (context, value, _) =>
                                    CircularProgressIndicator(
                                      value: _capturing ? null : value,
                                      strokeWidth: 2.5,
                                    ),
                              ),
                            )
                          : const Icon(Icons.camera_alt_outlined),
                      label: Text(
                        holding ? l10n.liveScanHoldStill : l10n.liveScanCapture,
                        style: const TextStyle(fontSize: 17),
                      ),
                    ),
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

/// The floating card: the total read so far and whether the items agree,
/// or a hint to aim at the total.
class LiveTotalCard extends StatelessWidget {
  const LiveTotalCard({super.key, required this.reading});

  final LiveReading? reading;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    final reading = this.reading;
    final total = reading?.total;

    final Widget content;
    if (reading == null || total == null) {
      content = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.center_focus_weak, color: colors.onSurfaceVariant),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              l10n.liveScanAim,
              style: TextStyle(fontSize: 15, color: colors.onSurface),
            ),
          ),
        ],
      );
    } else {
      String money(double amount) =>
          BillProcessor.formatCurrency(amount, reading.currency);
      final (IconData icon, Color color, String note) = reading.matches
          ? (Icons.check_circle, Colors.green.shade700, l10n.liveScanMatches)
          : (
              Icons.info_outline,
              Colors.orange.shade800,
              l10n.liveScanItemsAddUp(money(reading.itemsTotal)),
            );
      content = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            l10n.liveScanTotal(money(total)),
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
      );
    }

    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        decoration: BoxDecoration(
          color: colors.surface.withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(24),
          boxShadow: const [BoxShadow(blurRadius: 12, color: Colors.black26)],
        ),
        child: content,
      ),
    );
  }
}
