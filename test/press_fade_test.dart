import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:split_the_check/theme/app_theme.dart';
import 'package:split_the_check/ui/press_fade.dart';

void main() {
  double opacityOf(WidgetTester tester, Finder child) => tester
      .widget<AnimatedOpacity>(
        find.ancestor(of: child, matching: find.byType(AnimatedOpacity)).first,
      )
      .opacity;

  testWidgets('no ripple anywhere: the theme turns splashes off', (
    tester,
  ) async {
    final theme = AppTheme.softLight;
    expect(theme.splashFactory, NoSplash.splashFactory);
    expect(theme.textButtonTheme.style?.foregroundBuilder, isNotNull);
    expect(theme.iconButtonTheme.style?.foregroundBuilder, isNotNull);
    expect(theme.outlinedButtonTheme.style?.foregroundBuilder, isNotNull);
    expect(
      theme.filledButtonTheme.style?.overlayColor?.resolve({
        WidgetState.pressed,
      }),
      Colors.black.withValues(alpha: 0.16),
    );
  });

  testWidgets('a text button fades while held and comes back', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.softLight,
        home: Scaffold(
          body: Center(
            child: TextButton(onPressed: () {}, child: const Text('Add item')),
          ),
        ),
      ),
    );
    final label = find.text('Add item');
    expect(opacityOf(tester, label), 1);

    final press = await tester.startGesture(tester.getCenter(label));
    await tester.pump();
    expect(opacityOf(tester, label), pressedOpacity);

    await press.up();
    await tester.pump();
    expect(opacityOf(tester, label), 1);
  });

  testWidgets('a face fades while held, but not when the strip scrolls', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [
              PressFade(onTap: () => taps++, child: const Text('P1')),
              const SizedBox(height: 2000),
            ],
          ),
        ),
      ),
    );
    final face = find.text('P1');

    final press = await tester.startGesture(tester.getCenter(face));
    await tester.pump(kPressTimeout);
    expect(opacityOf(tester, face), pressedOpacity);
    await press.up();
    await tester.pumpAndSettle();
    expect(opacityOf(tester, face), 1);
    expect(taps, 1);

    final scroll = await tester.startGesture(tester.getCenter(face));
    await scroll.moveBy(const Offset(0, -40));
    await tester.pump(kPressTimeout);
    expect(opacityOf(tester, face), 1);
    await scroll.up();
    await tester.pumpAndSettle();
    expect(taps, 1);
  });
}
