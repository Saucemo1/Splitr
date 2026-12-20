import '../l10n/l10n.dart';

import 'package:material_ui/material_ui.dart';

enum AlertType { error, success, info }

/// A soft, calm notice card: a tinted background, a small icon, the message,
/// and an optional "Try again" link under it. The close button sits in the
/// top corner. Colours are kept light so a failed scan doesn't feel alarming.
class AlertMessage extends StatelessWidget {
  final String message;
  final AlertType type;
  final VoidCallback? onDismiss;
  final VoidCallback? onRetry;

  const AlertMessage({
    super.key,
    required this.message,
    this.type = AlertType.error,
    this.onDismiss,
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final (background, border, foreground, icon) = switch (type) {
      AlertType.error => (
        const Color(0xFFFDF1F1),
        const Color(0xFFF6D4D4),
        const Color(0xFF9F2D2D),
        Icons.info_outline_rounded,
      ),
      AlertType.success => (
        const Color(0xFFF0FBF4),
        const Color(0xFFCDEBD8),
        const Color(0xFF1F6B3A),
        Icons.check_circle_outline_rounded,
      ),
      AlertType.info => (
        const Color(0xFFF0F6FF),
        const Color(0xFFD3E3FA),
        const Color(0xFF1F4E8C),
        Icons.info_outline_rounded,
      ),
    };

    return Container(
      margin: const EdgeInsets.only(bottom: 16.0),
      padding: EdgeInsetsDirectional.fromSTEB(
        16.0,
        14.0,
        onDismiss != null ? 6.0 : 16.0,
        onRetry != null ? 6.0 : 14.0,
      ),
      decoration: BoxDecoration(
        color: background,
        border: Border.all(color: border),
        borderRadius: BorderRadius.circular(16.0),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1.0),
            child: Icon(icon, size: 20.0, color: foreground),
          ),
          const SizedBox(width: 10.0),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  message,
                  style: TextStyle(
                    color: foreground,
                    fontSize: 14.0,
                    fontWeight: FontWeight.w500,
                    height: 1.4,
                  ),
                ),
                if (onRetry != null)
                  TextButton(
                    onPressed: onRetry,
                    style: TextButton.styleFrom(
                      foregroundColor: foreground,
                      padding: const EdgeInsets.symmetric(horizontal: 0),
                      minimumSize: const Size(0, 36),
                      tapTargetSize: MaterialTapTargetSize.padded,
                    ),
                    child: Text(
                      context.l10n.tryAgain,
                      style: const TextStyle(
                        fontSize: 14.0,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (onDismiss != null)
            IconButton(
              onPressed: onDismiss,
              tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
              icon: const Icon(Icons.close_rounded),
              color: foreground.withValues(alpha: 0.7),
              iconSize: 18.0,
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
              padding: EdgeInsets.zero,
            ),
        ],
      ),
    );
  }
}
