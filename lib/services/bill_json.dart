import 'dart:math';

import '../models/bill_models.dart';

/// Turns the bill JSON returned by the backend (the shape of
/// `ParsedBillJson` in functions/src/bill.ts) into a [ParsedBill], giving
/// each item an id. A missing grand total is worked out from the parts; a
/// missing subtotal stays missing, so the receipt check only compares
/// against a subtotal that was really printed.
ParsedBill parsedBillFromScanJson(Map<String, dynamic> json, {Random? random}) {
  final raw = GeminiParsedBill.fromJson(json);
  final seed = (random ?? Random()).nextInt(1 << 32);

  final items = [
    for (final (index, item) in raw.items.indexed)
      if (item.description.trim().isNotEmpty)
        BillItem(
          id: 'item-$seed-$index',
          description: item.description.trim(),
          quantity: item.quantity < 1 ? 1 : item.quantity,
          unitPrice: item.unitPrice,
          totalPrice: item.totalPrice,
        ),
  ];

  List<Charge> charges(List<GeminiCharge> list) => [
    for (final c in list) Charge(description: c.description, amount: c.amount),
  ];
  final discounts = charges(raw.discounts);
  final taxes = charges(raw.taxes);
  final serviceCharges = charges(raw.serviceCharges);
  final otherCharges = charges(raw.otherCharges);

  double sum(Iterable<double> values) => values.fold(0.0, (a, b) => a + b);
  final grandTotal =
      raw.grandTotal ??
      (raw.subtotal ?? sum(items.map((i) => i.totalPrice))) -
          sum(discounts.map((c) => c.amount)) +
          sum(taxes.map((c) => c.amount)) +
          sum(serviceCharges.map((c) => c.amount)) +
          sum(otherCharges.map((c) => c.amount));

  return ParsedBill(
    items: items,
    subtotal: raw.subtotal,
    discounts: discounts,
    taxes: taxes,
    serviceCharges: serviceCharges,
    otherCharges: otherCharges,
    grandTotal: grandTotal,
    currency: raw.currency.trim().isEmpty ? 'USD' : raw.currency.trim(),
  );
}
