import 'package:intl/intl.dart';

import '../models/bill_models.dart';

class BillProcessor {
  static List<SplitCalculation> calculateSplits(
    ParsedBill? bill,
    List<Person> people,
    ItemAssignments assignments,
  ) {
    if (bill == null || people.isEmpty) {
      return [];
    }

    final results = people
        .map(
          (person) => SplitCalculation(
            personId: person.id,
            personName: person.name,
            itemsValue: 0.0,
            sharedCostsAndDiscounts: 0.0,
            totalOwed: 0.0,
            breakdown: SplitBreakdown(
              items: [],
              sharedItemContributions: [],
              taxShare: 0.0,
              serviceChargeShare: 0.0,
              otherChargesShare: 0.0,
              discountShare: 0.0,
              proportion: 0.0,
            ),
          ),
        )
        .toList();

    // 1. Assign item costs based on assignment type (simple or quantity-based)
    for (final item in bill.items) {
      final owner = assignments[item.id];

      if (owner is List && owner.isNotEmpty) {
        // Simple assignment (for single quantity items or cost-split)
        final simpleAssignment = owner.cast<String>();
        final numAssignees = simpleAssignment
            .where((id) => results.any((p) => p.personId == id))
            .length;
        if (numAssignees == 0) continue;
        final pricePerAssignee = item.totalPrice / numAssignees;

        // Create shared item contribution if multiple people are sharing
        final sharedContribution = numAssignees > 1
            ? SharedItemContribution(
                description: item.description,
                amount: pricePerAssignee,
              )
            : null;

        for (final personId in simpleAssignment) {
          // Ignore stale assignments for people who were removed.
          if (!results.any((p) => p.personId == personId)) continue;
          final personResult = results.firstWhere(
            (p) => p.personId == personId,
            orElse: () => throw Exception('Person not found: $personId'),
          );

          // Add shared contribution to the person's breakdown
          final updatedSharedContributions = sharedContribution != null
              ? [
                  ...personResult.breakdown.sharedItemContributions,
                  sharedContribution,
                ]
              : personResult.breakdown.sharedItemContributions;

          final newPersonResult = SplitCalculation(
            personId: personResult.personId,
            personName: personResult.personName,
            itemsValue: personResult.itemsValue + pricePerAssignee,
            sharedCostsAndDiscounts: personResult.sharedCostsAndDiscounts,
            totalOwed: personResult.totalOwed,
            breakdown: SplitBreakdown(
              items: [
                ...personResult.breakdown.items,
                BillItem(
                  id: item.id,
                  description: item.description,
                  quantity: item.quantity,
                  unitPrice: item.unitPrice,
                  totalPrice: pricePerAssignee,
                ),
              ],
              sharedItemContributions: updatedSharedContributions,
              taxShare: personResult.breakdown.taxShare,
              serviceChargeShare: personResult.breakdown.serviceChargeShare,
              otherChargesShare: personResult.breakdown.otherChargesShare,
              discountShare: personResult.breakdown.discountShare,
              proportion: personResult.breakdown.proportion,
            ),
          );
          final index = results.indexWhere((p) => p.personId == personId);
          results[index] = newPersonResult;
        }
      } else if (owner is Map && owner.isNotEmpty) {
        // Quantity assignment
        final quantityAssignment = owner.cast<String, int>();
        final unitPrice = item.quantity > 0
            ? item.totalPrice / item.quantity
            : 0.0;

        for (final entry in quantityAssignment.entries) {
          final personId = entry.key;
          final quantity = entry.value;

          if (quantity > 0 && results.any((p) => p.personId == personId)) {
            final personResult = results.firstWhere(
              (p) => p.personId == personId,
              orElse: () => throw Exception('Person not found: $personId'),
            );
            final valueForPerson = unitPrice * quantity;
            final newPersonResult = SplitCalculation(
              personId: personResult.personId,
              personName: personResult.personName,
              itemsValue: personResult.itemsValue + valueForPerson,
              sharedCostsAndDiscounts: personResult.sharedCostsAndDiscounts,
              totalOwed: personResult.totalOwed,
              breakdown: SplitBreakdown(
                items: [
                  ...personResult.breakdown.items,
                  BillItem(
                    id: item.id,
                    description: item.description,
                    quantity: item.quantity,
                    unitPrice: unitPrice,
                    totalPrice: valueForPerson,
                    assignedQuantity: quantity,
                  ),
                ],
                sharedItemContributions:
                    personResult.breakdown.sharedItemContributions,
                taxShare: personResult.breakdown.taxShare,
                serviceChargeShare: personResult.breakdown.serviceChargeShare,
                otherChargesShare: personResult.breakdown.otherChargesShare,
                discountShare: personResult.breakdown.discountShare,
                proportion: personResult.breakdown.proportion,
              ),
            );
            final index = results.indexWhere((p) => p.personId == personId);
            results[index] = newPersonResult;
          }
        }
      }
    }

    // 2. Totals. Shared charges are split in proportion to each person's
    //    share of the WHOLE bill's items, so charges belonging to items nobody
    //    has claimed yet stay unassigned instead of landing on whoever has items.
    final totalAssignedValue = results.fold<double>(
      0.0,
      (sum, p) => sum + p.itemsValue,
    );
    final totalItemsValue = bill.items.fold<double>(
      0.0,
      (sum, i) => sum + i.totalPrice,
    );

    final totalDiscounts = bill.discounts.fold<double>(
      0.0,
      (sum, d) => sum + d.amount,
    );
    final totalTaxes = bill.taxes.fold<double>(0.0, (sum, t) => sum + t.amount);
    final totalServiceCharges = bill.serviceCharges.fold<double>(
      0.0,
      (sum, sc) => sum + sc.amount,
    );
    final totalOtherCharges = bill.otherCharges.fold<double>(
      0.0,
      (sum, oc) => sum + oc.amount,
    );

    final everythingAssigned =
        totalItemsValue > 0 &&
        (totalAssignedValue - totalItemsValue).abs() < 0.005;

    // 3. Distribute discounts, taxes, service and other charges.
    for (int i = 0; i < results.length; i++) {
      final personResult = results[i];
      final proportion = totalItemsValue > 0
          ? personResult.itemsValue / totalItemsValue
          : 0.0;

      final taxShare = totalTaxes * proportion;
      final serviceChargeShare = totalServiceCharges * proportion;
      final otherChargesShare = totalOtherCharges * proportion;
      final discountShare = totalDiscounts * proportion;

      final sharedCostsAndDiscounts =
          (taxShare + serviceChargeShare + otherChargesShare) - discountShare;

      results[i] = SplitCalculation(
        personId: personResult.personId,
        personName: personResult.personName,
        itemsValue: personResult.itemsValue,
        sharedCostsAndDiscounts: sharedCostsAndDiscounts,
        totalOwed: personResult.itemsValue + sharedCostsAndDiscounts,
        breakdown: SplitBreakdown(
          items: personResult.breakdown.items,
          sharedItemContributions:
              personResult.breakdown.sharedItemContributions,
          taxShare: taxShare,
          serviceChargeShare: serviceChargeShare,
          otherChargesShare: otherChargesShare,
          discountShare: discountShare,
          proportion: proportion,
        ),
      );
    }

    // 4. Round to cents so the shares add up exactly. Once every item is
    //    assigned the shares must add up to the bill's grand total; before
    //    that they add up to the assigned portion only.
    final rawSum = results.fold<double>(0.0, (sum, r) => sum + r.totalOwed);
    final targetTotal = everythingAssigned && bill.grandTotal != null
        ? bill.grandTotal!
        : rawSum;
    return _roundToCents(results, targetTotal);
  }

