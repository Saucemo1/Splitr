import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:split_the_check/main.dart';
import 'package:split_the_check/services/app_language.dart';
import 'package:split_the_check/services/privacy_policy.dart';

void main() {
  for (final (language, label) in [
    ('en', 'Privacy policy'),
    ('ar', 'سياسة الخصوصية'),
  ]) {
    testWidgets('the home screen links to the privacy policy ($language)', (
      tester,
    ) async {
      final originalErrorBuilder = ErrorWidget.builder;
      addTearDown(() => ErrorWidget.builder = originalErrorBuilder);
      const channel = MethodChannel('splitr/links');
      final calls = <MethodCall>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'version') return null;
        calls.add(call);
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      await tester.pumpWidget(
        BillSplitterApp(language: AppLanguage(deviceLanguage: () => language)),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(label));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();

      expect(calls.single.method, 'open');
      expect(calls.single.arguments, privacyPolicyLink);
      expect(Uri.parse(privacyPolicyLink).scheme, 'https');
    });
  }

  testWidgets('a phone that cannot open it stays on the home screen', (
    tester,
  ) async {
    const channel = MethodChannel('splitr/links');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      channel,
      (_) async => throw PlatformException(code: 'no-browser'),
    );
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await openPrivacyPolicy();
    expect(tester.takeException(), isNull);
  });
}
