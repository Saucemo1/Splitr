import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_ar.dart';
import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('ar'),
    Locale('en'),
  ];

  /// No description provided for @switchLanguageLabel.
  ///
  /// In en, this message translates to:
  /// **'Switch to Arabic'**
  String get switchLanguageLabel;

  /// No description provided for @appErrorMessage.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong.\nPlease restart the app.'**
  String get appErrorMessage;

  /// No description provided for @restart.
  ///
  /// In en, this message translates to:
  /// **'Restart'**
  String get restart;

  /// No description provided for @couldNotOpenImage.
  ///
  /// In en, this message translates to:
  /// **'Could not open that image. Please try another one.'**
  String get couldNotOpenImage;

  /// No description provided for @cameraPermissionTitle.
  ///
  /// In en, this message translates to:
  /// **'Splitr needs the camera'**
  String get cameraPermissionTitle;

  /// No description provided for @cameraPermissionBody.
  ///
  /// In en, this message translates to:
  /// **'Turn it on in Settings to scan receipts.'**
  String get cameraPermissionBody;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @openSettings.
  ///
  /// In en, this message translates to:
  /// **'Open Settings'**
  String get openSettings;

  /// No description provided for @newBillTitle.
  ///
  /// In en, this message translates to:
  /// **'Start a new bill?'**
  String get newBillTitle;

  /// No description provided for @newBillBody.
  ///
  /// In en, this message translates to:
  /// **'Everything on this bill will be cleared.'**
  String get newBillBody;

  /// No description provided for @keepBill.
  ///
  /// In en, this message translates to:
  /// **'Keep this bill'**
  String get keepBill;

  /// No description provided for @startOver.
  ///
  /// In en, this message translates to:
  /// **'Start over'**
  String get startOver;

  /// No description provided for @startNewBill.
  ///
  /// In en, this message translates to:
  /// **'Start a new bill'**
  String get startNewBill;

  /// No description provided for @readingReceipt.
  ///
  /// In en, this message translates to:
  /// **'Reading the receipt…'**
  String get readingReceipt;

  /// No description provided for @tryAgain.
  ///
  /// In en, this message translates to:
  /// **'Try Again'**
  String get tryAgain;

  /// No description provided for @errorNoFile.
  ///
  /// In en, this message translates to:
  /// **'No file provided for scanning.'**
  String get errorNoFile;

  /// No description provided for @errorUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Scanning on the phone isn\'t available on this device.'**
  String get errorUnsupported;

  /// No description provided for @errorUnreadable.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t read that receipt. Try a sharper, well-lit photo.'**
  String get errorUnreadable;

  /// No description provided for @errorNoItems.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t find any items on that receipt. Try a flat, well-lit photo with the prices in view.'**
  String get errorNoItems;

  /// No description provided for @errorNetwork.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach the scanner. Check your connection and try again.'**
  String get errorNetwork;

  /// No description provided for @errorGeneric.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Please try again.'**
  String get errorGeneric;

  /// No description provided for @duplicateName.
  ///
  /// In en, this message translates to:
  /// **'A person with this name already exists.'**
  String get duplicateName;

  /// No description provided for @removedPerson.
  ///
  /// In en, this message translates to:
  /// **'Removed {name}'**
  String removedPerson(String name);

  /// No description provided for @removePersonLabel.
  ///
  /// In en, this message translates to:
  /// **'Remove {name}'**
  String removePersonLabel(String name);

  /// No description provided for @undo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get undo;

  /// No description provided for @noItemsFound.
  ///
  /// In en, this message translates to:
  /// **'No items were found in the bill.'**
  String get noItemsFound;

  /// No description provided for @deletedItem.
  ///
  /// In en, this message translates to:
  /// **'Deleted {item}'**
  String deletedItem(String item);

  /// No description provided for @personUnits.
  ///
  /// In en, this message translates to:
  /// **'{name}, {count} of {total}'**
  String personUnits(String name, int count, int total);

  /// No description provided for @quantityTimesPrice.
  ///
  /// In en, this message translates to:
  /// **'{quantity} × {price}'**
  String quantityTimesPrice(int quantity, String price);

  /// No description provided for @priceSharedBy.
  ///
  /// In en, this message translates to:
  /// **'{price} shared by'**
  String priceSharedBy(String price);

  /// No description provided for @someOfUnits.
  ///
  /// In en, this message translates to:
  /// **'{count} of {all} · {price} each'**
  String someOfUnits(int count, int all, String price);

  /// No description provided for @longPressTip.
  ///
  /// In en, this message translates to:
  /// **'Hold a circle to set how many'**
  String get longPressTip;

  /// No description provided for @billTotal.
  ///
  /// In en, this message translates to:
  /// **'Bill total'**
  String get billTotal;

  /// No description provided for @items.
  ///
  /// In en, this message translates to:
  /// **'Items'**
  String get items;

  /// No description provided for @total.
  ///
  /// In en, this message translates to:
  /// **'Total'**
  String get total;

  /// No description provided for @itemsMatchReceipt.
  ///
  /// In en, this message translates to:
  /// **'Items match the receipt'**
  String get itemsMatchReceipt;

  /// No description provided for @editedReceiptSaid.
  ///
  /// In en, this message translates to:
  /// **'Edited · the receipt said {amount} for items'**
  String editedReceiptSaid(String amount);

  /// No description provided for @notAssignedYet.
  ///
  /// In en, this message translates to:
  /// **'{amount} not assigned yet'**
  String notAssignedYet(String amount);

  /// No description provided for @shareWithGroup.
  ///
  /// In en, this message translates to:
  /// **'Share with the group'**
  String get shareWithGroup;

  /// No description provided for @ourBill.
  ///
  /// In en, this message translates to:
  /// **'Our bill'**
  String get ourBill;

  /// No description provided for @hideSummary.
  ///
  /// In en, this message translates to:
  /// **'Hide Summary'**
  String get hideSummary;

  /// No description provided for @viewSummary.
  ///
  /// In en, this message translates to:
  /// **'View Summary'**
  String get viewSummary;

  /// No description provided for @assignedItems.
  ///
  /// In en, this message translates to:
  /// **'Assigned Items'**
  String get assignedItems;

  /// No description provided for @feesAndCharges.
  ///
  /// In en, this message translates to:
  /// **'Fees & Charges'**
  String get feesAndCharges;

  /// No description provided for @tax.
  ///
  /// In en, this message translates to:
  /// **'Tax'**
  String get tax;

  /// No description provided for @serviceFee.
  ///
  /// In en, this message translates to:
  /// **'Service'**
  String get serviceFee;

  /// No description provided for @otherCharges.
  ///
  /// In en, this message translates to:
  /// **'Other Charges'**
  String get otherCharges;

  /// No description provided for @discount.
  ///
  /// In en, this message translates to:
  /// **'Discount'**
  String get discount;

  /// No description provided for @shareDetails.
  ///
  /// In en, this message translates to:
  /// **'Share Details'**
  String get shareDetails;

  /// No description provided for @generatedBySplitr.
  ///
  /// In en, this message translates to:
  /// **'Generated by Splitr'**
  String get generatedBySplitr;

  /// No description provided for @onTheAppStore.
  ///
  /// In en, this message translates to:
  /// **'On the App Store'**
  String get onTheAppStore;

  /// No description provided for @shareSubject.
  ///
  /// In en, this message translates to:
  /// **'Bill Split Details - {name}'**
  String shareSubject(String name);

  /// No description provided for @nothingAssignedYet.
  ///
  /// In en, this message translates to:
  /// **'Nothing assigned yet'**
  String nothingAssignedYet(String name);

  /// No description provided for @nothingAssignedBody.
  ///
  /// In en, this message translates to:
  /// **'They owe nothing until items are assigned to them. Tap their circle on an item above to add it to their share.'**
  String get nothingAssignedBody;

  /// No description provided for @done.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get done;

  /// No description provided for @editItem.
  ///
  /// In en, this message translates to:
  /// **'Edit Item'**
  String get editItem;

  /// No description provided for @itemDescription.
  ///
  /// In en, this message translates to:
  /// **'Item'**
  String get itemDescription;

  /// No description provided for @itemDescriptionHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Fries'**
  String get itemDescriptionHint;

  /// No description provided for @quantity.
  ///
  /// In en, this message translates to:
  /// **'Qty'**
  String get quantity;

  /// No description provided for @originalQuantity.
  ///
  /// In en, this message translates to:
  /// **'Was {quantity}'**
  String originalQuantity(int quantity);

  /// No description provided for @unitPrice.
  ///
  /// In en, this message translates to:
  /// **'Price each'**
  String get unitPrice;

  /// No description provided for @unitPriceHint.
  ///
  /// In en, this message translates to:
  /// **'0.00'**
  String get unitPriceHint;

  /// No description provided for @originalUnitPrice.
  ///
  /// In en, this message translates to:
  /// **'Was {price}'**
  String originalUnitPrice(String price);

  /// No description provided for @saveChanges.
  ///
  /// In en, this message translates to:
  /// **'Save Changes'**
  String get saveChanges;

  /// No description provided for @howManyHad.
  ///
  /// In en, this message translates to:
  /// **'How many did {name} have?'**
  String howManyHad(String name);

  /// No description provided for @unitsOnBill.
  ///
  /// In en, this message translates to:
  /// **'{item} · {count} on the bill'**
  String unitsOnBill(String item, int count);

  /// No description provided for @unitsLeft.
  ///
  /// In en, this message translates to:
  /// **'{count} left'**
  String unitsLeft(int count);

  /// No description provided for @noUnitsLeft.
  ///
  /// In en, this message translates to:
  /// **'None left'**
  String get noUnitsLeft;

  /// No description provided for @notNow.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get notNow;

  /// No description provided for @unassignedUnits.
  ///
  /// In en, this message translates to:
  /// **'Unassigned: {remaining} / {total}'**
  String unassignedUnits(int remaining, int total);

  /// No description provided for @shareHeader.
  ///
  /// In en, this message translates to:
  /// **'💰 Bill Split Details for {name}'**
  String shareHeader(String name);

  /// No description provided for @shareTotalAmount.
  ///
  /// In en, this message translates to:
  /// **'💵 Total Amount: {amount}'**
  String shareTotalAmount(String amount);

  /// No description provided for @shareAssignedItems.
  ///
  /// In en, this message translates to:
  /// **'📋 Assigned Items:'**
  String get shareAssignedItems;

  /// No description provided for @shareSharedItems.
  ///
  /// In en, this message translates to:
  /// **'🤝 Shared Items:'**
  String get shareSharedItems;

  /// No description provided for @shareFees.
  ///
  /// In en, this message translates to:
  /// **'💸 Fees & Charges:'**
  String get shareFees;

  /// No description provided for @shareBreakdown.
  ///
  /// In en, this message translates to:
  /// **'📊 Breakdown:'**
  String get shareBreakdown;

  /// No description provided for @shareItemsValue.
  ///
  /// In en, this message translates to:
  /// **'Items Value'**
  String get shareItemsValue;

  /// No description provided for @shareSharedCosts.
  ///
  /// In en, this message translates to:
  /// **'Shared Costs'**
  String get shareSharedCosts;

  /// No description provided for @shareFooter.
  ///
  /// In en, this message translates to:
  /// **'Generated by Splitr 📱'**
  String get shareFooter;

  /// No description provided for @quantitySuffix.
  ///
  /// In en, this message translates to:
  /// **'{quantity}x'**
  String quantitySuffix(int quantity);

  /// No description provided for @groupOurBill.
  ///
  /// In en, this message translates to:
  /// **'🧾 Our bill: {amount}'**
  String groupOurBill(String amount);

  /// No description provided for @groupNotAssigned.
  ///
  /// In en, this message translates to:
  /// **'Not assigned yet: {amount}'**
  String groupNotAssigned(String amount);

  /// No description provided for @groupFooter.
  ///
  /// In en, this message translates to:
  /// **'Includes each person\'s share of tax and service. Split with Splitr'**
  String get groupFooter;

  /// Between items in a list.
  ///
  /// In en, this message translates to:
  /// **', '**
  String get listSeparator;

  /// No description provided for @liveScanAim.
  ///
  /// In en, this message translates to:
  /// **'Point the camera at the receipt'**
  String get liveScanAim;

  /// No description provided for @liveScanTotal.
  ///
  /// In en, this message translates to:
  /// **'Total: {amount}'**
  String liveScanTotal(String amount);

  /// No description provided for @liveScanMatches.
  ///
  /// In en, this message translates to:
  /// **'Matches the items'**
  String get liveScanMatches;

  /// No description provided for @liveScanItemsAddUp.
  ///
  /// In en, this message translates to:
  /// **'Items add up to {amount}'**
  String liveScanItemsAddUp(String amount);

  /// No description provided for @liveScanClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get liveScanClose;

  /// No description provided for @liveScanHoldSteady.
  ///
  /// In en, this message translates to:
  /// **'Hold the phone steady'**
  String get liveScanHoldSteady;

  /// No description provided for @liveScanFitWhole.
  ///
  /// In en, this message translates to:
  /// **'Fit the whole receipt in the frame'**
  String get liveScanFitWhole;

  /// No description provided for @editAction.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get editAction;

  /// No description provided for @deleteAction.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get deleteAction;

  /// No description provided for @homeTitle.
  ///
  /// In en, this message translates to:
  /// **'Who had what?'**
  String get homeTitle;

  /// No description provided for @scanPrompt.
  ///
  /// In en, this message translates to:
  /// **'Point the camera at the receipt. We read every item.'**
  String get scanPrompt;

  /// No description provided for @scanReceipt.
  ///
  /// In en, this message translates to:
  /// **'Scan receipt'**
  String get scanReceipt;

  /// No description provided for @homeHint.
  ///
  /// In en, this message translates to:
  /// **'Scan the receipt. Split it in seconds.'**
  String get homeHint;

  /// No description provided for @privacyPolicy.
  ///
  /// In en, this message translates to:
  /// **'Privacy policy'**
  String get privacyPolicy;

  /// Stamped on the home screen beside updateAvailable. One short word.
  ///
  /// In en, this message translates to:
  /// **'NEW'**
  String get newStamp;

  /// No description provided for @updateAvailable.
  ///
  /// In en, this message translates to:
  /// **'A new version is available'**
  String get updateAvailable;

  /// Opens the app's page in the App Store.
  ///
  /// In en, this message translates to:
  /// **'Update'**
  String get updateAction;

  /// No description provided for @fromPhotos.
  ///
  /// In en, this message translates to:
  /// **'From photos'**
  String get fromPhotos;

  /// No description provided for @typeItIn.
  ///
  /// In en, this message translates to:
  /// **'Type it in'**
  String get typeItIn;

  /// No description provided for @readingTitle.
  ///
  /// In en, this message translates to:
  /// **'Reading receipt'**
  String get readingTitle;

  /// No description provided for @readingHint.
  ///
  /// In en, this message translates to:
  /// **'This takes a second or two.'**
  String get readingHint;

  /// No description provided for @receiptItemCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 item} other{{count} items}}'**
  String receiptItemCount(int count);

  /// No description provided for @scanned.
  ///
  /// In en, this message translates to:
  /// **'Scanned'**
  String get scanned;

  /// No description provided for @scanAgain.
  ///
  /// In en, this message translates to:
  /// **'Scan again'**
  String get scanAgain;

  /// No description provided for @addItem.
  ///
  /// In en, this message translates to:
  /// **'Add item'**
  String get addItem;

  /// No description provided for @manualBillEmpty.
  ///
  /// In en, this message translates to:
  /// **'Add each item from the receipt.'**
  String get manualBillEmpty;

  /// No description provided for @addPersonButton.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get addPersonButton;

  /// No description provided for @personNumber.
  ///
  /// In en, this message translates to:
  /// **'Person {number}'**
  String personNumber(int number);

  /// No description provided for @sharedByEveryone.
  ///
  /// In en, this message translates to:
  /// **'Shared by everyone'**
  String get sharedByEveryone;

  /// No description provided for @shared.
  ///
  /// In en, this message translates to:
  /// **'Shared'**
  String get shared;

  /// No description provided for @itemNames.
  ///
  /// In en, this message translates to:
  /// **'{item}: {names}'**
  String itemNames(String item, String names);

  /// No description provided for @everyonesShare.
  ///
  /// In en, this message translates to:
  /// **'Everyone\'s share'**
  String get everyonesShare;

  /// No description provided for @share.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get share;

  /// No description provided for @rename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get rename;

  /// No description provided for @remove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get remove;

  /// No description provided for @viewReceiptPhoto.
  ///
  /// In en, this message translates to:
  /// **'View receipt photo'**
  String get viewReceiptPhoto;

  /// No description provided for @editSavedName.
  ///
  /// In en, this message translates to:
  /// **'Edit name'**
  String get editSavedName;

  /// No description provided for @forgetSavedName.
  ///
  /// In en, this message translates to:
  /// **'Remove from suggestions'**
  String get forgetSavedName;

  /// No description provided for @addSavedName.
  ///
  /// In en, this message translates to:
  /// **'Add {name}'**
  String addSavedName(String name);

  /// No description provided for @needItemName.
  ///
  /// In en, this message translates to:
  /// **'Give it a name'**
  String get needItemName;

  /// No description provided for @quantityRange.
  ///
  /// In en, this message translates to:
  /// **'1 to {max}'**
  String quantityRange(int max);

  /// No description provided for @needPrice.
  ///
  /// In en, this message translates to:
  /// **'Enter a price'**
  String get needPrice;

  /// No description provided for @itemLimits.
  ///
  /// In en, this message translates to:
  /// **'Up to {quantity} each, and {digits} digits before the decimal'**
  String itemLimits(int quantity, int digits);

  /// No description provided for @bigItemCheck.
  ///
  /// In en, this message translates to:
  /// **'for one item: is that right?'**
  String get bigItemCheck;

  /// No description provided for @bigItemCheckOthers.
  ///
  /// In en, this message translates to:
  /// **'for one item: is that right? It\'s more than {times} times anything else on this bill.'**
  String bigItemCheckOthers(int times);

  /// No description provided for @fixIt.
  ///
  /// In en, this message translates to:
  /// **'Fix it'**
  String get fixIt;

  /// No description provided for @addIt.
  ///
  /// In en, this message translates to:
  /// **'Add it'**
  String get addIt;

  /// No description provided for @saveIt.
  ///
  /// In en, this message translates to:
  /// **'Save it'**
  String get saveIt;

  /// No description provided for @tapPlusHint.
  ///
  /// In en, this message translates to:
  /// **'Tap + to add who had it'**
  String get tapPlusHint;

  /// No description provided for @whosHere.
  ///
  /// In en, this message translates to:
  /// **'Who\'s here?'**
  String get whosHere;

  /// No description provided for @addName.
  ///
  /// In en, this message translates to:
  /// **'Add name'**
  String get addName;

  /// No description provided for @someoneNew.
  ///
  /// In en, this message translates to:
  /// **'Someone new'**
  String get someoneNew;

  /// No description provided for @sharedItemsOnly.
  ///
  /// In en, this message translates to:
  /// **'Shared items only'**
  String get sharedItemsOnly;

  /// No description provided for @peopleAndNames.
  ///
  /// In en, this message translates to:
  /// **'People and names'**
  String get peopleAndNames;

  /// No description provided for @addPersonToItem.
  ///
  /// In en, this message translates to:
  /// **'Add someone who had {item}'**
  String addPersonToItem(String item);

  /// No description provided for @noPeopleYet.
  ///
  /// In en, this message translates to:
  /// **'Tap + on a line to start'**
  String get noPeopleYet;

  /// No description provided for @groupFull.
  ///
  /// In en, this message translates to:
  /// **'That\'s the limit: {count} people.'**
  String groupFull(int count);

  /// No description provided for @unitsTakenFrom.
  ///
  /// In en, this message translates to:
  /// **'{count} taken from {name}'**
  String unitsTakenFrom(int count, String name);

  /// No description provided for @fruitBlueberry.
  ///
  /// In en, this message translates to:
  /// **'Blueberry'**
  String get fruitBlueberry;

  /// No description provided for @fruitPeach.
  ///
  /// In en, this message translates to:
  /// **'Peach'**
  String get fruitPeach;

  /// No description provided for @fruitKiwi.
  ///
  /// In en, this message translates to:
  /// **'Kiwi'**
  String get fruitKiwi;

  /// No description provided for @fruitGrape.
  ///
  /// In en, this message translates to:
  /// **'Grape'**
  String get fruitGrape;

  /// No description provided for @fruitCherry.
  ///
  /// In en, this message translates to:
  /// **'Cherry'**
  String get fruitCherry;

  /// No description provided for @fruitLemon.
  ///
  /// In en, this message translates to:
  /// **'Lemon'**
  String get fruitLemon;

  /// No description provided for @fruitPear.
  ///
  /// In en, this message translates to:
  /// **'Pear'**
  String get fruitPear;

  /// No description provided for @fruitStrawberry.
  ///
  /// In en, this message translates to:
  /// **'Strawberry'**
  String get fruitStrawberry;

  /// No description provided for @fruitOlive.
  ///
  /// In en, this message translates to:
  /// **'Olive'**
  String get fruitOlive;

  /// No description provided for @fruitFig.
  ///
  /// In en, this message translates to:
  /// **'Fig'**
  String get fruitFig;

  /// No description provided for @crossOut.
  ///
  /// In en, this message translates to:
  /// **'Cross out'**
  String get crossOut;

  /// No description provided for @putBack.
  ///
  /// In en, this message translates to:
  /// **'Put back'**
  String get putBack;

  /// No description provided for @crossedOut.
  ///
  /// In en, this message translates to:
  /// **'Crossed out'**
  String get crossedOut;

  /// No description provided for @ticketHint.
  ///
  /// In en, this message translates to:
  /// **'Tap each split to share'**
  String get ticketHint;

  /// No description provided for @send.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get send;

  /// No description provided for @sent.
  ///
  /// In en, this message translates to:
  /// **'Sent'**
  String get sent;

  /// No description provided for @showEveryone.
  ///
  /// In en, this message translates to:
  /// **'Everyone'**
  String get showEveryone;

  /// No description provided for @oneLess.
  ///
  /// In en, this message translates to:
  /// **'One less'**
  String get oneLess;

  /// No description provided for @oneMore.
  ///
  /// In en, this message translates to:
  /// **'One more'**
  String get oneMore;

  /// No description provided for @tipShared.
  ///
  /// In en, this message translates to:
  /// **'No one added? Everyone shares it'**
  String get tipShared;

  /// No description provided for @tipCrossOut.
  ///
  /// In en, this message translates to:
  /// **'Swipe a line to cross it out'**
  String get tipCrossOut;

  /// No description provided for @tipEdit.
  ///
  /// In en, this message translates to:
  /// **'Tap a name or price to change it'**
  String get tipEdit;

  /// No description provided for @home.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get home;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['ar', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'ar':
      return AppLocalizationsAr();
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
