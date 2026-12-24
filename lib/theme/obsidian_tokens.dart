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

/// Interface style (Settings > Interface Style). `frosted` is the default
/// rounded monochrome frosted-glass look; `standard` is the old dark-grey &
/// purple UI; the poster styles are the opt-in 1950s/60s printed-poster look
/// that mirrors the website's `ui-poster` skin. Stored with the website's keys.
enum ObsidianUiStyle {
  frosted,
  standard,
  posterSheet,
  posterSoda,
  posterDiner,
  posterBlueprint,
  posterJazz;

  String get storageKey => switch (this) {
        ObsidianUiStyle.frosted => 'frosted',
        ObsidianUiStyle.standard => 'standard',
        ObsidianUiStyle.posterSheet => 'poster-sheet',
        ObsidianUiStyle.posterSoda => 'poster-soda',
        ObsidianUiStyle.posterDiner => 'poster-diner',
        ObsidianUiStyle.posterBlueprint => 'poster-blueprint',
        ObsidianUiStyle.posterJazz => 'poster-jazz',
      };

  static ObsidianUiStyle fromStorage(String? value) => switch (value) {
        'standard' => ObsidianUiStyle.standard,
        'poster-sheet' => ObsidianUiStyle.posterSheet,
        'poster-soda' => ObsidianUiStyle.posterSoda,
        'poster-diner' => ObsidianUiStyle.posterDiner,
        'poster-blueprint' => ObsidianUiStyle.posterBlueprint,
        'poster-jazz' => ObsidianUiStyle.posterJazz,
        'frosted' || _ => ObsidianUiStyle.frosted,
      };

  bool get isFrosted => this == ObsidianUiStyle.frosted;
  bool get isPoster =>
      this != ObsidianUiStyle.standard && this != ObsidianUiStyle.frosted;
  bool get isDarkPoster => this == ObsidianUiStyle.posterJazz;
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

  // Vintage poster style: display and script faces, and the active style.
  static const String fontPoster = 'Shrikhand';
  static const String fontScript = 'Yellowtail';
  static ObsidianUiStyle uiStyle = ObsidianUiStyle.frosted;
  static bool pageColorsEnabled = true;
  static bool get isFrosted => uiStyle.isFrosted;
  static bool get isPoster => uiStyle.isPoster;
  static bool get isPosterSoda => uiStyle == ObsidianUiStyle.posterSoda;
  static bool get isPosterDark => uiStyle.isDarkPoster;

  static ObsidianTokens get activePosterTokens => switch (uiStyle) {
        ObsidianUiStyle.posterSoda => posterSoda,
        ObsidianUiStyle.posterDiner => posterDiner,
        ObsidianUiStyle.posterBlueprint => posterBlueprint,
        ObsidianUiStyle.posterJazz => posterJazz,
        ObsidianUiStyle.posterSheet ||
        ObsidianUiStyle.standard ||
        ObsidianUiStyle.frosted =>
          posterSheet,
      };

  static Color get posterMasthead => switch (uiStyle) {
        ObsidianUiStyle.posterSoda => const Color(0xFF153C28),
        ObsidianUiStyle.posterDiner => const Color(0xFFF6F1E6),
        ObsidianUiStyle.posterBlueprint => const Color(0xFFEFE8D6),
        ObsidianUiStyle.posterJazz => const Color(0xFF0D0F10),
        ObsidianUiStyle.posterSheet ||
        ObsidianUiStyle.standard ||
        ObsidianUiStyle.frosted =>
          const Color(0xFFF4EAD2),
      };

  static Color get posterMastheadTitle => switch (uiStyle) {
        ObsidianUiStyle.posterSoda => const Color(0xFFF5CF2E),
        ObsidianUiStyle.posterDiner => const Color(0xFFC8372D),
        ObsidianUiStyle.posterBlueprint => const Color(0xFF143558),
        ObsidianUiStyle.posterJazz => const Color(0xFFF3F7F6),
        ObsidianUiStyle.posterSheet ||
        ObsidianUiStyle.standard ||
        ObsidianUiStyle.frosted =>
          const Color(0xFFC83B24),
      };

  static Color get posterMastheadInk => switch (uiStyle) {
        ObsidianUiStyle.posterSoda => const Color(0xFFF5CF2E),
        ObsidianUiStyle.posterDiner => const Color(0xFF1D2324),
        ObsidianUiStyle.posterBlueprint => const Color(0xFF14263A),
        ObsidianUiStyle.posterJazz => const Color(0xFFF3F7F6),
        ObsidianUiStyle.posterSheet ||
        ObsidianUiStyle.standard ||
        ObsidianUiStyle.frosted =>
          const Color(0xFF221C17),
      };

