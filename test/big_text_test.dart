import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:split_the_check/controllers/bill_split_controller.dart';
import 'package:split_the_check/services/app_language.dart';
import 'package:split_the_check/main.dart';

import 'support/sample_bill.dart';

/// The bill page at the phone's biggest text sizes, on small and regular
/// phones, in English and Arabic: nothing may overflow.
void main() {
  late File receipt;

  setUpAll(() async {
    final dir = await Directory.systemTemp.createTemp('splitr_big_text');
    receipt = File('${dir.path}/receipt.jpg')
      ..writeAsBytesSync(Uint8List.fromList([1, 2, 3]));
  });

  Future<BillSplitController> pumpBill(
    WidgetTester tester, {
    required double textScale,
    required double width,
    String language = 'en',
  }) async {
    tester.view
      ..physicalSize = Size(width * 3, 800 * 3)
      ..devicePixelRatio = 3;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    // The app sets its own error screen; put the test's back after.
    final errorWidget = ErrorWidget.builder;
    addTearDown(() => ErrorWidget.builder = errorWidget);
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final controller = BillSplitController(scanner: (_) async => sampleBill());
    await tester.runAsync(() => controller.scan(receipt));
    controller
      ..addPerson('Alexandria')
      ..addPerson('Sam');
    await tester.pumpWidget(
      BillSplitterApp(
        controller: controller,
        language: AppLanguage(deviceLanguage: () => language),
      ),
    );
    await tester.pumpAndSettle();
    return controller;
  }

  /// Scrolls through the whole page, failing on any overflow on the way.
  Future<void> scrollThrough(WidgetTester tester) async {
    final page = tester
        .state<ScrollableState>(
          find
              .byWidgetPredicate(
                (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
              )
              .first,
        )
        .position;
    for (var y = 0.0; y <= page.maxScrollExtent; y += 200) {
      page.jumpTo(y);
      await tester.pump();
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 'at $y');
    }
  }

  for (final language in ['en', 'ar']) {
    for (final width in [320.0, 375.0, 402.0]) {
      for (final scale in [1.0, 1.35, 1.6, 2.0, 3.1]) {
        testWidgets('$language, ${width.round()} wide, text at $scale', (
          tester,
        ) async {
          await pumpBill(
            tester,
            textScale: scale,
            width: width,
            language: language,
          );
          expect(tester.takeException(), isNull);
          await scrollThrough(tester);
        });

        testWidgets(
          '$language, ${width.round()} wide, text at $scale: nine people, '
          'then the people sheet',
          (tester) async {
            final controller = await pumpBill(
              tester,
              textScale: scale,
              width: width,
              language: language,
            );
            for (var i = 0; i < 7; i++) {
              controller.addPersonTo('burger', (n) => 'Person $n');
            }
            controller.setUnits('beer', controller.people.first.id, 1);
            await tester.pumpAndSettle();
            await scrollThrough(tester);
            await tester.tap(find.byType(FloatingActionButton));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  }

  for (final language in ['en', 'ar']) {
    for (final width in [320.0, 375.0]) {
      testWidgets('the first screen, $language, ${width.round()} wide', (
        tester,
      ) async {
        tester.view
          ..physicalSize = Size(width * 3, 800 * 3)
          ..devicePixelRatio = 3;
        tester.platformDispatcher.textScaleFactorTestValue = 3.1;
        final errorWidget = ErrorWidget.builder;
        addTearDown(() => ErrorWidget.builder = errorWidget);
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpWidget(
          BillSplitterApp(
            controller: BillSplitController(scanner: (_) async => sampleBill()),
            language: AppLanguage(deviceLanguage: () => language),
          ),
        );
        await tester.pump(const Duration(seconds: 1));
        expect(tester.takeException(), isNull);
        await scrollThrough(tester);
      });
    }
  }

  testWidgets('text stops growing at twice the normal size', (tester) async {
    await pumpBill(tester, textScale: 3.1, width: 402);
    final scaler = MediaQuery.textScalerOf(tester.element(find.text('Beer')));
    expect(scaler.scale(10), 20);
  });

  testWidgets('with big text an item puts its price under its name', (
    tester,
  ) async {
    await pumpBill(tester, textScale: 1.0, width: 402);
    double gap() =>
        tester.getTopLeft(find.text('15.00').first).dy -
        tester.getBottomLeft(find.text('Beer').first).dy;
    expect(gap(), lessThan(0)); // Side by side.

    await pumpBill(tester, textScale: 2.0, width: 402);
    expect(gap(), greaterThanOrEqualTo(0)); // Below.
  });

  testWidgets('the face letters stay the size of the circle', (tester) async {
    await pumpBill(tester, textScale: 2.0, width: 402);
    final letters = tester.widget<Text>(find.text('Sa').first);
    expect(letters.textScaler, TextScaler.noScaling);
  });

  for (final (language, home, keep) in [
    ('en', 'Home', 'Keep this bill'),
    ('ar', 'الرئيسية', 'الاحتفاظ بالفاتورة'),
  ]) {
    for (final scale in [1.0, 3.1]) {
      testWidgets('the new-bill slip fits ($language, text ×$scale)', (
        tester,
      ) async {
        final controller = await pumpBill(
          tester,
          textScale: scale,
          width: 320,
          language: language,
        );
        await tester.tap(find.byTooltip(home));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(find.text(keep));
        await tester.pumpAndSettle();
        await tester.tap(find.text(keep));
        await tester.pumpAndSettle();
        expect(find.text(keep), findsNothing);
        expect(controller.parsedBill, isNotNull);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
