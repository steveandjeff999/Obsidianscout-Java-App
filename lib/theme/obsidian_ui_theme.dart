import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models/config_models.dart';
import 'obsidian_page_transitions.dart';
import 'obsidian_tokens.dart';
import 'poster_shapes.dart';

/// App theme. Colors, type and corners mirror the website design layer
/// (see [ObsidianTokens]). A server theme preset still overrides the tokens,
/// except the "Default" preset, which means "use the site's own look".
class ObsidianUITheme {
  // Brand default colors (Dark)
  static const Color defaultBackground = Color(0xFF0E0E11);
  static const Color defaultSurface = Color(0xFF16161A);

  // Brand default colors (Light)
  static const Color defaultBackgroundLight = Color(0xFFF5F4F0);
  static const Color defaultSurfaceLight = Color(0xFFFFFFFF);

  static const Color defaultPrimaryAccent = Color(0xFF8B7CF6); // violet (dark)
  static const Color defaultSecondaryAccent = Color(0xFFA39BD6);
  static const Color successGreen = Color(0xFF1F9D6B);
  static const Color warningOrange = Color(0xFFD9890B);
  static const Color errorRed = Color(0xFFD23F3F);

  // Fallback / legacy constants
  static const Color background = defaultBackground;
  static const Color surface = defaultSurface;
  static const Color backgroundLight = defaultBackgroundLight;
  static const Color surfaceLight = defaultSurfaceLight;

  // Active custom theme state
  static ThemePresetModel? _customTheme;
  static bool _customThemeEnabled = true;
  static bool _useDefaultDarkPalette = true;

  static void setCustomTheme(ThemePresetModel? theme, {bool enabled = true}) {
    _customTheme = theme;
    _customThemeEnabled = enabled;
  }

  static void setUseDefaultDarkPalette(bool value) {
    _useDefaultDarkPalette = value;
  }

  static void setFont(String preset, String customName) {
    ObsidianTokens.fontPreset = preset;
    ObsidianTokens.customFontName = customName;
  }

  static void setAccessibility({
    required String colorVisionProfile,
    required bool safeAllianceColors,
    required bool showPatterns,
  }) {
    ObsidianTokens.colorVisionProfile = colorVisionProfile;
    ObsidianTokens.safeAllianceColors = safeAllianceColors;
    ObsidianTokens.showColorblindPatterns = showPatterns;
  }

  static void setPageColorsEnabled(bool enabled) {
    ObsidianTokens.pageColorsEnabled = enabled;
  }

  static const Set<String> _defaultDarkAccent = {'', '3ccfc0', '7065a2'};
  static const Set<String> _defaultDarkAccent2 = {'', 'f2a353', '968cc9'};
  static const Set<String> _defaultDarkAccent3 = {'', '6aa2ff', 'b4acdc'};
  static const Set<String> _defaultDarkInk = {'', 'f4f2ed', 'f2f1f6'};
  static const Set<String> _defaultDarkMuted = {'', 'c3bfb8', 'b5b3c2'};
  static const Set<String> _defaultDarkCard = {'', '111116', '2b2c32'};
  static const Set<String> _defaultDarkBg = {'', '222327'};

  static const Set<String> _defaultLightAccent = {'', '0b8f88', '5b4ec7'};
  static const Set<String> _defaultLightAccent2 = {'', 'f28b35', '7065a2'};
  static const Set<String> _defaultLightAccent3 = {'', '255a9c', '7d71dc'};
  static const Set<String> _defaultLightInk = {'', '1d1a17', '1b1a17'};
  static const Set<String> _defaultLightMuted = {'', '5f5b55', '6e6b64'};
  static const Set<String> _defaultLightCard = {'', 'ffffff'};
  static const Set<String> _defaultLightBg = {'', 'f6f1e8', 'f5f4f0'};

  static String? _resolveField(String? value, bool isDefaultPreset, Set<String> defaults) {
    if (value == null) return null;
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;
    final normalized = trimmed.replaceAll('#', '').toLowerCase();
    if (isDefaultPreset && defaults.contains(normalized)) return null;
    return trimmed;
  }

  /// Contrasting foreground (`#09090B` or white) for a given fill color using YIQ luminance.
  static Color contrastOn(Color color) {
    final r = (color.r * 255).round();
    final g = (color.g * 255).round();
    final b = (color.b * 255).round();
    final yiq = (r * 299 + g * 587 + b * 114) / 1000.0;
    return yiq >= 165.0 ? const Color(0xFF09090B) : Colors.white;
  }

  /// True when the preset carries only untouched per-field defaults.
  static bool _isExplicitDefault(ThemePresetModel t) {
    if (t.name.isNotEmpty && t.name != 'Default') return false;
    final legacy = t.hasLegacyDefaults;
    return _resolveField(t.darkBg, legacy, _defaultDarkBg) == null &&
        _resolveField(t.lightBg, legacy, _defaultLightBg) == null &&
        _resolveField(t.darkCard, legacy, _defaultDarkCard) == null &&
        _resolveField(t.lightCard, legacy, _defaultLightCard) == null &&
        _resolveField(t.darkAccent, legacy, _defaultDarkAccent) == null &&
        _resolveField(t.lightAccent, legacy, _defaultLightAccent) == null &&
        _resolveField(t.darkAccent2, legacy, _defaultDarkAccent2) == null &&
        _resolveField(t.lightAccent2, legacy, _defaultLightAccent2) == null &&
        _resolveField(t.darkAccent3, legacy, _defaultDarkAccent3) == null &&
        _resolveField(t.lightAccent3, legacy, _defaultLightAccent3) == null &&
        _resolveField(t.darkInk, legacy, _defaultDarkInk) == null &&
        _resolveField(t.lightInk, legacy, _defaultLightInk) == null &&
        _resolveField(t.darkMuted, legacy, _defaultDarkMuted) == null &&
        _resolveField(t.lightMuted, legacy, _defaultLightMuted) == null;
  }

