import 'package:material_ui/material_ui.dart';

import 'controllers/bill_split_controller.dart';
import 'l10n/l10n.dart';

import 'screens/bill_splitter_screen.dart';
import 'services/app_language.dart';
import 'services/app_scanner.dart';
import 'services/bill_processor.dart';
import 'services/firebase_setup.dart';
import 'theme/app_theme.dart';

void main() async {
  // Ensure Flutter is initialized
  WidgetsFlutterBinding.ensureInitialized();

  // Add comprehensive error handling to prevent crashes
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    debugPrint('Flutter Error: ${details.exception}');
    debugPrint('Stack trace: ${details.stack}');
  };

  // AI scanning needs Firebase; without it receipts are read on the phone.
  configureAppScanner(aiEnabled: await initFirebase());

  // Catch any errors during app initialization
  try {
    runApp(const BillSplitterApp());
  } catch (error, stackTrace) {
    debugPrint('App initialization error: $error');
    debugPrint('Stack trace: $stackTrace');
    // Try to run a minimal app to show error
    runApp(
      MaterialApp(
        home: Scaffold(
          appBar: AppBar(title: const Text('Splitr - Error')),
          body: const Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.error, size: 64, color: Colors.red),
                SizedBox(height: 16),
                Text(
                  'App failed to start.\nPlease restart the app.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 18),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// Lets the error screen reach the app's Navigator: the error widget is
// built above it, so Navigator.of(context) would fail there.
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

class BillSplitterApp extends StatefulWidget {
  const BillSplitterApp({super.key, this.language, this.controller});

  /// Supplied by tests; the app creates its own otherwise.
  final AppLanguage? language;

  /// Supplied by tests; the screen creates its own otherwise.
  final BillSplitController? controller;

  @override
  State<BillSplitterApp> createState() => _BillSplitterAppState();
}

class _BillSplitterAppState extends State<BillSplitterApp>
    with WidgetsBindingObserver {
  late final AppLanguage _language = widget.language ?? AppLanguage();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (widget.language == null) _language.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    debugPrint('App lifecycle state changed: $state');

    switch (state) {
      case AppLifecycleState.paused:
        debugPrint('App paused - cleaning up resources...');
        break;
      case AppLifecycleState.detached:
        debugPrint('App detached - forcing cleanup...');
        break;
      case AppLifecycleState.resumed:
        debugPrint('App resumed');
        break;
      default:
        break;
    }
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    // The phone's language decides when nothing else has.
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return AppLanguageScope(
      language: _language,
      child: ListenableBuilder(
        listenable: _language,
        builder: (context, _) {
          // Amounts are written the Arabic way (14.50 ر.س) in Arabic.
          BillProcessor.arabicStyle = _language.isArabic;
          return _buildApp();
        },
      ),
    );
  }

  Widget _buildApp() {
    return MaterialApp(
      title: 'Splitr',
      navigatorKey: appNavigatorKey,
      locale: _language.locale,
      supportedLocales: AppLanguage.supported,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      theme: AppTheme.softLight,
      home: BillSplitterScreen(controller: widget.controller),
      debugShowCheckedModeBanner: false,
      // Add error handling for widget tree errors
      builder: (context, widget) {
        ErrorWidget.builder = (FlutterErrorDetails errorDetails) {
          return Scaffold(
            appBar: AppBar(title: const Text('Splitr - Error')),
            body: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.error, size: 64, color: Colors.red),
                  const SizedBox(height: 16),
                  Text(
                    context.l10n.appErrorMessage,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 18),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: () {
                      // Start over with a fresh screen and fresh state
                      appNavigatorKey.currentState?.pushAndRemoveUntil(
                        MaterialPageRoute(
                          builder: (context) => const BillSplitterScreen(),
                        ),
                        (route) => false,
                      );
                    },
                    child: Text(context.l10n.restart),
                  ),
                ],
              ),
            ),
          );
        };
        return widget!;
      },
    );
  }
}
