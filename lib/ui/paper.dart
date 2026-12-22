import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'svg_path.dart';

/// The colour of the slot receipts print from.
const _slotColor = Color(0xFF2A2070);

/// Lines ruled on the receipt.
const ruleColor = Color(0xFFDAD5EC);

/// Dots leading from a name to its price.
const leaderColor = Color(0xFFCFCAE3);

/// The red pen an item is crossed out with.
const penColor = Color(0xFFD6336C);

/// White receipt paper, torn along the bottom.
class ReceiptPaper extends StatelessWidget {
  const ReceiptPaper({super.key, required this.child, this.rounded = false});

  final Widget child;

  /// Rounds the top corners, for paper that isn't coming out of the slot.
  final bool rounded;

  @override
  Widget build(BuildContext context) => ClipPath(
    clipper: _TornEdge(rounded ? 18 : 0),
    child: ColoredBox(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.only(bottom: _TornEdge.depth),
        child: child,
      ),
    ),
  );
}

class _TornEdge extends CustomClipper<Path> {
  const _TornEdge(this.radius);

  static const depth = 9.0;
  final double radius;

  @override
  Path getClip(Size size) {
    final teeth = math.max(1, (size.width / 16).round());
    final tooth = size.width / teeth;
    final path = Path()
      ..moveTo(0, radius)
      ..arcToPoint(Offset(radius, 0), radius: Radius.circular(radius))
      ..lineTo(size.width - radius, 0)
      ..arcToPoint(Offset(size.width, radius), radius: Radius.circular(radius))
      ..lineTo(size.width, size.height - depth);
    for (var i = teeth; i > 0; i--) {
      path
        ..lineTo((i - 0.5) * tooth, size.height)
        ..lineTo((i - 1) * tooth, size.height - depth);
    }
    return path..close();
  }

  @override
  bool shouldReclip(_TornEdge old) => old.radius != radius;
}

/// The printer's slot.
class PrinterSlot extends StatelessWidget {
  const PrinterSlot({super.key});

  static const height = 16.0;

  @override
  Widget build(BuildContext context) => Container(
    height: height,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(height / 2),
      gradient: const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF120D38), _slotColor],
        stops: [0, 0.6],
      ),
    ),
  );
}

/// Feeds [child] out from under whatever is above it, line by line, once
/// for each new [job]. A null job, or reduced motion, just shows it.
class PrintOut extends StatefulWidget {
  const PrintOut({
    super.key,
    required this.job,
    required this.child,
    this.duration = const Duration(milliseconds: 1500),
    this.after,
    this.onPrinted,
  });

  final Object? job;
  final Widget child;
  final Duration duration;

  /// Shown under the paper once it's out.
  final Widget? after;

  /// Called each time a job has come out.
  final VoidCallback? onPrinted;

  @override
  State<PrintOut> createState() => _PrintOutState();
}

class _PrintOutState extends State<PrintOut>
    with SingleTickerProviderStateMixin {
  late final _feed = AnimationController(
    vsync: this,
    duration: widget.duration,
    value: 1,
  );
  static const _lines = 24;
  Object? _printed;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _print();
  }

  @override
  void didUpdateWidget(PrintOut old) {
    super.didUpdateWidget(old);
    _print();
  }

  void _print() {
    final job = widget.job;
    if (job == null || identical(job, _printed)) return;
    _printed = job;
    if (MediaQuery.disableAnimationsOf(context)) return;
    _feed.forward(from: 0).whenComplete(() => widget.onPrinted?.call());
  }

  @override
  void dispose() {
    _feed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final after = widget.after;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AnimatedBuilder(
          animation: _feed,
          builder: (context, child) => FractionalTranslation(
            translation: Offset(0, (_feed.value * _lines).floor() / _lines - 1),
            child: child,
          ),
          child: widget.child,
        ),
        if (after != null)
          FadeTransition(
            opacity: CurvedAnimation(
              parent: _feed,
              curve: const Interval(0.85, 1),
            ),
            child: after,
          ),
      ],
    );
  }
}

/// A dashed rule across the paper.
class DashedRule extends StatelessWidget {
  const DashedRule({super.key, this.color = ruleColor});

  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 1.5,
    width: double.infinity,
    child: CustomPaint(painter: DashPainter(color)),
  );
}

/// Dashes (or, with [dash] as long as the line is thick, dots) along the
/// middle of the box.
class DashPainter extends CustomPainter {
  const DashPainter(
    this.color, {
    this.dash = 5,
    this.gap = 4,
    this.width = 1.5,
  });

  final Color color;
  final double dash;
  final double gap;
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = width;
    final y = size.height / 2;
    for (var x = 0.0; x < size.width; x += dash + gap) {
      canvas.drawLine(
        Offset(x, y),
        Offset(math.min(x + dash, size.width), y),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(DashPainter old) => old.color != color;
}

/// A pen stroke through a line of text: the part of it from the left or,
/// with [fromLeft] false, from the right that is [drawn].
class PenPainter extends CustomPainter {
  const PenPainter({required this.drawn, required this.fromLeft});

  final double drawn;
  final bool fromLeft;

  static final _stroke = svgPath(
    'M2 15C40 6 70 20 110 12s70 5 105-1 55 6 83-2',
  );

  @override
  void paint(Canvas canvas, Size size) {
    if (drawn <= 0) return;
    final w = size.width * drawn;
    final path = _stroke.transform(
      Matrix4.diagonal3Values(size.width / 300, size.height / 26, 1).storage,
    );
    canvas
      ..clipRect(
        Rect.fromLTWH(fromLeft ? 0 : size.width - w, -9, w, size.height + 18),
      )
      ..drawPath(
        path,
        Paint()
          ..color = penColor
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 3,
      );
  }

  @override
  bool shouldRepaint(PenPainter old) =>
      old.drawn != drawn || old.fromLeft != fromLeft;
}
