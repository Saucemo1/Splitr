import 'package:material_ui/material_ui.dart';

/// The app's App Store link (`appStoreLink`) as a QR code. The link never changes, so the code is drawn
/// from its squares; a new link needs a new code here.
class AppStoreCode extends StatelessWidget {
  const AppStoreCode({super.key, this.size = 87});

  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(size: Size.square(size), painter: const _CodePainter()),
  );
}

class _CodePainter extends CustomPainter {
  const _CodePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.width / _squares.length;
    // Without smoothing, so there are no pale seams between the squares.
    final ink = Paint()
      ..color = const Color(0xFF1B1B1F)
      ..isAntiAlias = false;
    for (final (y, row) in _squares.indexed) {
      for (var x = 0; x < row.length; x++) {
        if (row[x] == '#') {
          canvas.drawRect(Rect.fromLTWH(x * side, y * side, side, side), ink);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_CodePainter old) => false;
}

const _squares = [
  '#######........#####..#######',
  '#.....#...#......#..#.#.....#',
  '#.###.#.#.....#.#...#.#.###.#',
  '#.###.#.##.##....#.#..#.###.#',
  '#.###.#.##.#####..###.#.###.#',
  '#.....#.#.#.#####.#.#.#.....#',
  '#######.#.#.#.#.#.#.#.#######',
  '........######.##..##........',
  '#.#####...#.#.##.#.#..#####..',
  '..##.....####..#...####.#...#',
  '#.##.##..##.....#.#.#.##.....',
  '.##.##..###.#.##..##.##.##.#.',
  '#....##.#.#.#....#.....#.##..',
  '.##.#....#...####..######...#',
  '##.##.##.....##...#..#..###..',
  '.....#.####.##.##.###...#..#.',
  '.#.####.##..#.######...#.##..',
  '##.###.###.......###..###.#.#',
  '#.##..#..#.#...###..##..#.#..',
  '#.##.#.#....#.#.....##..#..#.',
  '#..#####.#..#..#.#..#####.###',
  '........####.##..##.#...#####',
  '#######..##..##...###.#.###..',
  '#.....#.######.....##...#....',
  '#.###.#.##..#.#..#..#####.#.#',
  '#.###.#.#..#.#....#....#.##..',
  '#.###.#.##...###...##.######.',
  '#.....#..##....#..#.##.###.#.',
  '#######.###.#.###.##.#..#.#..',
];
