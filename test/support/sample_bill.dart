import 'package:split_the_check/models/bill_models.dart';

/// 3 beers at 5.00 and a 10.00 burger; no taxes, so totals are easy to read.
ParsedBill sampleBill() => ParsedBill(
  items: [
    BillItem(
      id: 'beer',
      description: 'Beer',
      quantity: 3,
      unitPrice: 5,
      totalPrice: 15,
    ),
    BillItem(id: 'burger', description: 'Burger', quantity: 1, totalPrice: 10),
  ],
  discounts: const [],
  taxes: const [],
  serviceCharges: const [],
  otherCharges: const [],
  grandTotal: 25,
  currency: 'USD',
);
