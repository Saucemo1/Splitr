import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'split_share_text.dart' show appStoreLink;

/// Knows whether the App Store has a newer Splitr than this one. It asks
/// Apple for the app's public listing and sends nothing about the bill.
/// Without internet, or if anything goes wrong, there is no update.
class AppUpdate extends ChangeNotifier {
  AppUpdate({this.listing = _appStoreListing, DateTime Function()? now})
    : _now = now ?? DateTime.now;

  /// The App Store's answer about the app, as text.
  final Future<String> Function() listing;
  final DateTime Function() _now;

  static const _phone = MethodChannel('splitr/links');

  bool _available = false;
  DateTime? _checked;
  bool _gone = false;

  bool get available => _available;

  /// Looks once each time the app starts, and again when it has stayed open
  /// for a day since the last answer.
  Future<void> check() async {
    final last = _checked;
    if (last != null && _now().difference(last) < const Duration(days: 1)) {
      return;
    }
    try {
      final phone = await _phone.invokeMapMethod<String, String>('version');
      if (phone == null) return;
      final results = (jsonDecode(await listing()) as Map)['results'] as List;
      final store = results.first as Map;
      final available =
          isNewer(store['version'] as String, than: phone['app']!) &&
          // Never point someone at an update their iPhone can't install.
          !isNewer(store['minimumOsVersion'] as String, than: phone['system']!);
      _checked = _now();
      if (_gone || available == _available) return;
      _available = available;
      notifyListeners();
    } catch (_) {
      // Offline, or an answer this version doesn't understand.
    }
  }

  /// Opens Splitr's page in the App Store.
  Future<void> open() async {
    try {
      await _phone.invokeMethod<bool>('open', appStoreLink);
    } on PlatformException {
      // Nothing to open it with: stay on the home screen.
    } on MissingPluginException {
      // Same.
    }
  }

  @override
  void dispose() {
    _gone = true;
    super.dispose();
  }

  /// Whether version [a] comes after [than], part by part: 2.0.10 is newer
  /// than 2.0.9, and 2.1 is the same as 2.1.0.
  static bool isNewer(String a, {required String than}) {
    List<int> parts(String v) => v.split('.').map(int.parse).toList();
    final (left, right) = (parts(a), parts(than));
    for (var i = 0; i < left.length || i < right.length; i++) {
      final l = i < left.length ? left[i] : 0;
      final r = i < right.length ? right[i] : 0;
      if (l != r) return l > r;
    }
    return false;
  }

  static Future<String> _appStoreListing() async {
    const wait = Duration(seconds: 10);
    final client = HttpClient()..connectionTimeout = wait;
    try {
      final request = await client.getUrl(
        Uri.https('itunes.apple.com', '/lookup', {'id': '6752111525'}),
      );
      final response = await request.close().timeout(wait);
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException('App Store said ${response.statusCode}');
      }
      return await response.transform(utf8.decoder).join().timeout(wait);
    } finally {
      client.close(force: true);
    }
  }
}
