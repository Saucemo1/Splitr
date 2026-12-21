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

  /// Language toggle in the top bar; shows the language it switches to.
  ///
  /// In en, this message translates to:
  /// **'العربية'**
  String get switchLanguage;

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
  /// **'Camera Permission Required'**
  String get cameraPermissionTitle;

  /// No description provided for @cameraPermissionBody.
  ///
  /// In en, this message translates to:
  /// **'To take photos of bills, please allow camera access in Settings.'**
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
  /// **'This clears the receipt, the people and everything assigned.'**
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

  /// Scan the same receipt again.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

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

  /// Step 2 title: add the people sharing the bill.
  ///
  /// In en, this message translates to:
  /// **'Add People'**
  String get addPeopleStep;

  /// No description provided for @personNameHint.
  ///
  /// In en, this message translates to:
  /// **'Enter person\'s name'**
  String get personNameHint;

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

  /// Step 3 title: who ordered what.
  ///
  /// In en, this message translates to:
  /// **'Assign Items'**
  String get assignStep;

  /// No description provided for @addPeopleFirst.
  ///
  /// In en, this message translates to:
  /// **'Add people to start assigning items.'**
  String get addPeopleFirst;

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

  /// No description provided for @assignToEveryone.
  ///
  /// In en, this message translates to:
  /// **'Assign {item} to everyone'**
  String assignToEveryone(String item);

  /// No description provided for @unassignEveryone.
  ///
  /// In en, this message translates to:
  /// **'Unassign everyone from {item}'**
  String unassignEveryone(String item);

  /// No description provided for @personUnits.
  ///
  /// In en, this message translates to:
  /// **'{name}, {count} of {total}'**
  String personUnits(String name, int count, int total);

  /// No description provided for @quantityTimesPrice.
  ///
  /// In en, this message translates to:
  /// **'{quantity} x {price}'**
  String quantityTimesPrice(int quantity, String price);

  /// No description provided for @edited.
  ///
  /// In en, this message translates to:
  /// **'EDITED'**
  String get edited;

  /// No description provided for @longPressTip.
  ///
  /// In en, this message translates to:
  /// **'Long press to assign units.'**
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

  /// No description provided for @itemsLessThanReceipt.
  ///
  /// In en, this message translates to:
  /// **'Items are {difference} less than the receipt ({subtotal}). An item may be missing.'**
  String itemsLessThanReceipt(String difference, String subtotal);

  /// No description provided for @itemsMoreThanReceipt.
  ///
  /// In en, this message translates to:
  /// **'Items are {difference} more than the receipt ({subtotal}). Check for a misread price.'**
  String itemsMoreThanReceipt(String difference, String subtotal);

  /// No description provided for @everythingCovered.
  ///
  /// In en, this message translates to:
  /// **'Everything is covered'**
  String get everythingCovered;

  /// No description provided for @notAssignedYet.
  ///
  /// In en, this message translates to:
  /// **'{amount} not assigned yet'**
  String notAssignedYet(String amount);

  /// No description provided for @sharesAddUp.
  ///
  /// In en, this message translates to:
  /// **'Everyone\'s shares add up to {total}'**
  String sharesAddUp(String total);

  /// No description provided for @ofTotal.
  ///
  /// In en, this message translates to:
  /// **'of {total}'**
  String ofTotal(String total);

  /// No description provided for @itemsLeftOfTotal.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 item left} other{{count} items left}} · of {total}'**
  String itemsLeftOfTotal(int count, String total);

  /// No description provided for @resultsStep.
  ///
  /// In en, this message translates to:
  /// **'Split Results'**
  String get resultsStep;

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
  /// **'Service Fee'**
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
  /// **'They owe nothing until items are assigned to them. Tap their name on an item above to add it to their share.'**
  String get nothingAssignedBody;

  /// No description provided for @selectPeopleCombined.
  ///
  /// In en, this message translates to:
  /// **'Select People for Combined Total'**
  String get selectPeopleCombined;

  /// No description provided for @done.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get done;

  /// No description provided for @clearAll.
  ///
  /// In en, this message translates to:
  /// **'Clear All'**
  String get clearAll;

  /// No description provided for @combinedTotal.
  ///
  /// In en, this message translates to:
  /// **'Combined total'**
  String get combinedTotal;

  /// No description provided for @combinedTotalValue.
  ///
  /// In en, this message translates to:
  /// **'{amount}, {selected} of {total} people selected'**
  String combinedTotalValue(String amount, int selected, int total);

  /// No description provided for @selectedOfTotal.
  ///
  /// In en, this message translates to:
  /// **'{selected} of {total}'**
  String selectedOfTotal(int selected, int total);

  /// No description provided for @editItem.
  ///
  /// In en, this message translates to:
  /// **'Edit Item'**
  String get editItem;

  /// No description provided for @itemDescription.
  ///
  /// In en, this message translates to:
  /// **'Item Description'**
  String get itemDescription;

  /// No description provided for @itemDescriptionHint.
  ///
  /// In en, this message translates to:
  /// **'Enter item description'**
  String get itemDescriptionHint;

  /// No description provided for @quantity.
  ///
  /// In en, this message translates to:
  /// **'Quantity'**
  String get quantity;

  /// No description provided for @quantityHint.
  ///
  /// In en, this message translates to:
  /// **'Enter quantity'**
  String get quantityHint;

  /// No description provided for @originalQuantity.
  ///
  /// In en, this message translates to:
  /// **'Original Quantity: {quantity}'**
  String originalQuantity(int quantity);

  /// No description provided for @unitPrice.
  ///
  /// In en, this message translates to:
  /// **'Unit price'**
  String get unitPrice;

  /// No description provided for @unitPriceHint.
  ///
  /// In en, this message translates to:
  /// **'Enter unit price'**
  String get unitPriceHint;

  /// No description provided for @originalUnitPrice.
  ///
  /// In en, this message translates to:
  /// **'Original Unit Price: {price}'**
  String originalUnitPrice(String price);

  /// No description provided for @saveChanges.
  ///
  /// In en, this message translates to:
  /// **'Save Changes'**
  String get saveChanges;

  /// No description provided for @invalidFields.
  ///
  /// In en, this message translates to:
  /// **'Please fill in all fields with valid values'**
  String get invalidFields;

  /// No description provided for @assignUnits.
  ///
  /// In en, this message translates to:
  /// **'Assign Units'**
  String get assignUnits;

  /// No description provided for @unassignedUnits.
  ///
  /// In en, this message translates to:
  /// **'Unassigned: {remaining} / {total}'**
  String unassignedUnits(int remaining, int total);

  /// No description provided for @remainingUnits.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, other{Remaining to assign: {count} units}}'**
  String remainingUnits(int count);

  /// No description provided for @allUnitsAssigned.
  ///
  /// In en, this message translates to:
  /// **'All units assigned!'**
  String get allUnitsAssigned;

  /// No description provided for @assign.
  ///
  /// In en, this message translates to:
  /// **'Assign'**
  String get assign;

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

  /// No description provided for @liveScanTitle.
  ///
  /// In en, this message translates to:
  /// **'Scan receipt'**
  String get liveScanTitle;

  /// No description provided for @liveScanAim.
  ///
  /// In en, this message translates to:
  /// **'Point the camera at the receipt\'s total'**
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

  /// No description provided for @errorCaptureFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t take the photo. Please try again.'**
  String get errorCaptureFailed;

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

  /// No description provided for @splitABill.
  ///
  /// In en, this message translates to:
  /// **'Split a bill'**
  String get splitABill;

  /// No description provided for @scanPrompt.
  ///
  /// In en, this message translates to:
  /// **'Point the camera at the receipt. We will read every item.'**
  String get scanPrompt;

  /// No description provided for @scanReceipt.
  ///
  /// In en, this message translates to:
  /// **'Scan receipt'**
  String get scanReceipt;

  /// No description provided for @scanReceiptHint.
  ///
  /// In en, this message translates to:
  /// **'Hold it up, it finishes by itself'**
  String get scanReceiptHint;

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

  /// No description provided for @yourReceipt.
  ///
  /// In en, this message translates to:
  /// **'Your receipt'**
  String get yourReceipt;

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

  /// No description provided for @typedIn.
  ///
  /// In en, this message translates to:
  /// **'Typed in'**
  String get typedIn;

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

  /// No description provided for @stepProgress.
  ///
  /// In en, this message translates to:
  /// **'Step {step} of {total}'**
  String stepProgress(int step, int total);

  /// No description provided for @whosSplitting.
  ///
  /// In en, this message translates to:
  /// **'Who\'s splitting?'**
  String get whosSplitting;

  /// No description provided for @me.
  ///
  /// In en, this message translates to:
  /// **'Me'**
  String get me;

  /// No description provided for @addPersonButton.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get addPersonButton;

  /// No description provided for @peopleCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 person} other{{count} people}}'**
  String peopleCount(int count);

  /// No description provided for @setHowMany.
  ///
  /// In en, this message translates to:
  /// **'Splitting evenly? Skip names, just set how many'**
  String get setHowMany;

  /// No description provided for @howMany.
  ///
  /// In en, this message translates to:
  /// **'How many people?'**
  String get howMany;

  /// No description provided for @personNumber.
  ///
  /// In en, this message translates to:
  /// **'Person {number}'**
  String personNumber(int number);

  /// No description provided for @tapWhatOneHad.
  ///
  /// In en, this message translates to:
  /// **'Tap what {name} had'**
  String tapWhatOneHad(String name);

  /// No description provided for @tapWhatSomeShared.
  ///
  /// In en, this message translates to:
  /// **'Tap what {names} shared'**
  String tapWhatSomeShared(String names);

  /// No description provided for @untappedStayShared.
  ///
  /// In en, this message translates to:
  /// **'Untapped items stay shared'**
  String get untappedStayShared;

  /// No description provided for @pickPeopleHint.
  ///
  /// In en, this message translates to:
  /// **'Tap a face, then tap what they had. Everything else is shared.'**
  String get pickPeopleHint;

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

  /// No description provided for @whoHadIt.
  ///
  /// In en, this message translates to:
  /// **'Who had it'**
  String get whoHadIt;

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

  /// No description provided for @eachAmount.
  ///
  /// In en, this message translates to:
  /// **'{amount} each'**
  String eachAmount(String amount);

  /// No description provided for @splitEvenlyBetween.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Just you so far} other{Split evenly between {count}}}'**
  String splitEvenlyBetween(int count);

  /// No description provided for @personShare.
  ///
  /// In en, this message translates to:
  /// **'{name}\'s share'**
  String personShare(String name);

  /// No description provided for @togetherNames.
  ///
  /// In en, this message translates to:
  /// **'{names} together'**
  String togetherNames(String names);

  /// No description provided for @seeAllPeople.
  ///
  /// In en, this message translates to:
  /// **'All {count}'**
  String seeAllPeople(int count);

  /// No description provided for @addsUpTo.
  ///
  /// In en, this message translates to:
  /// **'Adds up to {total}'**
  String addsUpTo(String total);

  /// No description provided for @shareWithGroupHint.
  ///
  /// In en, this message translates to:
  /// **'Sends each person their share and what they had'**
  String get shareWithGroupHint;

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

  /// No description provided for @tapAgainToFinish.
  ///
  /// In en, this message translates to:
  /// **'tap {names} again to finish'**
  String tapAgainToFinish(String names);

  /// No description provided for @viewReceiptPhoto.
  ///
  /// In en, this message translates to:
  /// **'View receipt photo'**
  String get viewReceiptPhoto;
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
