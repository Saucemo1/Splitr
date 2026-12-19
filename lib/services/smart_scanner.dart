import 'dart:typed_data';

import '../models/bill_models.dart';
import 'scan_failure.dart';

/// Reads a receipt image and returns the bill.
typedef ScanFunction = Future<ParsedBill> Function(Uint8List imageBytes);

/// Tries the AI scan first, when this build has one, and falls back to
/// reading the receipt on the phone when AI scanning is off, refused (daily
/// limit, no scans left) or fails. People always get a bill they can check
/// and fix, and the bill says how it was read.
class SmartScanner {
  SmartScanner({this.ai, required this.onDevice});

  /// The AI scan, or null when this build has no backend configured.
  final ScanFunction? ai;
  final ScanFunction onDevice;

  Future<ParsedBill> call(Uint8List imageBytes) async {
    final ai = this.ai;
    if (ai == null) return onDevice(imageBytes);

    String note;
    try {
      return await ai(imageBytes);
    } on ScanFailure catch (failure) {
      note = fallbackNote(failure);
    } catch (_) {
      note = "AI scanning didn't work this time, so it was read on your phone.";
    }
    final bill = await onDevice(imageBytes);
    return bill.readOnDevice(note: note);
  }

  /// Why the receipt was read on the phone instead, in a few words.
  static String fallbackNote(ScanFailure failure) => switch (failure.reason) {
    'daily-limit' =>
      "You've used today's AI scans, so it was read on your phone.",
    'no-credits' => 'You have no AI scans left, so it was read on your phone.',
    'burst-limit' =>
      'Too many AI scans in a row, so it was read on your phone.',
    'network' =>
      'No connection to the AI scanner, so it was read on your phone.',
    'no-items' =>
      "The AI scan found no items, so it was read on your phone. Check it "
          'closely.',
    _ => "AI scanning isn't available right now, so it was read on your phone.",
  };
}
