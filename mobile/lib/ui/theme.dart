import 'package:material_ui/material_ui.dart';

/// Paleta oficial de NevadIA (inspirada en el PNN Los Nevados).
class NvColors {
  static const bosque = Color(0xFF183D2B); // verde bosque profundo
  static const paramo = Color(0xFF527A46); // verde páramo
  static const salvia = Color(0xFFDCE7D5); // verde salvia
  static const nieve = Color(0xFFFAFAF7); // blanco nieve
  static const beige = Color(0xFFF1E9DB); // beige natural
  static const glaciar = Color(0xFF247BA0); // azul glaciar
  static const dorado = Color(0xFFD4A74A); // dorado frailejón
  static const texto = Color(0xFF172820); // texto oscuro
  static const muted = Color(0xFF56635B);
  static const line = Color(0xFFE2E5DE);
  static const card = Color(0xFFFFFFFF);
  static const ambar = Color(0xFF7A4B00);
  static const ambarBg = Color(0xFFFFF2D4);
  static const rojo = Color(0xFF9E1F17);
  static const rojoBg = Color(0xFFFCE6E3);
  static const violeta = Color(0xFF55388A);
  static const violetaBg = Color(0xFFEFE8F8);
}

class NvTheme {
  static const radius = 18.0;

  static ThemeData build({bool highContrast = false}) {
    final text = highContrast ? Colors.black : NvColors.texto;
    final muted = highContrast ? const Color(0xFF1F2A24) : NvColors.muted;
    final line = highContrast ? const Color(0xFF6B756F) : NvColors.line;
    final scheme = ColorScheme.fromSeed(
      seedColor: NvColors.bosque,
      primary: NvColors.bosque,
      secondary: NvColors.paramo,
      tertiary: NvColors.glaciar,
      surface: highContrast ? Colors.white : NvColors.nieve,
      onSurface: text,
      error: NvColors.rojo,
    );
    final base = ThemeData(useMaterial3: true, colorScheme: scheme, fontFamily: 'Manrope');
    return base.copyWith(
      scaffoldBackgroundColor: highContrast ? Colors.white : NvColors.nieve,
      dividerColor: line,
      textTheme: base.textTheme.copyWith(
        displaySmall: TextStyle(fontSize: 34, height: 1.12, fontWeight: FontWeight.w300, color: text, letterSpacing: -0.5),
        headlineMedium: TextStyle(fontSize: 29, height: 1.15, fontWeight: FontWeight.w300, color: text, letterSpacing: -0.4),
        headlineSmall: TextStyle(fontSize: 23, height: 1.2, fontWeight: FontWeight.w400, color: text),
        titleLarge: TextStyle(fontSize: 19, height: 1.25, fontWeight: FontWeight.w600, color: text),
        titleMedium: TextStyle(fontSize: 16.5, height: 1.3, fontWeight: FontWeight.w600, color: text),
        bodyLarge: TextStyle(fontSize: 16.5, height: 1.5, fontWeight: FontWeight.w400, color: text),
        bodyMedium: TextStyle(fontSize: 15, height: 1.5, fontWeight: FontWeight.w400, color: muted),
        bodySmall: TextStyle(fontSize: 13, height: 1.45, fontWeight: FontWeight.w400, color: muted),
        labelLarge: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: 0.1),
        labelSmall: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 1.6, color: highContrast ? NvColors.bosque : NvColors.paramo),
      ).apply(fontFamily: 'Manrope'),
      appBarTheme: AppBarTheme(
        backgroundColor: highContrast ? Colors.white : NvColors.nieve,
        foregroundColor: text,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(fontFamily: 'Manrope', fontSize: 16, fontWeight: FontWeight.w600, color: text),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: NvColors.bosque,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(58),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle: const TextStyle(fontFamily: 'Manrope', fontSize: 16.5, fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: NvColors.bosque,
          backgroundColor: Colors.white,
          minimumSize: const Size.fromHeight(54),
          side: BorderSide(color: line, width: highContrast ? 2 : 1.2),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle: const TextStyle(fontFamily: 'Manrope', fontSize: 15.5, fontWeight: FontWeight.w600),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: Colors.white,
        selectedColor: NvColors.bosque,
        side: BorderSide(color: line),
        labelStyle: TextStyle(fontFamily: 'Manrope', fontSize: 14, fontWeight: FontWeight.w600, color: text),
        secondaryLabelStyle: const TextStyle(fontFamily: 'Manrope', fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white),
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        showCheckmark: false,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        hintStyle: TextStyle(color: muted.withValues(alpha: 0.8), fontSize: 15),
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: line)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: line, width: highContrast ? 2 : 1)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: NvColors.paramo, width: 2)),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((s) => Colors.white),
        trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? NvColors.bosque : const Color(0xFFD9DED6)),
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        indicatorColor: NvColors.salvia,
        height: 72,
        labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
              fontFamily: 'Manrope',
              fontSize: 12.5,
              fontWeight: s.contains(WidgetState.selected) ? FontWeight.w800 : FontWeight.w500,
              color: s.contains(WidgetState.selected) ? NvColors.bosque : muted,
            )),
        iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(
              size: 26,
              color: s.contains(WidgetState.selected) ? NvColors.bosque : muted,
            )),
      ),
      snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating, backgroundColor: NvColors.bosque),
    );
  }
}
