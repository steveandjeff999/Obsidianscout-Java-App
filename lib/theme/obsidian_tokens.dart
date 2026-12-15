import 'package:flutter/material.dart';

/// User-selected appearance mode.
/// `defaultTheme` is the dark-grey + `#7065A2` purple default for new users.
enum ObsidianThemeMode {
  defaultTheme,
  dark,
  light,
  system;

  String get storageKey {
    switch (this) {
      case ObsidianThemeMode.defaultTheme:
        return 'default';
      case ObsidianThemeMode.dark:
        return 'dark';
      case ObsidianThemeMode.light:
        return 'light';
      case ObsidianThemeMode.system:
        return 'system';
    }
  }

  static ObsidianThemeMode fromStorage(String? value) {
    switch (value) {
      case 'dark':
        return ObsidianThemeMode.dark;
      case 'light':
        return ObsidianThemeMode.light;
      case 'system':
        return ObsidianThemeMode.system;
      case 'default':
      default:
        return ObsidianThemeMode.defaultTheme;
    }
  }

  ObsidianThemeMode get nextToggleMode {
    switch (this) {
      case ObsidianThemeMode.defaultTheme:
        return ObsidianThemeMode.dark;
      case ObsidianThemeMode.dark:
        return ObsidianThemeMode.light;
      case ObsidianThemeMode.light:
      case ObsidianThemeMode.system:
        return ObsidianThemeMode.defaultTheme;
    }
  }

  ThemeMode get materialThemeMode {
    switch (this) {
      case ObsidianThemeMode.defaultTheme:
      case ObsidianThemeMode.dark:
        return ThemeMode.dark;
      case ObsidianThemeMode.light:
        return ThemeMode.light;
      case ObsidianThemeMode.system:
        return ThemeMode.system;
    }
  }

  String get displayLabel {
    switch (this) {
      case ObsidianThemeMode.defaultTheme:
        return 'Default';
      case ObsidianThemeMode.dark:
        return 'Dark';
      case ObsidianThemeMode.light:
        return 'Light';
      case ObsidianThemeMode.system:
        return 'System';
    }
  }

  IconData get icon {
    switch (this) {
      case ObsidianThemeMode.defaultTheme:
        return Icons.contrast_rounded;
      case ObsidianThemeMode.dark:
        return Icons.dark_mode_rounded;
      case ObsidianThemeMode.light:
        return Icons.light_mode_rounded;
      case ObsidianThemeMode.system:
        return Icons.brightness_auto_rounded;
    }
  }
}

/// Design tokens mirrored from the website (css/base/variables.css and design.css).
/// Warm greys in light mode, neutral greys in dark mode, one violet accent.
@immutable
class ObsidianTokens extends ThemeExtension<ObsidianTokens> {
  final Color ink;
  final Color muted;
  final Color bg;
  final Color surface;
  final Color surface2;
  final Color surface3;
  final Color accent;
  final Color accent2;
  final Color accent3;
  final Color border;
  final Color borderSubtle;
  final Color success;
  final Color warning;
  final Color danger;
  final Color allianceRed;
  final Color allianceBlue;
  final Color allianceRedSurface;
  final Color allianceBlueSurface;

  const ObsidianTokens({
    required this.ink,
    required this.muted,
    required this.bg,
    required this.surface,
    required this.surface2,
    required this.surface3,
    required this.accent,
    required this.accent2,
    required this.accent3,
    required this.border,
    required this.borderSubtle,
    required this.success,
    required this.warning,
    required this.danger,
    required this.allianceRed,
    required this.allianceBlue,
    required this.allianceRedSurface,
    required this.allianceBlueSurface,
  });

  // Accessibility / colorblind preferences (synced from ApiService / SharedPreferences).
  static String colorVisionProfile = 'off'; // off, protanopia, deuteranopia, tritanopia, high_contrast
  static bool safeAllianceColors = false;
  static bool showColorblindPatterns = false;

  // Radii: containers, controls, chips/badges.
  static const double radius = 6.0;
  static const double radiusSm = 4.0;
  static const double radiusPill = 5.0;

