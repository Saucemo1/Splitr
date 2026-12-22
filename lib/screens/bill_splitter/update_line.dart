import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/l10n.dart';
import '../../ui/press_fade.dart';

/// The last line of the home receipt when the App Store has a newer Splitr:
/// a NEW stamp, the news and a button. All of it opens the App Store.
class UpdateLine extends StatelessWidget {
  const UpdateLine({super.key, required this.onTap});

  final VoidCallback onTap;

  static const _ink = Color(0xFFC9481A);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    final stamp = Transform.rotate(
      angle: -0.14,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          border: Border.all(color: _ink, width: 2),
          borderRadius: BorderRadius.circular(5),
        ),
        child: Text(
          l10n.newStamp,
          style: const TextStyle(
            color: _ink,
            fontSize: 13,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
    final news = Text(
      l10n.updateAvailable,
      style: const TextStyle(
        fontSize: 16,
        height: 1.25,
        fontWeight: FontWeight.w700,
      ),
    );
    final button = DecoratedBox(
      decoration: ShapeDecoration(
        color: colors.primary,
        shape: const StadiumBorder(),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        child: Text(
          l10n.updateAction,
          style: TextStyle(
            color: colors.onPrimary,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
    // With large text the three don't fit side by side.
    final large = MediaQuery.textScalerOf(context).scale(16) > 21;

    return Semantics(
      button: true,
      label: '${l10n.updateAvailable}. ${l10n.updateAction}',
      excludeSemantics: true,
      onTap: onTap,
      child: PressFade(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Padding(
          padding: const EdgeInsets.only(top: 18, bottom: 4),
          child: large
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 12,
                  children: [stamp, news, button],
                )
              : Row(
                  spacing: 12,
                  children: [
                    stamp,
                    Expanded(child: news),
                    button,
                  ],
                ),
        ),
      ),
    );
  }
}
