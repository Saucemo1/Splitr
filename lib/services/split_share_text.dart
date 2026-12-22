import 'package:flutter/widgets.dart' show Locale;

import '../l10n/app_localizations.dart';
import '../models/bill_models.dart';
import 'bill_processor.dart';

AppLocalizations get _english => lookupAppLocalizations(const Locale('en'));

/// Splitr on the App Store. Without a country, so it opens each person's own.
const appStoreLink = 'https://apps.apple.com/app/id6752111525';

/// The message that goes with a ticket's picture: the picture says the rest.
String pictureMessage(AppLocalizations l10n) =>
    '${l10n.generatedBySplitr} $appStoreLink';

/// Someone's part of the bill in words, for when there is no picture to
/// send, in the language of [l10n] (English by default).
String buildShareText(
  SplitCalculation split,
  String currency, {
  AppLocalizations? l10n,
}) {
  final l = l10n ?? _english;
  String money(double amount) => BillProcessor.formatCurrency(amount, currency);
  final breakdown = split.breakdown;
  final buffer = StringBuffer();

  // Header
  buffer.writeln(l.shareHeader(split.personName));
  buffer.writeln('=' * 40);
  buffer.writeln();

  // Total amount
  buffer.writeln(
    l.shareTotalAmount(BillProcessor.formatWithCode(split.totalOwed, currency)),
  );
  buffer.writeln();

  // Assigned Items
  if (breakdown.items.isNotEmpty) {
    buffer.writeln(l.shareAssignedItems);
    for (final item in breakdown.items) {
      // A shared item gets no count: its units aren't this person's alone.
      final units = item.assignedQuantity;
      final count = units == null ? '' : ' (${l.quantitySuffix(units)})';
      buffer.writeln('• ${item.description}$count - ${money(item.totalPrice)}');
    }
    buffer.writeln();
  }

  // Shared Items
  if (breakdown.sharedItemContributions.isNotEmpty) {
    buffer.writeln(l.shareSharedItems);
    for (final contribution in breakdown.sharedItemContributions) {
      buffer.writeln(
        '• ${contribution.description} - ${money(contribution.amount)}',
      );
    }
    buffer.writeln();
  }

  // Fees & Charges
  if (breakdown.taxShare > 0 ||
      breakdown.serviceChargeShare > 0 ||
      breakdown.otherChargesShare > 0 ||
      breakdown.discountShare > 0) {
    buffer.writeln(l.shareFees);
    if (breakdown.taxShare > 0) {
      buffer.writeln('• ${l.tax}: ${money(breakdown.taxShare)}');
    }
    if (breakdown.serviceChargeShare > 0) {
      buffer.writeln(
        '• ${l.serviceFee}: ${money(breakdown.serviceChargeShare)}',
      );
    }
    if (breakdown.otherChargesShare > 0) {
      buffer.writeln(
        '• ${l.otherCharges}: ${money(breakdown.otherChargesShare)}',
      );
    }
    if (breakdown.discountShare > 0) {
      buffer.writeln('• ${l.discount}: -${money(breakdown.discountShare)}');
    }
    buffer.writeln();
  }

  // Breakdown summary
  buffer.writeln(l.shareBreakdown);
  buffer.writeln('• ${l.shareItemsValue}: ${money(split.itemsValue)}');
  buffer.writeln(
    '• ${l.shareSharedCosts}: ${money(split.sharedCostsAndDiscounts)}',
  );
  buffer.writeln('• ${l.total}: ${money(split.totalOwed)}');
  buffer.writeln();

  // Footer
  buffer.writeln(l.shareFooter);

  return buffer.toString();
}

/// The whole bill in words, for when there is no picture to send: each person and what they owe, with the
/// items behind it, and anything nobody has been assigned yet.
String buildGroupShareText({
  required List<SplitCalculation> splits,
  required String currency,
  required double billTotal,
  required double notAssigned,
  AppLocalizations? l10n,
}) {
  final l = l10n ?? _english;
  String money(double amount) => BillProcessor.formatCurrency(amount, currency);
  final buffer = StringBuffer()
    ..writeln(l.groupOurBill(BillProcessor.formatWithCode(billTotal, currency)))
    ..writeln();

  for (final split in splits) {
    final items = [
      for (final item in split.breakdown.items) itemHadLabel(item),
    ];
    buffer.writeln('• ${split.personName}: ${money(split.totalOwed)}');
    if (items.isNotEmpty) buffer.writeln('   ${items.join(l.listSeparator)}');
  }

  if (notAssigned > 0) {
    buffer
      ..writeln()
      ..writeln(l.groupNotAssigned(money(notAssigned)));
  }

  buffer
    ..writeln()
    ..write(l.groupFooter);
  return buffer.toString();
}

/// How one item reads in a person's list: "2× Beer" when they have two or
/// more units of it, else just its name (also when they share it, since a
/// share of 2 teas between three people is not 2 teas each).
String itemHadLabel(BillItem item) {
  final units = item.assignedQuantity ?? 1;
  return units > 1 ? '$units× ${item.description}' : item.description;
}
