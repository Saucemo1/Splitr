import 'package:material_ui/material_ui.dart';

import '../ui/press_fade.dart';

class AppTheme {
  static const Color _primary = Color(0xFF6B5BFF); // indigo-violet
  static const Color _onPrimary = Color(0xFFFFFFFF);
  static const Color _primaryContainer = Color(0xFFE6E2FF);
  static const Color _onPrimaryContainer = Color(0xFF221A7A);
  static const Color _secondary = Color(0xFFFF71B8);
  static const Color _tertiary = Color(0xFF4DD0E1);
  static const Color _background = Color(0xFFF3EFFE); // lavender
  static const Color _onBackground = Color(0xFF18181B);
  static const Color _surface = Color(0xFFFFFFFF);
  static const Color _onSurface = Color(0xFF1B1B1F);
  static const Color _surfaceVariant = Color(0xFFF7F7FB);
  static const Color _onSurfaceVariant = Color(0xFF4A5568);
  static const Color _outline = Color(0xFFE5E1FA);
  static const Color _error = Color(0xFFC62828);

  /// The purple of words that are buttons: dark enough to read on lavender.
  static const textPurple = Color(0xFF5B4BEA);
  static const Color _onError = Color(0xFFFFFFFF);

  /// Pressing shows no ripple, as on iOS. Cards and rows darken a little
  /// while held, filled buttons a little more, and words and icons fade.
  static final _cardPressed = Colors.black.withValues(alpha: 0.06);
  static final _filledPressed = WidgetStateProperty.resolveWith(
    (states) => states.contains(WidgetState.pressed)
        ? Colors.black.withValues(alpha: 0.16)
        : Colors.transparent,
  );
  static final _wordButton = _fade.copyWith(
    foregroundColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.disabled)
          ? _onSurface.withValues(alpha: 0.38)
          : textPurple,
    ),
  );
  static const _fade = ButtonStyle(
    overlayColor: WidgetStatePropertyAll(Colors.transparent),
    foregroundBuilder: pressFadeBuilder,
  );

  static ThemeData get softLight {
    return ThemeData(
      useMaterial3: true,
      splashFactory: NoSplash.splashFactory,
      highlightColor: _cardPressed,
      hoverColor: Colors.transparent,
      textButtonTheme: TextButtonThemeData(style: _wordButton),
      iconButtonTheme: const IconButtonThemeData(style: _fade),
      colorScheme: const ColorScheme.light(
        primary: _primary,
        onPrimary: _onPrimary,
        primaryContainer: _primaryContainer,
        onPrimaryContainer: _onPrimaryContainer,
        secondary: _secondary,
        tertiary: _tertiary,
        surface: _surface,
        onSurface: _onSurface,
        surfaceContainerHighest: _surfaceVariant,
        onSurfaceVariant: _onSurfaceVariant,
        outline: _outline,
        error: _error,
        onError: _onError,
      ),
      fontFamily: 'SF Pro Display',
      textTheme: const TextTheme(
        displayLarge: TextStyle(
          fontSize: 44,
          height: 1.1,
          fontWeight: FontWeight.w800,
          letterSpacing: -1.0,
          fontFamily: 'Merriweather',
          color: _onBackground,
        ),
        headlineMedium: TextStyle(
          fontSize: 28,
          height: 1.2,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
          fontFamily: 'Merriweather',
          color: _onBackground,
        ),
        titleLarge: TextStyle(
          fontSize: 20,
          height: 1.2,
          fontWeight: FontWeight.w700,
          color: _onSurface,
        ),
        bodyLarge: TextStyle(fontSize: 16, height: 1.5, color: _onSurface),
        labelLarge: TextStyle(
          fontSize: 14,
          height: 1.2,
          fontWeight: FontWeight.w600,
          color: _onSurface,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          elevation: 0,
          shadowColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        ).copyWith(overlayColor: _filledPressed),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          elevation: 0,
          shadowColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        ).copyWith(overlayColor: _filledPressed),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          elevation: 0,
          shadowColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        ).merge(_fade),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        shadowColor: Colors.transparent,
        color: _surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(28),
          side: const BorderSide(color: _outline, width: 1),
        ),
        margin: const EdgeInsets.only(bottom: 16),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: _surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide: const BorderSide(color: _outline, width: 1),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide: const BorderSide(color: _outline, width: 1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide: const BorderSide(color: _primary, width: 2),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 12,
        ),
      ),
      scaffoldBackgroundColor: _background,
    );
  }
}
