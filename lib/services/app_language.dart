import 'dart:ui' show Locale, PlatformDispatcher;

import 'package:flutter/widgets.dart';

import '../models/bill_models.dart';

/// Which language the app shows: English or Arabic.
///
/// - A phone set to Arabic gets Arabic.
/// - Scanning an Arabic receipt switches to Arabic, even after someone
///   chose English, since a new receipt is a new bill.
/// - Scanning a receipt that isn't Arabic goes back to English only if the
///   switch was automatic: a chosen Arabic, or an Arabic phone, stays.
/// - The toggle in the top bar switches either way.
class AppLanguage extends ChangeNotifier {
  AppLanguage({String Function()? deviceLanguage})
    : _deviceLanguage =
          deviceLanguage ??
          (() => PlatformDispatcher.instance.locale.languageCode);

  static const english = Locale('en');
  static const arabic = Locale('ar');
  static const supported = [english, arabic];

  final String Function() _deviceLanguage;
  Locale? _chosen;
  bool _arabicReceipt = false;

  Locale get locale {
    if (_chosen != null) return _chosen!;
    if (_deviceLanguage() == 'ar' || _arabicReceipt) return arabic;
    return english;
  }

  bool get isArabic => locale == arabic;

  void toggle() {
    _chosen = isArabic ? english : arabic;
    notifyListeners();
  }

  void receiptScanned(ParsedBill bill) {
    final before = locale;
    _arabicReceipt = isArabicBill(bill);
    if (_arabicReceipt && _chosen == english) _chosen = null;
    if (locale != before) notifyListeners();
  }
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