  /// The active preset if it has at least one customized color, or null when untouched.
  static ThemePresetModel? get activeCustomTheme {
    // The poster styles carry their own printed palette, like the website,
    // where team colour presets do not apply under `ui-poster`.
    if (ObsidianTokens.isPoster) return null;
    if (!_customThemeEnabled || _customTheme == null) return null;
    return _isExplicitDefault(_customTheme!) ? null : _customTheme;
  }

  static bool get isCustomThemeActive => activeCustomTheme != null;

  static bool get isCustomThemeActiveAndNonDefault => activeCustomTheme != null;

  static ObsidianTokens get _activeDarkBase => ObsidianTokens.isFrosted
      ? ObsidianTokens.frostedDark
      : (_useDefaultDarkPalette ? ObsidianTokens.defaultDark : ObsidianTokens.dark);

  static Color? _pickResolvedColor(
    ThemePresetModel? custom,
    String? rawValue,
    Set<String> defaults,
  ) {
    if (custom == null) return null;
    final resolved = _resolveField(rawValue, custom.hasLegacyDefaults, defaults);
    return resolved != null ? parseHex(resolved) : null;
  }

  static Color deriveDarkCardSurface(Color bg, {Color? accent}) {
    Color elevated = Color.alphaBlend(Colors.white.withValues(alpha: 0.05), bg);
    if (accent != null) {
      elevated = Color.alphaBlend(accent.withValues(alpha: 0.03), elevated);
    }
    return elevated;
  }

  // Dynamic Accents (Context-free fallback)
  static Color get primaryAccent {
    if (ObsidianTokens.isPoster) return ObsidianTokens.activePosterTokens.accent2;
    final c = activeCustomTheme;
    return _pickResolvedColor(c, c?.darkAccent, _defaultDarkAccent) ?? _activeDarkBase.accent;
  }

  static Color get secondaryAccent {
    final c = activeCustomTheme;
    return _pickResolvedColor(c, c?.darkAccent2, _defaultDarkAccent2) ?? _activeDarkBase.accent2;
  }

  static Color get tertiaryAccent {
    final c = activeCustomTheme;
    return _pickResolvedColor(c, c?.darkAccent3, _defaultDarkAccent3) ?? _activeDarkBase.accent3;
  }

  // ---- Corners -------------------------------------------------------------
  // Site: containers 6, controls 4, chips 5. A preset's corner setting overrides them
  // (see js/layout/theme.js); the Default preset ignores the old 999px "pill" default.

  /// Radius string a preset asks for in the given mode, or null for the site's own corners.
  static String? _presetRadius({required bool dark}) {
    if (ObsidianTokens.isPoster) return null;
    if (!_customThemeEnabled || _customTheme == null) return null;
    final t = _customTheme!;
    var r = dark
        ? (t.darkRadius.isNotEmpty ? t.darkRadius : t.btnRadius)
        : (t.lightRadius.isNotEmpty ? t.lightRadius : t.btnRadius);
    if (r.trim().isEmpty) return null;
    if (t.hasLegacyDefaults && parseRadius(r, fallback: 0) >= 999) return null;
    return r;
  }

  /// Button / control radius.
  static double controlRadius({required bool dark}) {
    final r = _presetRadius(dark: dark);
    if (r == null) return ObsidianTokens.isFrosted ? 999.0 : ObsidianTokens.radiusSm;
    return parseRadius(r, fallback: ObsidianTokens.radiusSm);
  }

  /// Card / dialog / sheet radius.
  static double containerRadius({required bool dark}) {
    final r = _presetRadius(dark: dark);
    if (r == null) return ObsidianTokens.isFrosted ? 18.0 : ObsidianTokens.radius;
    final v = parseRadius(r, fallback: ObsidianTokens.radius);
    return v >= 999 ? (ObsidianTokens.isFrosted ? 18.0 : 12.0) : v.clamp(0.0, 16.0).toDouble();
  }

  /// Input / small-control radius.
  static double smallRadius({required bool dark}) {
    final r = _presetRadius(dark: dark);
    // A theme saved with the old 999px default keeps the frosted corners.
    if (ObsidianTokens.isFrosted && (r == null || parseRadius(r, fallback: 0) >= 999)) return 12.0;
    if (r == null) return ObsidianTokens.radiusSm;
    return (containerRadius(dark: dark) * 0.6).roundToDouble();
  }

  /// Chip / badge radius.
  static double pillRadius({required bool dark}) {
    if (ObsidianTokens.isFrosted) return 999.0;
    final r = _presetRadius(dark: dark);
    if (r != null && parseRadius(r, fallback: 0) >= 999) return 999.0;
    return ObsidianTokens.radiusPill;
  }

