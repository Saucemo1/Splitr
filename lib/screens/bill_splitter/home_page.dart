import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../controllers/bill_split_controller.dart';
import '../../l10n/l10n.dart';
import '../../theme/fruits.dart';
import '../../ui/paper.dart';
import '../../ui/press_fade.dart';
import '../../ui/splitr_logo.dart';
import 'language_button.dart';
import 'privacy_button.dart';
import 'receipt_photo.dart';
import 'update_line.dart';

/// The first screen: a blank receipt feeds out of the printer, and the ways
/// to start a bill are its lines. While a photo is read, it's on the paper
/// instead.
class HomePage extends StatelessWidget {
  const HomePage({
    super.key,
    required this.controller,
    required this.onScan,
    required this.onFromPhotos,
    required this.onTypeIn,
    this.onUpdate,
    this.notice,
  });

  final BillSplitController controller;
  final VoidCallback onScan;
  final VoidCallback onFromPhotos;
  final VoidCallback onTypeIn;

  /// Opens the App Store. Null when there is no newer version.
  final VoidCallback? onUpdate;

  /// An error to show above the paper.
  final Widget? notice;

  @override
  Widget build(BuildContext context) {
    final reading = controller.uploadState == UploadState.loading;
    final notice = this.notice;
    return SafeArea(
      child: LayoutBuilder(
        builder: (context, size) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: size.maxHeight),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  children: [
                    const SizedBox(height: 14),
                    const Stack(
                      alignment: Alignment.center,
                      children: [
                        SizedBox(
                          width: double.infinity,
                          child: Center(child: SplitrLogo(height: 60)),
                        ),
                        // On the right in Arabic too.
                        Positioned(right: 6, child: LanguageButton()),
                      ],
                    ),
                    const SizedBox(height: 18),
                    if (notice != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: notice,
                      ),
                    Stack(
                      children: [
                        // The paper starts inside the slot, and what hasn't
                        // come out yet stays hidden.
                        Padding(
                          padding: const EdgeInsets.fromLTRB(
                            34,
                            PrinterSlot.height / 2,
                            34,
                            0,
                          ),
                          child: ClipRect(
                            child: PrintOut(
                              job: reading ? 'reading' : 'start',
                              duration: const Duration(milliseconds: 900),
                              child: ReceiptPaper(
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    22,
                                    40,
                                    22,
                                    26,
                                  ),
                                  child: reading
                                      ? _Reading(controller: controller)
                                      : _Start(
                                          onScan: onScan,
                                          onFromPhotos: onFromPhotos,
                                          onTypeIn: onTypeIn,
                                          onUpdate: onUpdate,
                                        ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const Positioned(
                          left: 18,
                          right: 18,
                          top: 0,
                          child: PrinterSlot(),
                        ),
                      ],
                    ),
                  ],
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: PrivacyButton(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.title, this.subtitle);

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text(
        title,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.headlineMedium,
      ),
      const SizedBox(height: 4),
      Text(
        subtitle,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 15,
          height: 1.35,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      const SizedBox(height: 20),
    ],
  );
}

class _Start extends StatelessWidget {
  const _Start({
    required this.onScan,
    required this.onFromPhotos,
    required this.onTypeIn,
    required this.onUpdate,
  });

  final VoidCallback onScan;
  final VoidCallback onFromPhotos;
  final VoidCallback onTypeIn;
  final VoidCallback? onUpdate;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Heading(l10n.homeTitle, l10n.homeHint),
        ExcludeSemantics(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              spacing: 9,
              children: [
                for (final fruit in Fruit.values.take(5))
                  CircleAvatar(
                    radius: 19,
                    backgroundColor: fruit.color,
                    child: FruitIcon(
                      fruit,
                      size: 23,
                      color: Colors.white,
                      detail: fruit.color,
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        _ScanButton(onTap: onScan),
        const SizedBox(height: 6),
        _LineButton(l10n.fromPhotos, onTap: onFromPhotos),
        const DashedRule(),
        _LineButton(l10n.typeItIn, onTap: onTypeIn),
        const DashedRule(),
        if (onUpdate case final onUpdate?) UpdateLine(onTap: onUpdate),
      ],
    );
  }
}

/// The main way in, large, with a receipt in a viewfinder.
class _ScanButton extends StatelessWidget {
  const _ScanButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.primary,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          HapticFeedback.lightImpact();
          onTap();
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 40, 16, 32),
          child: Column(
            children: [
              const SizedBox.square(
                dimension: 88,
                child: CustomPaint(
                  painter: _CornerBrackets(),
                  child: Center(child: _MiniReceipt()),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                context.l10n.scanReceipt,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: colors.onPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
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

/// A little torn-off receipt with a few lines on it.
class _MiniReceipt extends StatelessWidget {
  const _MiniReceipt();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    Widget line(double width) => Container(
      width: width,
      height: 4,
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: colors.primary,
        borderRadius: BorderRadius.circular(2),
      ),
    );
    return SizedBox(
      width: 40,
      height: 56,
      child: ReceiptPaper(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 10, 8, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [line(24), line(24), line(14)],
          ),
        ),
      ),
    );
  }
}

/// A line of the receipt that is a button: its name, dots, an arrow.
class _LineButton extends StatelessWidget {
  const _LineButton(this.label, {required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: PressFade(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 18),
        child: Row(
          spacing: 10,
          children: [
            // As wide as its words, so the arrow is always at the edge.
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width * 0.5,
              ),
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const Expanded(
              child: SizedBox(
                height: 8,
                child: CustomPaint(
                  painter: DashPainter(leaderColor, dash: 2, gap: 3, width: 2),
                ),
              ),
            ),
            Icon(
              Icons.arrow_forward, // Mirrors itself in Arabic.
              size: 20,
              color: Theme.of(context).colorScheme.primary,
            ),
          ],
        ),
      ),
    ),
  );
}

class _Reading extends StatelessWidget {
  const _Reading({required this.controller});

  final BillSplitController controller;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      _Heading(context.l10n.readingTitle, context.l10n.readingHint),
      _ReadingPhoto(
        file: controller.imageFile,
        onCancel: controller.cancelScanning,
      ),
    ],
  );
}

/// The photo being read, large, under a slow sweep of colour.
class _ReadingPhoto extends StatefulWidget {
  const _ReadingPhoto({required this.file, required this.onCancel});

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
          height: 300,
          width: double.infinity,
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(18),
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
                  cacheWidth: decodeWidth(
                    context,
                    MediaQuery.sizeOf(context).width,
                  ),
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
