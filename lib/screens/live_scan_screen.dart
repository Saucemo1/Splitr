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
class LiveScanScreen extends StatefulWidget {
  const LiveScanScreen({super.key, this.scanner = const LiveReceiptScanner()});

  final LiveReceiptScanner scanner;

  @override
  State<LiveScanScreen> createState() => _LiveScanScreenState();
}

class _LiveScanScreenState extends State<LiveScanScreen> {
  final _tracker = LiveTotalTracker(
    parser: ReceiptTextParser(
      fallbackCurrency: OnDeviceScanner.localCurrency(),
    ),
  );
  StreamSubscription<LiveScanEvent>? _events;
  bool _capturing = false;

  @override
  void initState() {
    super.initState();
    _events = widget.scanner.events.listen((event) {
      if (!mounted) return;
      if (event.unavailable) {
        Navigator.of(context).pop(const LiveScanResult.cameraUnavailable());
      } else if (_tracker.add(event.lines)) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _events?.cancel();
    super.dispose();
  }

  Future<void> _capture() async {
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
    if (mounted) setState(() => _capturing = false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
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
                      onPressed: _capturing ? null : _capture,
                      icon: _capturing
                          ? const SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.camera_alt_outlined),
                      label: Text(
                        l10n.liveScanCapture,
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
