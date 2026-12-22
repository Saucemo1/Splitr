import 'dart:ui';

final _token = RegExp(r'[MLCSlcsz]|-?(?:\d+\.?\d*|\.\d+)');

/// A [Path] from an SVG path's `d`, for the app's own small drawings. Knows
/// only what they use: M, L, C, S, their lower-case forms and z.
Path svgPath(String d) {
  final path = Path();
  final tokens = [for (final m in _token.allMatches(d)) m[0]!];
  var i = 0;
  var command = '';
  var at = Offset.zero;
  var lastControl = Offset.zero;

  Offset point(Offset from) => switch (command) {
    'l' ||
    'c' ||
    's' => from + Offset(double.parse(tokens[i++]), double.parse(tokens[i++])),
    _ => Offset(double.parse(tokens[i++]), double.parse(tokens[i++])),
  };

  while (i < tokens.length) {
    // Numbers with no new command carry on with the last one.
    if (RegExp(r'[A-Za-z]').hasMatch(tokens[i])) command = tokens[i++];
    switch (command) {
      case 'M':
        at = point(at);
        path.moveTo(at.dx, at.dy);
        command = 'L';
      case 'L' || 'l':
        at = point(at);
        path.lineTo(at.dx, at.dy);
      case 'C' || 'c' || 'S' || 's':
        final smooth = command == 'S' || command == 's';
        final first = smooth ? at * 2 - lastControl : point(at);
        final second = point(at);
        final end = point(at);
        path.cubicTo(first.dx, first.dy, second.dx, second.dy, end.dx, end.dy);
        lastControl = second;
        at = end;
      default:
        path.close();
    }
  }
  return path;
}