  static Color get posterMastheadShadow => switch (uiStyle) {
        ObsidianUiStyle.posterSoda => const Color(0xFFB8351F),
        ObsidianUiStyle.posterDiner => const Color(0x6B1C7C7D),
        ObsidianUiStyle.posterBlueprint => const Color(0x59C64B1D),
        ObsidianUiStyle.posterJazz => const Color(0xFFC92A37),
        ObsidianUiStyle.posterSheet ||
        ObsidianUiStyle.standard ||
        ObsidianUiStyle.frosted =>
          const Color(0x592A6A33),
      };

  static Color get posterBorderInk => switch (uiStyle) {
        ObsidianUiStyle.posterDiner => const Color(0xFF1D2324),
        ObsidianUiStyle.posterBlueprint => const Color(0xFF14263A),
        ObsidianUiStyle.posterJazz => const Color(0xFF3E464B),
        ObsidianUiStyle.posterSoda ||
        ObsidianUiStyle.posterSheet ||
        ObsidianUiStyle.standard ||
        ObsidianUiStyle.frosted =>
          const Color(0xFF221C17),
      };

  static Color get posterAccentBtn => switch (uiStyle) {
        ObsidianUiStyle.posterSoda => const Color(0xFFB8321C),
        ObsidianUiStyle.posterDiner => const Color(0xFFC8372D),
        ObsidianUiStyle.posterBlueprint => const Color(0xFFC64B1D),
        ObsidianUiStyle.posterJazz => const Color(0xFFE63946),
        ObsidianUiStyle.posterSheet ||
        ObsidianUiStyle.standard ||
        ObsidianUiStyle.frosted =>
          const Color(0xFFC83B24),
      };

  static Color get posterAccentBtnInk => const Color(0xFFFFFAF0);

  static Color get posterHighlight => switch (uiStyle) {
        ObsidianUiStyle.posterDiner => const Color(0xFFFFD147),
        ObsidianUiStyle.posterBlueprint => const Color(0xFFF2C249),
        ObsidianUiStyle.posterJazz => const Color(0xFF38D9C0),
        ObsidianUiStyle.posterSoda ||
        ObsidianUiStyle.posterSheet ||
        ObsidianUiStyle.standard ||
        ObsidianUiStyle.frosted =>
          const Color(0xFFF5CF2E),
      };

  static Color get posterHighlightInk =>
      isPosterDark ? const Color(0xFF072623) : activePosterTokens.ink;

  static Color get posterInputFill =>
      isPosterDark ? const Color(0xFF111416) : const Color(0xFFFFFDF7);

  static Color get posterHeaderBg => switch (uiStyle) {
        ObsidianUiStyle.posterSoda => const Color(0xFF1B4D33),
        ObsidianUiStyle.posterDiner => const Color(0xFF155F60),
        ObsidianUiStyle.posterBlueprint => const Color(0xFF143558),
        ObsidianUiStyle.posterJazz => const Color(0xFF1B3A6B),
        ObsidianUiStyle.posterSheet ||
        ObsidianUiStyle.standard ||
        ObsidianUiStyle.frosted =>
          const Color(0xFF2A5A31),
      };

  static Color get posterHeaderInk => switch (uiStyle) {
        ObsidianUiStyle.posterDiner => const Color(0xFFFFFDF8),
        ObsidianUiStyle.posterBlueprint => const Color(0xFFFAF6EB),
        ObsidianUiStyle.posterJazz => const Color(0xFFFFFFFF),
        ObsidianUiStyle.posterSoda ||
        ObsidianUiStyle.posterSheet ||
        ObsidianUiStyle.standard ||
        ObsidianUiStyle.frosted =>
          const Color(0xFFFDF8EC),
      };

  static Color get posterHeaderMuted => switch (uiStyle) {
        ObsidianUiStyle.posterSoda => const Color(0xFFE0EAD9),
        ObsidianUiStyle.posterDiner => const Color(0xFFD7ECEC),
        ObsidianUiStyle.posterBlueprint => const Color(0xFFD3E1F0),
        ObsidianUiStyle.posterJazz => const Color(0xFFD6E6FF),
        ObsidianUiStyle.posterSheet ||
        ObsidianUiStyle.standard ||
        ObsidianUiStyle.frosted =>
          const Color(0xFFE4EAD8),
      };

