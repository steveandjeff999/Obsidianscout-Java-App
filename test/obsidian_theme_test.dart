import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obsidianscout_app/models/config_models.dart';
import 'package:obsidianscout_app/theme/obsidian_tokens.dart';
import 'package:obsidianscout_app/theme/obsidian_ui_theme.dart';

void main() {
  // These cover the standard (dark-grey & purple) style; frosted has its own tests below.
  setUp(() => ObsidianTokens.uiStyle = ObsidianUiStyle.standard);
  tearDown(() {
    ObsidianTokens.uiStyle = ObsidianUiStyle.frosted;
    ObsidianUITheme.setCustomTheme(null);
    ObsidianUITheme.setFont('default', '');
  });

  test('site tokens drive light and dark themes', () {
    final light = ObsidianUITheme.lightTheme;
    final dark = ObsidianUITheme.darkTheme;
    expect(light.scaffoldBackgroundColor, ObsidianTokens.light.bg);
    expect(dark.scaffoldBackgroundColor, ObsidianTokens.dark.bg);
    expect(light.colorScheme.primary, ObsidianTokens.light.accent);
    expect(dark.colorScheme.primary, ObsidianTokens.dark.accent);
    expect(light.extension<ObsidianTokens>(), isNotNull);
    expect(light.textTheme.headlineMedium!.fontFamily, ObsidianTokens.fontSans);
    expect(ObsidianTokens.fontSans, 'IBM Plex Sans Devanagari');
    expect(light.textTheme.bodyMedium!.fontFamily, ObsidianTokens.fontSans);
  });

  test('site corner radii by default', () {
    expect(ObsidianUITheme.containerRadius(dark: true), ObsidianTokens.radius);
    expect(ObsidianUITheme.controlRadius(dark: false), ObsidianTokens.radiusSm);
    expect(ObsidianUITheme.pillRadius(dark: false), ObsidianTokens.radiusPill);
  });

  test('Default preset with shipped values uses the site look, 999px is ignored', () {
    final preset = ThemePresetModel.fromJson({
      'name': 'Default',
      'darkBg': '',
      'lightBg': '',
      'darkAccent': '#3ccfc0',
      'lightAccent': '#0b8f88',
      'btnRadius': '999px',
    });
    ObsidianUITheme.setCustomTheme(preset);
    expect(ObsidianUITheme.activeCustomTheme, isNull);
    expect(ObsidianUITheme.defaultTheme.scaffoldBackgroundColor, ObsidianTokens.defaultDark.bg);
    expect(ObsidianUITheme.defaultTheme.colorScheme.primary, ObsidianTokens.defaultDark.accent);
    expect(ObsidianUITheme.lightTheme.scaffoldBackgroundColor, ObsidianTokens.light.bg);
    expect(ObsidianUITheme.controlRadius(dark: true), ObsidianTokens.radiusSm);
  });

  test('ObsidianTokens.defaultDark and ObsidianThemeMode cycling match website defaults', () {
    expect(ObsidianTokens.defaultDark.bg, const Color(0xFF222327));
    expect(ObsidianTokens.defaultDark.surface, const Color(0xFF2B2C32));
    expect(ObsidianTokens.defaultDark.accent, const Color(0xFF7065A2));

    expect(ObsidianThemeMode.fromStorage(null), ObsidianThemeMode.defaultTheme);
    expect(ObsidianThemeMode.fromStorage(''), ObsidianThemeMode.defaultTheme);
    expect(ObsidianThemeMode.fromStorage('default'), ObsidianThemeMode.defaultTheme);
    expect(ObsidianThemeMode.fromStorage('dark'), ObsidianThemeMode.dark);
    expect(ObsidianThemeMode.fromStorage('light'), ObsidianThemeMode.light);
    expect(ObsidianThemeMode.fromStorage('system'), ObsidianThemeMode.system);

    expect(ObsidianThemeMode.defaultTheme.nextToggleMode, ObsidianThemeMode.dark);
    expect(ObsidianThemeMode.dark.nextToggleMode, ObsidianThemeMode.light);
    expect(ObsidianThemeMode.light.nextToggleMode, ObsidianThemeMode.defaultTheme);
  });

  test('Default preset per-field overrides allow #ffffff and #09090b while leaving untouched fields to base theme', () {
    final preset = ThemePresetModel.fromJson({
      'name': 'Default',
      'darkAccent': '#ffffff',
      'darkBg': '#09090b',
      'lightBg': '#ffffff',
      'darkCard': '#111116',
    });
    ObsidianUITheme.setCustomTheme(preset);

    final defDark = ObsidianUITheme.defaultTheme;
    expect(defDark.colorScheme.primary, const Color(0xFFFFFFFF));
    expect(defDark.colorScheme.onPrimary, const Color(0xFF09090B));
    expect(defDark.scaffoldBackgroundColor, const Color(0xFF09090B));
    expect(defDark.colorScheme.secondary, ObsidianTokens.defaultDark.accent2);

    final stdDark = ObsidianUITheme.darkTheme;
    expect(stdDark.colorScheme.primary, const Color(0xFFFFFFFF));
    expect(stdDark.colorScheme.secondary, ObsidianTokens.dark.accent2);

    final light = ObsidianUITheme.lightTheme;
    expect(light.scaffoldBackgroundColor, const Color(0xFFFFFFFF));
    expect(light.colorScheme.primary, ObsidianTokens.light.accent);
  });

  test('a named preset keeps its colors and corners', () {
    final preset = ThemePresetModel.fromJson({
      'name': 'Mine',
      'darkAccent': '#ff0000',
      'btnRadius': '12px',
    });
    ObsidianUITheme.setCustomTheme(preset);
    expect(ObsidianUITheme.defaultTheme.colorScheme.primary, const Color(0xFFFF0000));
    expect(ObsidianUITheme.darkTheme.colorScheme.primary, const Color(0xFFFF0000));
    expect(ObsidianUITheme.controlRadius(dark: true), 12.0);
    expect(ObsidianUITheme.containerRadius(dark: true), 12.0);
  });

  test('font presets and custom font override theme typography', () {
    ObsidianUITheme.setFont('ibm-plex-sans-devanagari', '');
    var light = ObsidianUITheme.lightTheme;
    expect(light.textTheme.bodyMedium!.fontFamily, 'IBM Plex Sans Devanagari');
    expect(light.textTheme.headlineMedium!.fontFamily, 'IBM Plex Sans Devanagari');

    ObsidianUITheme.setFont('ibm-plex-sans', '');
    light = ObsidianUITheme.lightTheme;
    expect(light.textTheme.bodyMedium!.fontFamily, 'IBM Plex Sans');
    expect(light.textTheme.headlineMedium!.fontFamily, 'IBM Plex Sans');

    ObsidianUITheme.setFont('roboto', '');
    light = ObsidianUITheme.lightTheme;
    expect(light.textTheme.bodyMedium!.fontFamily, 'Roboto');
    expect(light.textTheme.headlineMedium!.fontFamily, 'Roboto');

    ObsidianUITheme.setFont('system', '');
    expect(ObsidianTokens.activeSansFont, isNull);
    expect(ObsidianTokens.activeSerifFont, isNull);
    light = ObsidianUITheme.lightTheme;
    expect(light.textTheme.bodyMedium!.fontFamily, isNot(ObsidianTokens.fontSans));
    expect(light.textTheme.headlineMedium!.fontFamily, isNot(ObsidianTokens.fontSerif));

    ObsidianUITheme.setFont('custom', '  Inter  ');
    light = ObsidianUITheme.lightTheme;
    expect(light.textTheme.bodyMedium!.fontFamily, 'Inter');
    expect(light.textTheme.headlineMedium!.fontFamily, 'Inter');

    ObsidianUITheme.setFont('custom', 'Curlz MT Regular');
    light = ObsidianUITheme.lightTheme;
    expect(light.textTheme.bodyMedium!.fontFamily, 'Curlz MT');
    expect(light.listTileTheme.titleTextStyle!.fontFamily, 'Curlz MT');
    expect(light.textTheme.bodyMedium!.fontFamilyFallback, contains('Curlz MT Regular'));

    ObsidianUITheme.setFont('newsreader', '');
    light = ObsidianUITheme.lightTheme;
    expect(light.textTheme.bodyMedium!.fontFamily, ObsidianTokens.fontSerif);
    expect(light.textTheme.headlineMedium!.fontFamily, ObsidianTokens.fontSerif);

    ObsidianUITheme.setFont('default', '');
    light = ObsidianUITheme.lightTheme;
    expect(light.textTheme.bodyMedium!.fontFamily, ObsidianTokens.fontSans);
    expect(light.textTheme.headlineMedium!.fontFamily, ObsidianTokens.fontSans);
  });

  group('frosted (default style)', () {
    setUp(() => ObsidianTokens.uiStyle = ObsidianUiStyle.frosted);

    test('uses the frosted monochrome palettes', () {
      expect(ObsidianUITheme.lightTheme.scaffoldBackgroundColor, ObsidianTokens.frostedLight.bg);
      expect(ObsidianUITheme.darkTheme.scaffoldBackgroundColor, ObsidianTokens.frostedDark.bg);
      expect(ObsidianUITheme.darkTheme.colorScheme.primary, ObsidianTokens.frostedDark.accent);
    });

    test("uses a preset's corner size, as the website does", () {
      ObsidianUITheme.setCustomTheme(ThemePresetModel.fromJson({'name': 'Mine', 'btnRadius': '4px'}));
      expect(ObsidianUITheme.containerRadius(dark: true), 4.0);
      expect(ObsidianUITheme.controlRadius(dark: false), 4.0);
      expect(ObsidianUITheme.smallRadius(dark: true), 2.0);
      expect(ObsidianUITheme.pillRadius(dark: false), 999.0);
    });

    test('uses rounded frosted corners when the preset has no corner size', () {
      ObsidianUITheme.setCustomTheme(ThemePresetModel.fromJson({'name': 'Mine'}));
      expect(ObsidianUITheme.containerRadius(dark: true), 18.0);
      expect(ObsidianUITheme.smallRadius(dark: true), 12.0);
      expect(ObsidianUITheme.controlRadius(dark: false), 999.0);
      expect(ObsidianUITheme.pillRadius(dark: false), 999.0);
    });

    test('page colors off turns alliance and status colors monochrome', () {
      final off = ObsidianTokens.frostedDark.withPageColors(enabled: false, dark: true);
      expect(off.allianceRed, isNot(ObsidianTokens.frostedDark.allianceRed));
      expect(off.success, isNot(ObsidianTokens.frostedDark.success));
      final on = ObsidianTokens.frostedDark.withPageColors(enabled: true, dark: true);
      expect(on.allianceRed, ObsidianTokens.frostedDark.allianceRed);
    });
  });
}
