import '../../l10n/l10n.dart';

import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../controllers/bill_split_controller.dart';
import '../../models/bill_models.dart';
import '../../services/bill_processor.dart';
import '../../services/split_share_text.dart';
import '../../theme/person_colors.dart';
import '../../widgets/combined_total_row.dart';
import 'section_header.dart';

/// Step 4: what each person owes, a breakdown per person, and a combined
/// total for any group of people.
class SplitResultsSection extends StatelessWidget {
  const SplitResultsSection({super.key, required this.controller});

  final BillSplitController controller;

  void _showSelectionSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => ListenableBuilder(
        listenable: controller,
        builder: (context, _) => _CombinedTotalSheet(controller: controller),
      ),
    );
  }

  void _shareWithGroup(BuildContext buttonContext) {
    // iPad shows the share sheet as a popover anchored to the button.
    final box = buttonContext.findRenderObject() as RenderBox?;
    final origin = box == null
        ? null
        : box.localToGlobal(Offset.zero) & box.size;

    SharePlus.instance.share(
      ShareParams(
        text: buildGroupShareText(
          splits: controller.splitCalculations,
          currency: controller.parsedBill!.currency,
          billTotal: controller.effectiveTotals.grandTotal,
          notAssigned: controller.remainingToAssign,
          l10n: buttonContext.l10n,
        ),
        subject: buttonContext.l10n.ourBill,
        sharePositionOrigin: origin,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final splits = controller.splitCalculations;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 40),
        SectionHeader(step: 4, title: context.l10n.resultsStep),
        const SizedBox(height: 24),
        for (final split in splits)
          _SplitCard(
            key: ValueKey(split.personId),
            controller: controller,
            split: split,
          ),
        if (splits.isNotEmpty) ...[
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: Builder(
              // Own context so the iPad share popover anchors to this button.
              builder: (buttonContext) => FilledButton.icon(
                onPressed: () => _shareWithGroup(buttonContext),
                icon: const Icon(Icons.ios_share),
                label: Text(context.l10n.shareWithGroup),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
          ),
          const SizedBox(height: 24),
          CombinedTotalRow(
            amount: controller.summedTotal ?? 0.0,
            currency: controller.parsedBill!.currency,
            selectedCount: controller.selectedForSumming.length,
            totalCount: controller.people.length,
            onTap: () => _showSelectionSheet(context),
            isEnabled: controller.selectedForSumming.isNotEmpty,
          ),
        ],
      ],
    );
  }
}

class _PersonAvatar extends StatelessWidget {
  const _PersonAvatar({required this.person, required this.size});

  final Person person;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colorTheme = PersonColors.getColorTheme(person.color);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: colorTheme['unselected'],
        borderRadius: BorderRadius.circular(size / 2),
      ),
      child: Center(
        child: Text(
          person.name[0].toUpperCase(),
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: colorTheme['text'],
          ),
        ),
      ),
    );
  }
}

class _SplitCard extends StatelessWidget {
  const _SplitCard({super.key, required this.controller, required this.split});

  final BillSplitController controller;
  final SplitCalculation split;

  @override
  Widget build(BuildContext context) {
    final person = controller.personById(split.personId);
    if (person == null) return const SizedBox.shrink();

    final colors = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final isSelected = controller.isSelectedForSumming(split.personId);
    final isExpanded = controller.isExpanded(split.personId);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Column(
        children: [
          GestureDetector(
            onTap: () => controller.toggleSumSelection(split.personId),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  _PersonAvatar(person: person, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      person.name,
                      style: textTheme.titleMedium?.copyWith(
                        color: colors.primary,
                      ),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    BillProcessor.formatCurrency(
                      split.totalOwed,
                      controller.parsedBill!.currency,
                    ),
                    style: textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: colors.primary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    isSelected
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked,
                    color: isSelected
                        ? colors.primary
                        : colors.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: SizedBox(
              width: double.infinity,
              child: TextButton(
                onPressed: () => controller.toggleExpanded(split.personId),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  isExpanded
                      ? context.l10n.hideSummary
                      : context.l10n.viewSummary,
                  style: TextStyle(fontSize: 12, color: colors.primary),
                ),
              ),
            ),
          ),
          if (isExpanded)
            _SplitBreakdownPanel(
              split: split,
              currency: controller.parsedBill!.currency,
            ),
        ],
      ),
    );
  }
}

class _SplitBreakdownPanel extends StatelessWidget {
  const _SplitBreakdownPanel({required this.split, required this.currency});