  /// Rounds each share to whole cents (largest-remainder method) so that the
  /// rounded shares sum exactly to [target], rounded to cents.
  static List<SplitCalculation> _roundToCents(
    List<SplitCalculation> results,
    double target,
  ) {
    if (results.isEmpty) return results;
    final rawSum = results.fold<double>(0.0, (sum, r) => sum + r.totalOwed);
    final scale = rawSum.abs() > 1e-9 ? target / rawSum : 0.0;
    final exact = results
        .map((r) => rawSum.abs() > 1e-9 ? r.totalOwed * scale * 100 : 0.0)
        .toList();
    final cents = exact.map((c) => c.floor()).toList();
    var remaining =
        (target * 100).round() - cents.fold<int>(0, (s, c) => s + c);
    final order = List<int>.generate(results.length, (i) => i)
      ..sort((a, b) => (exact[b] - cents[b]).compareTo(exact[a] - cents[a]));
    for (var k = 0; remaining > 0 && k < order.length; k++, remaining--) {
      cents[order[k]] += 1;
    }
    return [
      for (var i = 0; i < results.length; i++)
        SplitCalculation(
          personId: results[i].personId,
          personName: results[i].personName,
          itemsValue: results[i].itemsValue,
          sharedCostsAndDiscounts: results[i].sharedCostsAndDiscounts,
          totalOwed: cents[i] / 100,
          breakdown: results[i].breakdown,
        ),
    ];
  }

