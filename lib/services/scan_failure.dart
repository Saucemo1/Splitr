/// A scan that didn't produce a bill, with a message fit to show the user.
class ScanFailure implements Exception {
  const ScanFailure(this.message, {this.reason = 'unknown'});

  /// Shown to the user as is.
  final String message;

  /// Machine-readable cause, e.g. `no-items`, `image-unreadable`, `unsupported`.
  final String reason;

  @override
  String toString() => message;
}
