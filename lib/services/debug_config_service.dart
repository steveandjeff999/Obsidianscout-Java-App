import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/local_store.dart';
import 'api_service.dart';
import 'server_compat.dart';

/// Makes and applies debug files: the user's team and user settings as one JSON file they can send in when a problem
/// can't be reproduced. Same format as the website's (js/components/debug-config.js).
///   server, team, user   from GET /api/user/debug-config, or the app's saved copies when that isn't possible
///   device, client       from this app
/// Only settings on [deviceSettings] are copied, and secure storage is never read. The same list decides what loading a
/// file may change. test/debug_config_test.dart fails when the app gets a preference key that is on neither list.
class DebugConfigService {
  static const String format = 'obsidianscout-debug';
  static const int formatVersion = 1;
  static const String backupKey = 'obsidianscout_debug_settings_backup';
  static const int maxFileBytes = 40 * 1024 * 1024;
  static const int _maxValue = 200000;

  /// App settings that go in the file, with the type each is stored as. `json` is a string holding JSON.
  static const Map<String, String> deviceSettings = {
    ApiService.keyThemeMode: 'text',
    ApiService.keyUiStyle: 'text',
    ApiService.keyUseServerCustomTheme: 'bool',
    ApiService.keyFontPreset: 'text',
    ApiService.keyCustomFontName: 'text',
    ApiService.keyColorVisionProfile: 'text',
    ApiService.keySafeAllianceColors: 'bool',
    ApiService.keyShowColorblindPatterns: 'bool',
    ApiService.keyUiMode: 'text',
    ApiService.keyDesktopTabs: 'bool',
    ApiService.keyKeepScreenOnWhileScouting: 'bool',
    ApiService.keyReviewBeforeSubmit: 'bool',
    ApiService.keyPageColorsEnabled: 'bool',
    ApiService.keyNextMatchToastEnabled: 'bool',
    ApiService.keyLocale: 'text',
    ApiService.keyRequestTimeoutSeconds: 'int',
    'obsidianscout_low_bandwidth_mode': 'text',
    'obsidianscout_auto_advance_assignments': 'bool',
    'obsidianscout:qr_max_chunk_size': 'int',
    'obsidianscout.voiceScout': 'bool',
    'scout_form_style': 'text',
    'app_tutorials_completed': 'list',
    'obsidian_gamepad_all_profiles_v1': 'json',
    'obsidian_gamepad_active_profile_v1': 'text',
  };

  /// Known keys that are sign-in details, data or caches, not settings. Never copied.
  static const Set<String> notSettings = {
    ApiService.keyServerUrl,
    ApiService.keySessionCookie,
    ApiService.keyKeepMeLoggedIn,
    ApiService.keySavedUsername,
    ApiService.keyDeviceId,
    'obsidianscout:scout_history',
    'obsidianscout:outbox',
    'obsidianscout:scanned_qr_entries',
    'obsidianscout:ble_trust_v1',
    'obsidianscout.dismissedBanners',
    backupKey,
  };
  static const List<String> _notSettingsPrefixes = ['obsidianscout:team_avatars:'];

  static bool isNotSetting(String key) => notSettings.contains(key) || _notSettingsPrefixes.any(key.startsWith);

  /// Team settings kept from the saved settings, which also hold the FIRST username.
  static const List<String> _teamFields = [
    'year', 'eventCode', 'alternateEventCode', 'eventKey', 'timezone', 'useStatboticsEpa', 'useTbaOpr', 'useMatch13xP',
    'recencyBias', 'chatEnabled', 'matchPredictionsEnabled', 'dataPublic', 'dataPublicIncludeNotes', 'scoutPages',
    'analyticsPages', 'adminPages', 'theme', 'themes', 'activeThemeName', 'setupWizardCompleted', 'registrationLocked',
    'selfRegisterRoles', 'program', 'statboticsBaseUrl', 'match13BaseUrl', 'assignmentReminderMinutes',
    'enableAssignmentPushReminders', 'enableAssignmentEmailReminders', 'scoutsSeeOwnAccuracy', 'showScoutDeviceStatus',
    'defensePlayedField', 'defendedField', //
  ];
  static const List<String> _formSecrets = [
    'tba_key', 'first_username', 'first_key', 'match13_key', 'tbaKey', 'firstUsername', 'firstKey', 'match13Key', 'apiKeys', //
  ];
  static const List<String> _userPreferences = [
    'notificationPreference', 'bugReportPreference', 'nodeAlertsEnabled', 'localAiEnabled', 'nonScoutingToolsEnabled',
    'tourProgress', //
  ];

  static Map<String, dynamic> _map(Object? v) => v is Map ? v.cast<String, dynamic>() : <String, dynamic>{};