  static Color get posterHeaderAccent => switch (uiStyle) {
        ObsidianUiStyle.posterDiner => const Color(0xFFFFD147),
        ObsidianUiStyle.posterBlueprint => const Color(0xFFF2C249),
        ObsidianUiStyle.posterJazz => const Color(0xFF38D9C0),
        ObsidianUiStyle.posterSoda ||
        ObsidianUiStyle.posterSheet ||
        ObsidianUiStyle.standard ||
        ObsidianUiStyle.frosted =>
          const Color(0xFFF5CF2E),
      };

  static Color get posterHeaderShadow => switch (uiStyle) {
        ObsidianUiStyle.posterSoda => const Color(0xFFB8321C),
        ObsidianUiStyle.posterDiner => const Color(0xFFC8372D),
        ObsidianUiStyle.posterBlueprint => const Color(0xFFC64B1D),
        ObsidianUiStyle.posterJazz => const Color(0xFF8C1620),
        ObsidianUiStyle.posterSheet ||
        ObsidianUiStyle.standard ||
        ObsidianUiStyle.frosted =>
          const Color(0xFFC0331D),
      };

  static Color get posterHeaderRule => switch (uiStyle) {
        ObsidianUiStyle.posterDiner => const Color(0xFFFFD147),
        ObsidianUiStyle.posterBlueprint => const Color(0xFFF2C249),
        ObsidianUiStyle.posterJazz => const Color(0xFF38D9C0),
        ObsidianUiStyle.posterSoda ||
        ObsidianUiStyle.posterSheet ||
        ObsidianUiStyle.standard ||
        ObsidianUiStyle.frosted =>
          const Color(0xFFF5CF2E),
      };

  static Color get posterDotColor => switch (uiStyle) {
        ObsidianUiStyle.posterSoda => const Color(0xFFF5CF2E),
        ObsidianUiStyle.posterDiner => const Color(0xFF155F60),
        ObsidianUiStyle.posterBlueprint => const Color(0xFF1D4B7A),
        ObsidianUiStyle.posterJazz => const Color(0xFFE63946),
        ObsidianUiStyle.posterSheet ||
        ObsidianUiStyle.standard ||
        ObsidianUiStyle.frosted =>
          const Color(0xFF221C17),
      };

  /// Fill, figure, label, and subtext colours for dashboard KPI tiles.
  static List<(Color fill, Color figure, Color label, Color sub)> get posterKpiPalette =>
      switch (uiStyle) {
        ObsidianUiStyle.posterSoda => const [
            (Color(0xFF2A6A33), Color(0xFFF5CF2E), Color(0xFFFDF8EC), Color(0xFFFDF8EC)),
            (Color(0xFFB8351F), Color(0xFFFFF8EA), Color(0xFFFDE9A8), Color(0xFFFFF8EA)),
            (Color(0xFF153C28), Color(0xFFF5CF2E), Color(0xFFFDF8EC), Color(0xFFFDF8EC)),
          ],
        ObsidianUiStyle.posterDiner => const [
            (Color(0xFF1C7C7D), Color(0xFFFFD147), Color(0xFFE4F5F5), Color(0xFFFFFDF8)),
            (Color(0xFFC8372D), Color(0xFFFFFDF8), Color(0xFFFFE8A3), Color(0xFFFFFDF8)),
            (Color(0xFFFFD147), Color(0xFFA12920), Color(0xFF155F60), Color(0xFF1D2324)),
          ],
        ObsidianUiStyle.posterBlueprint => const [
            (Color(0xFF1D4B7A), Color(0xFFF2C249), Color(0xFFD8E6F5), Color(0xFFFAF6EB)),
            (Color(0xFFC64B1D), Color(0xFFFFFAF0), Color(0xFFFFE4B5), Color(0xFFFFFAF0)),
            (Color(0xFFF2C249), Color(0xFF143558), Color(0xFF14263A), Color(0xFF14263A)),
          ],
        ObsidianUiStyle.posterJazz => const [
            (Color(0xFF14B8A6), Color(0xFF051C1A), Color(0xFF093530), Color(0xFF072623)),
            (Color(0xFFE63946), Color(0xFFFFFFFF), Color(0xFFFFE4E6), Color(0xFFFFFFFF)),
            (Color(0xFFF28C28), Color(0xFF1A0B01), Color(0xFF3B1A04), Color(0xFF1F0E02)),
          ],
        ObsidianUiStyle.posterSheet ||
        ObsidianUiStyle.standard ||
        ObsidianUiStyle.frosted =>
          const [
            (Color(0xFFF5CF2E), Color(0xFF9E2B18), Color(0xFF1E4F25), Color(0xFF221C17)),
            (Color(0xFF2A6A33), Color(0xFFF5CF2E), Color(0xFFFDF8EC), Color(0xFFFDF8EC)),
            (Color(0xFFB8351F), Color(0xFFFFF8EA), Color(0xFFFDE9A8), Color(0xFFFFF8EA)),
          ],
      };

