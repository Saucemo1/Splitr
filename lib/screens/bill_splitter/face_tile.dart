import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../controllers/bill_split_controller.dart';
import '../../l10n/l10n.dart';
import '../../models/bill_models.dart';
import '../../services/bill_processor.dart';
import 'person_face.dart';

/// What [personId] pays so far, written as a plain number, or null before
/// there is a bill or a split.
String? shareTextOf(BillSplitController c, String personId) {
  final bill = c.parsedBill;
  if (bill == null || c.people.length < 2) return null;
  final split = c.splitCalculations
      .where((s) => s.personId == personId)
      .firstOrNull;
  return BillProcessor.formatCurrency(split?.totalOwed ?? 0, bill.currency);
}

/// A face with the name and, under it, that person's share. The tile is at
/// least [minWidth] wide and grows to fit a long amount, so 125,430.50 is
/// never cut off; the strip it sits in scrolls sideways.
class FaceTile extends StatelessWidget {
  const FaceTile({
    super.key,
    required this.person,
    required this.initials,
    required this.selected,
    required this.dimmed,
    required this.onTap,
    this.onLongPress,
    this.share,
    this.faceSize = 46,
    this.minWidth = 64,
    this.fontSize = 12,
  });

  final Person person;
  final String initials;
  final bool selected;
  final bool dimmed;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final String? share;
  final double faceSize;
  final double minWidth;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final shareStyle = TextStyle(
      fontSize: fontSize,
      fontWeight: FontWeight.w800,
      color: selected
          ? colors.primary
          : dimmed
          ? colors.onSurfaceVariant
          : colors.onSurface,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    var width = minWidth;
    if (share != null) {
      final painter = TextPainter(
        text: TextSpan(text: share, style: shareStyle),
        textDirection: TextDirection.ltr,
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      if (painter.width + 10 > width) width = painter.width + 10;
    }
    return Semantics(
      button: true,
      selected: selected,
      label: share == null ? person.name : '${person.name}, $share',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        onLongPress: onLongPress,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: width,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              PersonFace(
                person: person,
                initials: initials,
                selected: selected,
                dimmed: dimmed,
                size: faceSize,
              ),
              SizedBox(height: faceSize > 40 ? 6 : 4),
              Text(
                person.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: fontSize - (share == null ? 0 : 1),
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: dimmed ? colors.onSurfaceVariant : colors.onSurface,
                ),
              ),
              if (share != null)
                Text(share!, maxLines: 1, softWrap: false, style: shareStyle),
            ],
          ),
        ),
      ),
    );
  }
}

/// The one line under the faces, shown only when it matters: who you're
/// assigning for and how to finish, or units nobody is paying for yet.
class FacesHintLine extends StatelessWidget {
  const FacesHintLine({super.key, required this.controller});

  final BillSplitController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    final bill = c.parsedBill;
    final picked = c.selectedPeople;
    final remaining = c.remainingToAssign;
    if (bill == null || c.people.length < 2) return const SizedBox.shrink();

    if (picked.isNotEmpty) {
      final names = picked.map((p) => p.name).join(l10n.listSeparator);
      return Padding(
        padding: const EdgeInsetsDirectional.only(top: 4),
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: picked.length == 1
                    ? l10n.tapWhatOneHad(picked.single.name)
                    : l10n.tapWhatSomeShared(names),
                style: TextStyle(
                  color: colors.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              TextSpan(text: ' · ${l10n.tapAgainToFinish(names)}'),
            ],
          ),
          style: TextStyle(fontSize: 12.5, color: colors.onSurfaceVariant),
        ),
      );
    }
    if (remaining > 0) {
      return Padding(
        padding: const EdgeInsetsDirectional.only(top: 4),
        child: Row(
          children: [
            const Icon(Icons.error_outline, size: 16, color: Color(0xFFB45309)),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                l10n.notAssignedYet(
                  BillProcessor.formatCurrency(remaining, bill.currency),
                ),
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFFB45309),
                ),
              ),
            ),
          ],
        ),
      );
    }
    return const SizedBox.shrink();
  }
}

/// The slim bar that pins under the app bar once the big faces scroll off:
/// small faces with their shares and the +, and the hint line when needed.
class PinnedFacesBar extends StatelessWidget {
  const PinnedFacesBar({
    super.key,
    required this.controller,
    required this.onAdd,
    this.onAddLongPress,
  });

  final BillSplitController controller;

  /// Tap +: the next numbered person. Hold +: type a name.
  final VoidCallback onAdd;
  final VoidCallback? onAddLongPress;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final colors = Theme.of(context).colorScheme;
    final initials = initialsFor(c.people);
    return Material(
      color: colors.surfaceContainerLow,
      elevation: 3,
      shadowColor: Colors.black26,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 76,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(vertical: 5),
                clipBehavior: Clip.none,
                children: [
                  for (final person in c.people)
                    FaceTile(
                      key: ValueKey('pinned-${person.id}'),
                      person: person,
                      initials: initials[person.id]!,
                      selected: c.isSelected(person.id),
                      dimmed:
                          c.selectedPeople.isNotEmpty &&
                          !c.isSelected(person.id),
                      share: shareTextOf(c, person.id),
                      onTap: () => c.toggleSelected(person.id),
                      faceSize: 30,
                      minWidth: 50,
                      fontSize: 11,
                    ),
                  Semantics(
                    button: true,
                    label: context.l10n.addPersonButton,
                    excludeSemantics: true,
                    child: GestureDetector(
                      onTap: onAdd,
                      onLongPress: onAddLongPress,
                      behavior: HitTestBehavior.opaque,
                      child: SizedBox(
                        width: 50,
                        child: Column(
                          children: [
                            Container(
                              width: 30,
                              height: 30,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: colors.primaryContainer,
                              ),
                              child: Icon(
                                Icons.add,
                                size: 18,
                                color: colors.primary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              context.l10n.addPersonButton,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: colors.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            FacesHintLine(controller: c),
          ],
        ),
      ),
    );
  }
}
