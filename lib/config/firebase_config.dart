import 'package:firebase_core/firebase_core.dart';

/// Firebase settings, supplied at build time so no project config lives in
/// the repo:
///
///   flutter run \
///     --dart-define=FIREBASE_API_KEY=... \
///     --dart-define=FIREBASE_APP_ID=... \
///     --dart-define=FIREBASE_PROJECT_ID=... \
///     --dart-define=FIREBASE_SENDER_ID=...
///
/// These identify the Firebase project; they are not secrets. Access to AI
/// scanning is protected by App Check and sign-in on the backend instead.
/// Without them the app still works and reads receipts on the phone.
abstract final class FirebaseConfig {
  static const _apiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const _appId = String.fromEnvironment('FIREBASE_APP_ID');
  static const _projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
  static const _senderId = String.fromEnvironment('FIREBASE_SENDER_ID');

  /// Host of the local Firebase emulators (for example `localhost`), for
  /// development. Only honoured in debug builds.
  static const emulatorHost = String.fromEnvironment('FIREBASE_EMULATOR_HOST');

  /// App Check debug token registered in the Firebase console, so simulator
  /// and debug builds can call the real backend. Debug builds only.
  static const appCheckDebugToken = String.fromEnvironment(
    'APP_CHECK_DEBUG_TOKEN',
  );

  /// Region of the scanReceipt function (see functions/src/index.ts).
  static const functionsRegion = 'us-central1';

  static bool get isConfigured =>
      _apiKey.isNotEmpty &&
      _appId.isNotEmpty &&
      _projectId.isNotEmpty &&
      _senderId.isNotEmpty;

  static FirebaseOptions get options => const FirebaseOptions(
    apiKey: _apiKey,
    appId: _appId,
    projectId: _projectId,
    messagingSenderId: _senderId,
    iosBundleId: 'com.splitthecheck.app',
  );
}
