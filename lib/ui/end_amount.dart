import 'package:material_ui/material_ui.dart';

/// An amount at the end of a row: as wide as it is, up to [share] of the
/// screen, where a huge one shrinks to fit.
class EndAmount extends StatelessWidget {
  const EndAmount(
    this.text, {
    super.key,
    required this.style,
    this.share = 0.4,
  });

  final String text;
  final TextStyle style;
  final double share;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(
      maxWidth: MediaQuery.sizeOf(context).width * share,
    ),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerEnd,
      child: Text(
        text,
        style: style.copyWith(
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    ),
  );
}
