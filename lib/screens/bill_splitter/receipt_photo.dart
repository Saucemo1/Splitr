import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/l10n.dart';
import '../../ui/press_fade.dart';

/// The receipt's photo, small; a tap shows it full screen.
class ReceiptThumbnail extends StatelessWidget {
  const ReceiptThumbnail(this.file, {super.key});

  final File file;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: context.l10n.viewReceiptPhoto,
    excludeSemantics: true,
    child: PressFade(
      key: const ValueKey('receipt-photo'),
      onTap: () => showReceiptPhoto(context, file),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SizedBox.square(
          dimension: 44,
          child: Hero(
            tag: _receiptPhotoTag,
            child: Image.file(
              file,
              fit: BoxFit.cover,
              alignment: Alignment.topCenter,
              cacheWidth: decodeWidth(context, 44),
            ),
          ),
        ),
      ),
    ),
  );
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

/// Decodes a full-size photo only as wide as it is shown, so a 12 MP
/// receipt doesn't hold 48 MB of memory for a thumbnail.
int decodeWidth(BuildContext context, double width) =>
    (width * MediaQuery.devicePixelRatioOf(context)).ceil();
