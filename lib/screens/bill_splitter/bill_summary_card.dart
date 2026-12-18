import 'package:material_ui/material_ui.dart';

import '../../controllers/bill_split_controller.dart';
import '../../models/bill_models.dart';
import '../../services/bill_processor.dart';

/// Totals under the item list: subtotal, each charge and the grand total,
/// with edited amounts shown in orange.
class BillSummaryCard extends StatelessWidget {
  const BillSummaryCard({super.key, required this.controller});

  final BillSplitController controller;

  @override
  Widget build(BuildContext context) {
    final bill = controller.parsedBill!;
    final totals = controller.effectiveTotals;
    final hasEdits = controller.hasAnyEditedItems;
    final colors = Theme.of(context).colorScheme;
    String money(double? amount) =>
        BillProcessor.formatCurrency(amount, bill.currency);

    final hasCharges =
        bill.discounts.isNotEmpty ||
        bill.taxes.isNotEmpty ||
        bill.serviceCharges.isNotEmpty ||
        bill.otherCharges.isNotEmpty;

    List<Widget> chargeRows(List<Charge> charges) => [
      for (final c in charges)
        _SummaryRow('${c.description}:', money(c.amount)),
    ];

    return Container(
      margin: const EdgeInsets.only(top: 24),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        border: Border.all(color: colors.outline),
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Bill Summary',
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(color: colors.primary),
          ),
          const SizedBox(height: 16),
          if (bill.subtotal != null) ...[
            _SummaryRow('Original Subtotal:', money(bill.subtotal)),
            _SummaryRow(
              'Effective Subtotal:',
              money(totals.subtotal),
              isOrange: hasEdits,
            ),
          ] else
            _SummaryRow(
              'Subtotal:',
              money(totals.subtotal),
              isOrange: hasEdits,
            ),
          if (hasCharges) ...[
            const SizedBox(height: 8),
            Text(
              'Additional Charges',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: colors.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            for (final d in bill.discounts)
              _SummaryRow(
                '${d.description}:',
                '- ${money(d.amount)}',
                isDiscount: true,
              ),
            ...chargeRows(bill.taxes),
            ...chargeRows(bill.serviceCharges),
            ...chargeRows(bill.otherCharges),
          ] else
            const _SummaryRow('Additional Charges:', 'None', isLight: true),
          const Divider(),
          _SummaryRow('Original Grand Total:', money(bill.grandTotal)),
          _SummaryRow(
            'Effective Grand Total:',
            money(totals.grandTotal),
            isTotal: true,
            isOrange: hasEdits,
          ),
          _SummaryRow(
            'Calculated Items Total:',
            money(totals.itemsTotal),
            isLight: true,
            isOrange: hasEdits,
          ),
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow(
    this.label,
    this.value, {
    this.isTotal = false,
    this.isDiscount = false,
    this.isLight = false,
    this.isOrange = false,
  });

  final String label;
  final String value;
  final bool isTotal;
  final bool isDiscount;
  final bool isLight;
  final bool isOrange;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final weight = isTotal ? FontWeight.bold : FontWeight.normal;
    final valueColor = isOrange
        ? Colors.orange
        : isDiscount
        ? Colors.green
        : isTotal
        ? colors.primary
        : colors.onSurface;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontWeight: weight,
              color: isLight ? colors.onSurfaceVariant : colors.onSurface,
            ),
          ),
          Text(
            value,
            style: TextStyle(fontWeight: weight, color: valueColor),
          ),
        ],
      ),
    );
  }
}
