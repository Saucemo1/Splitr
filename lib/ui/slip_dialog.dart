import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import 'paper.dart';

/// Opens a [SlipDialog] over the dimmed screen.
Future<T?> showSlip<T>(BuildContext context, {required WidgetBuilder builder}) {
  return showDialog<T>(
    context: context,
    barrierColor: slipBarrier,
    builder: builder,
  );
}

/// What dims the screen behind a slip or a ticket.
const slipBarrier = Color(0xB3171233);

/// A pop-up on a slip of receipt paper: a question, one big button, and a
/// quieter choice under it. Red is only for what clears or removes.
class SlipDialog extends StatelessWidget {
  const SlipDialog({
    super.key,
    required this.title,
    this.text,
    this.child,
    required this.action,
    required this.onAction,
    this.actionClears = false,
    required this.other,
    required this.onOther,
    this.otherRemoves = false,
  });

  final String title;
  final String? text;
  final Widget? child;

  final String action;
  final VoidCallback onAction;
  final bool actionClears;

  final String other;
  final VoidCallback onOther;
  final bool otherRemoves;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final text = this.text;
    final child = this.child;
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 26, vertical: 20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: ReceiptPaper(
          rounded: true,
          // Scrolls when large text makes it taller than the screen.
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 26, 22, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  namesRoute: true,
                  header: true,
                  child: Text(
                    title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 21,
                      height: 1.25,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (text != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    text,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 15.5,
                      height: 1.4,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
                if (child != null) ...[const SizedBox(height: 14), child],
                const SizedBox(height: 18),
                const DashedRule(),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: onAction,
                  style: FilledButton.styleFrom(
                    backgroundColor: actionClears ? colors.error : null,
                    minimumSize: const Size.fromHeight(50),
                    shape: const StadiumBorder(),
                    textStyle: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  child: Text(action, textAlign: TextAlign.center),
                ),
                const SizedBox(height: 4),
                TextButton(
                  onPressed: onOther,
                  style: TextButton.styleFrom(
                    foregroundColor: otherRemoves
                        ? colors.error
                        : AppTheme.textPurple,
                    minimumSize: const Size.fromHeight(46),
                    textStyle: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  child: Text(other, textAlign: TextAlign.center),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
