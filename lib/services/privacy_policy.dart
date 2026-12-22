import 'package:flutter/services.dart';

/// The policy the App Store page links to. Its text is edited on that site;
/// keep this the same as the link in App Store Connect.
const privacyPolicyLink =
    'https://www.freeprivacypolicy.com/live/6f615fef-b1de-4cb8-bd1c-9f05bbd10e3d';

const _links = MethodChannel('splitr/links');

/// Opens the privacy policy in the browser (see Links in AppDelegate.swift).
Future<void> openPrivacyPolicy() async {
  try {
    await _links.invokeMethod<bool>('open', privacyPolicyLink);
  } on PlatformException {
    // Nothing to open it with: stay on the home screen.
  } on MissingPluginException {
    // Same.
  }
}
