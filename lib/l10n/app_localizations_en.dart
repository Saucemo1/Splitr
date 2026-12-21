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
  String get retry => 'Retry';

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
  String get addPeopleStep => 'Add People';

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
  String get assignStep => 'Assign Items';

  @override
  String get addPeopleFirst => 'Add people to start assigning items.';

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
  String get everythingCovered => 'Everything is covered';

  @override
  String notAssignedYet(String amount) {
    return '$amount not assigned yet';
  }

  @override
  String sharesAddUp(String total) {
    return 'Everyone\'s shares add up to $total';
  }

  @override
  String ofTotal(String total) {
    return 'of $total';
  }

  @override
  String itemsLeftOfTotal(int count, String total) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items left',
      one: '1 item left',
    );
    return '$_temp0 · of $total';
  }

  @override
  String get resultsStep => 'Split Results';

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
  String get selectPeopleCombined => 'Select People for Combined Total';

  @override
  String get done => 'Done';

  @override
  String get clearAll => 'Clear All';

  @override
  String get combinedTotal => 'Combined total';

  @override
  String combinedTotalValue(String amount, int selected, int total) {
    return '$amount, $selected of $total people selected';
  }

  @override
  String selectedOfTotal(int selected, int total) {
    return '$selected of $total';
  }

  @override
  String get editItem => 'Edit Item';

  @override
  String get itemDescription => 'Item Description';

  @override
  String get itemDescriptionHint => 'Enter item description';

  @override
  String get quantity => 'Quantity';

  @override
  String get quantityHint => 'Enter quantity';

  @override
  String originalQuantity(int quantity) {
    return 'Original Quantity: $quantity';
  }

  @override
  String unitPrice(String currency) {
    return 'Unit Price ($currency)';
  }

  @override
  String get unitPriceHint => 'Enter unit price';

  @override
  String originalUnitPrice(String price) {
    return 'Original Unit Price: $price';
  }

  @override
  String get saveChanges => 'Save Changes';

  @override
  String get invalidFields => 'Please fill in all fields with valid values';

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
  String get liveScanTitle => 'Scan receipt';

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
  String get yourReceipt => 'Your receipt';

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
  String get typedIn => 'Typed in';

  @override
  String get scanAgain => 'Scan again';

  @override
  String get addItem => 'Add item';

  @override
  String get manualBillEmpty => 'Add each item from the receipt.';

  @override
  String stepProgress(int step, int total) {
    return 'Step $step of $total';
  }
}
