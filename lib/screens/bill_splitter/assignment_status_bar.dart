import '../../l10n/l10n.dart';

import 'package:material_ui/material_ui.dart';

import '../../controllers/bill_split_controller.dart';
import '../../services/bill_processor.dart';

/// Pinned to the bottom of the screen once people are added: how much of the
/// bill nobody is paying yet, or a check mark when every cent is covered.
/// People compare the split against the receipt, so a gap must never be
/// silent.
class AssignmentStatusBar extends StatelessWidget {
  const AssignmentStatusBar({super.key, required this.controller});

  final BillSplitController controller;

  @override
  Widget build(BuildContext context) {
    final bill = controller.parsedBill;
    if (bill == null || controller.people.isEmpty) {
      return const SizedBox.shrink();
    }

    final colors = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    String money(double amount) =>
        BillProcessor.formatCurrency(amount, bill.currency);

    final remaining = controller.remainingToAssign;
    final covered = remaining == 0;
    final itemCount = controller.unassignedItemCount;
    final total = money(controller.effectiveTotals.grandTotal);

    final l10n = context.l10n;
    final title = covered
        ? l10n.everythingCovered
        : l10n.notAssignedYet(money(remaining));
    final detail = covered
        ? l10n.sharesAddUp(total)
        : itemCount == 0
        ? l10n.ofTotal(total)
        : l10n.itemsLeftOfTotal(itemCount, total);

    final background = covered ? Colors.green.shade50 : colors.primaryContainer;
    final foreground = covered
        ? Colors.green.shade900
        : colors.onPrimaryContainer;

    return Semantics(
      liveRegion: true,
      container: true,
      label: '$title. $detail',
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: covered ? Colors.green.shade300 : colors.outline,
          ),
        ),
        child: Row(
          children: [
            Icon(
              covered ? Icons.check_circle : Icons.pending_outlined,
              color: covered ? Colors.green.shade700 : foreground,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: textTheme.titleSmall?.copyWith(
                      color: foreground,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    detail,
                    style: textTheme.bodySmall?.copyWith(color: foreground),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
