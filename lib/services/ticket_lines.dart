import '../l10n/app_localizations.dart';
import '../models/bill_models.dart';
import 'bill_processor.dart';

/// One line of a person's ticket: "Mango juice", "2 × 60.00", 120.00. For a
/// shared item the detail is "180.00 shared by", then the faces of [sharers],
/// theirs first.
typedef TicketLine = ({
  String label,
  String? detail,
  List<Person> sharers,
  double amount,
});

/// What a person's ticket lists: their items, then their part of each
/// charge. The amounts are rounded as shown and always add up to what they
/// owe: a leftover cent goes to a charge, or else to the biggest item.
///
/// [sharersOf] says who pays for an item not split by units.
List<TicketLine> ticketLines(
  SplitCalculation split,
  String currency, {
  required List<Person> Function(String itemId) sharersOf,
  required AppLocalizations l10n,
}) {
  final unit = [1, 10, 100, 1000][BillProcessor.decimalsFor(currency)];
  int units(double amount) => (amount * unit).round();

  final b = split.breakdown;
  List<Person> sharers(BillItem item) {
    if (item.assignedQuantity != null) return const [];
    final all = sharersOf(item.id);
    return [
      ...all.where((p) => p.id == split.personId),
      ...all.where((p) => p.id != split.personId),
    ];
  }

  final labels = <(String, String?, List<Person>)>[
    for (final item in b.items)
      if (sharers(item) case final who)
        (item.description, _detail(item, currency, who.length, l10n), who),
  ];
  final amounts = [for (final item in b.items) units(item.totalPrice)];
  final charges = [
    (l10n.tax, b.taxShare),
    (l10n.serviceFee, b.serviceChargeShare),
    (l10n.otherCharges, b.otherChargesShare),
    (l10n.discount, -b.discountShare),
  ].where((c) => units(c.$2) != 0).toList();
  for (final (label, amount) in charges) {
    labels.add((label, null, const []));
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
    for (final (i, (label, detail, sharers)) in labels.indexed)
      (
        label: label,
        detail: detail,
        sharers: sharers,
        amount: amounts[i] / unit,
      ),
  ];
}

/// "3 × 60.00" for units that are all theirs, "2 of 4 · 60.00 each" for some
/// of them, "180.00 shared by" for a shared item, null for a single item that
/// is all theirs.
String? _detail(
  BillItem item,
  String currency,
  int sharers,
  AppLocalizations l10n,
) {
  String money(double amount) => BillProcessor.formatCurrency(amount, currency);
  final own = item.assignedQuantity;
  if (own == null) return l10n.priceSharedBy(money(item.totalPrice * sharers));
  if (item.quantity <= 1) return null;
  final each = money(item.totalPrice / own);
  return own < item.quantity
      ? l10n.someOfUnits(own, item.quantity, each)
      : l10n.quantityTimesPrice(own, each);
}
