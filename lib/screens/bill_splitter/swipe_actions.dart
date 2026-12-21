import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// An item card that slides toward the start of the line (left in English,
/// right in Arabic) to show Edit and Delete side by side at its end, like
/// Mail. It stops once both show: pulling further gives a little and springs
/// back. The buttons stay open until one is tapped, the card is tapped, the
/// list scrolls or another item opens.
///
/// The reveal is liquid: a drop pulls out of the card's edge, swells, and
/// splits into the two buttons. Just before they settle the necks between
/// them snap and they sharpen into plain card-style pills, so at rest the
/// card and both buttons stand apart. Delete is always the outer button,
/// Edit the one beside the card.
class SwipeActions extends StatefulWidget {
  const SwipeActions({
    super.key,
    required this.editLabel,
    required this.deleteLabel,
    required this.onEdit,
    required this.onDelete,
    required this.child,
    this.cardColor,
  });

  final String editLabel;
  final String deleteLabel;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final Widget child;

  /// The card's fill, for the part of the liquid that comes out of it.
  final Color? cardColor;

  static const radius = 28.0;
  static const pillWidth = 64.0;
  static const gap = 6.0;

  /// How far the card slides to show both buttons: a gap, Delete, a gap,
  /// Edit, and a gap to the card.
  static const openWidth = 2 * pillWidth + 3 * gap;

  /// The most the card gives past [openWidth], however far it's pulled.
  static const maxGive = 18.0;

  /// The one item that's open, so opening another closes it.
  static final ValueNotifier<Object?> _open = ValueNotifier(null);

  @override
  State<SwipeActions> createState() => _SwipeActionsState();
}

