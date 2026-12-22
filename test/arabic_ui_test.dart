import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:split_the_check/controllers/bill_split_controller.dart';
import 'package:split_the_check/l10n/app_localizations.dart';
import 'package:split_the_check/main.dart';
import 'package:split_the_check/models/bill_models.dart';
import 'package:split_the_check/screens/bill_splitter/language_button.dart';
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

    test('English chosen by hand is back after the Arabic receipt', () {
      final l = language(device: 'ar')
        ..toggle()
        ..receiptScanned(arabicBill());
      expect(l.isArabic, isTrue);
      l.receiptScanned(sampleBill());
      expect(l.isArabic, isFalse);
    });

    test('a language chosen by hand is remembered', () async {
      final dir = await Directory.systemTemp.createTemp('splitr_language');
      addTearDown(() => dir.delete(recursive: true));
      Future<AppLanguage> open() => loadAppLanguage(folder: () async => dir);
      final file = File('${dir.path}/language.txt');

      final first = await open();
      expect(first.locale, AppLanguage.english); // The phone's.
      first.receiptScanned(arabicBill());
      expect(file.existsSync(), isFalse); // A receipt isn't a choice.
      first.receiptScanned(sampleBill());
      first.toggle();
      for (var i = 0; i < 100 && !file.existsSync(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect((await open()).isArabic, isTrue);

      file.writeAsStringSync('??');
      expect((await open()).locale, AppLanguage.english);
    });

    test('a receipt is Arabic when most of its names are', () {
      expect(isArabicBill(arabicBill()), isTrue);
      expect(isArabicBill(sampleBill()), isFalse);
    });
  });

  group('Arabic text', () {
    final ar = lookupAppLocalizations(const Locale('ar'));

    test('counts use the right Arabic plural', () {
      expect(ar.receiptItemCount(1), 'صنف واحد');
      expect(ar.receiptItemCount(2), 'صنفان');
      expect(ar.receiptItemCount(3), '3 أصناف');
      expect(ar.receiptItemCount(11), '11 صنفًا');
      expect(ar.receiptItemCount(100), '100 صنف');
    });

    test('amounts are plain numbers; the currency sets the decimals', () {
      expect(BillProcessor.formatCurrency(1234.5, 'SAR'), '1,234.50');
      expect(BillProcessor.formatCurrency(14.5, 'USD'), '14.50');
      expect(BillProcessor.formatCurrency(1.25, 'KWD'), '1.250');
      expect(BillProcessor.formatCurrency(1200, 'JPY'), '1,200');
      expect(BillProcessor.formatCurrency(125430.5, 'EGP'), '125,430.50');
      expect(BillProcessor.formatCurrency(-0.001, 'USD'), '0.00');
      expect(BillProcessor.formatWithCode(43.4, 'sar'), '43.40 SAR');
    });

    test('the group message is written in Arabic', () async {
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
      expect(text, startsWith('🧾 المبلغ الإجمالي: 20.70 SAR'));
      expect(text, contains('• سارة: 10.35'));
      // Two teas shared by two people: nobody had 2 teas.
      expect(text, contains('   شاي، فلافل'));
      expect(text, isNot(contains('2×')));
      expect(text, endsWith('تم التقسيم باستخدام تطبيق Splitr'));
    });
  });

  testWidgets('switching on the bill keeps the bill and what is typed', (
    tester,
  ) async {
    final originalErrorBuilder = ErrorWidget.builder;
    addTearDown(() => ErrorWidget.builder = originalErrorBuilder);
    tester.view
      ..physicalSize = const Size(402, 1600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = BillSplitController(scanner: (_) async => arabicBill());
    await tester.pumpWidget(
      BillSplitterApp(
        controller: controller,
        language: AppLanguage(deviceLanguage: () => 'ar'),
      ),
    );
    await tester.runAsync(() async {
      final dir = await Directory.systemTemp.createTemp('splitr_switch');
      final receipt = File('${dir.path}/r.jpg')..writeAsBytesSync(Uint8List(3));
      await controller.scan(receipt);
    });
    controller.addPerson('سارة');
    final items = controller.billItems;
    await tester.pumpAndSettle();

    // Halfway through a new item.
    await tester.ensureVisible(find.text('إضافة صنف'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إضافة صنف'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'كشري');
    await tester.ensureVisible(find.byType(LanguageButton));
    await tester.pumpAndSettle();
    final toggle = tester.getRect(find.byType(LanguageButton));
    final home = tester.getCenter(find.byTooltip('الرئيسية')).dx;
    expect(toggle.left, greaterThan(home));
    await tester.tap(find.byType(LanguageButton));
    await tester.pumpAndSettle();

    expect(find.byTooltip('Home'), findsOneWidget);
    expect(find.text('كشري'), findsOneWidget);
    expect(controller.billItems, items);
    expect(controller.people.single.name, 'سارة');
    expect(tester.getRect(find.byType(LanguageButton)).left, toggle.left);

    // An item added to the Arabic receipt doesn't undo the choice.
    controller.addItem(
      BillItem(id: 'extra', description: 'قهوة', quantity: 1, totalPrice: 5),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('Home'), findsOneWidget);
    expect(tester.takeException(), isNull);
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
    expect(find.text('Who had what?'), findsOneWidget);
    final englishToggle = tester.getRect(find.byType(LanguageButton));

    // Real file work must run outside the test's fake clock.
    await tester.runAsync(() async {
      final dir = await Directory.systemTemp.createTemp('splitr_ar_ui');
      final receipt = File('${dir.path}/r.jpg')..writeAsBytesSync(Uint8List(3));
      await controller.scan(receipt);
    });
    await tester.pump();
    await tester.pump();

    expect(find.text('اضغط + لإضافة من طلب الصنف'), findsOneWidget);
    expect(find.text('20.70'), findsWidgets);
    expect(
      Directionality.of(
        tester.element(find.text('اضغط + لإضافة من طلب الصنف')),
      ),
      TextDirection.rtl,
    );
    expect(controller.people, isEmpty);

    controller
      ..addPerson('سارة')
      ..addPerson('أحمد');
    await tester.pump();
    // The summary shows each share as a plain number.
    expect(find.text('10.35'), findsWidgets);

    // Home again: still Arabic, with the switch in the same place.
    controller.reset();
    await tester.pumpAndSettle();
    final arabicToggle = tester.getRect(find.byType(LanguageButton));
    expect(arabicToggle.center.dx, moreOrLessEquals(englishToggle.center.dx));
    expect(arabicToggle.center.dy, moreOrLessEquals(englishToggle.center.dy));

    await tester.ensureVisible(find.byType(LanguageButton));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(LanguageButton));
    await tester.pumpAndSettle();
    expect(
      Directionality.of(tester.element(find.text('Who had what?'))),
      TextDirection.ltr,
    );
  });
}
