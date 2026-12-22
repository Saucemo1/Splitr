import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'svg_path.dart';

/// The Splitr logo: the word printed on a receipt torn in two, with a leaf
/// on top. The letters are drawn shapes, so it needs no font.
class SplitrLogo extends StatelessWidget {
  const SplitrLogo({super.key, this.height = 44});

  final double height;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Splitr',
    image: true,
    child: CustomPaint(
      size: Size(
        height * _LogoPainter.box.width / _LogoPainter.box.height,
        height,
      ),
      painter: const _LogoPainter(),
    ),
  );
}

class _LogoPainter extends CustomPainter {
  const _LogoPainter();

  /// What the shapes below are drawn in.
  static const box = Rect.fromLTWH(-30, -17, 220.2, 106);

  /// The bottom of the tear, which the halves lean away from.
  static const _tear = Offset(90.1, 82);

  static final _leftHalf = svgPath(
    'M-24 8C-24 4.7 -21.3 2 -18 2L88.6 2L82.6 18L90.6 34L82.6 50'
    'L90.6 66L85.6 82L80.6 75L75.6 82L70.6 75L65.7 82L60.7 75L55.7 82'
    'L50.7 75L45.7 82L40.8 75L35.8 82L30.8 75L25.8 82L20.8 75L15.9 82'
    'L10.9 75L5.9 82L0.9 75L-4.1 82L-9.1 75L-14 82L-19 75L-24 82z',
  );
  static final _rightHalf = svgPath(
    'M174.2 8C174.2 4.7 171.5 2 168.2 2L88.6 2L82.6 18L90.6 34L82.6 50'
    'L90.6 66L85.6 82L90.5 75L95.4 82L100.3 75L105.3 82L110.2 75'
    'L115.1 82L120 75L125 82L129.9 75L134.8 82L139.7 75L144.6 82'
    'L149.6 75L154.5 82L159.4 75L164.3 82L169.2 75L174.2 82z',
  );
  static final _leaf = svgPath(
    'M93.1 -1C93.1 -10 101.1 -15 112.1 -14C111.1 -5 104.1 0 93.1 -1z',
  );
  static final _spl = svgPath(
    'M14.9 47.9C14.9 46.3 14.3 45.1 13.2 44.2'
    'C12.1 43.3 10.1 42.3 7.2 41.4C4.4 40.4 2 39.5 0.2 38.6'
    'C-5.7 35.7 -8.6 31.7 -8.6 26.7C-8.6 24.1 -7.9 21.9 -6.4 20'
    'C-5 18.1 -2.9 16.6 -0.2 15.5C2.5 14.4 5.5 13.9 8.9 13.9'
    'C12.1 13.9 15.1 14.5 17.7 15.6C20.3 16.8 22.3 18.5 23.7 20.6'
    'C25.2 22.8 25.9 25.2 25.9 28L14.9 28C14.9 26.1 14.4 24.7 13.2 23.7'
    'C12.1 22.7 10.6 22.2 8.6 22.2C6.7 22.2 5.1 22.6 4 23.5'
    'C2.8 24.3 2.3 25.4 2.3 26.8C2.3 27.9 2.9 29 4.2 29.9'
    'C5.4 30.9 7.6 31.8 10.8 32.9C13.9 33.9 16.5 35 18.5 36.1'
    'C23.4 39 25.9 42.9 25.9 47.8C25.9 51.8 24.4 54.9 21.4 57.2'
    'C18.4 59.5 14.3 60.6 9 60.6C5.3 60.6 2 60 -1 58.6'
    'C-4 57.3 -6.2 55.5 -7.7 53.2C-9.2 50.9 -10 48.2 -10 45.2L1 45.2'
    'C1 47.7 1.6 49.5 2.9 50.6C4.2 51.8 6.2 52.4 9 52.4'
    'C10.8 52.4 12.3 52 13.3 51.2C14.4 50.4 14.9 49.3 14.9 47.9z'
    'M61.2 43.3C61.2 48.6 60 52.8 57.7 55.9'
    'C55.3 59.1 52.1 60.6 48.1 60.6C45 60.6 42.4 59.5 40.4 57.2L40.4 73'
    'L29.9 73L29.9 26.2L39.7 26.2L40 29.3C42.1 26.8 44.7 25.6 48 25.6'
    'C52.2 25.6 55.4 27.1 57.7 30.2C60 33.2 61.2 37.5 61.2 42.8'
    'L61.2 43.3zM50.7 42.7C50.7 36.7 48.9 33.7 45.4 33.7'
    'C42.9 33.7 41.3 34.6 40.4 36.4L40.4 49.7'
    'C41.3 51.6 43 52.5 45.5 52.5C48.8 52.5 50.6 49.6 50.7 43.8'
    'L50.7 42.7zM75.8 60L65.2 60L65.2 12L75.8 12L75.8 60z',
  );
  static final _itr = svgPath(
    'M113.5 60L102.9 60L102.9 26.2L113.5 26.2L113.5 60zM131.4 17.8'
    'L131.4 26.2L136.9 26.2L136.9 33.5L131.4 33.5L131.4 49'
    'C131.4 50.2 131.6 51.1 132 51.6C132.5 52.1 133.4 52.4 134.8 52.4'
    'C135.8 52.4 136.7 52.3 137.4 52.2L137.4 59.7'
    'C135.5 60.3 133.5 60.6 131.4 60.6C127.8 60.6 125.1 59.8 123.4 58.1'
    'C121.7 56.4 120.8 53.8 120.8 50.3L120.8 33.5L116.5 33.5L116.5 26.2'
    'L120.8 26.2L120.8 17.8L131.4 17.8zM160.3 35.7L156.8 35.5'
    'C153.5 35.5 151.4 36.5 150.5 38.6L150.5 60L139.9 60L139.9 26.2'
    'L149.8 26.2L150.2 30.5C151.9 27.2 154.4 25.6 157.6 25.6'
    'C158.7 25.6 159.7 25.7 160.5 25.9L160.3 35.7z',
  );

  @override
  void paint(Canvas canvas, Size size) {
    final white = Paint()..color = Colors.white;
    canvas
      ..scale(size.height / box.height)
      ..translate(-box.left, -box.top);

    void half(double degrees, double dx, Color color, Path paper, Path word) {
      canvas
        ..save()
        ..translate(_tear.dx + dx, _tear.dy)
        ..rotate(degrees * math.pi / 180)
        ..translate(-_tear.dx, -_tear.dy)
        ..drawPath(paper, Paint()..color = color)
        ..translate(0, -4)
        ..drawPath(word, white);
      if (dx > 0) canvas.drawCircle(const Offset(108.2, 17.5), 5.8, white);
      canvas.restore();
    }

    half(-3.5, 0, const Color(0xFF6B5BFF), _leftHalf, _spl);
    half(3.5, 9, const Color(0xFFF07F4F), _rightHalf, _itr);
    canvas.drawPath(_leaf, Paint()..color = const Color(0xFF3FA66B));
  }

  @override
  bool shouldRepaint(_LogoPainter old) => false;
}
