import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:split_the_check/screens/bill_splitter/swipe_actions.dart';

void main() {
  Future<List<String>> pump(
    WidgetTester tester, {
    TextDirection direction = TextDirection.ltr,
    double height = 52,
  }) async {
    final taps = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: direction,
          child: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: SwipeActions(
                editLabel: 'Edit',
                deleteLabel: 'Delete',
                onEdit: () => taps.add('edit'),
                onDelete: () => taps.add('delete'),
                child: Card(
                  margin: EdgeInsets.zero,
                  child: SizedBox(
                    height: height,
                    child: const Center(child: Text('Fries')),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return taps;
  }

  testWidgets('Delete is the outer button, Edit beside the card', (
    tester,
  ) async {
    await pump(tester);
    await tester.drag(find.text('Fries'), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(
      tester.getCenter(find.text('Delete')).dx,
      greaterThan(tester.getCenter(find.text('Edit')).dx),
    );
  });

  testWidgets('in Arabic it slides right and the buttons swap sides', (
    tester,
  ) async {
    final taps = await pump(tester, direction: TextDirection.rtl);
    await tester.drag(find.text('Fries'), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(find.text('Edit'), findsNothing, reason: 'the wrong way');

    final before = tester.getCenter(find.text('Fries')).dx;
    await tester.drag(find.text('Fries'), const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(tester.getCenter(find.text('Fries')).dx, closeTo(before + 146, 1));
    final delete = tester.getCenter(find.text('Delete')).dx;
    final edit = tester.getCenter(find.text('Edit')).dx;
    expect(delete, lessThan(edit), reason: 'Delete at the outer, left edge');
    expect(edit, lessThan(tester.getTopLeft(find.byType(Card)).dx));

    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(taps, ['delete']);
    expect(find.text('Delete'), findsNothing, reason: 'it closes');
  });

  testWidgets('the buttons are as tall as the card', (tester) async {
    for (final h in [52.0, 92.0, 178.0]) {
      await pump(tester, height: h);
      await tester.drag(find.text('Fries'), const Offset(-300, 0));
      await tester.pumpAndSettle();
      final pill = find.ancestor(
        of: find.text('Edit'),
        matching: find.byType(Material),
      );
      expect(tester.getSize(pill.first).height, closeTo(h, 0.5));
    }
  });

  testWidgets('the card is kept, not rebuilt from scratch, while it slides', (
    tester,
  ) async {
    var made = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SwipeActions(
            editLabel: 'Edit',
            deleteLabel: 'Delete',
            onEdit: () {},
            onDelete: () {},
            child: _Counted(onMade: () => made++),
          ),
        ),
      ),
    );
    expect(made, 1);
    final g = await tester.startGesture(tester.getCenter(find.text('Fries')));
    for (var i = 0; i < 20; i++) {
      await g.moveBy(const Offset(-8, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    // The card followed the finger from the first moves on.
    expect(find.text('Edit'), findsOneWidget);
    await g.up();
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(200, 26));
    await tester.pumpAndSettle();
    expect(made, 1);
  });

  testWidgets('a short slide springs back closed', (tester) async {
    await pump(tester);
    await tester.drag(find.text('Fries'), const Offset(-30, 0));
    await tester.pumpAndSettle();
    expect(find.text('Edit'), findsNothing);
  });
}

class _Counted extends StatefulWidget {
  const _Counted({required this.onMade});

  final VoidCallback onMade;

  @override
  State<_Counted> createState() => _CountedState();
}

class _CountedState extends State<_Counted> {
  @override
  void initState() {
    super.initState();
    widget.onMade();
  }

  @override
  Widget build(BuildContext context) => const Card(
    margin: EdgeInsets.zero,
    child: SizedBox(height: 52, child: Center(child: Text('Fries'))),
  );
}
