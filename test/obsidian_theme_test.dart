import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obsidianscout_app/models/config_models.dart';
import 'package:obsidianscout_app/theme/obsidian_tokens.dart';
import 'package:obsidianscout_app/theme/obsidian_ui_theme.dart';

void main() {
  tearDown(() {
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
      'darkBg': '#09090b',
      'lightBg': '#ffffff',
      'darkAccent': '#3ccfc0',
      'lightAccent': '#0b8f88',
      'btnRadius': '999px',
    });
    ObsidianUITheme.setCustomTheme(preset);
    expect(ObsidianUITheme.activeCustomTheme, isNull);
    expect(ObsidianUITheme.lightTheme.scaffoldBackgroundColor, ObsidianTokens.light.bg);
    expect(ObsidianUITheme.controlRadius(dark: true), ObsidianTokens.radiusSm);
  });

  test('a named preset keeps its colors and corners', () {
    final preset = ThemePresetModel.fromJson({
      'name': 'Mine',
      'darkAccent': '#ff0000',
      'btnRadius': '12px',
    });
    ObsidianUITheme.setCustomTheme(preset);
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
}