  // Motion (--transition-fast / --transition-smooth).
  static const Curve curve = Cubic(0.16, 1, 0.3, 1);
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration smooth = Duration(milliseconds: 250);

  // Font families.
  static const String fontSans = 'IBM Plex Sans Devanagari';
  static const String fontSerif = 'Newsreader';
  static const String fontMono = 'IBM Plex Mono';
  static const List<String> fontFallback = ['IBM Plex Sans', 'Roboto', 'Noto Sans', 'Noto Sans Hebrew', 'Segoe UI'];
  static const List<String> serifFallback = ['Georgia', 'Times New Roman', 'serif'];

  static String fontPreset = 'default';
  static String customFontName = '';

  /// Active sans/body font family (`null` means OS system default).
  static String? get activeSansFont {
    switch (fontPreset) {
      case 'ibm-plex-sans-devanagari':
        return fontSans;
      case 'ibm-plex-sans':
        return 'IBM Plex Sans';
      case 'roboto':
        return 'Roboto';
      case 'system':
        return null;
      case 'newsreader':
        return fontSerif;
      case 'ibm-plex-mono':
        return fontMono;
      case 'custom':
        final trimmed = customFontName.trim();
        if (trimmed.isEmpty) return fontSans;
        return stripFontStyleSuffix(trimmed) ?? trimmed;
      case 'default':
      default:
        return fontSans;
    }
  }

  /// Strips common trailing font style/weight words (e.g. "Curlz MT Regular" -> "Curlz MT")
  /// so Windows/macOS display names still resolve to the underlying family name.
  static String? stripFontStyleSuffix(String name) {
    final stripped = name
        .replaceFirst(
          RegExp(
            r'\s+(?:Regular|Normal|Book|Roman|Medium|Semi\s*Bold|Demi\s*Bold|Extra\s*Bold|Ultra\s*Bold|Bold|Black|Heavy|Extra\s*Light|Ultra\s*Light|Light|Thin|Italic|Oblique)+$',
            caseSensitive: false,
          ),
          '',
        )
        .trim();
    if (stripped.isEmpty || stripped.toLowerCase() == name.trim().toLowerCase()) {
      return null;
    }
    return stripped;
  }

  /// Active sans/body fallback list, keeping the raw custom input as fallback if stripped.
  static List<String> get activeSansFallback {
    if (fontPreset == 'custom') {
      final trimmed = customFontName.trim();
      final stripped = trimmed.isNotEmpty ? stripFontStyleSuffix(trimmed) : null;
      if (stripped != null) {
        return [trimmed, ...fontFallback];
      }
    }
    return fontFallback;
  }

  /// Active heading/display font family (uses IBM Plex Sans Devanagari on default, or follows chosen font).
  static String? get activeSerifFont => activeSansFont;

  static List<String> get activeSerifFallback =>
      fontPreset == 'newsreader' ? serifFallback : activeSansFallback;

  static const ObsidianTokens light = ObsidianTokens(
    ink: Color(0xFF1B1A17),
    muted: Color(0xFF6E6B64),
    bg: Color(0xFFF5F4F0),
    surface: Color(0xFFFFFFFF),
    surface2: Color(0xFFF7F6F2),
    surface3: Color(0xFFEFEDE7),
    accent: Color(0xFF5B4EC7),
    accent2: Color(0xFF7065A2),
    accent3: Color(0xFF7D71DC),
    border: Color(0xFFE2DFD8),
    borderSubtle: Color(0xFFECEBE5),
    success: Color(0xFF1F9D6B),
    warning: Color(0xFFD9890B),
    danger: Color(0xFFD23F3F),
    allianceRed: Color(0xFFD23F3F),
    allianceBlue: Color(0xFF2563EB),
    allianceRedSurface: Color(0x14D23F3F),
    allianceBlueSurface: Color(0x142563EB),
  );