  static double get buttonRadius => controlRadius(dark: true);

  static double getButtonRadius(BuildContext context, {double fallback = ObsidianTokens.radiusSm}) {
    return _presetRadius(dark: isDark(context)) == null
        ? fallback
        : controlRadius(dark: isDark(context));
  }

  // Surfaces & borders (kept under the old "glass" names for existing call sites).
  static const Color glassSurface = Color(0xFF16161A);
  static const Color glassSurfaceHover = Color(0xFF1C1C21);
  static const Color glassBorderLight = Color(0xFF2A2A2E);
  static const Color glassBorderDark = Color(0xFF212125);
  static const Color glassInputBackground = Color(0xFF1C1C21);

  static const Color glassSurfaceLightMode = Color(0xFFFFFFFF);
  static const Color glassBorderLightMode = Color(0xFFE2DFD8);
  static const Color glassInputBackgroundLightMode = Color(0xFFF7F6F2);

  static const PageTransitionsTheme _pageTransitionsTheme = PageTransitionsTheme(
    builders: {
      TargetPlatform.android: SamsungSlideTransitionsBuilder(),
      TargetPlatform.iOS: SamsungSlideTransitionsBuilder(),
      TargetPlatform.fuchsia: SamsungSlideTransitionsBuilder(),
      TargetPlatform.windows: WindowsSlideUpTransitionsBuilder(),
      TargetPlatform.macOS: WindowsSlideUpTransitionsBuilder(),
      TargetPlatform.linux: WindowsSlideUpTransitionsBuilder(),
    },
  );

  /// Color hex parser supporting #RGB, #RRGGBB, #AARRGGBB
  static Color? parseHex(String? hexString) {
    if (hexString == null) return null;
    final clean = hexString.trim().replaceAll('#', '');
    if (clean.isEmpty) return null;
    if (clean.length == 6) {
      final val = int.tryParse('FF$clean', radix: 16);
      return val != null ? Color(val) : null;
    } else if (clean.length == 8) {
      final val = int.tryParse(clean, radix: 16);
      return val != null ? Color(val) : null;
    } else if (clean.length == 3) {
      final val = int.tryParse('FF${clean[0]}${clean[0]}${clean[1]}${clean[1]}${clean[2]}${clean[2]}', radix: 16);
      return val != null ? Color(val) : null;
    }
    return null;
  }

  /// Parses button radius string ("0px", "6px", "8px", "12px", "999px") to double
  static double parseRadius(String? radiusStr, {double fallback = 24.0}) {
    if (radiusStr == null || radiusStr.trim().isEmpty) return fallback;
    final clean = radiusStr.replaceAll('px', '').trim();
    final parsed = double.tryParse(clean);
    if (parsed != null) {
      if (parsed >= 999) return 999.0;
      return parsed;
    }
    return fallback;
  }

  /// Parses linear-gradient or solid background string
  static Gradient? parseGradient(String? bgStr) {
    if (bgStr == null || !bgStr.contains('gradient')) return null;
    try {
      double degrees = 135.0;
      final degMatch = RegExp(r'(\d+)deg').firstMatch(bgStr);
      if (degMatch != null) {
        degrees = double.tryParse(degMatch.group(1)!) ?? 135.0;
      }
      final colorMatches = RegExp(r'#(?:[0-9a-fA-F]{3,8})').allMatches(bgStr);
      final colors = colorMatches.map((m) => parseHex(m.group(0))!).whereType<Color>().toList();
      if (colors.length >= 2) {
        final rad = (degrees - 90) * (math.pi / 180);
        return LinearGradient(
          begin: Alignment(-math.cos(rad), -math.sin(rad)),
          end: Alignment(math.cos(rad), math.sin(rad)),
          colors: colors,
        );
      }
    } catch (_) {}
    return null;
  }

  static ThemeData get defaultTheme => _buildTheme(Brightness.dark, useDefaultDark: true);
  static ThemeData get darkTheme => _buildTheme(Brightness.dark, useDefaultDark: false);
  static ThemeData get lightTheme => _buildTheme(Brightness.light, useDefaultDark: false);

  /// The vintage poster theme for the active poster print.
  static ThemeData get posterTheme =>
      _buildTheme(ObsidianTokens.isPosterDark ? Brightness.dark : Brightness.light, useDefaultDark: false);

  static TextTheme _textTheme(ObsidianTokens t, Color ink, Color muted) {
    TextStyle serif(double size, FontWeight w) => TextStyle(
          fontFamily: ObsidianTokens.activeSerifFont,
          fontFamilyFallback: ObsidianTokens.activeSerifFallback,
          fontSize: size,
          fontWeight: w,
          color: ink,
          letterSpacing: -0.012 * size,
          height: 1.15,
        );
    TextStyle sans(double size, FontWeight w, Color c, {double ls = 0, double? h}) => TextStyle(
          fontFamily: ObsidianTokens.activeSansFont,
          fontFamilyFallback: ObsidianTokens.activeSansFallback,
          fontSize: size,
          fontWeight: w,
          color: c,
          letterSpacing: ls,
          height: h,
        );
    return TextTheme(
      displayLarge: serif(48, FontWeight.w500),
      displayMedium: serif(40, FontWeight.w500),
      displaySmall: serif(34, FontWeight.w500),
      headlineLarge: serif(32, FontWeight.w500),
      headlineMedium: serif(26, FontWeight.w500),
      headlineSmall: serif(22, FontWeight.w500),
      titleLarge: sans(18, FontWeight.w600, ink, ls: -0.09),
      titleMedium: sans(16, FontWeight.w600, ink, ls: -0.08),
      titleSmall: sans(14, FontWeight.w600, ink, ls: -0.07),
      bodyLarge: sans(16, FontWeight.w400, ink, h: 1.5),
      bodyMedium: sans(15, FontWeight.w400, ink, h: 1.5),
      bodySmall: sans(13, FontWeight.w400, muted, h: 1.45),
      labelLarge: sans(14, FontWeight.w500, ink),
      labelMedium: sans(13, FontWeight.w500, muted),
      labelSmall: sans(12, FontWeight.w500, muted),
    );
  }

