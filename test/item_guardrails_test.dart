import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:split_the_check/controllers/bill_split_controller.dart';
import 'package:split_the_check/l10n/l10n.dart';
import 'package:split_the_check/models/bill_models.dart';
import 'package:split_the_check/screens/bill_splitter/face_tile.dart';
import 'package:split_the_check/screens/bill_splitter_screen.dart';
import 'package:split_the_check/services/recent_names.dart';
import 'package:split_the_check/widgets/edit_item_sheet.dart';

void main() {
  group('reading typed numbers', () {
    test('a price takes "." or "," as the decimal mark, and Arabic digits', () {
      expect(parsePrice('5.50'), 5.5);
      expect(parsePrice('5,50'), 5.5);
      expect(parsePrice('٥٫٥٠'), 5.5);
      expect(parsePrice('.5'), 0.5);
      expect(parsePrice('5.'), 5);
    });

    test('a price refuses anything that is not a plain number', () {
      for (final bad in [
        'NaN',
        'Infinity',
        '1e400',
        '1e9',
        '-5',
        '1,234.50',
        '1 000',
        '.',
        '',
      ]) {
        expect(parsePrice(bad), isNull, reason: bad);
      }
    });

    test('a quantity is a whole number', () {
      expect(parseQuantity('3'), 3);
      expect(parseQuantity('٣'), 3);
      expect(parseQuantity('1.5'), isNull);
      expect(parseQuantity('-2'), isNull);
    });
  });

  group('what can be typed', () {
    TextEditingValue v(String t) => TextEditingValue(
      text: t,
      selection: TextSelection.collapsed(offset: t.length),
    );

    test('a price keeps to 9 digits, the currency decimals and one mark', () {
      var refused = 0;
      final f = PriceInputFormatter(decimals: 2, onRefused: () => refused++);
      String typed(String before, String after) =>
          f.formatEditUpdate(v(before), v(after)).text;

      expect(typed('5', '5,'), '5,');
      expect(typed('5,5', '5,50'), '5,50');
      expect(typed('5.50', '5.501'), '5.50');
      expect(typed('999999999', '9999999999'), '999999999');
      expect(refused, 2);
      expect(typed('5', '5.5.'), '5');
      expect(typed('', 'NaN'), '');
      expect(typed('', '1e9'), '');
      expect(typed('', '-5'), '');
      expect(typed('', '1,234.50'), '');
      expect(typed('', '١٢٫٥'), '١٢٫٥');
    });

    test('no decimal mark where amounts have no decimals', () {
      final f = PriceInputFormatter(decimals: 0);
      expect(f.formatEditUpdate(v('500'), v('500.')).text, '500');
    });

    test('a quantity keeps to 1–999', () {
      var refused = 0;
      final f = QuantityInputFormatter(onRefused: () => refused++);
      expect(f.formatEditUpdate(v('99'), v('999')).text, '999');
      expect(f.formatEditUpdate(v('999'), v('9999')).text, '999');
      expect(f.formatEditUpdate(v('1'), v('1.')).text, '1');
      expect(refused, 1);
    });
  });

  test('an item is checked only when far out of line with the bill', () {
    bool big(double total, double? other, [String currency = 'SAR']) =>
        EditItemSheet.isUnusuallyBig(
          total,
          biggestOther: other,
          currency: currency,
        );
    expect(big(125000, 50), isTrue);
    expect(big(400, 50), isFalse, reason: 'too small to ask about');
    expect(big(1200, 200), isFalse, reason: 'under 10 times');
    expect(big(150000, null), isTrue);
    expect(big(90000, null), isFalse);
    expect(big(5000000, null, 'IDR'), isFalse, reason: 'rupiah run large');
  });

  test('big shares are written short', () {
    final en = lookupAppLocalizations(const Locale('en'));
    final ar = lookupAppLocalizations(const Locale('ar'));
    expect(shortAmount(99999.5, 'SAR', en), '99,999.50');
    expect(shortAmount(120000, 'SAR', en), '120K');
    expect(shortAmount(4512000, 'SAR', en), '4.5M');
    expect(shortAmount(999960, 'SAR', en), '1M');
    expect(shortAmount(336333333338.33, 'SAR', en), '336.3B');
    expect(shortAmount(4.2e12, 'SAR', en), '4.2T');
    expect(shortAmount(4512000, 'SAR', ar), '4.5 مليون');
  });

  group('the item sheet', () {
    Future<List<BillItem>> pumpSheet(
      WidgetTester tester, {
      double? biggestOther,
    }) async {
      final saved = <BillItem>[];
      final blank = BillItem(
        id: 'n',
        description: '',
        quantity: 1,
        totalPrice: 0,
      );
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => EditItemSheet(
                    item: blank,
                    originalItem: blank,
                    currency: 'SAR',
                    isNew: true,
                    biggestOtherItem: biggestOther,
                    onSave: saved.add,
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return saved;
    }

    Finder field(int i) => find
        .descendant(
          of: find.byType(EditItemSheet),
          matching: find.byType(TextField),
        )
        .at(i);

    Finder addButton() => find.widgetWithText(FilledButton, 'Add item');

    testWidgets('shows each problem under its own field', (tester) async {
      final saved = await pumpSheet(tester);
      expect(find.text('Give it a name'), findsNothing);
      await tester.enterText(field(1), '0');
      await tester.pump();
      expect(find.text('1 to 999'), findsOneWidget);

      await tester.tap(addButton());
      await tester.pumpAndSettle();
      expect(find.text('Give it a name'), findsOneWidget);
      expect(find.text('Enter a price'), findsOneWidget);
      expect(saved, isEmpty);
    });

    testWidgets('reads a comma decimal and shows the line total', (
      tester,
    ) async {
      final saved = await pumpSheet(tester);
      await tester.enterText(field(0), 'Shawarma');
      await tester.enterText(field(1), '2');
      await tester.enterText(field(2), '5,50');
      await tester.pump();
      expect(find.text('2 x 5.50'), findsOneWidget);
      expect(find.text('11.00'), findsOneWidget);

      await tester.tap(addButton());
      await tester.pumpAndSettle();
      expect(saved.single.unitPrice, 5.5);
      expect(saved.single.totalPrice, 11);
    });

    testWidgets('checks a very large item once, then adds it', (tester) async {
      final saved = await pumpSheet(tester, biggestOther: 25);
      await tester.enterText(field(0), 'Fries');
      await tester.enterText(field(2), '125000');
      await tester.tap(addButton());
      await tester.pumpAndSettle();
      expect(find.textContaining('is that right?'), findsOneWidget);
      expect(saved, isEmpty);

      await tester.tap(find.text('Fix it'));
      await tester.pumpAndSettle();
      expect(find.textContaining('is that right?'), findsNothing);
      await tester.tap(addButton());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add it'));
      await tester.pumpAndSettle();
      expect(saved.single.totalPrice, 125000);
    });
  });

  testWidgets('huge amounts fit the item row and the faces', (tester) async {
    final controller = BillSplitController();
    controller.startManualBill();
    controller.addItem(
      BillItem(
        id: 'g',
        description: 'Gold bars, the good ones',
        quantity: 999,
        unitPrice: 999999999.99,
        totalPrice: 999 * 999999999.99,
      ),
    );
    controller.addItem(
      BillItem(id: 'f', description: 'Fries', quantity: 1, totalPrice: 25),
    );
    for (var i = 0; i < 3; i++) {
      controller.addNumbered((n) => 'P$n');
    }
    await tester.pumpWidget(
      MaterialApp(
        home: BillSplitterScreen(
          controller: controller,
          recentNames: MemoryRecentNames(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('333B'), findsNWidgets(3));
    expect(find.bySemanticsLabel('Add'), findsOneWidget);
  });
}
