import '../../l10n/l10n.dart';

import 'package:material_ui/material_ui.dart';

import '../../controllers/bill_split_controller.dart';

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
        duration: const Duration(seconds: 5),
        action: SnackBarAction(
          label: context.l10n.undo,
          onPressed: () => controller.restore(snapshot),
        ),
      ),
    );
}
