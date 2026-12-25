import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obsidianscout_app/models/config_models.dart';
import 'package:obsidianscout_app/models/api_response.dart';
import 'package:obsidianscout_app/screens/theme_editor_screen.dart';
import 'package:obsidianscout_app/services/api_service.dart';
import 'package:obsidianscout_app/theme/obsidian_ui_theme.dart';

class _MockThemeApi extends ApiService {
  _MockThemeApi(this._settings);
  final AppSettingsModel _settings;
  List<ThemePresetModel>? saved;

  @override
  bool get isAdmin => true;

  @override
  AppSettingsModel? get currentSettings => _settings;

  @override
  Future<ApiResponse<AppSettingsModel>> saveThemes({
    required List<ThemePresetModel> themes,
    required String activeThemeName,
  }) async {
    saved = List.of(themes);
    return ApiResponse.success(_settings);
  }
}

ThemePresetModel _club({String btnRadius = ''}) => ThemePresetModel.fromJson({
      ...const ThemePresetModel.blank(name: 'Club').toJson(),
      'darkAccent': '#ff0000',
      'btnRadius': btnRadius,
    });

void main() {
  tearDown(() => ObsidianUITheme.setCustomTheme(null));

  Future<_MockThemeApi> open(WidgetTester tester, ThemePresetModel preset) async {
    tester.view.physicalSize = const Size(1400, 6000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final api = _MockThemeApi(AppSettingsModel().copyWith(themes: [preset], activeThemeName: preset.name));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: ThemeEditorScreen(apiService: api))));
    await tester.pumpAndSettle();
    return api;
  }

  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.text('Save Theme Settings'));
    await tester.pumpAndSettle(const Duration(seconds: 5));
  }

  testWidgets('saving an untouched preset keeps its defaults blank', (tester) async {
    final api = await open(tester, _club());
    await save(tester);
    expect(api.saved!.single.toJson(), _club().toJson());
  });

  testWidgets('reset saves every field as a default', (tester) async {
    final api = await open(tester, _club());
    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();
    await save(tester);
    expect(api.saved!.single.toJson(), const ThemePresetModel.blank(name: 'Club').toJson());
  });

  testWidgets('an old Default preset is saved with blank defaults, keeping real changes', (tester) async {
    final api = await open(
      tester,
      ThemePresetModel.fromJson({
        ...const ThemePresetModel.blank().toJson(),
        'darkAccent': '#7065a2',
        'darkBg': '#123456',
        'btnRadius': '4px',
      }),
    );
    await save(tester);
    final saved = api.saved!.single;
    expect(saved.darkAccent, '');
    expect(saved.darkBg, '#123456');
    expect(saved.darkRadius, '');
    expect(saved.btnRadius, '');
  });

  testWidgets('a corner size held only in btnRadius is kept', (tester) async {
    final api = await open(tester, _club(btnRadius: '12px'));
    await save(tester);
    expect(api.saved!.single.darkRadius, '12px');
    expect(api.saved!.single.lightRadius, '12px');
  });

  test('sending a theme back does not drop the blank marker', () {
    final json = {...const ThemePresetModel.blank().toJson(), 'darkRadius': '8px'};
    expect(ThemePresetModel.fromJson(json).toJson()['btnRadius'], '');
  });

  test('a Default preset with the marker keeps a color that matches the old palette', () {
    ObsidianUITheme.setCustomTheme(
      ThemePresetModel.fromJson({...const ThemePresetModel.blank().toJson(), 'darkAccent': '#7065a2'}),
    );
    expect(ObsidianUITheme.primaryAccent, const Color(0xFF7065A2));
    ObsidianUITheme.setCustomTheme(const ThemePresetModel.blank());
    expect(ObsidianUITheme.activeCustomTheme, isNull);
  });
}