  static Map<String, dynamic> _pick(Map<String, dynamic> from, List<String> fields) => {
        for (final f in fields)
          if (from[f] != null) f: from[f],
      };

  static String _cleanUrl(Object? raw) {
    final u = Uri.tryParse(raw?.toString() ?? '');
    if (u == null || u.host.isEmpty) return '';
    return Uri(scheme: u.scheme, host: u.host, port: u.hasPort ? u.port : null, path: u.path).toString();
  }

  /// The whole file. Works offline and on older servers, with less in it; `problems` says what is missing.
  static Future<Map<String, dynamic>> build(ApiService api) async {
    final problems = <String>[];
    var server = <String, dynamic>{};
    final res = await api.requestJson('GET', '/api/user/debug-config');
    if (res.success && res.data is Map) {
      server = _map(res.data);
    } else {
      problems.add(res.isOffline
          ? "The server couldn't be reached; the app's saved copies were used"
          : "The server couldn't make its part (${res.message ?? 'unknown error'}); the app's saved copies were used");
      server = await fromSavedCopies(LocalStore.instance);
      if (server['team'] == null) problems.add('No saved team settings in the app');
      if (server['user'] == null) problems.add('No saved user settings in the app');
    }
    final device = await readDevice(problems);
    return {
      'format': format,
      'formatVersion': formatVersion,
      'source': 'app',
      'createdAt': DateTime.now().toUtc().toIso8601String(),
      'server': _map(server['server']),
      'team': _map(server['team']),
      'user': _map(server['user']),
      'device': device,
      'client': _client(api),
      'problems': [...(server['problems'] is List ? server['problems'] as List : const []), ...problems],
    };
  }

  static String fileName(Map<String, dynamic> file) {
    final stamp = (file['createdAt'] as String).substring(0, 16).replaceAll(RegExp('[-:]'), '').replaceAll('T', '-');
    return 'obsidianscout-debug-app-${_map(file['team'])['number'] ?? 'unknown'}-$stamp.json';
  }

  /// The server's parts rebuilt from copies the app keeps for offline use.
  static Future<Map<String, dynamic>> fromSavedCopies(LocalStore store) async {
    Future<Map<String, dynamic>> read(String key) async {
      try {
        final raw = await store.getString(key);
        return raw == null ? {} : _map(jsonDecode(raw));
      } catch (_) {
        return {};
      }
    }

    final savedMe = await read('cache_auth_me');
    final me = savedMe['user'] is Map ? _map(savedMe['user']) : savedMe;
    final savedSettings = await read('cache_settings');
    final settings = savedSettings['settings'] is Map ? _map(savedSettings['settings']) : savedSettings;
    final configs = <String, dynamic>{};
    for (final (kind, key) in const [('match', 'cache_config'), ('pit', 'cache_pit_config'), ('qualitative', 'cache_qual_config')]) {
      final saved = await read(key);
      final form = saved['config'] is Map ? _map(saved['config']) : saved;
      if (form['fields'] is! List) continue;
      configs[kind] = {
        'source': 'unknown',
        'effective': {
          for (final e in form.entries)
            if (!_formSecrets.contains(e.key)) e.key: e.value
        },
      };
    }

    final out = <String, dynamic>{};
    if (settings.isNotEmpty || configs.isNotEmpty) {
      final keys = _map(settings['apiKeys']);
      final clean = _pick(settings, _teamFields);
      for (final k in const ['statboticsBaseUrl', 'match13BaseUrl']) {
        if (clean[k] != null) clean[k] = _cleanUrl(clean[k]);
      }
      String has(String k) => (keys[k]?.toString() ?? '').isEmpty ? 'none' : 'set';
      out['team'] = {
        'from': 'app-cache',
        'number': me['teamNumber'],
        'program': settings['program'] ?? me['program'] ?? 'FRC',
        'settings': clean,
        'effective': _pick(settings, const ['year', 'eventCode', 'alternateEventCode', 'eventKey']),
        'keySources': {'tba': has('tbaKey'), 'first': has('firstKey'), 'match13': has('match13Key')},
        'configs': configs,
        'gamepadProfiles': const [],
      };
    }
    if (me['username'] != null) {
      out['user'] = {
        'from': 'app-cache',
        'username': me['username'],
        'role': me['role'],
        if (settings['customPages'] is List) 'customPages': settings['customPages'],
        'preferences': _pick(me, _userPreferences),
      };
    }
    if (savedMe['features'] is List) out['server'] = {'from': 'app-cache', 'features': savedMe['features']};
    return out;
  }

