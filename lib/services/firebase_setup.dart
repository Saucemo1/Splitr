import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../config/firebase_config.dart';

/// Starts Firebase and App Check. Returns false, and leaves AI scanning off,
/// when Firebase isn't configured for this build or fails to start; the app
/// then reads receipts on the phone. Never throws.
Future<bool> initFirebase() async {
  if (!FirebaseConfig.isConfigured) return false;
  try {
    await Firebase.initializeApp(options: FirebaseConfig.options);

    // App Check proves calls come from the genuine app. DeviceCheck needs no
    // extra entitlement; App Attest can replace it once that capability is
    // added to the provisioning profile.
    await FirebaseAppCheck.instance.activate(
      providerApple: kDebugMode
          ? AppleDebugProvider(
              debugToken: FirebaseConfig.appCheckDebugToken.isEmpty
                  ? null
                  : FirebaseConfig.appCheckDebugToken,
            )
          : const AppleDeviceCheckProvider(),
    );

    const host = FirebaseConfig.emulatorHost;
    if (kDebugMode && host.isNotEmpty) {
      await FirebaseAuth.instance.useAuthEmulator(host, 9099);
      FirebaseFunctions.instanceFor(region: FirebaseConfig.functionsRegion)
          .useFunctionsEmulator(host, 5001);
    }
    return true;
  } catch (error) {
    debugPrint('Firebase did not start; AI scanning is off: $error');
    return false;
  }
}
