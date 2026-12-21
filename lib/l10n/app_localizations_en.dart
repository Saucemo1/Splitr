// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get switchLanguage => 'العربية';

  @override
  String get switchLanguageLabel => 'Switch to Arabic';

  @override
  String get appErrorMessage =>
      'Something went wrong.\nPlease restart the app.';

  @override
  String get restart => 'Restart';

  @override
  String get couldNotOpenImage =>
      'Could not open that image. Please try another one.';

  @override
  String get cameraPermissionTitle => 'Camera Permission Required';

  @override
  String get cameraPermissionBody =>
      'To take photos of bills, please allow camera access in Settings.';

  @override
  String get cancel => 'Cancel';

  @override
  String get openSettings => 'Open Settings';

  @override
  String get newBillTitle => 'Start a new bill?';

  @override
  String get newBillBody =>
      'This clears the receipt, the people and everything assigned.';

  @override
  String get keepBill => 'Keep this bill';

  @override
  String get startOver => 'Start over';

  @override
  String get startNewBill => 'Start a new bill';

  @override
  String get readingReceipt => 'Reading the receipt…';

  @override
  String get tryAgain => 'Try Again';

  @override
  String get errorNoFile => 'No file provided for scanning.';

  @override
  String get errorUnsupported =>
      'Scanning on the phone isn\'t available on this device.';

  @override
  String get errorUnreadable =>
      'Couldn\'t read that receipt. Try a sharper, well-lit photo.';

  @override
  String get errorNoItems =>
      'Couldn\'t find any items on that receipt. Try a flat, well-lit photo with the prices in view.';

  @override
  String get errorNetwork =>
      'Couldn\'t reach the scanner. Check your connection and try again.';

  @override
  String get errorGeneric => 'Something went wrong. Please try again.';

  @override
  String get personNameHint => 'Enter person\'s name';

  @override
  String get duplicateName => 'A person with this name already exists.';

  @override
  String removedPerson(String name) {
    return 'Removed $name';
  }

  @override
  String removePersonLabel(String name) {
    return 'Remove $name';
  }

  @override
  String get undo => 'Undo';

  @override
  String get noItemsFound => 'No items were found in the bill.';

  @override
  String deletedItem(String item) {
    return 'Deleted $item';
  }

  @override
  String assignToEveryone(String item) {
    return 'Assign $item to everyone';
  }

  @override
  String unassignEveryone(String item) {
    return 'Unassign everyone from $item';
  }

  @override
  String personUnits(String name, int count, int total) {
    return '$name, $count of $total';
  }

  @override
  String quantityTimesPrice(int quantity, String price) {
    return '$quantity x $price';
  }

  @override
  String get edited => 'EDITED';

  @override
  String get longPressTip => 'Long press to assign units.';

  @override
  String get billTotal => 'Bill total';

  @override
  String get items => 'Items';

  @override
  String get total => 'Total';

  @override
  String get itemsMatchReceipt => 'Items match the receipt';

  @override
  String editedReceiptSaid(String amount) {
    return 'Edited · the receipt said $amount for items';
  }

  @override
  String itemsLessThanReceipt(String difference, String subtotal) {
    return 'Items are $difference less than the receipt ($subtotal). An item may be missing.';
  }

  @override
  String itemsMoreThanReceipt(String difference, String subtotal) {
    return 'Items are $difference more than the receipt ($subtotal). Check for a misread price.';
  }

  @override
  String notAssignedYet(String amount) {
    return '$amount not assigned yet';
  }

  @override
  String get shareWithGroup => 'Share with the group';

  @override
  String get ourBill => 'Our bill';

  @override
  String get hideSummary => 'Hide Summary';

  @override
  String get viewSummary => 'View Summary';

  @override
  String get assignedItems => 'Assigned Items';

  @override
  String get feesAndCharges => 'Fees & Charges';

  @override
  String get tax => 'Tax';

  @override
  String get serviceFee => 'Service Fee';

  @override
  String get otherCharges => 'Other Charges';

  @override
  String get discount => 'Discount';

  @override
  String get shareDetails => 'Share Details';

  @override
  String shareSubject(String name) {
    return 'Bill Split Details - $name';
  }

  @override
  String nothingAssignedYet(String name) {
    return 'Nothing assigned yet';
  }

  @override
  String get nothingAssignedBody =>
      'They owe nothing until items are assigned to them. Tap their name on an item above to add it to their share.';

  @override
  String get done => 'Done';

  @override
  String get editItem => 'Edit Item';

  @override
  String get itemDescription => 'Item';

  @override
  String get itemDescriptionHint => 'e.g. Fries';

  @override
  String get quantity => 'Qty';

  @override
  String originalQuantity(int quantity) {
    return 'Was $quantity';
  }

  @override
  String get unitPrice => 'Price each';

  @override
  String get unitPriceHint => '0.00';

  @override
  String originalUnitPrice(String price) {
    return 'Was $price';
  }

  @override
  String get saveChanges => 'Save Changes';

  @override
  String get assignUnits => 'Assign Units';

  @override
  String unassignedUnits(int remaining, int total) {
    return 'Unassigned: $remaining / $total';
  }

  @override
  String remainingUnits(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Remaining to assign: $count units',
    );
    return '$_temp0';
  }

  @override
  String get allUnitsAssigned => 'All units assigned!';

  @override
  String get assign => 'Assign';

  @override
  String shareHeader(String name) {
    return '💰 Bill Split Details for $name';
  }

  @override
  String shareTotalAmount(String amount) {
    return '💵 Total Amount: $amount';
  }

  @override
  String get shareAssignedItems => '📋 Assigned Items:';

  @override
  String get shareSharedItems => '🤝 Shared Items:';

  @override
  String get shareFees => '💸 Fees & Charges:';

  @override
  String get shareBreakdown => '📊 Breakdown:';

  @override
  String get shareItemsValue => 'Items Value';

  @override
  String get shareSharedCosts => 'Shared Costs';

  @override
  String get shareFooter => 'Generated by Splitr 📱';

  @override
  String quantitySuffix(int quantity) {
    return '${quantity}x';
  }

  @override
  String groupOurBill(String amount) {
    return '🧾 Our bill: $amount';
  }

  @override
  String groupNotAssigned(String amount) {
    return 'Not assigned yet: $amount';
  }

  @override
  String get groupFooter =>
      'Includes each person\'s share of tax and service. Split with Splitr';

  @override
  String get listSeparator => ', ';

  @override
  String get liveScanAim => 'Point the camera at the receipt\'s total';

  @override
  String liveScanTotal(String amount) {
    return 'Total: $amount';
  }

  @override
  String get liveScanMatches => 'Matches the items';

  @override
  String liveScanItemsAddUp(String amount) {
    return 'Items add up to $amount';
  }

  @override
  String get liveScanClose => 'Close';

  @override
  String get liveScanHoldSteady => 'Hold the phone steady';

  @override
  String get errorCaptureFailed =>
      'Couldn\'t take the photo. Please try again.';

  @override
  String get liveScanFitWhole => 'Fit the whole receipt in the frame';

  @override
  String get editAction => 'Edit';

  @override
  String get deleteAction => 'Delete';

  @override
  String get splitABill => 'Split a bill';

  @override
  String get scanPrompt =>
      'Point the camera at the receipt. We will read every item.';

  @override
  String get scanReceipt => 'Scan receipt';

  @override
  String get scanReceiptHint => 'Hold it up, it finishes by itself';

  @override
  String get fromPhotos => 'From photos';

  @override
  String get typeItIn => 'Type it in';

  @override
  String get readingTitle => 'Reading receipt';

  @override
  String get readingHint => 'This takes a second or two.';

  @override
  String receiptItemCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
    );
    return '$_temp0';
  }

  @override
  String get scanned => 'Scanned';

  @override
  String get scanAgain => 'Scan again';

  @override
  String get addItem => 'Add item';

  @override
  String get manualBillEmpty => 'Add each item from the receipt.';

  @override
  String get whosSplitting => 'Who\'s splitting?';

  @override
  String get addPersonButton => 'Add';

  @override
  String peopleCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count people',
      one: '1 person',
    );
    return '$_temp0';
  }

  @override
  String personNumber(int number) {
    return 'P$number';
  }

  @override
  String tapWhatOneHad(String name) {
    return 'Tap what $name had';
  }

  @override
  String tapWhatSomeShared(String names) {
    return 'Tap what $names shared';
  }

  @override
  String get pickPeopleHint =>
      'Tap a face, then tap what they had. Everything else is shared.';

  @override
  String get sharedByEveryone => 'Shared by everyone';

  @override
  String get shared => 'Shared';

  @override
  String get whoHadIt => 'Who had it';

  @override
  String itemNames(String item, String names) {
    return '$item: $names';
  }

  @override
  String get everyonesShare => 'Everyone\'s share';

  @override
  String get share => 'Share';

  @override
  String get rename => 'Rename';

  @override
  String get remove => 'Remove';

  @override
  String get viewReceiptPhoto => 'View receipt photo';

  @override
  String get addSomeone => 'Add someone';

  @override
  String nameSomeone(String name) {
    return 'Name $name';
  }

  @override
  String get nameOptional => 'Name (optional)';

  @override
  String get savedNames => 'Saved names';

  @override
  String removeFromGroup(String name) {
    return 'Remove $name';
  }

  @override
  String get editSavedName => 'Saved name';

  @override
  String get forgetSavedName => 'Remove from suggestions';

  @override
  String addSavedName(String name) {
    return 'Add $name';
  }

  @override
  String get needItemName => 'Give it a name';

  @override
  String quantityRange(int max) {
    return '1 to $max';
  }

  @override
  String get needPrice => 'Enter a price';

  @override
  String itemLimits(int quantity, int digits) {
    return 'Up to $quantity each, and $digits digits before the decimal';
  }

  @override
  String get bigItemCheck => 'for one item: is that right?';

  @override
  String bigItemCheckOthers(int times) {
    return 'for one item: is that right? It\'s more than $times times anything else on this bill.';
  }

  @override
  String get fixIt => 'Fix it';

  @override
  String get addIt => 'Add it';

  @override
  String get saveIt => 'Save it';

  @override
  String amountThousands(String amount) {
    return '${amount}K';
  }

  @override
  String amountMillions(String amount) {
    return '${amount}M';
  }

  @override
  String amountBillions(String amount) {
    return '${amount}B';
  }

  @override
  String amountTrillions(String amount) {
    return '${amount}T';
  }
}
