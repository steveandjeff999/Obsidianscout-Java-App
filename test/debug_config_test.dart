import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obsidianscout_app/data/local_store.dart';
import 'package:obsidianscout_app/services/api_service.dart';
import 'package:obsidianscout_app/services/debug_config_service.dart';
import 'package:obsidianscout_app/widgets/debug_config_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    LocalStore.debugForcePrefsBackend = true;
    SharedPreferences.setMockInitialValues({
      ApiService.keyThemeMode: 'dark',
      ApiService.keyReviewBeforeSubmit: false,
      ApiService.keyRequestTimeoutSeconds: 12,
      'app_tutorials_completed': ['a'],
      ApiService.keyDeviceId: 'SECRET',
      ApiService.keySessionCookie: 'SECRET',
      ApiService.keySavedUsername: 'SECRET',
      'obsidianscout_new_thing_2026txho': 'SECRET',
      'other_plugin_key': 'SECRET',
    });
  });
  tearDown(() => LocalStore.debugForcePrefsBackend = false);

  test('every preference key in the app is on one of the lists', () {
    final missing = <String>{};
    final key = RegExp(r'''(?:[kK]ey|Prefix)\w*\s*=\s*['"](obsidian[^'"$]+|scout_form_style|app_tutorials_completed)['"]''');
    final direct = RegExp(r'''prefs\.(?:get|set)\w*\(\s*['"](obsidian[^'"$]+)['"]''');
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      final src = f.readAsStringSync();
      for (final m in [...key.allMatches(src), ...direct.allMatches(src)]) {
        final k = m.group(1)!;
        if (!DebugConfigService.deviceSettings.containsKey(k) && !DebugConfigService.isNotSetting(k)) missing.add('$k (${f.path})');
      }
    }
    expect(missing, isEmpty, reason: 'Add these keys to deviceSettings or notSettings in debug_config_service.dart');
  });

  test('the device part has listed settings only', () async {
    final device = await DebugConfigService.readDevice([]);
    final settings = device['settings'] as Map;
    expect(settings[ApiService.keyThemeMode], 'dark');
    expect(settings[ApiService.keyReviewBeforeSubmit], false);
    expect(settings[ApiService.keyRequestTimeoutSeconds], 12);
    expect(device['unlistedKeys'], ['obsidianscout_new_thing_*']);
    expect(jsonEncode(device), isNot(contains('SECRET')));
  });

  test('saved copies make a file without secrets', () async {
    final store = LocalStore.instance;
    await store.setString('cache_auth_me', jsonEncode({
      'user': {'username': 'sam', 'teamNumber': 5454, 'program': 'FRC', 'role': 'SCOUT', 'email': 'SECRET', 'profilePicture': 'SECRET', 'notificationPreference': 'all'},
      'features': ['chat'],
    }));
    await store.setString('cache_settings', jsonEncode({
      'settings': {'year': 2026, 'eventKey': '2026txho', 'apiKeys': {'tbaKey': '********', 'firstUsername': 'SECRET'}, 'statboticsBaseUrl': 'https://u:SECRET@x.test/a?k=SECRET'},
    }));
    await store.setString('cache_config', jsonEncode({'title': 'Form', 'first_key': 'SECRET', 'fields': []}));
    final file = await DebugConfigService.build(ApiService());
    final team = file['team'] as Map;
    expect(file['source'], 'app');
    expect(team['from'], 'app-cache');
    expect(team['number'], 5454);
    expect(team['keySources']['tba'], 'set');
    expect(team['settings']['statboticsBaseUrl'], 'https://x.test/a');
    expect(team['configs']['match']['effective']['title'], 'Form');
    expect((file['user'] as Map)['username'], 'sam');
    expect(file['problems'], isNotEmpty);
    expect(jsonEncode(file), isNot(contains('SECRET')));
    expect(DebugConfigService.fileName(file), matches(r'^obsidianscout-debug-app-5454-\d{8}-\d{4}\.json$'));
  });

  test('using their app settings can be undone, and unsafe values are refused', () async {
    final prefs = await SharedPreferences.getInstance();
    Map<String, Object?> now() => {for (final k in prefs.getKeys()) k: prefs.get(k)};
    final before = now();
    final skipped = await DebugConfigService.applyDevice({
      ApiService.keyThemeMode: 'light',
      ApiService.keyReviewBeforeSubmit: 'yes',
      ApiService.keyCustomFontName: '<b>',
      ApiService.keyDeviceId: 'theirs',
      'obsidianscout:qr_max_chunk_size': '800',
      'obsidian_gamepad_all_profiles_v1': '{"not":"a list"}',
    });
    expect(skipped.toSet(), {ApiService.keyReviewBeforeSubmit, ApiService.keyCustomFontName, 'obsidian_gamepad_all_profiles_v1'});
    expect(prefs.getString(ApiService.keyThemeMode), 'light');
    expect(prefs.getInt('obsidianscout:qr_max_chunk_size'), 800);
    expect(prefs.containsKey(ApiService.keyRequestTimeoutSeconds), isFalse);
    expect(prefs.getString(ApiService.keyDeviceId), 'SECRET');
    await DebugConfigService.applyDevice({ApiService.keyThemeMode: 'system'});
    expect(await DebugConfigService.undoDevice(), isTrue);
    expect(now(), before);
  });

  testWidgets('the settings card shows what the file holds', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: DebugConfigCard(apiService: ApiService())))));
    await tester.pump();
    expect(find.text('Download debug file'), findsOneWidget);
    expect(find.textContaining('Not included: passwords'), findsOneWidget);
  });
}