  static const ObsidianTokens dark = ObsidianTokens(
    ink: Color(0xFFECECF1),
    muted: Color(0xFF9B9BA6),
    bg: Color(0xFF0E0E11),
    surface: Color(0xFF16161A),
    surface2: Color(0xFF1C1C21),
    surface3: Color(0xFF25252B),
    accent: Color(0xFF8B7CF6),
    accent2: Color(0xFFA39BD6),
    accent3: Color(0xFFB3A8FA),
    // rgba(255,255,255,.085) and .05 over the dark surface
    border: Color(0xFF2A2A2E),
    borderSubtle: Color(0xFF212125),
    success: Color(0xFF3FC28F),
    warning: Color(0xFFF2B23A),
    danger: Color(0xFFF07171),
    allianceRed: Color(0xFFEF4444),
    allianceBlue: Color(0xFF3B82F6),
    allianceRedSurface: Color(0x26EF4444),
    allianceBlueSurface: Color(0x263B82F6),
  );

  static const ObsidianTokens defaultDark = ObsidianTokens(
    ink: Color(0xFFF2F1F6),
    muted: Color(0xFFB5B3C2),
    bg: Color(0xFF222327),
    surface: Color(0xFF2B2C32),
    surface2: Color(0xFF34353D),
    surface3: Color(0xFF3E404A),
    accent: Color(0xFF7065A2),
    accent2: Color(0xFF968CC9),
    accent3: Color(0xFFB4ACDC),
    border: Color(0xFF42434E),
    borderSubtle: Color(0xFF353640),
    success: Color(0xFF47C997),
    warning: Color(0xFFF4B947),
    danger: Color(0xFFF27B7B),
    allianceRed: Color(0xFFF25C5C),
    allianceBlue: Color(0xFF4C8DF8),
    allianceRedSurface: Color(0x2EF25C5C),
    allianceBlueSurface: Color(0x2E4C8DF8),
  );

  /// Applies color-vision profile and high-contrast / safe-alliance overrides.
  ObsidianTokens withAccessibility({
    required String profile,
    required bool safeAlliances,
    required bool dark,
  }) {
    var next = this;
    switch (profile) {
      case 'protanopia':
      case 'deuteranopia':
        next = next.copyWith(
          success: dark ? const Color(0xFF56B4E9) : const Color(0xFF0072B2),
          warning: dark ? const Color(0xFFF0E442) : const Color(0xFFE69F00),
          danger: dark ? const Color(0xFFFF7A33) : const Color(0xFFD55E00),
        );
        break;
      case 'tritanopia':
        next = next.copyWith(
          success: dark ? const Color(0xFF2ED9A6) : const Color(0xFF009E73),
          warning: dark ? const Color(0xFFFBBF24) : const Color(0xFFE69F00),
          danger: dark ? const Color(0xFFFF5C6C) : const Color(0xFFCC2936),
        );
        break;
      case 'high_contrast':
        next = next.copyWith(
          ink: dark ? const Color(0xFFFFFFFF) : const Color(0xFF000000),
          muted: dark ? const Color(0xFFD4D4D8) : const Color(0xFF3F3F46),
          bg: dark ? const Color(0xFF000000) : const Color(0xFFFFFFFF),
          surface: dark ? const Color(0xFF0A0A0C) : const Color(0xFFFFFFFF),
          surface2: dark ? const Color(0xFF141418) : const Color(0xFFF4F4F5),
          surface3: dark ? const Color(0xFF1E1E24) : const Color(0xFFE4E4E7),
          accent: dark ? const Color(0xFF56B4E9) : const Color(0xFF005587),
          accent2: dark ? const Color(0xFFF0E442) : const Color(0xFF0072B2),
          accent3: dark ? const Color(0xFF93C5FD) : const Color(0xFF1D4ED8),
          border: dark ? const Color(0xFFD4D4D8) : const Color(0xFF1B1A17),
          borderSubtle: dark ? const Color(0xFF71717A) : const Color(0xFF52525B),
          success: dark ? const Color(0xFF56B4E9) : const Color(0xFF0072B2),
          warning: dark ? const Color(0xFFFDE047) : const Color(0xFFD97706),
          danger: dark ? const Color(0xFFFF7A33) : const Color(0xFFD55E00),
        );
        break;
      case 'off':
      default:
        break;
    }

    if (safeAlliances || profile == 'tritanopia' || profile == 'high_contrast') {
      next = next.copyWith(
        allianceRed: dark ? const Color(0xFFFF7A33) : const Color(0xFFD55E00),
        allianceBlue: dark ? const Color(0xFF56B4E9) : const Color(0xFF0072B2),
        allianceRedSurface: dark ? const Color(0x2EFF7A33) : const Color(0x1AD55E00),
        allianceBlueSurface: dark ? const Color(0x2E56B4E9) : const Color(0x1A0072B2),
      );
    }

    return next;
  }

