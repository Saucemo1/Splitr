import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../controllers/bill_split_controller.dart';
import '../../l10n/l10n.dart';
import '../../models/bill_models.dart';
import '../../services/bill_processor.dart';
import 'person_face.dart';

/// What [personId] pays so far, written as a plain number, or null before
/// there is a bill or a split. With [l10n], 100,000 or more is written
/// short, "120K" or "4.5M", to fit under a face.
String? shareTextOf(
  BillSplitController c,
  String personId, {
  AppLocalizations? l10n,
}) {
  final bill = c.parsedBill;
  if (bill == null || c.people.length < 2) return null;
  final split = c.splitCalculations
      .where((s) => s.personId == personId)
      .firstOrNull;
  final owed = split?.totalOwed ?? 0;
  return l10n == null
      ? BillProcessor.formatCurrency(owed, bill.currency)
      : shortAmount(owed, bill.currency, l10n);
}

/// [amount] as a plain number when under 100,000, else short with one
/// decimal: 120K, 4.5M, 336.3B, 1.2T (ألف, مليون, مليار, تريليون in Arabic).
String shortAmount(double amount, String currency, AppLocalizations l10n) {
  final size = amount.abs();
  if (size < 100000) return BillProcessor.formatCurrency(amount, currency);
  final units = <(double, String Function(String))>[
    (1e3, l10n.amountThousands),
    (1e6, l10n.amountMillions),
    (1e9, l10n.amountBillions),
    (1e12, l10n.amountTrillions),
  ];
  var i = units.lastIndexWhere((u) => size >= u.$1);
  var value = size / units[i].$1;
  // 999,960 rounds to "1000.0K": write it as 1M.
  if (double.parse(value.toStringAsFixed(1)) >= 1000 && i < units.length - 1) {
    i++;
    value = size / units[i].$1;
  }
  var text = value.toStringAsFixed(1);
  if (text.endsWith('.0')) text = text.substring(0, text.length - 2);
  return units[i].$2('${amount < 0 ? '-' : ''}$text');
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
    this.shareSpoken,
    this.faceSize = 46,
    this.minWidth = 64,
    this.fontSize = 12,
    this.nameShown = 1,
  });

  final Person person;
  final String initials;
  final bool selected;
  final bool dimmed;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final String? share;

  /// The share as VoiceOver reads it, when [share] is written short.
  final String? shareSpoken;
  final double faceSize;
  final double minWidth;
  final double fontSize;

  /// How much of the name shows, 1 to 0, as it folds away when pinned.
  final double nameShown;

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
      label: share == null
          ? person.name
          : '${person.name}, ${shareSpoken ?? share}',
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
              FoldAway(
                shown: nameShown,
                child: Text(
                  person.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: fontSize - (share == null ? 0 : 1),
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: dimmed ? colors.onSurfaceVariant : colors.onSurface,
                  ),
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

/// Shows [shown] of [child]'s height (1 all, 0 none), fading as it goes,
/// so a line can fold away with the scroll.
class FoldAway extends StatelessWidget {
  const FoldAway({super.key, required this.shown, required this.child});

  final double shown;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (shown >= 1) return child;
    if (shown <= 0) return const SizedBox.shrink();
    return ClipRect(
      child: Align(
        alignment: AlignmentDirectional.topStart,
        heightFactor: shown,
        child: Opacity(opacity: shown, child: child),
      ),
    );
  }
}

/// Marks the people card pinned under the app bar.
class PinnedPeopleCard extends StatelessWidget {
  const PinnedPeopleCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}
