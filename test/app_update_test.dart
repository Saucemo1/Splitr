import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:split_the_check/main.dart';
import 'package:split_the_check/screens/bill_splitter/update_line.dart';
import 'package:split_the_check/services/app_language.dart';
import 'package:split_the_check/services/app_update.dart';
import 'package:split_the_check/services/split_share_text.dart';

void main() {
  const channel = MethodChannel('splitr/links');
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  final opened = <Object?>[];

  setUp(() {
    opened.clear();
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'version') return {'app': '2.0.1', 'system': '18.2'};
      opened.add(call.arguments);
      return true;
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  String store(String version, {String system = '16.0'}) => jsonEncode({
    'resultCount': 1,
    'results': [
      {'version': version, 'minimumOsVersion': system},
    ],
  });
  Future<bool> available(Future<String> Function() listing) async {
    final update = AppUpdate(listing: listing);
    addTearDown(update.dispose);
    await update.check();
    return update.available;
  }

  test('versions compare by number, not by letter', () {
    expect(AppUpdate.isNewer('2.0.10', than: '2.0.9'), isTrue);
    expect(AppUpdate.isNewer('2.1', than: '2.0.9'), isTrue);
    expect(AppUpdate.isNewer('2.1', than: '2.1.0'), isFalse);
    expect(AppUpdate.isNewer('2.0.0', than: '2.0.1'), isFalse);
  });

  test('only a newer version this iPhone can install counts', () async {
    expect(await available(() async => store('2.1.0')), isTrue);
    expect(await available(() async => store('2.0.1')), isFalse);
    expect(await available(() async => store('2.0.0')), isFalse);
    expect(await available(() async => store('2.1.0', system: '19')), isFalse);
  });

  test('no internet or a strange answer means no update', () async {
    expect(await available(() async => throw Exception('offline')), isFalse);
    expect(await available(() async => 'sorry'), isFalse);
    expect(await available(() async => '{"results":[]}'), isFalse);
  });

  test('it asks again after a day, or after being offline', () async {
    var now = DateTime(2027);
    var asked = 0;
    var online = false;
    final update = AppUpdate(
      now: () => now,
      listing: () async {
        asked++;
        return online ? store('2.1.0') : throw Exception('offline');
      },
    );
    addTearDown(update.dispose);
    await update.check();
    online = true;
    await update.check();
    expect((asked, update.available), (2, true));
    await update.check();
    expect(asked, 2);
    now = now.add(const Duration(days: 1));
    await update.check();
    expect(asked, 3);
  });

  for (final (language, news) in [
    ('en', 'A new version is available'),
    ('ar', 'يتوفر إصدار جديد'),
  ]) {
    for (final scale in [1.0, 3.1]) {
      testWidgets('the home receipt ends with it ($language, text ×$scale)', (
        tester,
      ) async {
        final originalErrorBuilder = ErrorWidget.builder;
        addTearDown(() => ErrorWidget.builder = originalErrorBuilder);
        tester.view
          ..physicalSize = const Size(320, 693)
          ..devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final update = AppUpdate(listing: () async => store('2.1.0'));
        addTearDown(update.dispose);
        await tester.pumpWidget(
          BillSplitterApp(
            language: AppLanguage(deviceLanguage: () => language),
            update: update,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(find.text(news));
        await tester.pumpAndSettle();
        await tester.tap(find.byType(UpdateLine));
        await tester.pumpAndSettle();
        expect(opened, [appStoreLink]);
      });
    }
  }

  testWidgets('with the latest version there is no such line', (tester) async {
    final originalErrorBuilder = ErrorWidget.builder;
    addTearDown(() => ErrorWidget.builder = originalErrorBuilder);
    final update = AppUpdate(listing: () async => store('2.0.1'));
    addTearDown(update.dispose);
    await tester.pumpWidget(BillSplitterApp(update: update));
    await tester.pumpAndSettle();
    expect(find.byType(UpdateLine), findsNothing);
  });
}
