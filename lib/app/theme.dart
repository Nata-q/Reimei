import 'package:material_ui/material_ui.dart';

/// Thème Material 3 sombre, sobre et lisible (MVP français, usage crise).
///
/// Choix volontaires :
/// - contraste élevé pour lisibilité en conditions dégradées ;
/// - accents discrets (pas de glow / violet générique) ;
/// - densité confortable, pas de décor superflu.
abstract final class ReimeiTheme {
  static const Color _seed = Color(0xFF3D8B7A); // teal sombre, calme
  static const Color _surface = Color(0xFF121418);
  static const Color _surfaceContainer = Color(0xFF1A1D24);

  static ThemeData get dark {
    final base = ColorScheme.fromSeed(
      seedColor: _seed,
      brightness: Brightness.dark,
    );

    final scheme = base.copyWith(
      surface: _surface,
      onSurface: const Color(0xFFE6E8EC),
      onSurfaceVariant: const Color(0xFFB0B6C0),
      primary: const Color(0xFF6BB8A8),
      onPrimary: const Color(0xFF00332B),
      secondary: const Color(0xFF9AA3B2),
      error: const Color(0xFFE57373),
      outline: const Color(0xFF3A404C),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: _surface,
      appBarTheme: AppBarTheme(
        backgroundColor: _surface,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: scheme.onSurface,
          fontSize: 20,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.2,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: _surfaceContainer,
        indicatorColor: scheme.primary.withValues(alpha: 0.22),
        height: 72,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? scheme.primary : scheme.onSurfaceVariant,
          );
        }),
      ),
      cardTheme: CardThemeData(
        color: _surfaceContainer,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: scheme.outline.withValues(alpha: 0.45)),
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: scheme.primary,
        textColor: scheme.onSurface,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outline.withValues(alpha: 0.5),
        thickness: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: _surfaceContainer,
        contentTextStyle: TextStyle(color: scheme.onSurface),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}
