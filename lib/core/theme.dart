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
    required this.primaryContainer,
    required this.onPrimaryContainer,
    required this.brandStart,
    required this.brandEnd,
    required this.onBrand,
    required this.secondaryContainer,
    required this.onSecondaryContainer,
    required this.sand,
    required this.sandSoft,
    required this.sandIcon,
    required this.sandInk,
    required this.background,
    required this.surface,
    required this.surfaceLow,
    required this.surfaceContainer,
    required this.surfaceHigh,
    required this.surfaceHighest,
    required this.border,
    required this.outline,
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
  final Color primaryContainer;
  final Color onPrimaryContainer;
  final Color brandStart;
  final Color brandEnd;
  final Color onBrand;
  final Color secondaryContainer;
  final Color onSecondaryContainer;
  final Color sand;
  final Color sandSoft;
  final Color sandIcon;
  final Color sandInk;
  final Color background;
  final Color surface;
  final Color surfaceLow;
  final Color surfaceContainer;
  final Color surfaceHigh;
  final Color surfaceHighest;
  final Color border;
  final Color outline;
  final Color text;
  final Color textMuted;
  final Color danger;
  final Color dangerSoft;
  final Color success;
  final Color info;

  /// Mobile : rôles Material You (tons dérivés d'une graine sarcelle), hiérarchie
  /// par nuances de surface sans bordures ni ombres.
  static const light = MnemoPalette(
    brightness: Brightness.light,
    primary: Color(0xFF0B6B59),
    primaryDark: Color(0xFF005143),
    primarySoft: Color(0xFFCDE9DF),
    onPrimary: Color(0xFFFFFFFF),
    primaryContainer: Color(0xFFA1F2DB),
    onPrimaryContainer: Color(0xFF005143),
    brandStart: Color(0xFF0B6B59),
    brandEnd: Color(0xFF005143),
    onBrand: Colors.white,
    secondaryContainer: Color(0xFFCDE9DF),
    onSecondaryContainer: Color(0xFF334B44),
    sand: Color(0xFFE7B96B),
    sandSoft: Color(0xFFFBE7C6),
    sandIcon: Color(0xFF7A5714),
    sandInk: Color(0xFF3E2C06),
    background: Color(0xFFF5FBF7),
    surface: Color(0xFFFFFFFF),
    surfaceLow: Color(0xFFF0F6F2),
    surfaceContainer: Color(0xFFE9EFEB),
    surfaceHigh: Color(0xFFE3EAE6),
    surfaceHighest: Color(0xFFDEE4E0),
    border: Color(0xFFBFC9C4),
    outline: Color(0xFF6F7975),
    text: Color(0xFF171D1B),
    textMuted: Color(0xFF3F4945),
    danger: Color(0xFFBA1A1A),
    dangerSoft: Color(0xFFFFDAD6),
    success: Color(0xFF2F7D62),
    info: Color(0xFF3B6E9E),
  );

  /// Le vert d'accent s'éclaircit pour rester lisible sur les surfaces sombres.
  /// Fond gris très sombre teinté (#121316), surfaces par paliers tonaux.
  static const dark = MnemoPalette(
    brightness: Brightness.dark,
    primary: Color(0xFF85D6C0),
    primaryDark: Color(0xFFA1F2DB),
    primarySoft: Color(0xFF334B44),
    onPrimary: Color(0xFF00382D),
    primaryContainer: Color(0xFF005143),
    onPrimaryContainer: Color(0xFFA1F2DB),
    brandStart: Color(0xFF1B5E50),
    brandEnd: Color(0xFF0B2A25),
    onBrand: Colors.white,
    secondaryContainer: Color(0xFF334B44),
    onSecondaryContainer: Color(0xFFCDE9DF),
    sand: Color(0xFFE7B96B),
    sandSoft: Color(0xFF3A2E12),
    sandIcon: Color(0xFFE9BE74),
    sandInk: Color(0xFFF2D6A0),
    background: Color(0xFF121316),
    surface: Color(0xFF1B211F),
    surfaceLow: Color(0xFF171D1B),
    surfaceContainer: Color(0xFF1B211F),
    surfaceHigh: Color(0xFF252B29),
    surfaceHighest: Color(0xFF303634),
    border: Color(0xFF3F4945),
    outline: Color(0xFF89938F),
    text: Color(0xFFDEE4E0),
    textMuted: Color(0xFFBFC9C4),
    danger: Color(0xFFFFB4AB),
    dangerSoft: Color(0xFF5D1A14),
    success: Color(0xFF6FC9A5),
    info: Color(0xFF93B9DE),
  );

  /// Variantes bureau (Windows, Fluent) : fonds Mica neutres, bordures fines,
  /// même accent sarcelle réservé aux actions principales et états actifs.
  static const lightBureau = MnemoPalette(
    brightness: Brightness.light,
    primary: Color(0xFF166B5A),
    primaryDark: Color(0xFF0E4F43),
    primarySoft: Color(0xFFE1F0EB),
    onPrimary: Colors.white,
    primaryContainer: Color(0xFFE1F0EB),
    onPrimaryContainer: Color(0xFF0E4F43),
    brandStart: Color(0xFF166B5A),
    brandEnd: Color(0xFF0E4F43),
    onBrand: Colors.white,
    secondaryContainer: Color(0xFFE1F0EB),
    onSecondaryContainer: Color(0xFF0E4F43),
    sand: Color(0xFFE7B96B),
    sandSoft: Color(0xFFFBF2E2),
    sandIcon: Color(0xFF8A6423),
    sandInk: Color(0xFF6F4F18),
    background: Color(0xFFF3F3F3),
    surface: Color(0xFFFFFFFF),
    surfaceLow: Color(0xFFFFFFFF),
    surfaceContainer: Color(0xFFF3F3F3),
    surfaceHigh: Color(0xFFF3F3F3),
    surfaceHighest: Color(0xFFE1F0EB),
    border: Color(0xFFE5E5E5),
    outline: Color(0xFFE5E5E5),
    text: Color(0xFF1B1B1B),
    textMuted: Color(0xFF616161),
    danger: Color(0xFFB4453B),
    dangerSoft: Color(0xFFFBECEA),
    success: Color(0xFF2F7D62),
    info: Color(0xFF3B6E9E),
  );

  static const darkBureau = MnemoPalette(
    brightness: Brightness.dark,
    primary: Color(0xFF5ECCB4),
    primaryDark: Color(0xFFA9EFDF),
    primarySoft: Color(0xFF143129),
    onPrimary: Color(0xFF06261F),
    primaryContainer: Color(0xFF143129),
    onPrimaryContainer: Color(0xFFA9EFDF),
    brandStart: Color(0xFF1B5E50),
    brandEnd: Color(0xFF0B2A25),
    onBrand: Colors.white,
    secondaryContainer: Color(0xFF143129),
    onSecondaryContainer: Color(0xFFA9EFDF),
    sand: Color(0xFFE7B96B),
    sandSoft: Color(0xFF332817),
    sandIcon: Color(0xFFE9BE74),
    sandInk: Color(0xFFF2D6A0),
    background: Color(0xFF202020),
    surface: Color(0xFF2B2B2B),
    surfaceLow: Color(0xFF2B2B2B),
    surfaceContainer: Color(0xFF202020),
    surfaceHigh: Color(0xFF202020),
    surfaceHighest: Color(0xFF143129),
    border: Color(0xFF383838),
    outline: Color(0xFF383838),
    text: Color(0xFFF3F3F3),
    textMuted: Color(0xFFB0B0B0),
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

  static void apply(Brightness brightness, {bool bureau = false}) {
    _active = bureau
        ? (brightness == Brightness.dark
              ? MnemoPalette.darkBureau
              : MnemoPalette.lightBureau)
        : (brightness == Brightness.dark
              ? MnemoPalette.dark
              : MnemoPalette.light);
  }

  static Color get primary => _active.primary;
  static Color get primaryDark => _active.primaryDark;
  static Color get primarySoft => _active.primarySoft;
  static Color get onPrimary => _active.onPrimary;
  static Color get primaryContainer => _active.primaryContainer;
  static Color get onPrimaryContainer => _active.onPrimaryContainer;
  static Color get brandStart => _active.brandStart;
  static Color get brandEnd => _active.brandEnd;
  static Color get onBrand => _active.onBrand;
  static Color get secondaryContainer => _active.secondaryContainer;
  static Color get onSecondaryContainer => _active.onSecondaryContainer;
  static Color get sand => _active.sand;
  static Color get sandSoft => _active.sandSoft;
  static Color get sandIcon => _active.sandIcon;
  static Color get sandInk => _active.sandInk;
  static Color get background => _active.background;
  static Color get surface => _active.surface;
  static Color get surfaceLow => _active.surfaceLow;
  static Color get surfaceContainer => _active.surfaceContainer;
  static Color get surfaceHigh => _active.surfaceHigh;
  static Color get surfaceHighest => _active.surfaceHighest;
  static Color get border => _active.border;
  static Color get outline => _active.outline;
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
  // Sur bureau (Windows) : codes Fluent — police système, arrondis 8 px pour
  // les conteneurs et 4 px pour les contrôles, boutons compacts de 32 px.
  // Sur Android : Material Design 3 / Material You — police système (Roboto),
  // boutons en pilule, cartes 16 px sans bordure, hiérarchie tonale.
  final bureau =
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.linux ||
          defaultTargetPlatform == TargetPlatform.macOS);
  MnemoColors.apply(brightness, bureau: bureau);
  final c = MnemoColors.palette;
  final police = bureau ? 'Segoe UI Variable' : null;
  const policeRepli = ['Segoe UI', 'Inter', 'sans-serif'];
  final sombre = brightness == Brightness.dark;

  ColorScheme scheme;
  if (bureau) {
    scheme = ColorScheme.fromSeed(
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
  } else {
    final base = ColorScheme.fromSeed(
      seedColor: const Color(0xFF0B6B59),
      brightness: brightness,
    );
    scheme = base.copyWith(
      primary: c.primary,
      onPrimary: c.onPrimary,
      primaryContainer: c.primaryContainer,
      onPrimaryContainer: c.onPrimaryContainer,
      secondaryContainer: c.secondaryContainer,
      onSecondaryContainer: c.onSecondaryContainer,
      tertiary: c.sandIcon,
      onTertiary: sombre ? const Color(0xFF3E2C06) : Colors.white,
      tertiaryContainer: c.sandSoft,
      onTertiaryContainer: c.sandInk,
      error: c.danger,
      onError: sombre ? const Color(0xFF690005) : Colors.white,
      errorContainer: c.dangerSoft,
      onErrorContainer: c.danger,
      surface: c.background,
      onSurface: c.text,
      onSurfaceVariant: c.textMuted,
      outline: c.outline,
      outlineVariant: c.border,
      surfaceContainerLowest: c.surface,
      surfaceContainerLow: c.surfaceLow,
      surfaceContainer: c.surfaceContainer,
      surfaceContainerHigh: c.surfaceHigh,
      surfaceContainerHighest: c.surfaceHighest,
      inverseSurface: sombre ? const Color(0xFFDEE4E0) : const Color(0xFF2B322F),
      onInverseSurface: sombre ? const Color(0xFF2B322F) : const Color(0xFFECF2EE),
      inversePrimary: sombre ? const Color(0xFF0B6B59) : const Color(0xFF85D6C0),
      surfaceTint: Colors.transparent,
    );
  }

  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: police,
    fontFamilyFallback: bureau ? policeRepli : null,
    scaffoldBackgroundColor: c.background,
  );

  final textTheme = bureau
      ? base.textTheme.copyWith(
          displayLarge: base.textTheme.displayLarge?.copyWith(
            fontSize: 36,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.6,
            color: c.text,
          ),
          displaySmall: base.textTheme.displaySmall?.copyWith(
            fontSize: 28,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.4,
            color: c.text,
          ),
          headlineMedium: base.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.5,
            color: c.text,
          ),
          headlineSmall: base.textTheme.headlineSmall?.copyWith(
            fontSize: 20,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.2,
            color: c.text,
          ),
          titleLarge: base.textTheme.titleLarge?.copyWith(
            fontSize: 20,
            fontWeight: FontWeight.w600,
            color: c.text,
          ),
          titleMedium: base.textTheme.titleMedium?.copyWith(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: c.text,
          ),
          bodyLarge: base.textTheme.bodyLarge?.copyWith(
            fontSize: 14,
            height: 1.45,
            color: c.text,
          ),
          bodyMedium: base.textTheme.bodyMedium?.copyWith(
            fontSize: 14,
            height: 1.45,
            color: c.text,
          ),
          bodySmall: base.textTheme.bodySmall?.copyWith(
            fontSize: 12,
            color: c.textMuted,
          ),
          labelLarge: base.textTheme.labelLarge?.copyWith(
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        )
      : base.textTheme.copyWith(
          displayLarge: base.textTheme.displayLarge?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.6,
            color: c.text,
          ),
          displaySmall: base.textTheme.displaySmall?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.4,
            color: c.text,
          ),
          headlineMedium: base.textTheme.headlineMedium?.copyWith(
            fontSize: 28,
            fontWeight: FontWeight.w600,
            letterSpacing: 0,
            color: c.text,
          ),
          headlineSmall: base.textTheme.headlineSmall?.copyWith(
            fontSize: 24,
            fontWeight: FontWeight.w600,
            letterSpacing: 0,
            color: c.text,
          ),
          titleLarge: base.textTheme.titleLarge?.copyWith(
            fontSize: 22,
            fontWeight: FontWeight.w600,
            letterSpacing: 0,
            color: c.text,
          ),
          titleMedium: base.textTheme.titleMedium?.copyWith(
            fontSize: 16,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.15,
            color: c.text,
          ),
          titleSmall: base.textTheme.titleSmall?.copyWith(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.1,
            color: c.text,
          ),
          bodyLarge: base.textTheme.bodyLarge?.copyWith(
            fontSize: 16,
            height: 1.5,
            letterSpacing: 0.15,
            color: c.text,
          ),
          bodyMedium: base.textTheme.bodyMedium?.copyWith(
            fontSize: 14,
            height: 1.45,
            letterSpacing: 0.15,
            color: c.text,
          ),
          bodySmall: base.textTheme.bodySmall?.copyWith(
            fontSize: 12,
            letterSpacing: 0.2,
            color: c.textMuted,
          ),
          labelLarge: base.textTheme.labelLarge?.copyWith(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.1,
            color: c.text,
          ),
          labelMedium: base.textTheme.labelMedium?.copyWith(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: c.textMuted,
          ),
        );

  const pilule = StadiumBorder();

  return base.copyWith(
    textTheme: textTheme,
    appBarTheme: AppBarTheme(
      backgroundColor: c.background,
      foregroundColor: c.text,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: bureau ? 0 : 3,
      centerTitle: false,
      toolbarHeight: bureau ? 40 : 64,
      titleSpacing: bureau ? 12 : null,
      titleTextStyle: TextStyle(
        fontFamily: police,
        fontFamilyFallback: bureau ? policeRepli : null,
        fontSize: bureau ? 15 : 22,
        fontWeight: bureau ? FontWeight.w600 : FontWeight.w600,
        color: c.text,
      ),
    ),
    cardTheme: CardThemeData(
      color: bureau ? c.surface : c.surfaceLow,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(bureau ? 8 : 16),
        side: bureau ? BorderSide(color: c.border) : BorderSide.none,
      ),
    ),
    dividerTheme: DividerThemeData(color: c.border, thickness: 1, space: 1),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: bureau ? c.surface : c.surface,
      contentPadding: bureau
          ? const EdgeInsets.symmetric(horizontal: 10, vertical: 8)
          : const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      hintStyle: TextStyle(color: c.textMuted, fontWeight: FontWeight.w400),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(bureau ? 4 : 12),
        borderSide: BorderSide(color: bureau ? c.border : c.outline),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(bureau ? 4 : 12),
        borderSide: BorderSide(color: bureau ? c.border : c.outline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(bureau ? 4 : 12),
        borderSide: BorderSide(color: c.primary, width: bureau ? 1.4 : 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(bureau ? 4 : 12),
        borderSide: BorderSide(color: c.danger),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        // Mobile : couleurs par variante laissées au ColorScheme (FilledButton
        // = primary/onPrimary, FilledButton.tonal = secondaryContainer/onSecondaryContainer).
        backgroundColor: bureau ? c.primary : null,
        foregroundColor: bureau ? c.onPrimary : null,
        elevation: 0,
        minimumSize: Size(0, bureau ? 32 : 48),
        padding: bureau
            ? const EdgeInsets.symmetric(horizontal: 12, vertical: 6)
            : const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        shape: bureau
            ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(4))
            : pilule,
        textStyle: TextStyle(
          fontFamily: police,
          fontFamilyFallback: bureau ? policeRepli : null,
          fontWeight: bureau ? FontWeight.w600 : FontWeight.w500,
          fontSize: bureau ? 14 : 14,
          letterSpacing: 0.1,
        ),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: bureau ? c.primary : c.surface,
        foregroundColor: bureau ? c.onPrimary : c.primary,
        elevation: 0,
        minimumSize: Size(0, bureau ? 32 : 48),
        padding: bureau
            ? const EdgeInsets.symmetric(horizontal: 12, vertical: 6)
            : const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        shape: bureau
            ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(4))
            : pilule,
        textStyle: TextStyle(
          fontFamily: police,
          fontFamilyFallback: bureau ? policeRepli : null,
          fontWeight: bureau ? FontWeight.w600 : FontWeight.w500,
          fontSize: 14,
          letterSpacing: 0.1,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: bureau ? c.text : c.primary,
        minimumSize: Size(0, bureau ? 32 : 48),
        padding: bureau
            ? const EdgeInsets.symmetric(horizontal: 12, vertical: 6)
            : const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        side: BorderSide(color: bureau ? c.border : c.border),
        shape: bureau
            ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(4))
            : pilule,
        textStyle: TextStyle(
          fontFamily: police,
          fontFamilyFallback: bureau ? policeRepli : null,
          fontWeight: bureau ? FontWeight.w600 : FontWeight.w500,
          fontSize: bureau ? 14 : 14,
          letterSpacing: 0.1,
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: c.primary,
        minimumSize: Size(0, bureau ? 28 : 40),
        padding: bureau
            ? const EdgeInsets.symmetric(horizontal: 8, vertical: 4)
            : const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        shape: bureau
            ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(4))
            : pilule,
        textStyle: TextStyle(
          fontFamily: police,
          fontFamilyFallback: bureau ? policeRepli : null,
          fontWeight: bureau ? FontWeight.w600 : FontWeight.w500,
          fontSize: bureau ? 14 : 14,
          letterSpacing: 0.1,
        ),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        minimumSize: bureau ? const Size(32, 32) : null,
        padding: bureau ? EdgeInsets.zero : null,
        iconSize: bureau ? 18 : null,
        shape: bureau
            ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(4))
            : const CircleBorder(),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: c.primaryContainer,
      foregroundColor: c.onPrimaryContainer,
      elevation: 3,
      focusElevation: 3,
      hoverElevation: 4,
      highlightElevation: 3,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(bureau ? 8 : 16),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: c.surface,
      selectedColor: c.primarySoft,
      side: BorderSide(color: c.border),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(bureau ? 4 : 8),
      ),
      // Sans couleur explicite, Flutter laisse le libellé hériter d'un style
      // clair : les filtres deviennent illisibles sur fond blanc.
      labelStyle: TextStyle(
        fontFamily: police,
        fontFamilyFallback: bureau ? policeRepli : null,
        fontWeight: FontWeight.w500,
        fontSize: bureau ? 12.5 : 14,
        color: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? c.textMuted
              : states.contains(WidgetState.selected)
              ? c.primaryDark
              : c.text,
        ),
      ),
      padding: EdgeInsets.symmetric(
        horizontal: bureau ? 8 : 12,
        vertical: bureau ? 4 : 8,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: bureau ? null : 80,
      backgroundColor: bureau ? c.surface : c.surfaceContainer,
      indicatorColor: c.primarySoft,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 24,
          color: states.contains(WidgetState.selected)
              ? c.onSecondaryContainer
              : c.textMuted,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontFamily: police,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w600
              : FontWeight.w500,
          fontSize: 12,
          color: states.contains(WidgetState.selected)
              ? c.text
              : c.textMuted,
        ),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: scheme.inverseSurface,
      actionTextColor: scheme.inversePrimary,
      contentTextStyle: TextStyle(fontFamily: police, color: scheme.onInverseSurface),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(bureau ? 4 : 8),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: bureau ? c.surface : c.surfaceHigh,
      insetPadding: bureau ? null : const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(bureau ? 8 : 28),
        side: bureau ? BorderSide(color: c.border) : BorderSide.none,
      ),
      titleTextStyle: TextStyle(
        fontFamily: police,
        fontFamilyFallback: bureau ? policeRepli : null,
        fontWeight: bureau ? FontWeight.w600 : FontWeight.w500,
        fontSize: bureau ? 18 : 22,
        color: c.text,
      ),
      contentTextStyle: TextStyle(
        fontFamily: police,
        fontFamilyFallback: bureau ? policeRepli : null,
        fontSize: 14,
        height: 1.45,
        color: bureau ? c.text : c.textMuted,
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: bureau ? c.surface : c.surfaceContainer,
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(bureau ? 8 : 12),
        side: BorderSide(color: c.border),
      ),
      textStyle: TextStyle(
        fontFamily: police,
        fontFamilyFallback: bureau ? policeRepli : null,
        fontSize: 14,
        color: c.text,
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: bureau ? c.surface : c.surfaceLow,
      surfaceTintColor: Colors.transparent,
      showDragHandle: !bureau,
      dragHandleColor: c.textMuted.withValues(alpha: 0.4),
      dragHandleSize: const Size(32, 4),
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
