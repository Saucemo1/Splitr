import '../../l10n/l10n.dart';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../controllers/bill_split_controller.dart';
import '../../models/bill_models.dart';
import '../../services/bill_processor.dart';
import '../../services/split_share_text.dart';
import 'person_face.dart';

/// Opens the share sheet with everyone's share and what they had.
void shareWithGroup(BuildContext buttonContext, BillSplitController c) {
  // iPad shows the share sheet as a popover anchored to the button.
  final box = buttonContext.findRenderObject() as RenderBox?;
  final origin = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
  HapticFeedback.lightImpact();
  c.markShared();
  SharePlus.instance.share(
    ShareParams(
      text: buildGroupShareText(
        splits: c.splitsLargestFirst,
        currency: c.parsedBill!.currency,
        billTotal: c.effectiveTotals.grandTotal,
        notAssigned: c.remainingToAssign,
        l10n: buttonContext.l10n,
      ),
      subject: buttonContext.l10n.ourBill,
      sharePositionOrigin: origin,
    ),
  );
}

/// What each person owes, largest first, with what they had one tap away,
/// and the button that sends it all to the group.
class SplitResultsSection extends StatelessWidget {
  const SplitResultsSection({super.key, required this.controller});

  final BillSplitController controller;

  @override
  Widget build(BuildContext context) {
    final splits = controller.splitsLargestFirst;
    final bill = controller.parsedBill!;
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    final initials = initialsFor(controller.people);
    final remaining = controller.remainingToAssign;
    String money(double amount) =>
        BillProcessor.formatCurrency(amount, bill.currency);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 28),
        Text(
          l10n.everyonesShare,
          style: Theme.of(context).textTheme.titleLarge
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 12),
        Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var i = 0; i < splits.length; i++) ...[
                if (i > 0)
                  Divider(height: 1, indent: 66, color: colors.outline),
                _ShareRow(
                  key: ValueKey(splits[i].personId),
                  controller: controller,
                  split: splits[i],
                  initials: initials,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Icon(
              remaining == 0 ? Icons.check_circle : Icons.info_outline,
              size: 18,
              color: remaining == 0
                  ? Colors.green.shade700
                  : Colors.orange.shade800,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                remaining == 0
                    ? l10n.addsUpTo(
                        money(controller.effectiveTotals.grandTotal),
                      )
                    : l10n.notAssignedYet(money(remaining)),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: remaining == 0
                      ? Colors.green.shade800
                      : Colors.orange.shade900,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        SizedBox(
          width: double.infinity,
          height: 52,
          child: Builder(
            // Own context so the iPad share popover anchors to this button.
            builder: (buttonContext) => FilledButton.icon(
              onPressed: () => shareWithGroup(buttonContext, controller),
              icon: const Icon(Icons.ios_share),
              label: Text(l10n.shareWithGroup),
              style: FilledButton.styleFrom(
                shape: const StadiumBorder(),
                textStyle: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Center(
          child: Text(
            l10n.shareWithGroupHint,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
          ),
        ),
      ],
    );
  }
}

class _ShareRow extends StatelessWidget {
  const _ShareRow({
    super.key,
    required this.controller,
    required this.split,
    required this.initials,
  });

  final BillSplitController controller;
  final SplitCalculation split;
  final Map<String, String> initials;

  @override
  Widget build(BuildContext context) {
    final person = controller.personById(split.personId);
    if (person == null) return const SizedBox.shrink();
    final colors = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    final currency = controller.parsedBill!.currency;
    final isExpanded = controller.isExpanded(split.personId);
    final had = [
      for (final item in split.breakdown.items)
        (item.assignedQuantity ?? item.quantity) > 1
            ? '${item.assignedQuantity ?? item.quantity}× ${item.description}'
            : item.description,
    ].join(l10n.listSeparator);

    return Column(
      children: [
        InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            controller.toggleExpanded(split.personId);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                PersonFace(
                  person: person,
                  initials: initials[person.id] ?? '',
                  size: 36,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        person.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (had.isNotEmpty)
                        Text(
                          had,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  BillProcessor.formatCurrency(split.totalOwed, currency),
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: colors.primary,
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  isExpanded ? Icons.expand_less : Icons.expand_more,
                  size: 20,
                  color: colors.onSurfaceVariant,
                  semanticLabel: isExpanded
                      ? l10n.hideSummary
                      : l10n.viewSummary,
                ),
              ],
            ),
          ),
        ),
        if (isExpanded) _SplitBreakdownPanel(split: split, currency: currency),
      ],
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
