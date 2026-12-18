import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:split_the_check/main.dart';

void main() {
  testWidgets('App starts and renders its home screen',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    // The app installs its own ErrorWidget.builder; restore it so the
    // test framework's invariant check passes.
    final originalErrorBuilder = ErrorWidget.builder;

    await tester.pumpWidget(const BillSplitterApp());
    await tester.pump();

    expect(find.byType(MaterialApp), findsOneWidget);
    expect(tester.takeException(), isNull);

    ErrorWidget.builder = originalErrorBuilder;
  });
}