class _SwipeActionsState extends State<SwipeActions>
    with SingleTickerProviderStateMixin {
  late final AnimationController _reveal = AnimationController.unbounded(
    vsync: this,
  )..addListener(_changed);

  /// How far the finger has pulled, before the stiff stop is applied.
  double _pulled = 0;
  bool _wasOpen = false;
  ValueListenable<bool>? _scrolling;

  static const _spring = SpringDescription(
    mass: 1,
    stiffness: 260,
    damping: 18,
  );

  @override
  void initState() {
    super.initState();
    SwipeActions._open.addListener(_otherOpened);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scrolling?.removeListener(_scrolled);
    _scrolling = Scrollable.maybeOf(context)?.position.isScrollingNotifier;
    _scrolling?.addListener(_scrolled);
  }

  @override
  void dispose() {
    SwipeActions._open.removeListener(_otherOpened);
    if (SwipeActions._open.value == this) SwipeActions._open.value = null;
    _scrolling?.removeListener(_scrolled);
    _reveal.dispose();
    super.dispose();
  }

  void _changed() {
    // One tick on reaching open, not one per wobble as it settles.
    final value = _reveal.value;
    if (!_wasOpen && value >= SwipeActions.openWidth - 0.5) {
      HapticFeedback.selectionClick();
      _wasOpen = true;
    } else if (_wasOpen && value < SwipeActions.openWidth - 24) {
      _wasOpen = false;
    }
  }

  void _otherOpened() {
    if (SwipeActions._open.value != this && _reveal.value > 0) close();
  }

  void _scrolled() {
    if (_scrolling?.value == true && _reveal.value > 0) close();
  }

  void close() => _settle(0);

  /// Holds the card at [reveal], as if a finger were there.
  @visibleForTesting
  void debugSetReveal(double reveal) {
    _reveal.stop();
    _pulled = reveal;
    _reveal.value = reveal;
  }

  void _settle(double to, [double velocity = 0]) {
    _pulled = to;
    _reveal.animateWith(SpringSimulation(_spring, _reveal.value, to, velocity));
    if (to > 0) {
      SwipeActions._open.value = this;
    } else if (SwipeActions._open.value == this) {
      SwipeActions._open.value = null;
    }
  }

  /// +1 when sliding toward the line's start is a drag to the right.
  double get _toStart =>
      Directionality.of(context) == TextDirection.rtl ? 1 : -1;

  void _dragStart(DragStartDetails _) {
    _reveal.stop();
    _pulled = _reveal.value;
    SwipeActions._open.value = this;
  }

  void _dragUpdate(DragUpdateDetails d) {
    // A drag the wrong way does nothing, and needn't be undone.
    _pulled = math.max(0, _pulled + d.delta.dx * _toStart);
    _reveal.value = _stiff(_pulled);
  }

  void _dragEnd(DragEndDetails d) {
    final velocity = d.velocity.pixelsPerSecond.dx * _toStart;
    final open = _reveal.value > 56 || velocity > 600;
    _settle(open ? SwipeActions.openWidth : 0, velocity * 0.2);
  }

  /// Free up to [SwipeActions.openWidth], then stiff: at most
  /// [SwipeActions.maxGive] more, however far it's pulled.
  static double _stiff(double pulled) {
    const open = SwipeActions.openWidth;
    if (pulled <= 0) return 0;
    if (pulled <= open) return pulled;
    return open + SwipeActions.maxGive * (1 - math.exp(-(pulled - open) / 50));
  }

  void _tap(VoidCallback action) {
    close();
    action();
  }

  @override
  Widget build(BuildContext context) {
    // The card itself is built once and kept as a drawn layer, so sliding
    // only moves it; just the liquid and the buttons are rebuilt each frame.
    final card = RepaintBoundary(child: widget.child);
    return AnimatedBuilder(
      animation: _reveal,
      builder: (context, _) => _frame(context, card),
    );
  }

  Widget _frame(BuildContext context, Widget card) {
    final reveal = math.max(0.0, _reveal.value);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final colors = Theme.of(context).colorScheme;
    final shape = Theme.of(context).cardTheme.shape;
    final outline = shape is RoundedRectangleBorder
        ? shape.side.color
        : colors.outlineVariant;
    final surface = Theme.of(context).cardTheme.color ?? colors.surface;
    final shown = reveal > 0;

    return Semantics(
      customSemanticsActions: {
        CustomSemanticsAction(label: widget.editLabel): widget.onEdit,
        CustomSemanticsAction(label: widget.deleteLabel): widget.onDelete,
      },
      // The three layers are always there, empty when closed: adding one in
      // front of the card as a slide began made Flutter rebuild the card
      // from scratch, which dropped the start of the slide.
      child: Stack(
        children: [
          Positioned.fill(
            child: !shown
                ? const SizedBox.shrink()
                : _Reveal(
                    reveal: reveal,
                    rtl: rtl,
                    surface: surface,
                    cardColor: widget.cardColor ?? surface,
                    outline: outline,
                    editLabel: widget.editLabel,
                    deleteLabel: widget.deleteLabel,
                    onEdit: () => _tap(widget.onEdit),
                    onDelete: () => _tap(widget.onDelete),
                  ),
          ),
          Transform.translate(
            offset: Offset(reveal * _toStart, 0),
            child: GestureDetector(
              // Follow the finger from where it touched down, not from
              // where the slide was recognised, so the card never lags.
              dragStartBehavior: DragStartBehavior.down,
              onHorizontalDragStart: _dragStart,
              onHorizontalDragUpdate: _dragUpdate,
              onHorizontalDragEnd: _dragEnd,
              onHorizontalDragCancel: () => _settle(0),
              child: Stack(
                children: [
                  card,
                  // While open, a tap on the card only closes it.
                  Positioned.fill(
                    child: IgnorePointer(
                      ignoring: !(_pulled > 0 || shown),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: close,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: LayoutBuilder(
                builder: (context, box) {
                  if (!shown) return const SizedBox.shrink();
                  final l = _Layout(reveal, box.maxHeight);
                  if (l.crisp >= 1) return const SizedBox.shrink();
                  return CustomPaint(
                    painter: _LiquidPainter(
                      layout: l,
                      rtl: rtl,
                      fill: surface,
                      cardColor: widget.cardColor ?? surface,
                      outline: outline,
                      opacity: 1 - l.crisp,
                      seam: true,
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Where each shape is, for a given reveal: the liquid drop and, once it has
/// split, the two pills. Distances are from the line's end edge.
class _Layout {
  _Layout(this.reveal, this.height) {
    const w = SwipeActions.pillWidth, gap = SwipeActions.gap;
    const open = SwipeActions.openWidth;
    split = _smooth(((reveal - 34) / (open - 34)).clamp(0.0, 1.0));
    final drop = (reveal / 40).clamp(0.0, 1.0);
    final dropW = _lerp(0, math.min(height, 48), drop);
    final dropH = _lerp(0, math.min(height, 52), drop);
    final dropCentre = math.max(dropW / 2, reveal / 2);
    final over = math.max(0.0, reveal - open);
    deleteCentre = _lerp(dropCentre, gap + w / 2, split) + over * 0.4;
    editCentre = _lerp(dropCentre, gap + w + gap + w / 2, split) + over * 0.8;
    pillWidth = _lerp(dropW, w, split);
    pillHeight = _lerp(dropH, height, split);
    stretchX = 1 + over / 300;
    stretchY = 1 - over / 900;
    // The liquid hands over to the crisp pills near the end, so the necks
    // snap well before the pills come to rest.
    crisp = ((split - 0.72) / 0.2).clamp(0.0, 1.0);
    words = ((split - 0.85) / 0.15).clamp(0.0, 1.0);
  }

  final double reveal;
  final double height;
  late final double split;
  late final double deleteCentre;
  late final double editCentre;
  late final double pillWidth;
  late final double pillHeight;
  late final double stretchX;
  late final double stretchY;
  late final double crisp;
  late final double words;

  double get width => pillWidth * stretchX;
  double get pillH => pillHeight * stretchY;

  static double _lerp(double a, double b, double t) => a + (b - a) * t;
  static double _smooth(double t) => t * t * (3 - 2 * t);
}

class _Reveal extends StatelessWidget {
  const _Reveal({
    required this.reveal,
    required this.rtl,
    required this.surface,
    required this.cardColor,
    required this.outline,
    required this.editLabel,
    required this.deleteLabel,
    required this.onEdit,
    required this.onDelete,
  });

  final double reveal;
  final bool rtl;
  final Color surface;
  final Color cardColor;
  final Color outline;
  final String editLabel;
  final String deleteLabel;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final l = _Layout(reveal, box.maxHeight);
        Widget pill(double centre, Widget child) => PositionedDirectional(
          end: centre - l.width / 2,
          top: (box.maxHeight - l.pillH) / 2,
          width: l.width,
          height: l.pillH,
          child: child,
        );
        return Stack(
          clipBehavior: Clip.none,
          children: [
            if (l.crisp < 1)
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _LiquidPainter(
                      layout: l,
                      rtl: rtl,
                      fill: surface,
                      cardColor: cardColor,
                      outline: outline,
                      opacity: 1 - l.crisp,
                    ),
                  ),
                ),
              ),
            if (l.crisp > 0) ...[
              pill(
                l.deleteCentre,
                _Pill(
                  icon: Icons.delete_outline,
                  label: deleteLabel,
                  color: const Color(0xFFE53935),
                  surface: surface,
                  outline: outline,
                  shown: l.crisp,
                  words: l.words,
                  onTap: onDelete,
                ),
              ),
              pill(
                l.editCentre,
                _Pill(
                  icon: Icons.edit_outlined,
                  label: editLabel,
                  color: const Color(0xFFF08C00),
                  surface: surface,
                  outline: outline,
                  shown: l.crisp,
                  words: l.words,
                  onTap: onEdit,
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// A settled button, made like an item card: white, the card's thin border
/// and corner radius, a coloured icon over a coloured word.
class _Pill extends StatelessWidget {
  const _Pill({
    required this.icon,
    required this.label,
    required this.color,
    required this.surface,
    required this.outline,
    required this.shown,
    required this.words,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final Color surface;
  final Color outline;
  final double shown;
  final double words;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // Faded through their colours rather than an extra layer each.
    Color faded(Color c, double t) => c.withValues(alpha: c.a * t);
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: faded(surface, shown),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SwipeActions.radius),
          side: BorderSide(color: faded(outline, shown)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: shown > 0.8 ? onTap : null,
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Transform.scale(
                    scale: 0.6 + 0.4 * shown,
                    child: Icon(icon, color: faded(color, shown), size: 21),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      color: faded(color, words),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The liquid: the card's end and the two buttons as soft blobs, blurred
/// and cut back to a sharp edge so that where they're close they join
/// ("metaballs"). The card's thin border is drawn around the joined shape.
class _LiquidPainter extends CustomPainter {
  _LiquidPainter({
    required this.layout,
    required this.rtl,
    required this.fill,
    required this.cardColor,
    required this.outline,
    required this.opacity,
    this.seam = false,
  });

  /// Painted over the card: just the neck where it leaves the card, in the
  /// card's colour, so the card's border doesn't cut across it.
  final bool seam;

  final _Layout layout;
  final bool rtl;
  final Color fill;
  final Color cardColor;
  final Color outline;
  final double opacity;

  static const _blur = 6.0;

  // Keeps only what's more than half covered, at full strength: blurred
  // blobs that overlap pass, the soft fringe of a lone one is cut. At one
  // half a straight edge stays exactly where it was, so the copy of the
  // card's end lines up with the card and leaves no second outline.
  static const _threshold = <double>[
    1, 0, 0, 0, 0, //
    0, 1, 0, 0, 0, //
    0, 0, 1, 0, 0, //
    0, 0, 0, 22, -11 * 255,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final l = layout;
    // From "distance from the end edge" to x on the canvas.
    double x(double fromEnd) => rtl ? fromEnd : size.width - fromEnd;

    Rect pill(double centre) => Rect.fromCenter(
      center: Offset(x(centre), size.height / 2),
      width: l.width,
      height: l.pillH,
    );
    // The copy of the card's end sits a point inside the card, so its
    // outline falls exactly on the card's own border and never shows twice.
    final card = rtl
        ? Rect.fromLTRB(x(l.reveal) + 1, 1, x(l.reveal) + 90, size.height - 1)
        : Rect.fromLTRB(x(l.reveal) - 90, 1, x(l.reveal) - 1, size.height - 1);
    final shapes = [
      (card, cardColor),
      if (l.pillWidth > 0) (pill(l.deleteCentre), fill),
      if (l.pillWidth > 0) (pill(l.editCentre), fill),
    ];

    final edge = x(l.reveal);
    if (seam) {
      // A sliver over the card's end border, filled with the neck's cross
      // section taken a few points outside the card, where only the neck is.
      final shift = rtl ? 2.0 : -2.0;
      canvas.save();
      canvas.clipRect(Rect.fromLTRB(edge - 1.2, 0, edge + 1.2, size.height));
      canvas.translate(shift, 0);
      // Only what's within the blur's reach of the sliver.
      final near = Rect.fromLTRB(
        edge - shift - 24,
        -20,
        edge - shift + 24,
        size.height + 20,
      );
      _goo(canvas, near, [for (final s in shapes) (s.$1, cardColor)]);
      canvas.restore();
      return;
    }
    // Only the strip the liquid can reach: the uncovered end of the line
    // and the copy of the card's end, plus room for the blur.
    final strip = rtl
        ? Rect.fromLTRB(-20, -20, edge + 110, size.height + 20)
        : Rect.fromLTRB(edge - 110, -20, size.width + 20, size.height + 20);
    // The border: the same liquid one point larger, in the outline colour.
    _goo(canvas, strip, [for (final s in shapes) (s.$1.inflate(1), outline)]);
    _goo(canvas, strip, shapes);
  }

  /// One layer: what's drawn in it is blurred, cut back to a sharp edge and
  /// faded, all by a single filter when the layer is put down.
  void _goo(Canvas canvas, Rect bounds, List<(Rect, Color)> shapes) {
    canvas.saveLayer(bounds, Paint()..imageFilter = _filter);
    for (final (rect, color) in shapes) {
      final r = math.min(SwipeActions.radius, rect.shortestSide / 2);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(r)),
        Paint()..color = color,
      );
    }
    canvas.restore();
  }

  late final ui.ImageFilter _filter = ui.ImageFilter.compose(
    outer: ColorFilter.matrix(<double>[
      1, 0, 0, 0, 0, //
      0, 1, 0, 0, 0, //
      0, 0, 1, 0, 0, //
      0, 0, 0, opacity, 0,
    ]),
    inner: ui.ImageFilter.compose(
      outer: const ColorFilter.matrix(_threshold),
      // Outside the layer counts as empty, so its tight edges don't smear.
      inner: ui.ImageFilter.blur(
        sigmaX: _blur,
        sigmaY: _blur,
        tileMode: TileMode.decal,
      ),
    ),
  );

  @override
  bool shouldRepaint(_LiquidPainter old) =>
      old.layout.reveal != layout.reveal ||
      old.layout.height != layout.height ||
      old.rtl != rtl ||
      old.opacity != opacity ||
      old.seam != seam ||
      old.cardColor != cardColor;
}
