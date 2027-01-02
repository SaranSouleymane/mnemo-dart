import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Une palette complète, déclinée en clair et en sombre.
class MnemoPalette {
  const MnemoPalette({
    required this.brightness,
    required this.primary,
    required this.primaryDark,
    required this.primarySoft,
    required this.onPrimary,
    required this.brandStart,
    required this.brandEnd,
    required this.onBrand,
    required this.sand,
    required this.sandSoft,
    required this.sandIcon,
    required this.sandInk,
    required this.background,
    required this.surface,
    required this.border,
    required this.text,
    required this.textMuted,
    required this.danger,
    required this.dangerSoft,
    required this.success,
    required this.info,
  });

  final Brightness brightness;
  final Color primary;
  final Color primaryDark;
  final Color primarySoft;
  final Color onPrimary;
  final Color brandStart;
  final Color brandEnd;
  final Color onBrand;
  final Color sand;
  final Color sandSoft;
  final Color sandIcon;
  final Color sandInk;
  final Color background;
  final Color surface;
  final Color border;
  final Color text;
  final Color textMuted;
  final Color danger;
  final Color dangerSoft;
  final Color success;
  final Color info;

  static const light = MnemoPalette(
    brightness: Brightness.light,
    primary: Color(0xFF166B5A),
    primaryDark: Color(0xFF0E4F43),
    primarySoft: Color(0xFFE6F2EE),
    onPrimary: Colors.white,
    brandStart: Color(0xFF166B5A),
    brandEnd: Color(0xFF0E4F43),
    onBrand: Colors.white,
    sand: Color(0xFFE7B96B),
    sandSoft: Color(0xFFFBF2E2),
    sandIcon: Color(0xFF8A6423),
    sandInk: Color(0xFF6F4F18),
    background: Color(0xFFF7F8F6),
    surface: Color(0xFFFFFFFF),
    border: Color(0xFFE6E9E5),
    text: Color(0xFF18211E),
    textMuted: Color(0xFF67716D),
    danger: Color(0xFFB4453B),
    dangerSoft: Color(0xFFFBECEA),
    success: Color(0xFF2F7D62),
    info: Color(0xFF3B6E9E),
  );

  /// Le vert d'accent s'éclaircit pour rester lisible sur les surfaces sombres ;
  /// les aplats de marque (héro, boutons) gardent un vert profond.
  static const dark = MnemoPalette(
    brightness: Brightness.dark,
    primary: Color(0xFF5ECCB4),
    primaryDark: Color(0xFFA9EFDF),
    primarySoft: Color(0xFF143129),
    onPrimary: Color(0xFF06261F),
    brandStart: Color(0xFF1B5E50),
    brandEnd: Color(0xFF0B2A25),
    onBrand: Colors.white,
    sand: Color(0xFFE7B96B),
    sandSoft: Color(0xFF332817),
    sandIcon: Color(0xFFE9BE74),
    sandInk: Color(0xFFF2D6A0),
    background: Color(0xFF0E1311),
    surface: Color(0xFF171E1B),
    border: Color(0xFF2B3732),
    text: Color(0xFFE8EFEB),
    textMuted: Color(0xFF9CA9A3),
    danger: Color(0xFFF27F73),
    dangerSoft: Color(0xFF3B211E),
    success: Color(0xFF6FC9A5),
    info: Color(0xFF93B9DE),
  );
}

/// Palette active. Les écrans gardent `MnemoColors.x` : le passage en mode
/// sombre se contente de changer la palette avant la reconstruction.
class MnemoColors {
  static MnemoPalette _active = MnemoPalette.light;

  static MnemoPalette get palette => _active;
  static bool get isDark => _active.brightness == Brightness.dark;

  static void apply(Brightness brightness) {
    _active = brightness == Brightness.dark
        ? MnemoPalette.dark
        : MnemoPalette.light;
  }

  static Color get primary => _active.primary;
  static Color get primaryDark => _active.primaryDark;
  static Color get primarySoft => _active.primarySoft;
  static Color get onPrimary => _active.onPrimary;
  static Color get brandStart => _active.brandStart;
  static Color get brandEnd => _active.brandEnd;
  static Color get onBrand => _active.onBrand;
  static Color get sand => _active.sand;
  static Color get sandSoft => _active.sandSoft;
  static Color get sandIcon => _active.sandIcon;
  static Color get sandInk => _active.sandInk;
  static Color get background => _active.background;
  static Color get surface => _active.surface;
  static Color get border => _active.border;
  static Color get text => _active.text;
  static Color get textMuted => _active.textMuted;
  static Color get danger => _active.danger;
  static Color get dangerSoft => _active.dangerSoft;
  static Color get success => _active.success;
  static Color get info => _active.info;
}

/// Palette active liée au thème du contexte. L'appel à [Theme.of] inscrit
/// l'appelant comme dépendant : un basculement clair/sombre le reconstruit,
/// y compris pour les widgets créés en `const`.
MnemoPalette paletteOf(BuildContext context) {
  Theme.of(context);
  return MnemoColors.palette;
}

