import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../ui/svg_path.dart';

/// Everyone on a bill is a fruit until they get a name: a colour and a
/// small drawing, which their two letters replace. The colour stays.
enum Fruit {
  blueberry(Color(0xFF2F7BEA)),
  peach(Color(0xFFF07F4F)),
  kiwi(Color(0xFF4B9E3F)),
  grape(Color(0xFF8557E8)),
  cherry(Color(0xFFD6336C)),
  lemon(Color(0xFFC79200)),
  pear(Color(0xFF0E9F8E)),
  strawberry(Color(0xFFE2557F)),
  olive(Color(0xFF6C7A1F)),
  fig(Color(0xFFA0622D));

  const Fruit(this.color);

  final Color color;

  /// The fruit a person's `color` names; the first one if it's unknown.
  static Fruit named(String name) =>
      values.asNameMap()[name] ?? Fruit.blueberry;

  String label(AppLocalizations l10n) => switch (this) {
    blueberry => l10n.fruitBlueberry,
    peach => l10n.fruitPeach,
    kiwi => l10n.fruitKiwi,
    grape => l10n.fruitGrape,
    cherry => l10n.fruitCherry,
    lemon => l10n.fruitLemon,
    pear => l10n.fruitPear,
    strawberry => l10n.fruitStrawberry,
    olive => l10n.fruitOlive,
    fig => l10n.fruitFig,
  };
}

/// What an unnamed person is called: "Blueberry" for number 1, "Peach" for
/// 2, and once the fruits run out, "Blueberry 2" for number 11.
String Function(int number) fruitNames(AppLocalizations l10n) => (number) {
  final count = Fruit.values.length;
  final name = Fruit.values[(number - 1) % count].label(l10n);
  final round = (number - 1) ~/ count + 1;
  return round == 1 ? name : '$name $round';
};

/// A fruit drawn in [color], with its details cut out in [detail].
class FruitIcon extends StatelessWidget {
  const FruitIcon(
    this.fruit, {
    super.key,
    required this.size,
    required this.color,
    required this.detail,
  });

  final Fruit fruit;
  final double size;
  final Color color;
  final Color detail;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _FruitPainter(fruit, color, detail),
  );
}

/// Draws on a 24 by 24 grid.
class _FruitPainter extends CustomPainter {
  _FruitPainter(this.fruit, this.color, this.detail);

  final Fruit fruit;
  final Color color;
  final Color detail;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final fill = Paint()..color = color;
    final cut = Paint()..color = detail;
    Paint line(Color c, double width) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = width;
    void dot(double x, double y, double r, [Paint? paint]) =>
        canvas.drawCircle(Offset(x, y), r, paint ?? fill);
    void path(String d, [Paint? paint]) =>
        canvas.drawPath(svgPath(d), paint ?? fill);
    void stem(double x, double y, double w, double h) => canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x, y, w, h),
        const Radius.circular(0.9),
      ),
      fill,
    );

    switch (fruit) {
      case Fruit.blueberry:
        dot(12, 13, 8.5);
        // The crown on top, five-pointed as on a real one.
        path(
          'M12.0 7.4 L13.4 10.1 L16.4 10.6 L14.2 12.7 L14.7 15.7'
          ' L12.0 14.3 L9.3 15.7 L9.8 12.7 L7.6 10.6 L10.6 10.1z',
          cut,
        );
      case Fruit.peach:
        path(
          'M12 7c-5-2.5-9 1-8.5 6 .5 4.5 4 8 8.5 8s8-3.5 8.5-8c.5-5-3.5-8.5'
          '-8.5-6z',
        );
        path('M12.5 6c.3-3 2.5-4 5-3.7-.2 2.5-2 4.2-5 3.7z');
        path('M12 7.5c-2 3-2 7 0 10', line(detail, 1.5));
      case Fruit.kiwi:
        dot(12, 12, 9.5);
        dot(12, 12, 2.6, cut);
        for (final (x, y) in const [
          (12.0, 6.5),
          (12.0, 17.5),
          (6.5, 12.0),
          (17.5, 12.0),
          (8.1, 8.1),
          (15.9, 15.9),
          (15.9, 8.1),
          (8.1, 15.9),
        ]) {
          dot(x, y, 1, cut);
        }
      case Fruit.grape:
        for (final (x, y) in const [
          (7.0, 9.0),
          (12.2, 8.6),
          (17.3, 9.0),
          (9.5, 13.8),
          (14.8, 13.8),
          (12.1, 18.7),
        ]) {
          dot(x, y, 3.1);
        }
        stem(11.3, 1.5, 1.9, 5);
      case Fruit.cherry:
        dot(7, 17, 4.6);
        dot(17, 16, 4.6);
        path(
          'M7.5 13C8 8 11 4.5 15.5 2.5 14.5 6 15.5 9 17 12',
          line(color, 1.7),
        );
      case Fruit.lemon:
        canvas
          ..save()
          ..translate(12, 12)
          ..rotate(-0.4887)
          ..translate(-12, -12)
          ..scale(1.12)
          ..translate(-1.3, -1.3);
        path(
          'M3 12c1 0 1.5-1 2.2-2C7 7.3 9.3 6 12 6s5 1.3 6.8 4c.7 1 1.2 2 2.2 '
          '2-1 0-1.5 1-2.2 2-1.8 2.7-4.1 4-6.8 4s-5-1.3-6.8-4C4.5 13 4 12 3 '
          '12z',
        );
        canvas.restore();
      case Fruit.pear:
        path(
          'M12 5c2.4 0 3.3 2 3.7 4.2.4 2 3.3 3.3 3.3 6.8 0 3.5-3 5.5-7 '
          '5.5S5 19.5 5 16c0-3.5 2.9-4.8 3.3-6.8C8.7 7 9.6 5 12 5z',
        );
        stem(11.2, 1.5, 1.8, 4);
      case Fruit.strawberry:
        path(
          'M12 22c-4-2-8-7-7.5-11.5C5 7.5 8.5 6.5 12 8c3.5-1.5 7-.5 7.5 '
          '2.5C20 15 16 20 12 22z',
        );
        path('M12 7.5L7.5 4.5 11 5l1-3 1 3 3.5-.5z');
        for (final (x, y) in const [
          (9.0, 12.0),
          (15.0, 12.0),
          (12.0, 14.5),
          (10.0, 17.3),
          (14.0, 17.3),
        ]) {
          dot(x, y, 0.9, cut);
        }
      case Fruit.olive:
        canvas.drawOval(
          Rect.fromCenter(center: const Offset(12, 13), width: 14, height: 18),
          fill,
        );
        dot(12, 7.7, 2, cut);
      case Fruit.fig:
        path(
          'M12 2c.8 4 7.5 7 7.5 12.5 0 4-3.3 7-7.5 7s-7.5-3-7.5-7C4.5 9 11.2 '
          '6 12 2z',
        );
        path('M8.5 13c-.5 2 0 4 1.5 5.5', line(detail, 1.5));
    }
  }

  @override
  bool shouldRepaint(_FruitPainter old) =>
      old.fruit != fruit || old.color != color || old.detail != detail;
}
