import '../../l10n/l10n.dart';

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
            context.l10n.billTotal,
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(color: colors.primary),
          ),
          const SizedBox(height: 16),
          _SummaryRow(
            context.l10n.items,
            money(totals.itemsTotal),
            isOrange: hasEdits,
          ),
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
            context.l10n.total,
            money(totals.grandTotal),
            isTotal: true,
            isOrange: hasEdits,
          ),
          // Items over the receipt's subtotal get no line: the edits or the
          // misread price already show in the items above.
          if (bill.subtotal case final subtotal?
              when !_itemsOverReceipt(
                totals.itemsTotal,
                subtotal,
                hasEdits,
              )) ...[
            const SizedBox(height: 8),
            _ReceiptCheck(
              itemsTotal: totals.itemsTotal,
              receiptSubtotal: subtotal,
              hasEdits: hasEdits,
              money: money,
            ),
          ],
        ],
      ),
    );
  }
}

bool _itemsOverReceipt(double itemsTotal, double subtotal, bool hasEdits) =>
    !hasEdits && ((itemsTotal - subtotal) * 100).round() > 0;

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
    final l10n = context.l10n;
    final difference = ((itemsTotal - receiptSubtotal) * 100).round() / 100;

    final (IconData icon, Color color, String text) = switch (difference) {
      0.0 => (
        Icons.check_circle_outline,
        Colors.green.shade700,
        l10n.itemsMatchReceipt,
      ),
      _ when hasEdits => (
        Icons.edit_outlined,
        colors.onSurfaceVariant,
        l10n.editedReceiptSaid(money(receiptSubtotal)),
      ),
      < 0 => (
        Icons.info_outline,
        Colors.orange.shade800,
        l10n.itemsLessThanReceipt(money(-difference), money(receiptSubtotal)),
      ),
      _ => (
        Icons.edit_outlined,
        colors.onSurfaceVariant,
        l10n.editedReceiptSaid(money(receiptSubtotal)),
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
          Flexible(
            child: Text(
              label,
              style: TextStyle(fontWeight: weight, color: colors.onSurface),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            value,
            style: TextStyle(fontWeight: weight, color: valueColor),
          ),
        ],
      ),
    );
  }
}
