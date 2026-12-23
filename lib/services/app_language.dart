import 'dart:io';
import 'dart:ui' show Locale, PlatformDispatcher;

import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

import '../models/bill_models.dart';

/// Which language the app shows: English or Arabic.
///
/// - A phone set to Arabic gets Arabic.
/// - Scanning an Arabic receipt switches to Arabic, even after someone
///   chose English, since a new receipt is a new bill.
/// - Scanning a receipt that isn't Arabic goes back to English only if the
///   switch was automatic: a chosen Arabic, or an Arabic phone, stays.
/// - The toggle at the top of the screen switches either way, and the choice
///   stays while items are added to the same receipt. It is remembered the
///   next time the app opens.
class AppLanguage extends ChangeNotifier {
  AppLanguage({String Function()? deviceLanguage, this._chosen, this._save})
    : _deviceLanguage =
          deviceLanguage ??
          (() => PlatformDispatcher.instance.locale.languageCode);

  static const english = Locale('en');
  static const arabic = Locale('ar');
  static const supported = [english, arabic];

  final String Function() _deviceLanguage;
  final void Function(Locale)? _save;
  Locale? _chosen;
  bool _arabicReceipt = false;

  /// An Arabic receipt has set aside a chosen English, until the next one.
  bool _overruled = false;

  Locale get locale {
    if (_overruled) return arabic;
    if (_chosen != null) return _chosen!;
    if (_deviceLanguage() == 'ar' || _arabicReceipt) return arabic;
    return english;
  }

  bool get isArabic => locale == arabic;

  void toggle() {
    final chosen = isArabic ? english : arabic;
    _overruled = false;
    _chosen = chosen;
    _save?.call(chosen);
    notifyListeners();
  }

  /// Reports the bill on screen. [isNew] is false when it is the same
  /// receipt with an item added.
  void receiptScanned(ParsedBill bill, {bool isNew = true}) {
    final before = locale;
    _arabicReceipt = isArabicBill(bill);
    if (isNew) _overruled = _arabicReceipt && _chosen == english;
    if (locale != before) notifyListeners();
  }
}

/// The app's language with what was picked last time, kept in a small file in
/// the app's own folder. Without one, or if it can't be read, the phone
/// decides.
Future<AppLanguage> loadAppLanguage({
  Future<Directory> Function() folder = getApplicationSupportDirectory,
}) async {
  Future<File> file() async => File('${(await folder()).path}/language.txt');
  Locale? chosen;
  try {
    final code = (await (await file()).readAsString()).trim();
    chosen = AppLanguage.supported
        .where((l) => l.languageCode == code)
        .firstOrNull;
  } catch (_) {
    // Nothing picked yet.
  }
  return AppLanguage(
    chosen: chosen,
    save: (locale) async {
      try {
        final f = await file();
        await f.parent.create(recursive: true);
        await f.writeAsString(locale.languageCode, flush: true);
      } catch (_) {
        // It still counts until the app closes.
      }
    },
  );
}

/// True when the receipt's item and charge names are mostly Arabic.
bool isArabicBill(ParsedBill bill) {
  final text = [
    for (final item in bill.items) item.description,
    for (final c in [
      ...bill.taxes,
      ...bill.serviceCharges,
      ...bill.discounts,
      ...bill.otherCharges,
    ])
      c.description,
  ].join(' ');
  final arabic = RegExp(r'[ء-ي]').allMatches(text).length;
  final latin = RegExp('[A-Za-z]').allMatches(text).length;
  return arabic > latin;
}

/// Gives the screen the [AppLanguage], to switch it and to report scans.
class AppLanguageScope extends InheritedNotifier<AppLanguage> {
  const AppLanguageScope({
    super.key,
    required AppLanguage language,
    required super.child,
  }) : super(notifier: language);

  static AppLanguage? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppLanguageScope>()?.notifier;

  /// Like [maybeOf], without rebuilding the caller on changes; for use
  /// outside build.
  static AppLanguage? read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppLanguageScope>()?.notifier;
}
