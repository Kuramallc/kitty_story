import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Warm, calming, kid-friendly Material 3 theme for bedtime use.
class AppTheme {
  AppTheme._();

  /// Soft twilight purple — friendly by day, calming at night.
  static const Color seed = Color(0xFF7C4DFF);

  /// Every full-size button: tall and easy to hit. Named because Apple's sign-in
  /// button takes no style from the theme and has to be told.
  static const double buttonHeight = 56;
  static const double buttonRadius = 18;

  static ThemeData get light => _build(ColorScheme.fromSeed(seedColor: seed));
  static ThemeData get dark => _build(_darkScheme);

  /// The bedtime player, whatever the system setting is.
  ///
  /// That screen glows in a dark bedroom beside a child falling asleep, so it
  /// never uses the light theme's near-white background. The colours are
  /// sampled from the app icon: its night sky, and its gold moon as the accent.
  static ThemeData get night => _build(
    _darkScheme.copyWith(
      primary: const Color(0xFFFDD894), // moon
      onPrimary: const Color(0xFF1B1552),
      surface: const Color(0xFF06073F), // sky
      surfaceContainerLow: const Color(0xFF14124E), // sheets
      surfaceContainerHighest: const Color(0xFF3B367F), // slider track
    ),
  );

  /// Behind the player: the icon's sky, warming toward its purple clouds.
  static const nightSky = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF06073F), Color(0xFF1B1552)],
  );

  static final _darkScheme = ColorScheme.fromSeed(
    seedColor: seed,
    brightness: Brightness.dark,
  );

  static ThemeData _build(ColorScheme scheme) {
    final base = ThemeData(colorScheme: scheme, useMaterial3: true);
    final onApple = defaultTargetPlatform == TargetPlatform.iOS;

    // Filled and outlined buttons share one size and shape. Where they sit
    // together, the fill alone says which is the main choice.
    //
    // A finite min width (not Size.fromHeight, which is Size(infinity, 56)) so
    // they also lay out inside Rows — full-width buttons set their width via
    // the parent anyway.
    const buttonSize = Size(64, buttonHeight);
    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(buttonRadius),
    );
    final buttonText = TextStyle(
      fontSize: 18,
      fontWeight: FontWeight.w600,
      letterSpacing: onApple ? -0.44 : null,
    );

    return base.copyWith(
      textTheme: onApple ? _forSanFrancisco(base.textTheme) : null,
      scaffoldBackgroundColor: scheme.surface,
      appBarTheme: AppBarTheme(
        centerTitle: true,
        elevation: 0,
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: buttonSize,
          textStyle: buttonText,
          shape: buttonShape,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: buttonSize,
          textStyle: buttonText,
          shape: buttonShape,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainerHighest,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
    );
  }

  /// Material's type scale is spaced for Roboto, and the same values leave
  /// iOS's San Francisco visibly loose. These are Apple's own tracking values
  /// for each size, plus its 17pt default for body text.
  static TextTheme _forSanFrancisco(TextTheme t) => t.copyWith(
    headlineMedium: t.headlineMedium?.copyWith(letterSpacing: 0.38), // 28pt
    headlineSmall: t.headlineSmall?.copyWith(letterSpacing: 0.07), // 24pt
    titleLarge: t.titleLarge?.copyWith(letterSpacing: -0.26), // 22pt
    titleMedium: t.titleMedium?.copyWith(letterSpacing: -0.31), // 16pt
    titleSmall: t.titleSmall?.copyWith(letterSpacing: -0.15), // 14pt
    bodyLarge: t.bodyLarge?.copyWith(fontSize: 17, letterSpacing: -0.43),
    bodyMedium: t.bodyMedium?.copyWith(letterSpacing: -0.15), // 14pt
    bodySmall: t.bodySmall?.copyWith(letterSpacing: 0), // 12pt
    labelLarge: t.labelLarge?.copyWith(letterSpacing: -0.15), // 14pt
    labelMedium: t.labelMedium?.copyWith(letterSpacing: 0), // 12pt
    labelSmall: t.labelSmall?.copyWith(letterSpacing: 0.06), // 11pt
  );
}
