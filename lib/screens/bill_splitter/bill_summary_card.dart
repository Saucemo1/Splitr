import 'package:material_ui/material_ui.dart';

import '../../controllers/bill_split_controller.dart';
import '../../models/bill_models.dart';
import '../../services/bill_processor.dart';

/// Totals under the item list in everyday words: items, each charge, the
/// total, and a check of the items against the receipt's own subtotal.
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

    List<Widget> chargeRows(List<Charge> charges) => [
      for (final c in charges) _SummaryRow(c.description, money(c.amount)),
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
            'Bill total',
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(color: colors.primary),
          ),
          const SizedBox(height: 16),
          _SummaryRow('Items', money(totals.itemsTotal), isOrange: hasEdits),
          for (final d in bill.discounts)
            _SummaryRow(
              d.description,
              '- ${money(d.amount)}',
              isDiscount: true,
            ),
          ...chargeRows(bill.taxes),
          ...chargeRows(bill.serviceCharges),
          ...chargeRows(bill.otherCharges),
          const Divider(),
          _SummaryRow(
            'Total',
            money(totals.grandTotal),
            isTotal: true,
            isOrange: hasEdits,
          ),
          if (bill.subtotal != null) ...[
            const SizedBox(height: 8),
            _ReceiptCheck(
              itemsTotal: totals.itemsTotal,
              receiptSubtotal: bill.subtotal!,
              hasEdits: hasEdits,
              money: money,
            ),
          ],
        ],
      ),
    );
  }
}

/// Compares the items with the subtotal printed on the receipt, so a missed
/// or misread item shows up before anyone pays.
class _ReceiptCheck extends StatelessWidget {
  const _ReceiptCheck({
    required this.itemsTotal,
    required this.receiptSubtotal,
    required this.hasEdits,
    required this.money,
  });

  final double itemsTotal;
  final double receiptSubtotal;
  final bool hasEdits;
  final String Function(double?) money;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final difference = ((itemsTotal - receiptSubtotal) * 100).round() / 100;

    final (IconData icon, Color color, String text) = switch (difference) {
      0.0 => (
        Icons.check_circle_outline,
        Colors.green.shade700,
        'Items match the receipt',
      ),
      _ when hasEdits => (
        Icons.edit_outlined,
        colors.onSurfaceVariant,
        'Edited · the receipt said ${money(receiptSubtotal)} for items',
      ),
      < 0 => (
        Icons.info_outline,
        Colors.orange.shade800,
        'Items are ${money(-difference)} less than the receipt '
            '(${money(receiptSubtotal)}). An item may be missing.',
      ),
      _ => (
        Icons.info_outline,
        Colors.orange.shade800,
        'Items are ${money(difference)} more than the receipt '
            '(${money(receiptSubtotal)}). Check for a misread price.',
      ),
    };

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text, style: TextStyle(fontSize: 13, color: color)),
        ),
      ],
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow(
    this.label,
    this.value, {
    this.isTotal = false,
    this.isDiscount = false,
    this.isOrange = false,
  });

  final String label;
  final String value;
  final bool isTotal;
  final bool isDiscount;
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
            style: TextStyle(fontWeight: weight, color: colors.onSurface),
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
