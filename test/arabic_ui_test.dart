import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:split_the_check/controllers/bill_split_controller.dart';
import 'package:split_the_check/l10n/app_localizations.dart';
import 'package:split_the_check/main.dart';
import 'package:split_the_check/models/bill_models.dart';
import 'package:split_the_check/services/app_language.dart';
import 'package:split_the_check/services/bill_processor.dart';
import 'package:split_the_check/services/split_share_text.dart';

import 'support/sample_bill.dart';

ParsedBill arabicBill() => ParsedBill(
  items: [
    BillItem(
      id: 'tea',
      description: 'شاي',
      quantity: 2,
      unitPrice: 5,
      totalPrice: 10,
    ),
    BillItem(id: 'falafel', description: 'فلافل', quantity: 1, totalPrice: 8),
  ],
  discounts: const [],
  taxes: [Charge(description: 'ضريبة القيمة المضافة', amount: 2.7)],
  serviceCharges: const [],
  otherCharges: const [],
  grandTotal: 20.7,
  currency: 'SAR',
);

void main() {
  tearDown(() => BillProcessor.arabicStyle = false);

  group('app language', () {
    AppLanguage language({String device = 'en'}) =>
        AppLanguage(deviceLanguage: () => device);

    test('follows the phone before any scan', () {
      expect(language().locale, AppLanguage.english);
      expect(language(device: 'ar').locale, AppLanguage.arabic);
      expect(language(device: 'fr').locale, AppLanguage.english);
    });

    test('an Arabic receipt switches to Arabic, an English one back', () {
      final l = language();
      var changes = 0;
      l.addListener(() => changes++);

      l.receiptScanned(arabicBill());
      expect(l.isArabic, isTrue);
      l.receiptScanned(sampleBill());
      expect(l.isArabic, isFalse);
      expect(changes, 2);
    });

    test('an English receipt keeps an Arabic phone in Arabic', () {
      final l = language(device: 'ar')..receiptScanned(sampleBill());
      expect(l.isArabic, isTrue);
    });

    test('Arabic chosen by hand stays for an English receipt', () {
      final l = language()
        ..toggle()
        ..receiptScanned(sampleBill());
      expect(l.isArabic, isTrue);
    });

    test('a new Arabic receipt switches even after choosing English', () {
      final l = language()
        ..receiptScanned(arabicBill())
        ..toggle();
      expect(l.isArabic, isFalse);
      l.receiptScanned(arabicBill());
      expect(l.isArabic, isTrue);
    });

    test('a receipt is Arabic when most of its names are', () {
      expect(isArabicBill(arabicBill()), isTrue);
      expect(isArabicBill(sampleBill()), isFalse);
    });
  });

  group('Arabic text', () {
    final ar = lookupAppLocalizations(const Locale('ar'));

    test('counts use the right Arabic plural', () {
      expect(ar.itemsLeftOfTotal(1, 'X'), 'بقي صنف واحد · من أصل X');
      expect(ar.itemsLeftOfTotal(2, 'X'), 'بقي صنفان · من أصل X');
      expect(ar.itemsLeftOfTotal(3, 'X'), 'بقيت 3 أصناف · من أصل X');
      expect(ar.itemsLeftOfTotal(11, 'X'), 'بقي 11 صنفًا · من أصل X');
      expect(ar.itemsLeftOfTotal(100, 'X'), 'بقي 100 صنف · من أصل X');
    });

    test('amounts are written the Arabic way, with digits 0-9', () {
      BillProcessor.arabicStyle = true;
      expect(BillProcessor.formatCurrency(1234.5, 'SAR'), '1,234.50 ر.س');
      expect(BillProcessor.formatCurrency(1.25, 'KWD'), '1.250 د.ك');
      expect(BillProcessor.formatCurrency(14.5, 'USD'), '\$14.50');
    });

    test('labels name Arab currencies in Arabic', () {
      expect(BillProcessor.currencyLabel('SAR'), 'SAR');
      BillProcessor.arabicStyle = true;
      expect(BillProcessor.currencyLabel('SAR'), 'ر.س');
      expect(BillProcessor.currencyLabel('USD'), 'USD');
    });

    test('English keeps its format; dinars get three decimals', () {
      expect(BillProcessor.formatCurrency(55.5, 'SAR'), 'SAR55.50');
      expect(BillProcessor.formatCurrency(1.255, 'KWD'), 'KWD1.255');
    });

    test('the group message is written in Arabic', () async {
      BillProcessor.arabicStyle = true;
      final c = BillSplitController(scanner: (_) async => arabicBill());
      final dir = await Directory.systemTemp.createTemp('splitr_ar');
      await c.scan(File('${dir.path}/r.jpg')..writeAsBytesSync(Uint8List(3)));
      c.addPerson('سارة');
      c.addPerson('أحمد');
      c.selectAll('tea');
      c.selectAll('falafel');
      final text = buildGroupShareText(
        splits: c.splitCalculations,
        currency: 'SAR',
        billTotal: c.effectiveTotals.grandTotal,
        notAssigned: c.remainingToAssign,
        l10n: ar,
      );
      expect(text, startsWith('🧾 المبلغ الإجمالي: 20.70 ر.س'));
      expect(text, contains('• سارة: 10.35 ر.س'));
      expect(text, contains('2× شاي، فلافل'));
      expect(text, endsWith('تم التقسيم باستخدام تطبيق Splitr'));
    });
  });

  testWidgets('scanning an Arabic receipt turns the app Arabic and RTL', (
    tester,
  ) async {
    // The app installs its own ErrorWidget.builder; put it back after.
    final originalErrorBuilder = ErrorWidget.builder;
    addTearDown(() => ErrorWidget.builder = originalErrorBuilder);
    final controller = BillSplitController(scanner: (_) async => arabicBill());
    await tester.pumpWidget(
      BillSplitterApp(
        controller: controller,
        language: AppLanguage(deviceLanguage: () => 'en'),
      ),
    );
    expect(find.text('Add Bill'), findsOneWidget);
    final englishToggle = tester.getRect(find.text('العربية'));

    // Real file work must run outside the test's fake clock.
    await tester.runAsync(() async {
      final dir = await Directory.systemTemp.createTemp('splitr_ar_ui');
      final receipt = File('${dir.path}/r.jpg')..writeAsBytesSync(Uint8List(3));
      await controller.scan(receipt);
    });
    await tester.pump();
    await tester.pump();

    expect(find.text('إضافة الفاتورة'), findsOneWidget);
    expect(find.text('إضافة الأشخاص'), findsOneWidget);
    expect(find.text('20.70 ر.س'), findsWidgets);
    expect(
      Directionality.of(tester.element(find.text('إضافة الأشخاص'))),
      TextDirection.rtl,
    );

    controller.addPerson('سارة');
    await tester.pump();
    expect(find.text('20.70 ر.س لم تُوزَّع بعد'), findsOneWidget);
    expect(find.text('بقي صنفان · من أصل 20.70 ر.س'), findsOneWidget);

    // The toggle stays in the same corner in both languages.
    final arabicToggle = tester.getRect(find.text('English'));
    expect(arabicToggle.right, moreOrLessEquals(englishToggle.right));
    expect(arabicToggle.center.dy, moreOrLessEquals(englishToggle.center.dy));

    await tester.tap(find.text('English'));
    await tester.pump();
    expect(
      tester.getRect(find.text('العربية')).right,
      moreOrLessEquals(englishToggle.right),
    );
    expect(find.text('Add People'), findsOneWidget);
    expect(find.text('SAR20.70 not assigned yet'), findsOneWidget);
    expect(
      Directionality.of(tester.element(find.text('Add People'))),
      TextDirection.ltr,
    );
  });
}
