import 'package:material_ui/material_ui.dart';

import '../../controllers/bill_split_controller.dart';
import '../../l10n/l10n.dart';
import '../../models/bill_models.dart';
import '../../services/bill_processor.dart';
import '../../ui/end_amount.dart';

/// The end of the receipt: items, each charge, and the total in large
/// print, with a check of the items against the receipt's own subtotal.
class BillTotals extends StatelessWidget {
  const BillTotals({super.key, required this.controller});

  final BillSplitController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    final bill = controller.parsedBill!;
    final totals = controller.effectiveTotals;
    final edited = controller.hasAnyEditedItems;
    final orange = edited ? Colors.orange.shade800 : null;
    String money(double? amount) =>
        BillProcessor.formatCurrency(amount, bill.currency);
    final subtotal = bill.subtotal;
    final matches =
        subtotal != null && ((totals.itemsTotal - subtotal) * 100).round() == 0;

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Row(l10n.items, money(totals.itemsTotal), color: orange),
          for (final Charge d in bill.discounts)
            _Row(
              d.description,
              '- ${money(d.amount)}',
              color: Colors.green.shade800,
            ),
          for (final Charge c in [
            ...bill.taxes,
            ...bill.serviceCharges,
            ...bill.otherCharges,
          ])
            _Row(c.description, money(c.amount)),
          Container(
            height: 2.5,
            margin: const EdgeInsets.only(top: 8, bottom: 10),
            color: colors.onSurface,
          ),
          _Row(l10n.total, money(totals.grandTotal), big: true, color: orange),
          // Items that differ from the receipt's subtotal, over or under, get
          // no line unless someone edited them.
          if (subtotal != null && (controller.isCorrected || matches))
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                spacing: 6,
                children: [
                  Icon(
                    matches ? Icons.check : Icons.edit_outlined,
                    size: 16,
                    color: matches
                        ? Colors.green.shade800
                        : colors.onSurfaceVariant,
                  ),
                  Expanded(
                    child: Text(
                      matches
                          ? l10n.itemsMatchReceipt
                          : l10n.editedReceiptSaid(money(subtotal)),
                      style: TextStyle(
                        fontSize: 13,
                        color: matches
                            ? Colors.green.shade800
                            : colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value, {this.big = false, this.color});

  final String label;
  final String value;
  final bool big;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final style = big
        ? const TextStyle(fontSize: 25, fontWeight: FontWeight.w800)
        : const TextStyle(fontSize: 14.5);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          Expanded(
            child: big
                ? FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(label, style: style),
                  )
                : Text(label, style: style),
          ),
          EndAmount(
            value,
            style: style.copyWith(color: color),
            share: big ? 0.55 : 0.4,
          ),
        ],
      ),
    );
  }
}