  /// Hand-lettered display style for poster titles.
  static TextStyle posterDisplay({TextStyle? base, double? size, Color? color}) {
    return (base ?? const TextStyle()).copyWith(
      fontFamily: fontPoster,
      fontFamilyFallback: serifFallback,
      fontSize: size ?? base?.fontSize,
      fontWeight: FontWeight.w400,
      letterSpacing: 0.2,
      color: color ?? base?.color,
    );
  }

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

  /// Vintage poster, sheet-music print: cream paper, red lettering, green.
  static const ObsidianTokens posterSheet = ObsidianTokens(
    ink: Color(0xFF221C17),
    muted: Color(0xFF574B3F),
    bg: Color(0xFFF4EAD2),
    surface: Color(0xFFFDF8EC),
    surface2: Color(0xFFF7EFDB),
    surface3: Color(0xFFEFE3C6),
    accent: Color(0xFFA9321D),
    accent2: Color(0xFF2A6A33),
    accent3: Color(0xFF8F6A00),
    border: Color(0xFF8C7B62),
    borderSubtle: Color(0xFFD9CBA8),
    success: Color(0xFF2A6A33),
    warning: Color(0xFF9A5B00),
    danger: Color(0xFFA9321D),
    allianceRed: Color(0xFFC0331D),
    allianceBlue: Color(0xFF1F4FA8),
    allianceRedSurface: Color(0x1AC0331D),
    allianceBlueSurface: Color(0x1A1F4FA8),
  );

  /// Vintage poster, soda-fountain print: the content sits on a calm butter
  /// panel under a deep green masthead; cards keep a light cream face.
  static const ObsidianTokens posterSoda = ObsidianTokens(
    ink: Color(0xFF221C17),
    muted: Color(0xFF4A3F33),
    bg: Color(0xFFF5E7A8),
    surface: Color(0xFFFFFAF0),
    surface2: Color(0xFFF7EED6),
    surface3: Color(0xFFFAF3DF),
    accent: Color(0xFF8F2A17),
    accent2: Color(0xFF1E5638),
    accent3: Color(0xFF153C28),
    border: Color(0xFF6B5A3E),
    borderSubtle: Color(0xFFD9C27A),
    success: Color(0xFF2A6A33),
    warning: Color(0xFF8A5200),
    danger: Color(0xFF8F2A17),
    allianceRed: Color(0xFFB8351F),
    allianceBlue: Color(0xFF1F4FA8),
    allianceRedSurface: Color(0x1AB8351F),
    allianceBlueSurface: Color(0x1A1F4FA8),
  );

  /// Poster (Teal): warm ivory paper, turquoise & cherry red.
  static const ObsidianTokens posterDiner = ObsidianTokens(
    ink: Color(0xFF1D2324),
    muted: Color(0xFF435052),
    bg: Color(0xFFF6F1E6),
    surface: Color(0xFFFFFDF8),
    surface2: Color(0xFFEAF4F3),
    surface3: Color(0xFFF3F8F7),
    accent: Color(0xFFA12920),
    accent2: Color(0xFF155F60),
    accent3: Color(0xFFFFD147),
    border: Color(0xFF1D2324),
    borderSubtle: Color(0x331D2324),
    success: Color(0xFF155F60),
    warning: Color(0xFF9A5B00),
    danger: Color(0xFFC8372D),
    allianceRed: Color(0xFFC8372D),
    allianceBlue: Color(0xFF1F4FA8),
    allianceRedSurface: Color(0x1AC8372D),
    allianceBlueSurface: Color(0x1A1F4FA8),
  );

  /// Poster (Blue): manila drafting paper, Prussian blue & signal orange.
  static const ObsidianTokens posterBlueprint = ObsidianTokens(
    ink: Color(0xFF14263A),
    muted: Color(0xFF3A4F66),
    bg: Color(0xFFEFE8D6),
    surface: Color(0xFFFAF6EB),
    surface2: Color(0xFFE9EFF6),
    surface3: Color(0xFFF2F5FA),
    accent: Color(0xFFA13A14),
    accent2: Color(0xFF1D4B7A),
    accent3: Color(0xFFF2C249),
    border: Color(0xFF143558),
    borderSubtle: Color(0x38143558),
    success: Color(0xFF2A6A33),
    warning: Color(0xFF9A5B00),
    danger: Color(0xFFC64B1D),
    allianceRed: Color(0xFFC64B1D),
    allianceBlue: Color(0xFF1D4B7A),
    allianceRedSurface: Color(0x1AC64B1D),
    allianceBlueSurface: Color(0x1A1D4B7A),
  );

