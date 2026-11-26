import 'dart:ui' show PlatformDispatcher;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Modo claro / oscuro de la app. Se guarda en el teléfono; la primera vez
/// sigue el tema del sistema.
class UTTheme {
  static const _key = 'uthmovil_dark_mode';
  static final ValueNotifier<bool> dark = ValueNotifier<bool>(false);

  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      dark.value = prefs.getBool(_key) ??
          PlatformDispatcher.instance.platformBrightness == Brightness.dark;
    } catch (_) { /* Sin preferencias: se queda en modo claro. */ }
  }

  static Future<void> setDark(bool value) async {
    dark.value = value;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_key, value);
    } catch (_) { /* El cambio sigue aplicado durante esta sesión. */ }
  }

  /// Registra al widget como dependiente del tema para que se reconstruya
  /// al cambiar de modo (incluso si se creó con `const`).
  static bool watch(BuildContext context) {
    Theme.of(context);
    return dark.value;
  }
}

/// Paleta del Manual de Identidad Institucional UTH (colores pantalla, p. 26):
/// verde #0AB396, naranja #EA7C08 y negro #373435. Los tonos oscuros derivan
/// del verde oficial para que el texto blanco conserve contraste legible.
/// Los colores neutros cambian con el modo oscuro; los de marca son fijos.
class UTColors {
  static bool get _d => UTTheme.dark.value;

  static const brand = Color(0xFF0AB396); // Verde institucional (oficial)
  static const green = Color(0xFF079079); // Verde oficial oscurecido: botones e íconos
  static const forest = Color(0xFF064A40); // Fondo de tarjetas oscuras
  static const orange = Color(0xFFEA7C08); // Naranja institucional (oficial)

  /// Verde para texto sobre fondos [pale].
  static Color get dark => _d ? const Color(0xFF7FDCC4) : const Color(0xFF066B5B);
  /// Títulos (negro institucional en modo claro).
  static Color get deep => _d ? const Color(0xFFF1F4F3) : const Color(0xFF373435);
  static Color get ink => _d ? const Color(0xFFE2E7E5) : const Color(0xFF373435);
  static Color get muted => _d ? const Color(0xFFA4ADA9) : const Color(0xFF6B6869);
  static Color get subtle => _d ? const Color(0xFF7A8480) : const Color(0xFF9A9798);
  static Color get bg => _d ? const Color(0xFF0E1412) : const Color(0xFFF5F7F6);
  static Color get surface => _d ? const Color(0xFF18201D) : Colors.white;
  static Color get pale => _d ? const Color(0xFF16352E) : const Color(0xFFE3F6F1);
  static Color get line => _d ? const Color(0xFF2A3531) : const Color(0xFFE6E8E7);
  /// Tarjeta del edificio donde estás.
  static Color get here => _d ? const Color(0xFF13302A) : const Color(0xFFF2FBF8);
  static Color get warnBg => _d ? const Color(0xFF392A14) : const Color(0xFFFFF4E0);
  static Color get warnFg => _d ? const Color(0xFFF2C990) : const Color(0xFF7A4E12);
  /// Avisos y tooltips: siempre oscuros, con texto blanco.
  static Color get toast => _d ? const Color(0xFF2B3632) : const Color(0xFF373435);
  static Color get switchOff => _d ? const Color(0xFF2A3531) : const Color(0xFFE3E9E6);
  static Color get switchOffFg => _d ? const Color(0xFF8C9692) : const Color(0xFF8A9590);
}

/// Curvas fuertes: las de serie se sienten débiles.
class UTMotion {
  /// Entradas y feedback: arranca rápido, se siente inmediato.
  static const easeOut = Cubic(0.23, 1, 0.32, 1);

  /// Movimiento dentro de pantalla (indicadores, agujas).
  static const easeInOut = Cubic(0.77, 0, 0.175, 1);

  static const press = Duration(milliseconds: 140);
  static const fast = Duration(milliseconds: 180);
  static const base = Duration(milliseconds: 240);

