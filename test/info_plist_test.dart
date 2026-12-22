import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('iOS is told why the app uses the camera and photos', () {
    final plist = File('ios/Runner/Info.plist').readAsStringSync();
    for (final key in [
      'NSCameraUsageDescription',
      'NSPhotoLibraryUsageDescription',
      // Without it, "Save Image" on a shared picture asks for every photo.
      'NSPhotoLibraryAddUsageDescription',
    ]) {
      expect(plist, matches('<key>$key</key>\\s*<string>[^<]{20,}</string>'));
    }
  });

  test('the permission questions are in English and Arabic', () {
    final plist = File('ios/Runner/Info.plist').readAsStringSync();
    final keys = RegExp('<key>(NS\\w+UsageDescription)</key>')
        .allMatches(plist)
        .map((m) => m[1]!)
        .toList();
    expect(keys, isNotEmpty);
    for (final language in ['en', 'ar']) {
      final strings = File('ios/Runner/$language.lproj/InfoPlist.strings')
          .readAsStringSync();
      for (final key in keys) {
        expect(strings, contains('"$key" = "'), reason: '$language $key');
      }
    }
  });
}
