class ApiConfig {
  // The Gemini API key is never stored in source code.
  // Supply it at build/run time only:
  //   flutter run --dart-define=GEMINI_API_KEY=your_key
  // Note: any key compiled into an app binary can be extracted by users,
  // so production builds should call Gemini through a backend instead.
  static const String apiKey = String.fromEnvironment('GEMINI_API_KEY');
}
