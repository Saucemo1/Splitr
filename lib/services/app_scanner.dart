import 'backend_scanner.dart';
import 'on_device_scanner.dart';
import 'smart_scanner.dart';

SmartScanner? _scanner;

/// The scanner the app uses. On-device only until [configureAppScanner]
/// runs at launch.
SmartScanner get appScanner =>
    _scanner ??= SmartScanner(onDevice: OnDeviceScanner().scan);

/// Called from main() once Firebase has (or hasn't) started.
void configureAppScanner({required bool aiEnabled}) {
  _scanner = SmartScanner(
    ai: aiEnabled ? BackendScanner.firebase().scan : null,
    onDevice: OnDeviceScanner().scan,
  );
}