  static ThemeData _buildTheme(Brightness brightness, {bool useDefaultDark = false}) {
    final dark = brightness == Brightness.dark;
    final poster = ObsidianTokens.isPoster && (dark == ObsidianTokens.isPosterDark);
    final frosted = ObsidianTokens.isFrosted;
    final base = poster
        ? ObsidianTokens.activePosterTokens
        : frosted
            ? (dark ? ObsidianTokens.frostedDark : ObsidianTokens.frostedLight)
            : dark
                ? (useDefaultDark ? ObsidianTokens.defaultDark : ObsidianTokens.dark)
                : ObsidianTokens.light;
    final custom = activeCustomTheme;

    final effectiveAccent = _pickResolvedColor(
      custom,
      dark ? custom?.darkAccent : custom?.lightAccent,
      dark ? _defaultDarkAccent : _defaultLightAccent,
    );
    final effectiveAccent2 = _pickResolvedColor(
      custom,
      dark ? custom?.darkAccent2 : custom?.lightAccent2,
      dark ? _defaultDarkAccent2 : _defaultLightAccent2,
    );
    final effectiveAccent3 = _pickResolvedColor(
      custom,
      dark ? custom?.darkAccent3 : custom?.lightAccent3,
      dark ? _defaultDarkAccent3 : _defaultLightAccent3,
    );
    final effectiveInk = _pickResolvedColor(
      custom,
      dark ? custom?.darkInk : custom?.lightInk,
      dark ? _defaultDarkInk : _defaultLightInk,
    );
    final effectiveMuted = _pickResolvedColor(
      custom,
      dark ? custom?.darkMuted : custom?.lightMuted,
      dark ? _defaultDarkMuted : _defaultLightMuted,
    );
    final effectiveBg = _pickResolvedColor(
      custom,
      dark ? custom?.darkBg : custom?.lightBg,
      dark ? _defaultDarkBg : _defaultLightBg,
    );
    final effectiveCard = _pickResolvedColor(
      custom,
      dark ? custom?.darkCard : custom?.lightCard,
      dark ? _defaultDarkCard : _defaultLightCard,
    );

    final rawAccent = effectiveAccent ?? base.accent;
    final rawBg = effectiveBg ?? base.bg;
    final customizedDarkSurfaces = dark && (effectiveCard != null || effectiveBg != null);
    final rawSurface = effectiveCard ??
        (customizedDarkSurfaces ? deriveDarkCardSurface(rawBg, accent: rawAccent) : base.surface);

    // Custom-theme colors first, then the color-vision / high-contrast
    // overrides on top, so every ThemeData field below reflects both.
    final tokens = base.copyWith(
      ink: effectiveInk ?? base.ink,
      muted: effectiveMuted ?? base.muted,
      bg: rawBg,
      surface: rawSurface,
      accent: rawAccent,
      accent2: effectiveAccent2 ?? base.accent2,
      accent3: effectiveAccent3 ?? base.accent3,
      border: customizedDarkSurfaces
          ? Color.alphaBlend(Colors.white.withValues(alpha: 0.085), rawSurface)
          : base.border,
      borderSubtle: customizedDarkSurfaces
          ? Color.alphaBlend(Colors.white.withValues(alpha: 0.05), rawSurface)
          : base.borderSubtle,
    ).withPageColors(
      enabled: ObsidianTokens.pageColorsEnabled,
      dark: dark,
    ).withAccessibility(
      profile: ObsidianTokens.colorVisionProfile,
      safeAlliances: ObsidianTokens.safeAllianceColors,
      dark: dark,
    );
    final effective = tokens;
    final accent = tokens.accent;
    final onPrimary = contrastOn(accent);
    final bgSolid = tokens.bg;
    final ink = tokens.ink;
    final muted = tokens.muted;
    final surfaceColor = tokens.surface;
    final borderColor = tokens.border;

    final radius = controlRadius(dark: dark);
    final smallR = smallRadius(dark: dark);
    final cardR = containerRadius(dark: dark);
    final pillR = pillRadius(dark: dark);
    final textTheme = _textTheme(tokens, ink, muted);

    RoundedRectangleBorder shape(double r, {BorderSide side = BorderSide.none}) =>
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(r), side: side);
    OutlineInputBorder inputBorder(Color c, double w) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(smallR),
          borderSide: BorderSide(color: c, width: w),
        );
    final containerSide = BorderSide(color: borderColor);

    final theme = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      scaffoldBackgroundColor: bgSolid,
      primaryColor: accent,
      pageTransitionsTheme: _pageTransitionsTheme,
      extensions: [effective],
      fontFamily: ObsidianTokens.activeSansFont,
      fontFamilyFallback: ObsidianTokens.activeSansFallback,
      colorScheme: (dark ? const ColorScheme.dark() : const ColorScheme.light()).copyWith(
        primary: effective.accent,
        onPrimary: onPrimary,
        secondary: effective.accent2,
        tertiary: effective.accent3,
        surface: effective.surface,
        onSurface: effective.ink,
        onSurfaceVariant: effective.muted,
        surfaceContainerLowest: effective.bg,
        surfaceContainerLow: effective.surface2,
        surfaceContainer: effective.surface2,
        surfaceContainerHigh: effective.surface3,
        surfaceContainerHighest: effective.surface3,
        outline: effective.border,
        outlineVariant: effective.borderSubtle,
        error: effective.danger,
        onError: Colors.white,
      ),
      textTheme: textTheme,
      dividerTheme: DividerThemeData(color: borderColor, thickness: 1, space: 1),
      appBarTheme: AppBarTheme(
        backgroundColor: bgSolid,
        foregroundColor: ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: ObsidianTokens.serif(base: TextStyle(color: ink), size: 20, weight: FontWeight.w600),
        shape: Border(bottom: BorderSide(color: borderColor)),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          backgroundColor: accent,
          foregroundColor: onPrimary,
          shape: shape(radius),
          elevation: 0,
          shadowColor: Colors.transparent,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          backgroundColor: accent,
          foregroundColor: onPrimary,
          shape: shape(radius),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          foregroundColor: ink,
          side: BorderSide(color: borderColor),
          shape: shape(radius),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: accent,
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          shape: shape(radius),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: dark ? tokens.surface2 : tokens.surface,
        border: inputBorder(borderColor, 1),
        enabledBorder: inputBorder(borderColor, 1),
        focusedBorder: inputBorder(accent, 1.5),
        errorBorder: inputBorder(tokens.danger, 1),
        focusedErrorBorder: inputBorder(tokens.danger, 1.5),
        labelStyle: TextStyle(color: muted, fontSize: 13, fontWeight: FontWeight.w500),
        hintStyle: TextStyle(color: muted.withValues(alpha: 0.8)),
      ),
      cardTheme: CardThemeData(
        color: surfaceColor,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        shape: shape(cardR, side: containerSide),
        elevation: 0,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surfaceColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: shape(cardR, side: containerSide),
        titleTextStyle: ObsidianTokens.serif(base: TextStyle(color: ink), size: 22, weight: FontWeight.w600),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surfaceColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(cardR)),
          side: containerSide,
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: surfaceColor,
        surfaceTintColor: Colors.transparent,
        elevation: 2,
        shape: shape(cardR, side: containerSide),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: dark ? tokens.surface3 : tokens.ink,
        contentTextStyle: TextStyle(color: dark ? tokens.ink : Colors.white),
        shape: shape(cardR),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: tokens.surface2,
        labelStyle: TextStyle(color: ink, fontSize: 13, fontWeight: FontWeight.w500),
        shape: shape(pillR, side: BorderSide(color: borderColor)),
        side: BorderSide(color: borderColor),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: accent,
        foregroundColor: onPrimary,
        elevation: 1,
        shape: shape(cardR),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: accent,
        linearTrackColor: tokens.surface3,
        circularTrackColor: tokens.surface3,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? onPrimary : null),
        trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? accent : null),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? accent : null),
        checkColor: WidgetStateProperty.all(onPrimary),
        shape: shape(radius.clamp(2.0, 6.0).toDouble()),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? accent : null),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: ink,
        unselectedLabelColor: muted,
        indicatorColor: accent,
        indicatorSize: TabBarIndicatorSize.tab,
        dividerColor: borderColor,
        labelStyle: const TextStyle(fontWeight: FontWeight.w600),
        unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w500),
      ),
      drawerTheme: DrawerThemeData(
        backgroundColor: bgSolid,
        scrimColor: Colors.black54,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: bgSolid,
        surfaceTintColor: Colors.transparent,
        indicatorColor: accent.withValues(alpha: 0.12),
        indicatorShape: shape(cardR),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: bgSolid,
        indicatorColor: accent.withValues(alpha: 0.12),
        indicatorShape: shape(cardR),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: dark ? tokens.surface3 : tokens.ink,
          borderRadius: BorderRadius.circular(smallR),
        ),
        textStyle: TextStyle(color: dark ? tokens.ink : Colors.white, fontSize: 12),
      ),
      dataTableTheme: DataTableThemeData(
        headingRowColor: WidgetStateProperty.all(tokens.surface2),
        headingTextStyle: TextStyle(
          fontFamily: ObsidianTokens.activeSansFont,
          fontFamilyFallback: ObsidianTokens.activeSansFallback,
          fontSize: 12.5,
          fontWeight: FontWeight.w500,
          color: muted,
        ),
        dataTextStyle: TextStyle(
          fontFamily: ObsidianTokens.activeSansFont,
          fontFamilyFallback: ObsidianTokens.activeSansFallback,
          fontSize: 13.5,
          fontWeight: FontWeight.w400,
          color: ink,
        ),
        dividerThickness: 1,
        horizontalMargin: 16,
        columnSpacing: 20,
      ),
      listTileTheme: ListTileThemeData(
        iconColor: muted,
        textColor: ink,
        titleTextStyle: TextStyle(
          fontFamily: ObsidianTokens.activeSansFont,
          fontFamilyFallback: ObsidianTokens.activeSansFallback,
          fontSize: 14.5,
          fontWeight: FontWeight.w500,
          color: ink,
        ),
        subtitleTextStyle: TextStyle(
          fontFamily: ObsidianTokens.activeSansFont,
          fontFamilyFallback: ObsidianTokens.activeSansFallback,
          fontSize: 13,
          color: muted,
        ),
        shape: shape(smallR),
      ),
      expansionTileTheme: ExpansionTileThemeData(
        backgroundColor: surfaceColor,
        collapsedBackgroundColor: surfaceColor,
        iconColor: muted,
        collapsedIconColor: muted,
        textColor: ink,
        collapsedTextColor: ink,
        shape: shape(cardR, side: containerSide),
        collapsedShape: shape(cardR, side: containerSide),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? accent : tokens.surface2,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? onPrimary : muted,
          ),
          side: WidgetStateProperty.all(BorderSide(color: borderColor)),
          shape: WidgetStateProperty.all(shape(smallR)),
          textStyle: WidgetStateProperty.all(
            const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStateProperty.all(muted.withValues(alpha: 0.3)),
        radius: const Radius.circular(3),
        thickness: WidgetStateProperty.all(6),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: accent,
        inactiveTrackColor: tokens.surface3,
        thumbColor: accent,
        overlayColor: accent.withValues(alpha: 0.14),
      ),
    );
    return poster ? _posterOverrides(theme, tokens) : theme;
  }

  /// The printed-poster look on top of the regular theme, as on the website's
  /// `ui-poster` skin: molded 1950s/60s rounded panels, bold serif headings,
  /// pill buttons with an ink rule, and token-driven print palettes.
  static ThemeData _posterOverrides(ThemeData theme, ObsidianTokens t) {
    final borderInk = ObsidianTokens.posterBorderInk;
    final btnFill = ObsidianTokens.posterAccentBtn;
    final btnInk = ObsidianTokens.posterAccentBtnInk;
    final highlight = ObsidianTokens.posterHighlight;
    final soda = ObsidianTokens.isPosterSoda;
    final pill = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(999),
      side: BorderSide(color: borderInk, width: 1.5),
    );
    TextStyle display(double size) => ObsidianTokens.posterDisplay(size: size, color: t.accent).copyWith(
          height: 1.15,
          shadows: [Shadow(color: ObsidianTokens.posterMastheadShadow, offset: const Offset(2, 2))],
        );
    TextStyle program(double size, {Color? color}) => TextStyle(
          fontFamily: ObsidianTokens.fontSerif,
          fontFamilyFallback: ObsidianTokens.serifFallback,
          fontSize: size,
          fontWeight: FontWeight.w800,
          color: color ?? t.accent,
          height: 1.2,
          letterSpacing: 0.1,
        );
    final buttonText = TextStyle(
      fontFamily: ObsidianTokens.activeSansFont,
      fontFamilyFallback: ObsidianTokens.activeSansFallback,
      fontSize: 14,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.3,
    );
    const buttonPad = EdgeInsets.symmetric(horizontal: 20, vertical: 11);
    final cardShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: BorderSide(color: borderInk, width: 1.8),
    );
    OutlineInputBorder field(Color c, double w) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: c, width: w),
        );

    return theme.copyWith(
      textTheme: theme.textTheme.copyWith(
        displayLarge: display(46),
        displayMedium: display(38),
        displaySmall: display(32),
        headlineLarge: program(28, color: t.accent),
        headlineMedium: program(24, color: t.accent),
        headlineSmall: program(20, color: t.accent),
        titleLarge: program(18, color: t.accent),
      ),
      appBarTheme: theme.appBarTheme.copyWith(
        backgroundColor: ObsidianTokens.posterMasthead,
        foregroundColor: ObsidianTokens.posterMastheadInk,
        titleTextStyle: ObsidianTokens.posterDisplay(size: 22, color: ObsidianTokens.posterMastheadTitle),
        iconTheme: IconThemeData(color: ObsidianTokens.posterMastheadInk),
        actionsIconTheme: IconThemeData(color: ObsidianTokens.posterMastheadInk),
        shape: Border(bottom: BorderSide(color: ObsidianTokens.posterMastheadInk, width: 3)),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          padding: buttonPad,
          textStyle: buttonText,
          backgroundColor: btnFill,
          foregroundColor: btnInk,
          shape: pill,
          elevation: 0,
          shadowColor: Colors.transparent,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          padding: buttonPad,
          textStyle: buttonText,
          backgroundColor: btnFill,
          foregroundColor: btnInk,
          shape: pill,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          padding: buttonPad,
          textStyle: buttonText,
          backgroundColor: t.surface,
          foregroundColor: t.ink,
          side: BorderSide(color: borderInk, width: 1.5),
          shape: pill,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: t.accent,
          textStyle: buttonText,
          shape: const StadiumBorder(),
        ),
      ),
      floatingActionButtonTheme: theme.floatingActionButtonTheme.copyWith(
        backgroundColor: btnFill,
        foregroundColor: btnInk,
        shape: CircleBorder(side: BorderSide(color: borderInk, width: 2)),
      ),
      cardTheme: theme.cardTheme.copyWith(shape: cardShape),
      dialogTheme: theme.dialogTheme.copyWith(
        shape: cardShape,
        titleTextStyle: program(22),
      ),
      inputDecorationTheme: theme.inputDecorationTheme.copyWith(
        fillColor: ObsidianTokens.posterInputFill,
        border: field(t.border, 1.5),
        enabledBorder: field(t.border, 1.5),
        focusedBorder: field(soda ? const Color(0xFF153C28) : highlight, 2),
        labelStyle: TextStyle(color: t.muted, fontSize: 13.5, fontWeight: FontWeight.w600, letterSpacing: 0.3),
      ),
      chipTheme: theme.chipTheme.copyWith(
        backgroundColor: t.surface,
        shape: const GoogiePennantShapeBorder(),
        side: BorderSide(color: borderInk),
      ),
      snackBarTheme: theme.snackBarTheme.copyWith(
        backgroundColor: ObsidianTokens.posterHeaderBg,
        contentTextStyle: TextStyle(color: ObsidianTokens.posterHeaderInk, fontWeight: FontWeight.w600),
      ),
      tabBarTheme: theme.tabBarTheme.copyWith(
        indicatorColor: btnFill,
        indicatorSize: TabBarIndicatorSize.tab,
        indicator: ShapeDecoration(
          color: btnFill,
          shape: TrapezoidTabShapeBorder(borderColor: borderInk),
        ),
        labelColor: btnInk,
        unselectedLabelColor: t.muted,
        labelStyle: program(14, color: btnInk),
      ),
      navigationBarTheme: theme.navigationBarTheme.copyWith(
        backgroundColor: ObsidianTokens.posterMasthead,
        indicatorColor: soda ? highlight : btnFill.withValues(alpha: 0.2),
      ),
      navigationRailTheme: theme.navigationRailTheme.copyWith(
        backgroundColor: ObsidianTokens.posterMasthead,
        indicatorColor: soda ? highlight : btnFill.withValues(alpha: 0.2),
      ),
      drawerTheme: theme.drawerTheme.copyWith(backgroundColor: t.surface),
      dividerTheme: DividerThemeData(color: t.border, thickness: 1, space: 1),
    );
  }

  static bool isDark(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark;
  }

  /// Base light/dark tokens with the user's color-vision profile applied.
  static ObsidianTokens _tokens(BuildContext context) {
    final ext = Theme.of(context).extension<ObsidianTokens>();
    if (ext != null) return ext;
    final dark = isDark(context);
    return (dark ? _activeDarkBase : ObsidianTokens.light).withAccessibility(
      profile: ObsidianTokens.colorVisionProfile,
      safeAlliances: ObsidianTokens.safeAllianceColors,
      dark: dark,
    );
  }

  static bool get _highContrast => ObsidianTokens.colorVisionProfile == 'high_contrast';

  /// The team custom theme, unless High Contrast overrides it.
  static ThemePresetModel? get _customForColors => _highContrast ? null : activeCustomTheme;

  static Color getPrimaryAccent(BuildContext context) {
    final custom = _customForColors;
    final dark = isDark(context);
    return _pickResolvedColor(
          custom,
          dark ? custom?.darkAccent : custom?.lightAccent,
          dark ? _defaultDarkAccent : _defaultLightAccent,
        ) ??
        _tokens(context).accent;
  }

  static Color getSecondaryAccent(BuildContext context) {
    final custom = _customForColors;
    final dark = isDark(context);
    return _pickResolvedColor(
          custom,
          dark ? custom?.darkAccent2 : custom?.lightAccent2,
          dark ? _defaultDarkAccent2 : _defaultLightAccent2,
        ) ??
        _tokens(context).accent2;
  }

  static Color getTertiaryAccent(BuildContext context) {
    final custom = _customForColors;
    final dark = isDark(context);
    return _pickResolvedColor(
          custom,
          dark ? custom?.darkAccent3 : custom?.lightAccent3,
          dark ? _defaultDarkAccent3 : _defaultLightAccent3,
        ) ??
        _tokens(context).accent3;
  }

  // Semantic status colors that follow light / dark mode.
  static Color success(BuildContext context) => _tokens(context).success;
  static Color warning(BuildContext context) => _tokens(context).warning;
  static Color danger(BuildContext context) => _tokens(context).danger;

  static Color getGlassSurfaceColor(BuildContext context) => getSurfaceColor(context);

  static Color getGlassBorderColor(BuildContext context) => getBorderColor(context);

  static Color getPrimaryTextColor(BuildContext context) {
    final custom = _customForColors;
    final dark = isDark(context);
    return _pickResolvedColor(
          custom,
          dark ? custom?.darkInk : custom?.lightInk,
          dark ? _defaultDarkInk : _defaultLightInk,
        ) ??
        _tokens(context).ink;
  }

  static Color getSecondaryTextColor(BuildContext context) {
    final custom = _customForColors;
    final dark = isDark(context);
    return _pickResolvedColor(
          custom,
          dark ? custom?.darkMuted : custom?.lightMuted,
          dark ? _defaultDarkMuted : _defaultLightMuted,
        ) ??
        _tokens(context).muted;
  }

  static Color getTertiaryTextColor(BuildContext context) =>
      getSecondaryTextColor(context).withValues(alpha: 0.8);

  static Color getFaintTextColor(BuildContext context) =>
      getSecondaryTextColor(context).withValues(alpha: 0.55);

  static Color getBorderColor(BuildContext context) {
    final dark = isDark(context);
    final custom = _customForColors;
    if (dark && custom != null) {
      final hasCustomSurface =
          _pickResolvedColor(custom, custom.darkCard, _defaultDarkCard) != null ||
              _pickResolvedColor(custom, custom.darkBg, _defaultDarkBg) != null;
      if (hasCustomSurface) {
        return Color.alphaBlend(Colors.white.withValues(alpha: 0.085), getSurfaceColor(context));
      }
    }
    return _tokens(context).border;
  }

  static Color getInputFillColor(BuildContext context) {
    final t = _tokens(context);
    return isDark(context) ? t.surface2 : t.surface;
  }

  static Color getSurfaceColor(BuildContext context) {
    final dark = isDark(context);
    final custom = _customForColors;
    final cardColor = _pickResolvedColor(
      custom,
      dark ? custom?.darkCard : custom?.lightCard,
      dark ? _defaultDarkCard : _defaultLightCard,
    );
    if (cardColor != null) return cardColor;
    if (dark && custom != null && _pickResolvedColor(custom, custom.darkBg, _defaultDarkBg) != null) {
      return deriveDarkCardSurface(getBackgroundColor(context), accent: getPrimaryAccent(context));
    }
    return _tokens(context).surface;
  }

  static Color getElevatedSurfaceColor(BuildContext context) {
    if (isDark(context)) {
      return Color.alphaBlend(Colors.white.withValues(alpha: 0.04), getSurfaceColor(context));
    }
    return _tokens(context).surface;
  }

  static BorderSide getTooltipBorder(BuildContext context) {
    return BorderSide(color: getBorderColor(context), width: 1.0);
  }

  static Color getBackgroundColor(BuildContext context) {
    final custom = _customForColors;
    final dark = isDark(context);
    return _pickResolvedColor(
          custom,
          dark ? custom?.darkBg : custom?.lightBg,
          dark ? _defaultDarkBg : _defaultLightBg,
        ) ??
        _tokens(context).bg;
  }

  static Decoration getBackgroundDecoration(BuildContext context) {
    final custom = _customForColors;
    final dark = isDark(context);
    if (custom != null) {
      final bgStr = _resolveField(
        dark ? custom.darkBg : custom.lightBg,
        custom.hasLegacyDefaults,
        dark ? _defaultDarkBg : _defaultLightBg,
      );
      if (bgStr != null) {
        final grad = parseGradient(bgStr);
        if (grad != null) {
          return BoxDecoration(gradient: grad);
        }
        final solid = parseHex(bgStr);
        if (solid != null) {
          return BoxDecoration(color: solid);
        }
      }
    }
    return BoxDecoration(color: _tokens(context).bg);
  }

  /// Card corner radius. [defaultRadius] is only used when a screen wants to override the
  /// site's container radius; most callers should omit it.
  static double getCardBorderRadius(BuildContext context, {double? defaultRadius}) {
    final dark = isDark(context);
    if (_presetRadius(dark: dark) != null) return containerRadius(dark: dark);
    return (defaultRadius ?? ObsidianTokens.radius).clamp(0.0, 16.0).toDouble();
  }

  /// Poster style card face: rounded 1950s molded cardstock with double-rule trim.
  static Decoration posterCardDecoration(BuildContext context, {Color? borderColor}) {
    return BoxDecoration(
      color: getSurfaceColor(context),
      borderRadius: BorderRadius.circular(16),
      border: PosterDoubleRule(color: borderColor ?? ObsidianTokens.posterBorderInk),
    );
  }

  static TextStyle tabularFigures({TextStyle? style}) {
    return (style ?? const TextStyle()).copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
  }
}

