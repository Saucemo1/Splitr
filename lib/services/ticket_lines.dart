import '../l10n/app_localizations.dart';
import '../models/bill_models.dart';
import 'bill_processor.dart';

/// One line of a person's ticket: "Mango juice", "1 × 60.00", 60.00.
typedef TicketLine = ({String label, String? detail, double amount});

/// What a person's ticket lists: their items, then their part of each
/// charge. The amounts are rounded as shown and always add up to what they
/// owe: a leftover cent goes to a charge, or else to the biggest item.
///
/// [sharersOf] says how many people pay for an item not split by units.
List<TicketLine> ticketLines(
  SplitCalculation split,
  String currency, {
  required int Function(String itemId) sharersOf,
  required AppLocalizations l10n,
}) {
  final unit = [1, 10, 100, 1000][BillProcessor.decimalsFor(currency)];
  int units(double amount) => (amount * unit).round();

  final b = split.breakdown;
  final labels = <(String, String?)>[
    for (final item in b.items)
      (item.description, _detail(item, currency, sharersOf(item.id), l10n)),
  ];
  final amounts = [for (final item in b.items) units(item.totalPrice)];
  final charges = [
    (l10n.tax, b.taxShare),
    (l10n.serviceFee, b.serviceChargeShare),
    (l10n.otherCharges, b.otherChargesShare),
    (l10n.discount, -b.discountShare),
  ].where((c) => units(c.$2) != 0).toList();
  for (final (label, amount) in charges) {
    labels.add((label, null));
    amounts.add(units(amount));
  }
  if (amounts.isEmpty) return const [];

  final left = units(split.totalOwed) - amounts.fold<int>(0, (a, b) => a + b);
  // The biggest of the charges, or of the items when there are none.
  var into = charges.isEmpty ? 0 : b.items.length;
  for (var i = into; i < amounts.length; i++) {
    if (amounts[i] > amounts[into]) into = i;
  }
  amounts[into] += left;

  return [
    for (final (i, (label, detail)) in labels.indexed)
      (label: label, detail: detail, amount: amounts[i] / unit),
  ];
}

/// "1 × 60.00" for someone's own units, "2 × 60.00 ÷ 3" or "÷ 3" for a
/// shared item, null for a single item that is all theirs.
String? _detail(
  BillItem item,
  String currency,
  int sharers,
  AppLocalizations l10n,
) {
  String times(int quantity, double each) => l10n.quantityTimesPrice(
    quantity,
    BillProcessor.formatCurrency(each, currency),
  );
  final own = item.assignedQuantity;
  if (own != null) {
    return item.quantity > 1 ? times(own, item.totalPrice / own) : null;
  }
  final all = item.quantity > 1
      ? '${times(item.quantity, item.totalPrice * sharers / item.quantity)} '
      : '';
  return '$all÷ $sharers';
}
