import '../../l10n/l10n.dart';

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../controllers/bill_split_controller.dart';
import '../../models/bill_models.dart';
import '../../services/bill_processor.dart';

/// Step 1: scan the receipt (the main way in), pick a photo, or type it in.
/// While a photo is read it stays large under a scanning sweep; once there's
/// a bill, a short summary takes the options' place.
class AddBillSection extends StatelessWidget {
  const AddBillSection({
    super.key,
    required this.controller,
    required this.onPickImage,
    required this.onTypeIn,
  });

  final BillSplitController controller;
  final ValueChanged<ImageSource> onPickImage;
  final VoidCallback onTypeIn;

  /// How many of the four steps (bill, people, assign, split) are reached.
  int get _stepsReached {
    final hasBill = controller.parsedBill != null;
    // Everything is shared until claimed, so a bill is split as soon as
    // there's someone to split it with; the last step is sending it.
    final hasPeople = hasBill && controller.people.length >= 2;
    final shared =
        hasPeople && controller.remainingToAssign == 0 && controller.hasShared;
    return 1 + (hasBill ? 1 : 0) + (hasPeople ? 1 : 0) + (shared ? 1 : 0);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    final state = controller.uploadState;
    final hasBill = state == UploadState.ready && controller.parsedBill != null;
    final reading = state == UploadState.loading;

    final title = hasBill
        ? l10n.yourReceipt
        : reading
        ? l10n.readingTitle
        : l10n.splitABill;
    final subtitle = reading
        ? l10n.readingHint
        : hasBill
        ? null
        : l10n.scanPrompt;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _StepProgress(reached: _stepsReached, total: 4),
        const SizedBox(height: 22),
        Text(title, style: Theme.of(context).textTheme.headlineMedium),
        if (subtitle != null) ...[
          const SizedBox(height: 6),
          Text(
            subtitle,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: colors.onSurfaceVariant, height: 1.4),
          ),
        ],
        const SizedBox(height: 18),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          switchInCurve: Curves.easeOut,
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: SizeTransition(
              sizeFactor: animation,
              alignment: const Alignment(0, -1),
              child: child,
            ),
          ),
          child: hasBill
              ? _ReceiptSummary(
                  key: const ValueKey('ready'),
                  controller: controller,
                  onScanAgain: () => onPickImage(ImageSource.camera),
                  onFromPhotos: () => onPickImage(ImageSource.gallery),
                )
              : reading
              ? _ReadingPhoto(
                  key: const ValueKey('reading'),
                  file: controller.imageFile,
                  onCancel: controller.cancelScanning,
                )
              : _StartOptions(
                  key: const ValueKey('start'),
                  onScan: () => onPickImage(ImageSource.camera),
                  onFromPhotos: () => onPickImage(ImageSource.gallery),
                  onTypeIn: onTypeIn,
                ),
        ),
      ],
    );
  }
}

/// A thin bar of four segments, the reached ones filled.
class _StepProgress extends StatelessWidget {
  const _StepProgress({required this.reached, required this.total});