  /// The `device` part: listed settings, and only the names of the app's keys nobody has put on a list yet.
  static Future<Map<String, dynamic>> readDevice(List<String> problems) async {
    final prefs = await SharedPreferences.getInstance();
    final settings = <String, dynamic>{};
    final unlisted = <String>{};
    for (final key in prefs.getKeys()) {
      if (deviceSettings.containsKey(key)) {
        final value = prefs.get(key);
        if (value is String && value.length > _maxValue) {
          problems.add('$key is too large and was left out');
        } else {
          settings[key] = value;
        }
      } else if (key.startsWith('obsidian') && !isNotSetting(key)) {
        final name = key.replaceAll(RegExp(r'[0-9a-f]{8}-[0-9a-f-]{20,}|\d+[a-z0-9]*', caseSensitive: false), '*');
        unlisted.add(name.length > 80 ? name.substring(0, 80) : name);
      }
    }
    return {'from': 'app', 'settings': settings, 'unlistedKeys': unlisted.toList()..sort()};
  }

  static Map<String, dynamic> _client(ApiService api) {
    final dispatcher = PlatformDispatcher.instance;
    final view = dispatcher.views.isEmpty ? null : dispatcher.views.first;
    String? osVersion;
    if (!kIsWeb) {
      try {
        osVersion = Platform.operatingSystemVersion;
      } catch (_) {}
    }
    return {
      'platform': kIsWeb ? 'app-web' : defaultTargetPlatform.name,
      'osVersion': osVersion,
      'appVersion': const String.fromEnvironment('OBSIDIAN_RELEASE_VERSION', defaultValue: 'dev'),
      'appApiLevel': kAppApiLevel,
      'serverAddress': _cleanUrl(api.currentServerUrl),
      'online': api.isOnline,
      'language': dispatcher.locale.toLanguageTag(),
      'timezoneOffsetMinutes': DateTime.now().timeZoneOffset.inMinutes,
      'darkMode': dispatcher.platformBrightness == Brightness.dark,
      'textScale': dispatcher.textScaleFactor,
      if (view != null)
        'window': {
          'width': (view.physicalSize.width / view.devicePixelRatio).round(),
          'height': (view.physicalSize.height / view.devicePixelRatio).round(),
          'pixelRatio': view.devicePixelRatio,
        },
      'unsentEntries': {'total': api.outboxCount.value},
    };
  }

  /// Whether [value] from a file may be stored for [key]. Files can be edited by whoever sends them.
  static bool isSafeValue(String key, Object? value) {
    switch (deviceSettings[key]) {
      case 'bool':
        return value is bool;
      case 'int':
        final n = value is int ? value : int.tryParse('$value');
        return n != null && n >= 0 && n <= 100000;
      case 'text':
        return value is String && RegExp(r'^[\p{L}\p{N} _.,:+-]{0,128}$', unicode: true).hasMatch(value);
      case 'list':
        return value is List && value.length <= 500 && value.every((e) => e is String && e.length <= 128);
      case 'json':
        if (value is! String || value.length > _maxValue) return false;
        try {
          final decoded = jsonDecode(value);
          return decoded is List && decoded.every((e) => e is Map);
        } catch (_) {
          return false;
        }
      default:
        return false;
    }
  }

  static Future<void> _write(SharedPreferences prefs, String key, Object? value) async {
    if (value is bool) {
      await prefs.setBool(key, value);
    } else if (deviceSettings[key] == 'int') {
      await prefs.setInt(key, value is int ? value : int.parse('$value'));
    } else if (value is List) {
      await prefs.setStringList(key, value.cast<String>());
    } else {
      await prefs.setString(key, value as String);
    }
  }

  static Future<bool> hasBackup() async => (await SharedPreferences.getInstance()).containsKey(backupKey);

  /// Sets this app up like the file's, and returns the settings that were refused. The app's own settings are kept so
  /// [undoDevice] can put them back. Services read these when the app starts, so it must be reopened.
  static Future<List<String>> applyDevice(Map<String, dynamic> settings) async {
    final prefs = await SharedPreferences.getInstance();
    if (!prefs.containsKey(backupKey)) {
      await prefs.setString(backupKey, jsonEncode({
        for (final k in deviceSettings.keys)
          if (prefs.containsKey(k)) k: prefs.get(k)
      }));
    }
    final skipped = <String>[];
    for (final key in deviceSettings.keys) {
      if (!settings.containsKey(key)) {
        await prefs.remove(key);
      } else if (isSafeValue(key, settings[key])) {
        await _write(prefs, key, settings[key]);
      } else {
        skipped.add(key);
      }
    }
    return skipped;
  }

  static Future<bool> undoDevice() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(backupKey);
    if (raw == null) return false;
    final own = _map(jsonDecode(raw));
    for (final key in deviceSettings.keys) {
      if (own[key] == null) {
        await prefs.remove(key);
      } else {
        await _write(prefs, key, own[key]);
      }
    }
    await prefs.remove(backupKey);
    return true;
  }
}