ThemeData buildMnemoTheme([Brightness brightness = Brightness.light]) {
  MnemoColors.apply(brightness);
  final c = MnemoColors.palette;
  // Sur bureau, mêmes contrôles mais compacts : pas de boutons ni de champs
  // de taille mobile étirés sur une grande fenêtre.
  final bureau =
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.linux ||
          defaultTargetPlatform == TargetPlatform.macOS);
  final scheme = ColorScheme.fromSeed(
    seedColor: c.primary,
    brightness: brightness,
  ).copyWith(
    primary: c.primary,
    onPrimary: c.onPrimary,
    secondary: c.sand,
    surface: c.surface,
    onSurface: c.text,
    onSurfaceVariant: c.textMuted,
    error: c.danger,
    outline: c.border,
    surfaceContainerHighest: c.primarySoft,
  );

  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: 'Manrope',
    scaffoldBackgroundColor: c.background,
  );

  final textTheme = base.textTheme.copyWith(
    displayLarge: base.textTheme.displayLarge?.copyWith(
      fontWeight: FontWeight.w700,
      letterSpacing: -1.2,
      color: c.text,
    ),
    displaySmall: base.textTheme.displaySmall?.copyWith(
      fontWeight: FontWeight.w700,
      letterSpacing: -0.8,
      color: c.text,
    ),
    headlineMedium: base.textTheme.headlineMedium?.copyWith(
      fontWeight: FontWeight.w700,
      letterSpacing: -0.5,
      color: c.text,
    ),
    headlineSmall: base.textTheme.headlineSmall?.copyWith(
      fontWeight: FontWeight.w700,
      letterSpacing: -0.3,
      color: c.text,
    ),
    titleLarge: base.textTheme.titleLarge?.copyWith(
      fontWeight: FontWeight.w700,
      color: c.text,
    ),
    titleMedium: base.textTheme.titleMedium?.copyWith(
      fontWeight: FontWeight.w600,
      color: c.text,
    ),
    bodyLarge: base.textTheme.bodyLarge?.copyWith(height: 1.45, color: c.text),
    bodyMedium: base.textTheme.bodyMedium?.copyWith(
      height: 1.45,
      color: c.text,
    ),
    bodySmall: base.textTheme.bodySmall?.copyWith(color: c.textMuted),
    labelLarge: base.textTheme.labelLarge?.copyWith(
      fontWeight: FontWeight.w600,
    ),
  );

  return base.copyWith(
    textTheme: textTheme,
    appBarTheme: AppBarTheme(
      backgroundColor: c.background,
      foregroundColor: c.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: 'Manrope',
        fontSize: bureau ? 17 : 20,
        fontWeight: FontWeight.w700,
        color: c.text,
      ),
    ),
    cardTheme: CardThemeData(
      color: c.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(bureau ? 12 : 22),
        side: BorderSide(color: c.border),
      ),
    ),
    dividerTheme: DividerThemeData(color: c.border, thickness: 1, space: 1),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.surface,
      contentPadding: bureau
          ? const EdgeInsets.symmetric(horizontal: 14, vertical: 12)
          : const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      hintStyle: TextStyle(color: c.textMuted, fontWeight: FontWeight.w400),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(bureau ? 10 : 16),
        borderSide: BorderSide(color: c.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(bureau ? 10 : 16),
        borderSide: BorderSide(color: c.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(bureau ? 10 : 16),
        borderSide: BorderSide(color: c.primary, width: 1.6),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(bureau ? 10 : 16),
        borderSide: BorderSide(color: c.danger),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: c.primary,
        foregroundColor: c.onPrimary,
        minimumSize: Size(0, bureau ? 40 : 54),
        padding: bureau
            ? const EdgeInsets.symmetric(horizontal: 16, vertical: 10)
            : const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(bureau ? 10 : 16),
        ),
        textStyle: TextStyle(
          fontFamily: 'Manrope',
          fontWeight: FontWeight.w700,
          fontSize: bureau ? 13.5 : 15,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: c.text,
        minimumSize: Size(0, bureau ? 40 : 52),
        padding: bureau
            ? const EdgeInsets.symmetric(horizontal: 14, vertical: 10)
            : const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        side: BorderSide(color: c.border),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(bureau ? 10 : 16),
        ),
        textStyle: TextStyle(
          fontFamily: 'Manrope',
          fontWeight: FontWeight.w600,
          fontSize: bureau ? 13.5 : 15,
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: c.primary,
        textStyle: TextStyle(
          fontFamily: 'Manrope',
          fontWeight: FontWeight.w600,
          fontSize: bureau ? 13 : null,
        ),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: c.surface,
      selectedColor: c.primarySoft,
      side: BorderSide(color: c.border),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(bureau ? 8 : 12),
      ),
      // Sans couleur explicite, Flutter laisse le libellé hériter d'un style
      // clair : les filtres deviennent illisibles sur fond blanc.
      labelStyle: TextStyle(
        fontFamily: 'Manrope',
        fontWeight: FontWeight.w600,
        fontSize: bureau ? 12.5 : 13,
        color: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? c.textMuted
              : states.contains(WidgetState.selected)
              ? c.primaryDark
              : c.text,
        ),
      ),
      padding: EdgeInsets.symmetric(
        horizontal: bureau ? 8 : 10,
        vertical: bureau ? 6 : 8,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: c.surface,
      indicatorColor: c.primarySoft,
      elevation: 0,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected)
              ? c.primary
              : c.textMuted,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontFamily: 'Manrope',
          fontWeight: FontWeight.w600,
          fontSize: 11,
          color: states.contains(WidgetState.selected)
              ? c.primary
              : c.textMuted,
        ),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: c.text,
      contentTextStyle: TextStyle(fontFamily: 'Manrope', color: c.background),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(bureau ? 10 : 14),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(bureau ? 16 : 24),
      ),
      titleTextStyle: TextStyle(
        fontFamily: 'Manrope',
        fontWeight: FontWeight.w700,
        fontSize: bureau ? 17 : 20,
        color: c.text,
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    sliderTheme: base.sliderTheme.copyWith(
      activeTrackColor: c.primary,
      thumbColor: c.primary,
      inactiveTrackColor: c.primarySoft,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: c.primary,
      linearTrackColor: c.primarySoft,
      circularTrackColor: c.primarySoft,
    ),
  );
}