  static bool reduced(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;
}

class UTText {
  static TextStyle get display => TextStyle(
      fontSize: 30, fontWeight: FontWeight.w800, color: UTColors.deep,
      height: 1.1, letterSpacing: -0.8);
  static TextStyle get title => TextStyle(
      fontSize: 22, fontWeight: FontWeight.w800, color: UTColors.deep,
      height: 1.15, letterSpacing: -0.5);
  static TextStyle get section => TextStyle(
      fontSize: 16, fontWeight: FontWeight.w800, color: UTColors.deep,
      letterSpacing: -0.2);
  static TextStyle get body => TextStyle(fontSize: 14, color: UTColors.muted, height: 1.5);
  static TextStyle get small => TextStyle(fontSize: 12, color: UTColors.muted, height: 1.4);
  static const eyebrow = TextStyle(
      fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.4,
      color: UTColors.green);
  static const tabular = [FontFeature.tabularFigures()];
}

/// Tema de Material para el modo indicado. [UTTheme.dark] debe tener ya ese
/// valor, porque la paleta [UTColors] se lee de ahí.
ThemeData uthTheme([bool dark = false]) {
  final scheme = ColorScheme.fromSeed(
    seedColor: UTColors.green,
    brightness: dark ? Brightness.dark : Brightness.light,
    primary: UTColors.green,
    onPrimary: Colors.white,
    secondary: UTColors.orange,
    surface: UTColors.surface,
    onSurface: UTColors.ink,
  );
  return ThemeData(
    useMaterial3: true,
    brightness: dark ? Brightness.dark : Brightness.light,
    // Tipografía corporativa del manual (p. 21): familia Arial.
    fontFamily: 'Arial',
    fontFamilyFallback: const ['Helvetica', 'Arimo', 'Liberation Sans', 'Roboto'],
    colorScheme: scheme,
    scaffoldBackgroundColor: UTColors.bg,
    splashFactory: NoSplash.splashFactory, // El feedback lo da la escala al presionar.
    highlightColor: Colors.transparent,
    appBarTheme: AppBarTheme(
      backgroundColor: UTColors.bg,
      foregroundColor: UTColors.deep,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      systemOverlayStyle: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: UTColors.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: UTColors.pale,
      elevation: 0,
      height: 68,
      labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
        fontSize: 11,
        fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
        color: s.contains(WidgetState.selected) ? UTColors.deep : UTColors.muted,
      )),
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(
        size: 22,
        color: s.contains(WidgetState.selected)
            ? (dark ? UTColors.brand : UTColors.green) : UTColors.muted,
      )),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: UTColors.toast,
      contentTextStyle: const TextStyle(color: Colors.white, fontSize: 13),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    tooltipTheme: TooltipThemeData(
      waitDuration: const Duration(milliseconds: 400),
      decoration: BoxDecoration(color: UTColors.toast, borderRadius: BorderRadius.circular(8)),
      textStyle: const TextStyle(color: Colors.white, fontSize: 12),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: const WidgetStatePropertyAll(Colors.white),
      trackColor: WidgetStateProperty.resolveWith((s) =>
          s.contains(WidgetState.selected) ? UTColors.green : UTColors.switchOff),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: UTColors.green,
      selectionColor: UTColors.green.withValues(alpha: .3),
      selectionHandleColor: UTColors.green,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: UTColors.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      hintStyle: TextStyle(color: UTColors.subtle, fontSize: 14),
      border: OutlineInputBorder(
          borderSide: BorderSide(color: UTColors.line),
          borderRadius: BorderRadius.circular(16)),
      enabledBorder: OutlineInputBorder(
          borderSide: BorderSide(color: UTColors.line),
          borderRadius: BorderRadius.circular(16)),
      focusedBorder: OutlineInputBorder(
          borderSide: const BorderSide(color: UTColors.green, width: 1.5),
          borderRadius: BorderRadius.circular(16)),
    ),
    dividerTheme: DividerThemeData(color: UTColors.line, thickness: 1, space: 1),
  );
}
