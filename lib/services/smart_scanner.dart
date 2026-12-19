import 'dart:typed_data';

import '../models/bill_models.dart';

/// Reads a receipt image and returns the bill.
typedef ScanFunction = Future<ParsedBill> Function(Uint8List imageBytes);

/// Tries the AI scan first, when this build has one, and falls back to
/// reading the receipt on the phone when AI scanning is off, refused (daily
/// limit, no scans left) or fails. People always get a bill they can check
/// and fix; [ParsedBill.source] says how it was read.
class SmartScanner {
  SmartScanner({this.ai, required this.onDevice});

  /// The AI scan, or null when this build has no backend configured.
  final ScanFunction? ai;
  final ScanFunction onDevice;

  Future<ParsedBill> call(Uint8List imageBytes) async {
    final ai = this.ai;
    if (ai == null) return onDevice(imageBytes);

    try {
      return await ai(imageBytes);
    } catch (_) {
      // Off, refused (limits, no credits) or failed: read it on the phone.
    }
    return (await onDevice(imageBytes)).readOnDevice();
  }
}
