import '../../l10n/l10n.dart';

import 'package:material_ui/material_ui.dart';

import '../../controllers/bill_split_controller.dart';

/// How long the undo bar stays before it fades away.
const undoBarDuration = Duration(seconds: 2);

/// Its fade in, and the slower fade away.
const undoBarAnimation = AnimationStyle(
  duration: Duration(milliseconds: 180),
  reverseDuration: Duration(milliseconds: 450),
);

/// Ends rounded to 80% of a full pill, whatever the bar's height.
final undoBarShape = ShapeBorder.lerp(
  const RoundedRectangleBorder(),
  const StadiumBorder(),
  0.8,
)!;

/// Shows "[message] · Undo" after a removal. Undo puts back [snapshot],
/// taken just before the removal. Replaces any earlier undo bar, so only
/// the latest removal can be undone.
void showUndoSnackBar(
  BuildContext context, {
  required String message,
  required BillSplitController controller,
  required BillSnapshot snapshot,
}) {
  final messenger = ScaffoldMessenger.of(context);
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        shape: undoBarShape,
        duration: undoBarDuration,
        // A bar with an action stays until dismissed unless told not to.
        persist: false,
        action: SnackBarAction(
          label: context.l10n.undo,
          onPressed: () => controller.restore(snapshot),
        ),
      ),
      snackBarAnimationStyle: undoBarAnimation,
    );
}
