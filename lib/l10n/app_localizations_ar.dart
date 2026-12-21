// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class AppLocalizationsAr extends AppLocalizations {
  AppLocalizationsAr([String locale = 'ar']) : super(locale);

  @override
  String get switchLanguage => 'English';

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
  String get cameraPermissionTitle => 'يلزم الوصول إلى الكاميرا';

  @override
  String get cameraPermissionBody =>
      'لتصوير الفواتير، اسمح للتطبيق باستخدام الكاميرا من الإعدادات.';

  @override
  String get cancel => 'إلغاء';

  @override
  String get openSettings => 'فتح الإعدادات';

  @override
  String get newBillTitle => 'فاتورة جديدة؟';

  @override
  String get newBillBody =>
      'سيُحذف كل ما في الفاتورة الحالية: الأصناف والأشخاص وما وُزِّع.';

  @override
  String get keepBill => 'متابعة الفاتورة الحالية';

  @override
  String get startOver => 'البدء من جديد';

  @override
  String get startNewBill => 'فاتورة جديدة';

  @override
  String get readingReceipt => 'جارٍ قراءة الفاتورة…';

  @override
  String get tryAgain => 'إعادة المحاولة';

  @override
  String get errorNoFile => 'لم تُختر أي صورة.';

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
  String get personNameHint => 'اسم الشخص';

  @override
  String get duplicateName => 'هذا الاسم مضاف من قبل.';

  @override
  String removedPerson(String name) {
    return 'أُزيل $name';
  }

  @override
  String removePersonLabel(String name) {
    return 'إزالة $name';
  }

  @override
  String get undo => 'تراجع';

  @override
  String get noItemsFound => 'لم يُعثر على أصناف في الفاتورة.';

  @override
  String deletedItem(String item) {
    return 'حُذف «$item»';
  }

  @override
  String assignToEveryone(String item) {
    return '«$item» للجميع';
  }

  @override
  String unassignEveryone(String item) {
    return 'إلغاء توزيع «$item» على الجميع';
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
  String get edited => 'معدّل';

  @override
  String get longPressTip => 'للتقسيم، اضغط مع الاستمرار على الصنف.';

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
    return 'معدّل · الأصناف في الفاتورة $amount';
  }

  @override
  String itemsLessThanReceipt(String difference, String subtotal) {
    return 'الأصناف أقل من الفاتورة ($subtotal) بـ $difference. قد يكون صنف ناقصًا.';
  }

  @override
  String itemsMoreThanReceipt(String difference, String subtotal) {
    return 'الأصناف أكثر من الفاتورة ($subtotal) بـ $difference. تحقّق من سعر قُرئ خطأ.';
  }

  @override
  String notAssignedYet(String amount) {
    return '$amount لم تُوزَّع بعد';
  }

  @override
  String get shareWithGroup => 'مشاركة مع المجموعة';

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
  String get serviceFee => 'رسوم الخدمة';

  @override
  String get otherCharges => 'رسوم أخرى';

  @override
  String get discount => 'الخصم';

  @override
  String get shareDetails => 'مشاركة';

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
      'لا مبلغ مستحق حتى تُوزَّع الأصناف. اضغط على الاسم في أي صنف بالأعلى لإضافته إلى النصيب.';

  @override
  String get done => 'تم';

  @override
  String get editItem => 'تعديل الصنف';

  @override
  String get itemDescription => 'الصنف';

  @override
  String get itemDescriptionHint => 'مثلاً: بطاطس';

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
  String get assignUnits => 'تقسيم الكمية';

  @override
  String unassignedUnits(int remaining, int total) {
    return 'غير موزّع: $remaining / $total';
  }

  @override
  String remainingUnits(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'بقيت $count وحدة',
      many: 'بقيت $count وحدة',
      few: 'بقيت $count وحدات',
      two: 'بقيت وحدتان',
      one: 'بقيت وحدة واحدة',
    );
    return '$_temp0';
  }

  @override
  String get allUnitsAssigned => 'وُزِّعت الكمية كلها';

  @override
  String get assign => 'توزيع';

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
  String get liveScanAim => 'وجّه الكاميرا إلى إجمالي الفاتورة';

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
  String get errorCaptureFailed =>
      'تعذّر التقاط الصورة. يُرجى المحاولة مرة أخرى.';

  @override
  String get liveScanFitWhole => 'اجعل الفاتورة كاملة داخل الإطار';

  @override
  String get editAction => 'تعديل';

  @override
  String get deleteAction => 'حذف';

  @override
  String get splitABill => 'قسّم الفاتورة';

  @override
  String get scanPrompt => 'وجّه الكاميرا إلى الفاتورة. سنقرأ كل صنف.';

  @override
  String get scanReceipt => 'امسح الفاتورة';

  @override
  String get scanReceiptHint => 'ثبّتها أمام الكاميرا ويكتمل المسح تلقائيًا';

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
  String get scanned => 'ممسوحة';

  @override
  String get scanAgain => 'مسح من جديد';

  @override
  String get addItem => 'إضافة صنف';

  @override
  String get manualBillEmpty => 'أضف أصناف الفاتورة واحدًا تلو الآخر.';

  @override
  String get whosSplitting => 'من سيتقاسم الفاتورة؟';

  @override
  String get addPersonButton => 'إضافة';

  @override
  String peopleCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count شخص',
      many: '$count شخصًا',
      few: '$count أشخاص',
      two: 'شخصان',
      one: 'شخص واحد',
    );
    return '$_temp0';
  }

  @override
  String personNumber(int number) {
    return 'P$number';
  }

  @override
  String tapWhatOneHad(String name) {
    return 'اضغط على ما طلبه $name';
  }

  @override
  String tapWhatSomeShared(String names) {
    return 'اضغط على ما تشاركه $names';
  }

  @override
  String get pickPeopleHint =>
      'اضغط على شخص، ثم على ما طلبه. الباقي مشترك بين الجميع.';

  @override
  String get sharedByEveryone => 'مشترك بين الجميع';

  @override
  String get shared => 'مشترك';

  @override
  String get whoHadIt => 'من طلبه';

  @override
  String itemNames(String item, String names) {
    return '$item: $names';
  }

  @override
  String get everyonesShare => 'حصة كل شخص';

  @override
  String get share => 'مشاركة';

  @override
  String get rename => 'تغيير الاسم';

  @override
  String get remove => 'إزالة';

  @override
  String get viewReceiptPhoto => 'عرض صورة الفاتورة';

  @override
  String get addSomeone => 'إضافة شخص';

  @override
  String nameSomeone(String name) {
    return 'تسمية $name';
  }

  @override
  String get nameOptional => 'الاسم (اختياري)';

  @override
  String get savedNames => 'الأسماء المحفوظة';

  @override
  String removeFromGroup(String name) {
    return 'إزالة $name';
  }

  @override
  String get editSavedName => 'اسم محفوظ';

  @override
  String get forgetSavedName => 'إزالة من الاقتراحات';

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
  String amountThousands(String amount) {
    return '$amount ألف';
  }

  @override
  String amountMillions(String amount) {
    return '$amount مليون';
  }

  @override
  String amountBillions(String amount) {
    return '$amount مليار';
  }

  @override
  String amountTrillions(String amount) {
    return '$amount تريليون';
  }
}