/// A printed double rule: a heavier outer line and a fine inner line with a
/// gap of the card's own colour between them, like the frames on the website's
/// poster cards. Used as a [BoxDecoration.border].
class PosterDoubleRule extends BoxBorder {
  final Color color;
  final double outer;
  final double gap;
  final double inner;

  const PosterDoubleRule({required this.color, this.outer = 1.5, this.gap = 3, this.inner = 1});

  double get _width => outer + gap + inner;

  @override
  BorderSide get top => BorderSide(color: color, width: _width);

  @override
  BorderSide get bottom => BorderSide(color: color, width: _width);

  @override
  bool get isUniform => true;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(_width);

  @override
  ShapeBorder scale(double t) =>
      PosterDoubleRule(color: color, outer: outer * t, gap: gap * t, inner: inner * t);

  @override
  void paint(
    Canvas canvas,
    Rect rect, {
    TextDirection? textDirection,
    BoxShape shape = BoxShape.rectangle,
    BorderRadius? borderRadius,
  }) {
    final radius = borderRadius ?? BorderRadius.zero;
    final outerPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = outer;
    final innerPaint = Paint()
      ..color = color.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = inner;
    canvas.drawRRect(radius.toRRect(rect.deflate(outer / 2)), outerPaint);
    final innerRect = rect.deflate(outer + gap + inner / 2);
    canvas.drawRRect(
      BorderRadius.circular(math.max(0, radius.topLeft.x - outer - gap)).toRRect(innerRect),
      innerPaint,
    );
  }
}