  /// Writes amounts the Arabic way, "14.50 ر.س", for Arab currencies.
  /// Set by the app from its language; the digits stay 0–9.
  static bool arabicStyle = false;

  /// Currencies divided into 1000 fils or baisa, shown with 3 decimals.
  static const _threeDecimals = {
    'KWD',
    'BHD',
    'OMR',
    'JOD',
    'TND',
    'IQD',
    'LYD',
  };

  static const _arabicSymbols = {
    'SAR': 'ر.س', 'AED': 'د.إ', 'KWD': 'د.ك', 'QAR': 'ر.ق', 'OMR': 'ر.ع', //
    'BHD': 'د.ب', 'JOD': 'د.أ', 'EGP': 'ج.م', 'LBP': 'ل.ل', 'SYP': 'ل.س',
    'IQD': 'د.ع', 'LYD': 'د.ل', 'TND': 'د.ت', 'DZD': 'د.ج', 'MAD': 'د.م',
  };

  /// The currency's short name for labels: "ر.س" in Arabic for Arab
  /// currencies, the code otherwise ("SAR").
  static String currencyLabel(String currency) =>
      (arabicStyle ? _arabicSymbols[currency.toUpperCase()] : null) ?? currency;

  static String formatCurrency(double? amount, String currency) {
    if (amount == null) return 'N/A';

    final code = currency.toUpperCase();
    final decimals = _threeDecimals.contains(code) ? 3 : 2;
    final arabicSymbol = arabicStyle ? _arabicSymbols[code] : null;
    if (arabicSymbol != null) {
      final number = NumberFormat('#,##0.${'0' * decimals}', 'en_US');
      return '${number.format(amount)} $arabicSymbol';
    }

    try {
      final formatter = NumberFormat.currency(
        locale: 'en_US',
        symbol: _getCurrencySymbol(currency),
        decimalDigits: decimals,
      );
      return formatter.format(amount);
    } catch (error) {
      final formatter = NumberFormat('#,##0.00', 'en_US');
      return '${_getCurrencySymbol(currency)} ${formatter.format(amount)}';
    }
  }

  static String _getCurrencySymbol(String currency) {
    switch (currency.toUpperCase()) {
      case 'USD':
        return '\$';
      case 'EUR':
        return '€';
      case 'GBP':
        return '£';
      case 'JPY':
        return '¥';
      case 'CAD':
        return 'C\$';
      case 'AUD':
        return 'A\$';
      default:
        return currency;
    }
  }
}