  /// Poster (Dark): Diner Neon — Black, Cherry Red, Royal Blue, Turquoise & Tangerine.
  static const ObsidianTokens posterJazz = ObsidianTokens(
    ink: Color(0xFFF3F7F6),
    muted: Color(0xFFA4B0B2),
    bg: Color(0xFF0D0F10),
    surface: Color(0xFF16191B),
    surface2: Color(0xFF1F2427),
    surface3: Color(0xFF1B1F22),
    accent: Color(0xFFE63946),
    accent2: Color(0xFF14B8A6),
    accent3: Color(0xFFF28C28),
    border: Color(0xFF3E464B),
    borderSubtle: Color(0x21F3F7F6),
    success: Color(0xFF38D9C0),
    warning: Color(0xFFF28C28),
    danger: Color(0xFFFF6B78),
    allianceRed: Color(0xFFFF6B78),
    allianceBlue: Color(0xFF60A5FA),
    allianceRedSurface: Color(0x29FF6B78),
    allianceBlueSurface: Color(0x2960A5FA),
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

  /// Frosted Monochrome Dark (matches website `css/base/frosted.css`).
  static const ObsidianTokens frostedDark = ObsidianTokens(
    ink: Color(0xFFF7F7F9),
    muted: Color(0x8AF7F7F9),
    bg: Color(0xFF020203),
    surface: Color(0xCC08080A),
    surface2: Color(0xE00E0E12),
    surface3: Color(0xEB16161C),
    accent: Color(0xFFF5F5F7),
    accent2: Color(0xFFD4D4D8),
    accent3: Color(0xFFFFFFFF),
    border: Color(0x1FFFFFFF),
    borderSubtle: Color(0x12FFFFFF),
    success: Color(0xFF3FC28F),
    warning: Color(0xFFF2B23A),
    danger: Color(0xFFF07171),
    allianceRed: Color(0xFFEF4444),
    allianceBlue: Color(0xFF3B82F6),
    allianceRedSurface: Color(0x29EF4444),
    allianceBlueSurface: Color(0x293B82F6),
  );

  /// Frosted Monochrome Light (matches website `css/base/frosted.css`).
  static const ObsidianTokens frostedLight = ObsidianTokens(
    ink: Color(0xFF0A0A0C),
    muted: Color(0x8F0A0A0C),
    bg: Color(0xFFECECEF),
    surface: Color(0xB8FFFFFF),
    surface2: Color(0xDBFFFFFF),
    surface3: Color(0xF0F2F2F6),
    accent: Color(0xFF0A0A0C),
    accent2: Color(0xFF3F3F46),
    accent3: Color(0xFF000000),
    border: Color(0x17000000),
    borderSubtle: Color(0x0F000000),
    success: Color(0xFF1F9D6B),
    warning: Color(0xFFD9890B),
    danger: Color(0xFFD23F3F),
    allianceRed: Color(0xFFD23F3F),
    allianceBlue: Color(0xFF2563EB),
    allianceRedSurface: Color(0x17D23F3F),
    allianceBlueSurface: Color(0x172563EB),
  );

  /// Applies monochrome override when Frosted Monochrome has "Enable page colors" off.
  ObsidianTokens withPageColors({required bool enabled, required bool dark}) {
    if (enabled || !isFrosted) return this;
    if (dark) {
      return copyWith(
        allianceRed: const Color(0xFFE4E4E7),
        allianceBlue: const Color(0xFFA1A1AA),
        allianceRedSurface: const Color(0x1CFFFFFF),
        allianceBlueSurface: const Color(0x0EFFFFFF),
        success: const Color(0xFFF4F4F5),
        warning: const Color(0xFFD4D4D8),
        danger: const Color(0xFFE4E4E7),
      );
    }
    return copyWith(
      allianceRed: const Color(0xFF18181B),
      allianceBlue: const Color(0xFF52525B),
      allianceRedSurface: const Color(0x17000000),
      allianceBlueSurface: const Color(0x0B000000),
      success: const Color(0xFF18181B),
      warning: const Color(0xFF3F3F46),
      danger: const Color(0xFF18181B),
    );
  }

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
    if (isPoster) {
      // Poster style: titles are the bold programme serif, and those set in
      // plain ink are printed in red, like the website's card headings.
      final color = base?.color;
      final inked = color == null || color == posterSheet.ink;
      return (base ?? const TextStyle()).copyWith(
        fontFamily: fontSerif,
        fontFamilyFallback: serifFallback,
        fontSize: size ?? base?.fontSize,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.15,
        color: inked ? posterSheet.accent : color,
      );
    }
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
