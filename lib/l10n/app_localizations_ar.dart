// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class AppLocalizationsAr extends AppLocalizations {
  AppLocalizationsAr([String locale = 'ar']) : super(locale);

  @override
  String get switchLanguageLabel => 'التبديل إلى الإنجليزية';

  @override
  String get appErrorMessage => 'حدث خطأ ما.\nأعد تشغيل التطبيق.';

  @override
  String get restart => 'إعادة التشغيل';

  @override
  String get couldNotOpenImage =>
      'تعذّر فتح هذه الصورة. يُرجى اختيار صورة أخرى.';

  @override
  String get cameraPermissionTitle => 'يحتاج Splitr إلى الكاميرا';

  @override
  String get cameraPermissionBody => 'فعّلها من الإعدادات لمسح الفواتير.';

  @override
  String get cancel => 'إلغاء';

  @override
  String get openSettings => 'فتح الإعدادات';

  @override
  String get newBillTitle => 'فاتورة جديدة؟';

  @override
  String get newBillBody => 'سيُحذف كل ما في هذه الفاتورة.';

  @override
  String get keepBill => 'الاحتفاظ بالفاتورة';

  @override
  String get startOver => 'البدء من جديد';

  @override
  String get startNewBill => 'فاتورة جديدة';

  @override
  String get readingReceipt => 'جارٍ قراءة الفاتورة…';

  @override
  String get tryAgain => 'إعادة المحاولة';

  @override
  String get errorNoFile => 'لم يتم اضافة أي صورة.';

  @override
  String get errorUnsupported => 'قراءة الفواتير غير متاحة على هذا الجهاز.';

  @override
  String get errorUnreadable =>
      'تعذّرت قراءة الفاتورة. يُرجى استخدام صورة أوضح بإضاءة كافية.';

  @override
  String get errorNoItems =>
      'تعذّر العثور على أصناف. يُرجى تصوير الفاتورة مسطّحةً بإضاءة كافية بحيث تظهر الأسعار بوضوح.';

  @override
  String get errorNetwork => 'تعذّر الاتصال. تحقّق من الإنترنت وحاول مرة أخرى.';

  @override
  String get errorGeneric => 'حدث خطأ ما. حاول مرة أخرى.';

  @override
  String get duplicateName => 'هذا الاسم مضاف من قبل.';

  @override
  String removedPerson(String name) {
    return 'تم حذف $name';
  }

  @override
  String removePersonLabel(String name) {
    return 'حذف $name';
  }

  @override
  String get undo => 'تراجع';

  @override
  String get noItemsFound => 'لم يُعثر على أصناف في الفاتورة.';

  @override
  String deletedItem(String item) {
    return 'تم حذف «$item»';
  }

  @override
  String personUnits(String name, int count, int total) {
    return '$name، $count من $total';
  }

  @override
  String quantityTimesPrice(int quantity, String price) {
    return '$quantity × $price';
  }

  @override
  String priceSharedBy(String price) {
    return '$price على';
  }

  @override
  String someOfUnits(int count, int all, String price) {
    return '$count من $all · $price للواحد';
  }

  @override
  String get longPressTip => 'اضغط مطولاً على الدائرة لتحديد الكمية';

  @override
  String get billTotal => 'المبلغ الإجمالي';

  @override
  String get items => 'الأصناف';

  @override
  String get total => 'الإجمالي';

  @override
  String get itemsMatchReceipt => 'الأصناف مطابقة للفاتورة';

  @override
  String editedReceiptSaid(String amount) {
    return 'معدّلة · الأصناف في الفاتورة $amount';
  }

  @override
  String notAssignedYet(String amount) {
    return '$amount لم تُوزَّع بعد';
  }

  @override
  String get shareWithGroup => 'مشاركة مع الكل';

  @override
  String get ourBill => 'إجمالي الفاتورة';

  @override
  String get hideSummary => 'إخفاء التفاصيل';

  @override
  String get viewSummary => 'عرض التفاصيل';

  @override
  String get assignedItems => 'الأصناف';

  @override
  String get feesAndCharges => 'الرسوم';

  @override
  String get tax => 'الضريبة';

  @override
  String get serviceFee => 'الخدمة';

  @override
  String get otherCharges => 'رسوم أخرى';

  @override
  String get discount => 'الخصم';

  @override
  String get shareDetails => 'مشاركة';

  @override
  String get generatedBySplitr => 'تم الإنشاء بواسطة Splitr';

  @override
  String get onTheAppStore => 'على App Store';

  @override
  String shareSubject(String name) {
    return 'حصة $name من الفاتورة';
  }

  @override
  String nothingAssignedYet(String name) {
    return 'لا مبلغ مستحق على $name حتى الآن';
  }

  @override
  String get nothingAssignedBody =>
      'لم يتم تعيين أصناف. اضغط على دائرة الشخص في أي صنف بالأعلى لتعيينه.';

  @override
  String get done => 'تم';

  @override
  String get editItem => 'تعديل الصنف';

  @override
  String get itemDescription => 'الصنف';

  @override
  String get itemDescriptionHint => 'مثلاً: بيتزا';

  @override
  String get quantity => 'الكمية';

  @override
  String originalQuantity(int quantity) {
    return 'كانت $quantity';
  }

  @override
  String get unitPrice => 'سعر الواحدة';

  @override
  String get unitPriceHint => '0.00';

  @override
  String originalUnitPrice(String price) {
    return 'كان $price';
  }

  @override
  String get saveChanges => 'حفظ';

  @override
  String howManyHad(String name) {
    return 'كم نصيب $name؟';
  }

  @override
  String unitsOnBill(String item, int count) {
    return '$item · $count في الفاتورة';
  }

  @override
  String unitsLeft(int count) {
    return 'متبقٍ $count';
  }

  @override
  String get noUnitsLeft => 'لم يتبقَّ شيء';

  @override
  String get notNow => 'ليس الآن';

  @override
  String unassignedUnits(int remaining, int total) {
    return 'غير موزّع: $remaining / $total';
  }

  @override
  String shareHeader(String name) {
    return '💰 حصة $name من الفاتورة';
  }

  @override
  String shareTotalAmount(String amount) {
    return '💵 المبلغ: $amount';
  }

  @override
  String get shareAssignedItems => '📋 الأصناف:';

  @override
  String get shareSharedItems => '🤝 أصناف مشتركة:';

  @override
  String get shareFees => '💸 الرسوم:';

  @override
  String get shareBreakdown => '📊 التفاصيل:';

  @override
  String get shareItemsValue => 'قيمة الأصناف';

  @override
  String get shareSharedCosts => 'تكاليف مشتركة';

  @override
  String get shareFooter => 'تم التقسيم باستخدام تطبيق Splitr 📱';

  @override
  String quantitySuffix(int quantity) {
    return '×$quantity';
  }

  @override
  String groupOurBill(String amount) {
    return '🧾 المبلغ الإجمالي: $amount';
  }

  @override
  String groupNotAssigned(String amount) {
    return 'لم يُوزَّع بعد: $amount';
  }

  @override
  String get groupFooter =>
      'يشمل نصيب كل شخص من الضريبة والخدمة · تم التقسيم باستخدام تطبيق Splitr';

  @override
  String get listSeparator => '، ';

  @override
  String get liveScanAim => 'وجّه الكاميرا إلى الفاتورة';

  @override
  String liveScanTotal(String amount) {
    return 'الإجمالي: $amount';
  }

  @override
  String get liveScanMatches => 'مطابق لمجموع الأصناف';

  @override
  String liveScanItemsAddUp(String amount) {
    return 'مجموع الأصناف $amount';
  }

  @override
  String get liveScanClose => 'إغلاق';

  @override
  String get liveScanHoldSteady => 'ثبّت الهاتف';

  @override
  String get liveScanFitWhole => 'اجعل الفاتورة كاملة داخل الإطار';

  @override
  String get editAction => 'تعديل';

  @override
  String get deleteAction => 'حذف';

  @override
  String get homeTitle => 'ما هي حصة كل فرد؟';

  @override
  String get scanPrompt => 'وجّه الكاميرا إلى الفاتورة. سنقرأ كل صنف.';

  @override
  String get scanReceipt => 'امسح الفاتورة';

  @override
  String get homeHint => 'امسح الفاتورة، وقسّمها في ثوانٍ.';

  @override
  String get privacyPolicy => 'سياسة الخصوصية';

  @override
  String get newStamp => 'جديد';

  @override
  String get updateAvailable => 'يتوفر إصدار جديد';

  @override
  String get updateAction => 'تحديث';

  @override
  String get fromPhotos => 'من الصور';

  @override
  String get typeItIn => 'إدخال يدوي';

  @override
  String get readingTitle => 'قراءة الفاتورة';

  @override
  String get readingHint => 'يستغرق ذلك ثانية أو ثانيتين.';

  @override
  String receiptItemCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count صنف',
      many: '$count صنفًا',
      few: '$count أصناف',
      two: 'صنفان',
      one: 'صنف واحد',
      zero: 'لا أصناف',
    );
    return '$_temp0';
  }

  @override
  String get scanned => 'تم التقاطها';

  @override
  String get scanAgain => 'التقط من جديد';

  @override
  String get addItem => 'إضافة صنف';

  @override
  String get manualBillEmpty => 'أضف أصناف الفاتورة واحدًا تلو الآخر.';

  @override
  String get addPersonButton => 'إضافة';

  @override
  String personNumber(int number) {
    return 'شخص $number';
  }

  @override
  String get sharedByEveryone => 'مشترك بين الجميع';

  @override
  String get shared => 'مشترك';

  @override
  String itemNames(String item, String names) {
    return '$item: $names';
  }

  @override
  String get everyonesShare => 'حصة كل فرد';

  @override
  String get share => 'مشاركة';

  @override
  String get rename => 'تغيير الاسم';

  @override
  String get remove => 'حذف';

  @override
  String get viewReceiptPhoto => 'عرض صورة الفاتورة';

  @override
  String get editSavedName => 'تعديل الاسم';

  @override
  String get forgetSavedName => 'حذف من الاقتراحات';

  @override
  String addSavedName(String name) {
    return 'إضافة $name';
  }

  @override
  String get needItemName => 'اكتب اسم الصنف';

  @override
  String quantityRange(int max) {
    return 'من 1 إلى $max';
  }

  @override
  String get needPrice => 'اكتب السعر';

  @override
  String itemLimits(int quantity, int digits) {
    return 'حتى $quantity من الصنف، و$digits أرقام قبل الفاصلة';
  }

  @override
  String get bigItemCheck => 'لصنف واحد: هل هذا صحيح؟';

  @override
  String bigItemCheckOthers(int times) {
    return 'لصنف واحد: هل هذا صحيح؟ هذا أكثر من $times أضعاف أي صنف آخر في الفاتورة.';
  }

  @override
  String get fixIt => 'تعديل';

  @override
  String get addIt => 'إضافة';

  @override
  String get saveIt => 'حفظ';

  @override
  String get tapPlusHint => 'اضغط + لإضافة من طلب الصنف';

  @override
  String get whosHere => 'المشاركون في الفاتورة';

  @override
  String get addName => 'إضافة اسم';

  @override
  String get someoneNew => 'شخص جديد';

  @override
  String get sharedItemsOnly => 'أصناف مشتركة فقط';

  @override
  String get peopleAndNames => 'الأشخاص والأسماء';

  @override
  String addPersonToItem(String item) {
    return 'إضافة شخص طلب «$item»';
  }

  @override
  String get noPeopleYet => 'اضغط + بجانب أي صنف للبدء';

  @override
  String groupFull(int count) {
    return 'الحد الأقصى $count شخصًا.';
  }

  @override
  String unitsTakenFrom(int count, String name) {
    return '$count من حصة $name';
  }

  @override
  String get fruitBlueberry => 'توت';

  @override
  String get fruitPeach => 'خوخ';

  @override
  String get fruitKiwi => 'كيوي';

  @override
  String get fruitGrape => 'عنب';

  @override
  String get fruitCherry => 'كرز';

  @override
  String get fruitLemon => 'ليمون';

  @override
  String get fruitPear => 'كمثرى';

  @override
  String get fruitStrawberry => 'فراولة';

  @override
  String get fruitOlive => 'زيتون';

  @override
  String get fruitFig => 'تين';

  @override
  String get crossOut => 'شطب';

  @override
  String get putBack => 'إرجاع';

  @override
  String get crossedOut => 'مشطوب';

  @override
  String get ticketHint => 'اضغط على كل حصة لمشاركتها';

  @override
  String get send => 'إرسال';

  @override
  String get sent => 'أُرسلت';

  @override
  String get showEveryone => 'الجميع';

  @override
  String get oneLess => 'أقل بواحد';

  @override
  String get oneMore => 'أكثر بواحد';

  @override
  String get tipShared => 'صنف بلا أشخاص؟ يتقاسمه الجميع';

  @override
  String get tipCrossOut => 'اسحب السطر لشطبه';

  @override
  String get tipEdit => 'اضغط على الاسم أو السعر لتعديله';

  @override
  String get home => 'الرئيسية';
}