  final SplitCalculation split;
  final String currency;

  void _share(BuildContext buttonContext) {
    // iPad shows the share sheet as a popover and needs an anchor rect;
    // without one the share call fails on iPad.
    final box = buttonContext.findRenderObject() as RenderBox?;
    final origin = box == null
        ? null
        : box.localToGlobal(Offset.zero) & box.size;

    SharePlus.instance.share(
      ShareParams(
        text: buildShareText(split, currency, l10n: buttonContext.l10n),
        subject: buttonContext.l10n.shareSubject(split.personName),
        sharePositionOrigin: origin,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final breakdown = split.breakdown;
    final colors = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    final headingStyle = Theme.of(context).textTheme.titleSmall
        ?.copyWith(color: colors.onSurface, fontWeight: FontWeight.bold);
    final hasFees =
        breakdown.taxShare > 0 ||
        breakdown.serviceChargeShare > 0 ||
        breakdown.otherChargesShare > 0 ||
        breakdown.discountShare > 0;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: const BorderRadius.only(
          bottomLeft: Radius.circular(12),
          bottomRight: Radius.circular(12),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (breakdown.items.isNotEmpty) ...[
            Text(l10n.assignedItems, style: headingStyle),
            const SizedBox(height: 8),
            for (final item in breakdown.items)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        item.description,
                        style: TextStyle(
                          fontSize: 12,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                    Text(
                      BillProcessor.formatCurrency(item.totalPrice, currency),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: colors.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 16),
          ] else ...[
            _NoItemsNote(name: split.personName),
            const SizedBox(height: 16),
          ],
          if (hasFees) ...[
            Text(l10n.feesAndCharges, style: headingStyle),
            const SizedBox(height: 8),
            if (breakdown.taxShare > 0)
              _FeeRow(l10n.tax, breakdown.taxShare, currency),
            if (breakdown.serviceChargeShare > 0)
              _FeeRow(l10n.serviceFee, breakdown.serviceChargeShare, currency),
            if (breakdown.otherChargesShare > 0)
              _FeeRow(l10n.otherCharges, breakdown.otherChargesShare, currency),
            if (breakdown.discountShare > 0)
              _FeeRow(
                l10n.discount,
                -breakdown.discountShare,
                currency,
                isDiscount: true,
              ),
            const SizedBox(height: 16),
          ],
          SizedBox(
            width: double.infinity,
            child: Builder(
              // Own context so the iPad share popover anchors to this button.
              builder: (buttonContext) => ElevatedButton.icon(
                onPressed: () => _share(buttonContext),
                icon: const Icon(Icons.share),
                label: Text(l10n.shareDetails),
                style: ElevatedButton.styleFrom(
                  backgroundColor: colors.primary,
                  foregroundColor: colors.onPrimary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NoItemsNote extends StatelessWidget {
  const _NoItemsNote({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.primaryContainer.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: colors.primary.withValues(alpha: 0.2),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.info_outline, size: 16, color: colors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  context.l10n.nothingAssignedYet(name),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: colors.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            context.l10n.nothingAssignedBody,
            style: TextStyle(
              fontSize: 10,
              color: colors.onSurfaceVariant,
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }
}

class _FeeRow extends StatelessWidget {
  const _FeeRow(
    this.label,
    this.amount,
    this.currency, {
    this.isDiscount = false,
  });

  final String label;
  final double amount;
  final String currency;
  final bool isDiscount;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
          ),
          Text(
            '${isDiscount ? '-' : ''}${BillProcessor.formatCurrency(amount.abs(), currency)}',
            style: TextStyle(
              fontSize: 12,
              color: isDiscount ? colors.error : colors.onSurfaceVariant,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _CombinedTotalSheet extends StatelessWidget {
  const _CombinedTotalSheet({required this.controller});

  final BillSplitController controller;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.l10n.selectPeopleCombined,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 16),
          for (final person in controller.people)
            ListTile(
              leading: _PersonAvatar(person: person, size: 32),
              title: Text(person.name),
              trailing: Checkbox(
                value: controller.isSelectedForSumming(person.id),
                onChanged: (_) => controller.toggleSumSelection(person.id),
              ),
              onTap: () => controller.toggleSumSelection(person.id),
            ),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(context.l10n.done),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: () {
                    controller.clearSumSelection();
                    Navigator.pop(context);
                  },
                  child: Text(context.l10n.clearAll),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