  final int reached;
  final int total;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      label: context.l10n.stepProgress(reached, total),
      child: ExcludeSemantics(
        child: Row(
          children: [
            for (var i = 0; i < total; i++) ...[
              if (i > 0) const SizedBox(width: 5),
              Expanded(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  height: 4,
                  decoration: BoxDecoration(
                    color: i < reached ? colors.primary : colors.outline,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StartOptions extends StatelessWidget {
  const _StartOptions({
    super.key,
    required this.onScan,
    required this.onFromPhotos,
    required this.onTypeIn,
  });

  final VoidCallback onScan;
  final VoidCallback onFromPhotos;
  final VoidCallback onTypeIn;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      children: [
        _ScanCard(onTap: onScan),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _OptionTile(
                icon: Icons.photo_outlined,
                label: l10n.fromPhotos,
                onTap: onFromPhotos,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _OptionTile(
                icon: Icons.edit_outlined,
                label: l10n.typeItIn,
                onTap: onTypeIn,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// The main way in: a viewfinder with a receipt in it, swept by a line of
/// light a couple of times when it appears, then still.
class _ScanCard extends StatefulWidget {
  const _ScanCard({required this.onTap});

  final VoidCallback onTap;

  @override
  State<_ScanCard> createState() => _ScanCardState();
}

class _ScanCardState extends State<_ScanCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _sweep =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1400),
      )..addStatusListener((status) {
        // Redraw once it stops, to hide the line; starting is already drawn.
        if (!status.isAnimating && mounted) setState(() {});
      });

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _sweep.value = 0.5;
    } else if (!_sweep.isAnimating && _sweep.value == 0) {
      _sweep.repeat(reverse: true, count: 2);
    }
  }

  @override
  void dispose() {
    _sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    return Semantics(
      button: true,
      label: l10n.scanReceipt,
      hint: l10n.scanReceiptHint,
      excludeSemantics: true,
      child: Material(
        color: colors.primary,
        borderRadius: BorderRadius.circular(28),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            HapticFeedback.lightImpact();
            widget.onTap();
          },
          splashColor: Colors.white24,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
            child: Column(
              children: [
                SizedBox(
                  height: 120,
                  width: double.infinity,
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.13),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        const Positioned.fill(
                          child: Padding(
                            padding: EdgeInsets.all(12),
                            child: CustomPaint(painter: _CornerBrackets()),
                          ),
                        ),
                        const _MiniReceipt(),
                        AnimatedBuilder(
                          animation: _sweep,
                          builder: (context, _) => Positioned(
                            top:
                                20 +
                                76 * Curves.easeInOut.transform(_sweep.value),
                            left: 22,
                            right: 22,
                            // Gone when it rests at the top.
                            child: Opacity(
                              opacity: _sweep.isAnimating
                                  ? (_sweep.value * 8).clamp(0.0, 1.0)
                                  : 0,
                              child: Container(
                                height: 2,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(1),
                                  boxShadow: const [
                                    BoxShadow(
                                      color: Colors.white70,
                                      blurRadius: 8,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.scanReceipt,
                            style: TextStyle(
                              color: colors.onPrimary,
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            l10n.scanReceiptHint,
                            style: TextStyle(
                              color: colors.onPrimary.withValues(alpha: 0.85),
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: colors.onPrimary,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.arrow_forward, // Mirrors itself in Arabic.
                        color: colors.primary,
                        size: 22,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The four corners of a viewfinder.
class _CornerBrackets extends CustomPainter {
  const _CornerBrackets();

  @override
  void paint(Canvas canvas, Size size) {
    const arm = 22.0;
    const r = 8.0;
    final paint = Paint()
      ..color = Colors.white
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final w = size.width;
    final h = size.height;
    final path = Path()
      // Top left
      ..moveTo(0, arm)
      ..lineTo(0, r)
      ..arcToPoint(const Offset(r, 0), radius: const Radius.circular(r))
      ..lineTo(arm, 0)
      // Top right
      ..moveTo(w - arm, 0)
      ..lineTo(w - r, 0)
      ..arcToPoint(Offset(w, r), radius: const Radius.circular(r))
      ..lineTo(w, arm)
      // Bottom right
      ..moveTo(w, h - arm)
      ..lineTo(w, h - r)
      ..arcToPoint(Offset(w - r, h), radius: const Radius.circular(r))
      ..lineTo(w - arm, h)
      // Bottom left
      ..moveTo(arm, h)
      ..lineTo(r, h)
      ..arcToPoint(Offset(0, h - r), radius: const Radius.circular(r))
      ..lineTo(0, h - arm);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_CornerBrackets oldDelegate) => false;
}

/// A little paper receipt: a few lines and a total.
class _MiniReceipt extends StatelessWidget {
  const _MiniReceipt();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    Widget line(double width, {Color? color}) => Container(
      width: width,
      height: 4,
      margin: const EdgeInsets.only(bottom: 5),
      decoration: BoxDecoration(
        color: color ?? colors.primaryContainer,
        borderRadius: BorderRadius.circular(2),
      ),
    );
    return Container(
      width: 66,
      height: 84,
      padding: const EdgeInsets.fromLTRB(9, 10, 9, 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          line(48),
          line(38),
          line(48),
          line(30),
          const Spacer(),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: line(26, color: colors.primary),
          ),
        ],
      ),
    );
  }
}

class _OptionTile extends StatelessWidget {
  const _OptionTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: colors.outline),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, size: 19, color: colors.primary),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The photo being read, large, under a slow sweep of colour.
class _ReadingPhoto extends StatefulWidget {
  const _ReadingPhoto({super.key, required this.file, required this.onCancel});

  final File? file;
  final VoidCallback onCancel;

  @override
  State<_ReadingPhoto> createState() => _ReadingPhotoState();
}

class _ReadingPhotoState extends State<_ReadingPhoto>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shimmer = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  )..repeat();

  @override
  void dispose() {
    _shimmer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final file = widget.file;
    final still = MediaQuery.disableAnimationsOf(context);
    return Column(
      children: [
        Container(
          height: 320,
          width: double.infinity,
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: colors.outline),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (file != null)
                Image.file(
                  file,
                  fit: BoxFit.cover,
                  alignment: Alignment.topCenter,
                )
              else
                Icon(
                  Icons.receipt_long_outlined,
                  size: 48,
                  color: colors.onSurfaceVariant,
                ),
              if (!still)
                AnimatedBuilder(
                  animation: _shimmer,
                  builder: (context, _) {
                    final t = _shimmer.value * 1.6 - 0.3;
                    return DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            colors.primary.withValues(alpha: 0),
                            colors.primary.withValues(alpha: 0.28),
                            colors.primary.withValues(alpha: 0),
                          ],
                          stops: [
                            (t - 0.15).clamp(0.0, 1.0),
                            t.clamp(0.0, 1.0),
                            (t + 0.02).clamp(0.0, 1.0),
                          ],
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            FadeTransition(
              opacity: still
                  ? const AlwaysStoppedAnimation(1)
                  : Tween<double>(begin: 1, end: 0.3).animate(
                      CurvedAnimation(
                        parent: _shimmer,
                        curve: const _PingPong(),
                      ),
                    ),
              child: Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: colors.primary,
                  shape: BoxShape.circle,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                context.l10n.readingReceipt,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
            ),
            TextButton(
              onPressed: widget.onCancel,
              style: TextButton.styleFrom(foregroundColor: colors.error),
              child: Text(context.l10n.cancel),
            ),
          ],
        ),
      ],
    );
  }
}

/// Goes 0 → 1 → 0 over one cycle, so a repeating controller pulses.
class _PingPong extends Curve {
  const _PingPong();

  @override
  double transformInternal(double t) => t < 0.5 ? t * 2 : (1 - t) * 2;
}

/// Once there's a bill: the photo (or a typed-in mark), how many items and
/// the total, with ways to start again from another receipt.
class _ReceiptSummary extends StatelessWidget {
  const _ReceiptSummary({
    super.key,
    required this.controller,
    required this.onScanAgain,
    required this.onFromPhotos,
  });

  final BillSplitController controller;
  final VoidCallback onScanAgain;
  final VoidCallback onFromPhotos;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    final bill = controller.parsedBill!;
    final file = controller.imageFile;
    final count = controller.effectiveItems.length;
    final total = controller.effectiveTotals.grandTotal;
    final manual = bill.source == ScanSource.manual;

    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: colors.outline),
      ),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(16),
                ),
                clipBehavior: Clip.antiAlias,
                child: file != null
                    ? Semantics(
                        button: true,
                        label: l10n.viewReceiptPhoto,
                        excludeSemantics: true,
                        child: GestureDetector(
                          key: const ValueKey('receipt-photo'),
                          onTap: () => showReceiptPhoto(context, file),
                          child: Hero(
                            tag: _receiptPhotoTag,
                            child: Image.file(
                              file,
                              fit: BoxFit.cover,
                              alignment: Alignment.topCenter,
                            ),
                          ),
                        ),
                      )
                    : Icon(
                        manual
                            ? Icons.edit_note
                            : Icons.document_scanner_outlined,
                        color: colors.primary,
                      ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.receiptItemCount(count),
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      manual ? l10n.typedIn : l10n.scanned,
                      style: TextStyle(color: colors.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              Text(
                BillProcessor.formatCurrency(total, bill.currency),
                style: TextStyle(
                  color: colors.primary,
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Divider(color: colors.outline, height: 1),
          Row(
            children: [
              Expanded(
                child: TextButton.icon(
                  onPressed: onScanAgain,
                  icon: const Icon(Icons.document_scanner_outlined, size: 18),
                  label: Text(l10n.scanAgain),
                ),
              ),
              Expanded(
                child: TextButton.icon(
                  onPressed: onFromPhotos,
                  icon: const Icon(Icons.photo_outlined, size: 18),
                  label: Text(l10n.fromPhotos),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

const _receiptPhotoTag = 'receipt-photo';

/// Opens the receipt photo full screen: pinch or double-tap to zoom, drag
/// to move around, and close with the button or by swiping down.
Future<void> showReceiptPhoto(BuildContext context, File file) {
  HapticFeedback.selectionClick();
  return Navigator.of(context).push(
    PageRouteBuilder<void>(
      opaque: false,
      barrierColor: Colors.black,
      transitionDuration: const Duration(milliseconds: 250),
      reverseTransitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (context, animation, _) => FadeTransition(
        opacity: animation,
        child: _ReceiptPhotoViewer(file: file),
      ),
    ),
  );
}

class _ReceiptPhotoViewer extends StatefulWidget {
  const _ReceiptPhotoViewer({required this.file});

  final File file;

  @override
  State<_ReceiptPhotoViewer> createState() => _ReceiptPhotoViewerState();
}

class _ReceiptPhotoViewerState extends State<_ReceiptPhotoViewer>
    with SingleTickerProviderStateMixin {
  final _zoom = TransformationController();
  late final AnimationController _zoomAnimation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  )..addListener(() => _zoom.value = _zoomTween!.evaluate(_zoomAnimation));
  Matrix4Tween? _zoomTween;
  TapDownDetails? _doubleTapAt;
  double _dragDown = 0;

  bool get _zoomedIn => _zoom.value.getMaxScaleOnAxis() > 1.01;

  void _toggleZoom() {
    final end = Matrix4.identity();
    if (!_zoomedIn) {
      final at = _doubleTapAt?.localPosition ?? Offset.zero;
      const scale = 2.5;
      end
        ..translateByDouble(-at.dx * (scale - 1), -at.dy * (scale - 1), 0, 1)
        ..scaleByDouble(scale, scale, 1, 1);
    }
    _zoomTween = Matrix4Tween(begin: _zoom.value, end: end);
    _zoomAnimation.forward(from: 0);
  }

  @override
  void dispose() {
    _zoomAnimation.dispose();
    _zoom.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fade = (1 - _dragDown / 400).clamp(0.3, 1.0);
    return Scaffold(
      backgroundColor: Colors.black.withValues(alpha: fade),
      body: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              onDoubleTapDown: (d) => _doubleTapAt = d,
              onDoubleTap: _toggleZoom,
              // Swipe down to close, only while not zoomed in.
              onVerticalDragUpdate: _zoomedIn
                  ? null
                  : (d) => setState(
                      () => _dragDown = (_dragDown + d.delta.dy).clamp(
                        0,
                        double.infinity,
                      ),
                    ),
              onVerticalDragEnd: _zoomedIn
                  ? null
                  : (d) {
                      if (_dragDown > 120 ||
                          d.velocity.pixelsPerSecond.dy > 700) {
                        Navigator.of(context).pop();
                      } else {
                        setState(() => _dragDown = 0);
                      }
                    },
              child: Transform.translate(
                offset: Offset(0, _dragDown),
                child: InteractiveViewer(
                  transformationController: _zoom,
                  minScale: 1,
                  maxScale: 6,
                  onInteractionEnd: (_) => setState(() {}),
                  child: Center(
                    child: Hero(
                      tag: _receiptPhotoTag,
                      child: Image.file(widget.file, fit: BoxFit.contain),
                    ),
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Align(
              alignment: AlignmentDirectional.topEnd,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: IconButton.filled(
                  tooltip: context.l10n.liveScanClose,
                  onPressed: () => Navigator.of(context).pop(),
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.white24,
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.close),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