  static ObsidianTokens of(BuildContext context) =>
      Theme.of(context).extension<ObsidianTokens>() ??
      (Theme.of(context).brightness == Brightness.dark ? dark : light);

  /// Fixed-width numerals for team numbers, scores and counters.
  static TextStyle mono({TextStyle? base, double? size, FontWeight weight = FontWeight.w400}) {
    return (base ?? const TextStyle()).copyWith(
      fontFamily: fontMono,
      fontFamilyFallback: fontFallback,
      fontSize: size ?? base?.fontSize,
      fontWeight: weight,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
  }

  /// Serif style for page and section titles.
  static TextStyle serif({TextStyle? base, double? size, FontWeight weight = FontWeight.w500}) {
    return (base ?? const TextStyle()).copyWith(
      fontFamily: activeSerifFont,
      fontFamilyFallback: activeSerifFallback,
      fontSize: size ?? base?.fontSize,
      fontWeight: weight,
      letterSpacing: -0.012 * (size ?? base?.fontSize ?? 16),
    );
  }

  @override
  ObsidianTokens copyWith({
    Color? ink,
    Color? muted,
    Color? bg,
    Color? surface,
    Color? surface2,
    Color? surface3,
    Color? accent,
    Color? accent2,
    Color? accent3,
    Color? border,
    Color? borderSubtle,
    Color? success,
    Color? warning,
    Color? danger,
    Color? allianceRed,
    Color? allianceBlue,
    Color? allianceRedSurface,
    Color? allianceBlueSurface,
  }) {
    return ObsidianTokens(
      ink: ink ?? this.ink,
      muted: muted ?? this.muted,
      bg: bg ?? this.bg,
      surface: surface ?? this.surface,
      surface2: surface2 ?? this.surface2,
      surface3: surface3 ?? this.surface3,
      accent: accent ?? this.accent,
      accent2: accent2 ?? this.accent2,
      accent3: accent3 ?? this.accent3,
      border: border ?? this.border,
      borderSubtle: borderSubtle ?? this.borderSubtle,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      danger: danger ?? this.danger,
      allianceRed: allianceRed ?? this.allianceRed,
      allianceBlue: allianceBlue ?? this.allianceBlue,
      allianceRedSurface: allianceRedSurface ?? this.allianceRedSurface,
      allianceBlueSurface: allianceBlueSurface ?? this.allianceBlueSurface,
    );
  }

  @override
  ObsidianTokens lerp(ThemeExtension<ObsidianTokens>? other, double t) {
    if (other is! ObsidianTokens) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return ObsidianTokens(
      ink: l(ink, other.ink),
      muted: l(muted, other.muted),
      bg: l(bg, other.bg),
      surface: l(surface, other.surface),
      surface2: l(surface2, other.surface2),
      surface3: l(surface3, other.surface3),
      accent: l(accent, other.accent),
      accent2: l(accent2, other.accent2),
      accent3: l(accent3, other.accent3),
      border: l(border, other.border),
      borderSubtle: l(borderSubtle, other.borderSubtle),
      success: l(success, other.success),
      warning: l(warning, other.warning),
      danger: l(danger, other.danger),
      allianceRed: l(allianceRed, other.allianceRed),
      allianceBlue: l(allianceBlue, other.allianceBlue),
      allianceRedSurface: l(allianceRedSurface, other.allianceRedSurface),
      allianceBlueSurface: l(allianceBlueSurface, other.allianceBlueSurface),
    );
  }
}
