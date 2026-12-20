import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../config/firebase_config.dart';
import '../models/bill_models.dart';
import 'bill_json.dart';
import 'scan_failure.dart';

/// Sends `{image, mimeType}` to scanReceipt and returns its response.
/// Throws [ScanFailure] on any error.
typedef ScanCall = Future<Map<String, dynamic>> Function(
  Map<String, Object> data,
);

/// What scanReceipt said about the user's AI scans, after a scan.
class AiScanStatus {
  const AiScanStatus({required this.credits, required this.charged});

  /// Prepaid AI scans left.
  final int credits;

  /// Whether the scan used one of them.
  final bool charged;
}

/// Reads receipts with AI through the scanReceipt Cloud Function. The app
/// holds no AI key: the backend checks App Check, sign-in and the user's
/// limits and credits.
class BackendScanner {
  BackendScanner(this._call);

  /// Calls the deployed function, signing in anonymously first if needed.
  factory BackendScanner.firebase() => BackendScanner(_callScanReceipt);

  final ScanCall _call;

  /// Credits as of the last successful scan, or null before the first.
  AiScanStatus? lastStatus;

  Future<ParsedBill> scan(Uint8List imageBytes) async {
    final response = await _call({
      'image': base64Encode(imageBytes),
      'mimeType': imageMimeType(imageBytes),
    });

    final bill = response['bill'];
    if (bill is! Map<String, dynamic>) {
      throw const ScanFailure(
        "Couldn't read that receipt. Please try again.",
        reason: 'bad-response',
      );
    }
    final credits = response['aiCredits'];
    lastStatus = AiScanStatus(
      credits: credits is num ? credits.toInt() : 0,
      charged: response['charged'] == true,
    );

    final parsed = parsedBillFromScanJson(bill);
    if (parsed.items.isEmpty) {
      throw const ScanFailure(
        "Couldn't find any items on that receipt.",
        reason: 'no-items',
      );
    }
    return parsed;
  }
}

/// The MIME type of a JPEG, PNG, WebP or HEIC image, from its first bytes.
/// Defaults to JPEG, which is what the image picker produces.
String imageMimeType(Uint8List bytes) {
  bool startsWith(List<int> sig, [int offset = 0]) =>
      bytes.length >= offset + sig.length &&
      [for (var i = 0; i < sig.length; i++) bytes[offset + i]].join(',') ==
          sig.join(',');

  if (startsWith([0x89, 0x50, 0x4E, 0x47])) return 'image/png';
  if (startsWith([0x52, 0x49, 0x46, 0x46]) &&
      startsWith([0x57, 0x45, 0x42, 0x50], 8)) {
    return 'image/webp';
  }
  if (startsWith([0x66, 0x74, 0x79, 0x70], 4)) {
    final brand = String.fromCharCodes(bytes.sublist(8, 12));
    if (brand.startsWith('hei') || brand.startsWith('hev')) return 'image/heic';
    if (brand == 'mif1' || brand == 'msf1') return 'image/heif';
  }
  return 'image/jpeg';
}

/// Maps a scanReceipt error to a [ScanFailure]. The backend's own messages
/// are already written for people, so they are kept; transport errors get a
/// plain one.
ScanFailure scanFailureFromFunctionsError({
  required String code,
  String? message,
  Object? details,
}) {
  final reason = details is Map ? details['reason'] : null;
  if (reason is String) {
    return ScanFailure(
      message?.isNotEmpty == true
          ? message!
          : "Couldn't read that receipt. Please try again.",
      reason: reason,
    );
  }
  return switch (code) {
    'unavailable' || 'deadline-exceeded' => const ScanFailure(
      "Couldn't reach the scanner. Check your connection and try again.",
      reason: 'network',
    ),
    'unauthenticated' || 'permission-denied' => const ScanFailure(
      'AI scanning is not available right now.',
      reason: 'not-allowed',
    ),
    _ => const ScanFailure(
      'Something went wrong. Please try again.',
      reason: 'internal',
    ),
  };
}

Future<Map<String, dynamic>> _callScanReceipt(Map<String, Object> data) async {
  try {
    final auth = FirebaseAuth.instance;
    if (auth.currentUser == null) await auth.signInAnonymously();

    final callable =
        FirebaseFunctions.instanceFor(
          region: FirebaseConfig.functionsRegion,
        ).httpsCallable(
          'scanReceipt',
          options: HttpsCallableOptions(timeout: const Duration(seconds: 70)),
        );
    final result = await callable.call<Object?>(data);
    // Platform maps arrive as Map<Object?, Object?>; normalise them.
    final json = jsonDecode(jsonEncode(result.data));
    if (json is Map<String, dynamic>) return json;
    throw const ScanFailure(
      "Couldn't read that receipt. Please try again.",
      reason: 'bad-response',
    );
  } on FirebaseFunctionsException catch (e) {
    throw scanFailureFromFunctionsError(
      code: e.code,
      message: e.message,
      details: e.details,
    );
  } on FirebaseAuthException catch (e) {
    throw e.code == 'network-request-failed'
        ? const ScanFailure(
            "Couldn't reach the scanner. Check your connection and try again.",
            reason: 'network',
          )
        : const ScanFailure(
            'AI scanning is not available right now.',
            reason: 'sign-in-failed',
          );
  }
}
