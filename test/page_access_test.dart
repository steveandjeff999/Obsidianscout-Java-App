import 'package:flutter_test/flutter_test.dart';
import 'package:obsidianscout_app/models/config_models.dart';
import 'package:obsidianscout_app/services/api_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('UserModel and AppSettingsModel Serialization', () {
    test('UserModel serializes and deserializes correctly', () {
      final user = UserModel(
        id: '42',
        username: 'lead_scout',
        teamNumber: 1234,
        program: 'FRC',
        role: 'ANALYTICS',
        email: 'lead@scout.org',
        profilePicture: 'https://example.com/avatar.png',
      );

      final json = user.toJson();
      expect(json['id'], '42');
      expect(json['username'], 'lead_scout');
      expect(json['teamNumber'], 1234);
      expect(json['program'], 'FRC');
      expect(json['role'], 'ANALYTICS');
      expect(json['profilePicture'], 'https://example.com/avatar.png');

      final deserialized = UserModel.fromJson(json);
      expect(deserialized.id, '42');
      expect(deserialized.username, 'lead_scout');
      expect(deserialized.teamNumber, 1234);
      expect(deserialized.program, 'FRC');
      expect(deserialized.role, 'ANALYTICS');
      expect(deserialized.roleDisplayLabel, 'Analytics');
      expect(deserialized.isSuperAdmin, false);
      expect(deserialized.isAdmin, false);
    });

    test('AppSettingsModel parses custom permissions', () {
      final json = {
        'year': 2026,
        'eventCode': 'mndu',
        'eventKey': '2026mndu',
        'timezone': 'America/Chicago',
        'preferredSource': 'tba',
        'chatEnabled': false,
        'scoutPages': ['scout', 'qr-scanner'],
        'analyticsPages': ['graphs', 'teams'],
        'adminPages': ['admin-settings'],
        'program': 'FRC',
        'serverVersion': '1.5.0',
      };

      final settings = AppSettingsModel.fromJson(json);
      expect(settings.year, 2026);
      expect(settings.eventCode, 'mndu');
      expect(settings.chatEnabled, false);
      expect(settings.scoutPages, ['scout', 'qr-scanner']);
      expect(settings.analyticsPages, ['graphs', 'teams']);
      expect(settings.adminPages, ['admin-settings']);
      expect(settings.program, 'FRC');
    });
  });

  group('ApiService Page Access Permissions Logic', () {
    late ApiService apiService;

    setUp(() {
      apiService = ApiService();
    });

    test('Bypass pages are accessible to any user', () {
      apiService.setCachedUserForTesting(UserModel(
          id: '1', username: 'test_scout', teamNumber: 1234, role: 'SCOUT'));

      expect(apiService.hasPageAccess('dashboard'), isTrue);
      expect(apiService.hasPageAccess('settings'), isTrue);
      expect(apiService.hasPageAccess('login'), isTrue);
      expect(apiService.hasPageAccess('theme-editor'), isTrue);
    });

    test(
        'Prescout, docs, contact, and scout-history are configurable and respect role permissions',
        () {
      apiService.setCachedUserForTesting(UserModel(
          id: '1b', username: 'test_scout', teamNumber: 1234, role: 'SCOUT'));
      apiService.setCachedSettingsForTesting(AppSettingsModel(
        scoutPages: ['scout'], // docs, contact, prescout, scout-history omitted
      ));

      expect(apiService.hasPageAccess('scout'), isTrue);
      expect(apiService.hasPageAccess('docs'), isFalse);
      expect(apiService.hasPageAccess('contact'), isFalse);
      expect(apiService.hasPageAccess('prescout'), isFalse);
      expect(apiService.hasPageAccess('scout-history'), isFalse);
    });

    test('Page aliases resolve correctly in hasPageAccess', () {
      apiService.setCachedUserForTesting(UserModel(
          id: '1c', username: 'test_scout', teamNumber: 1234, role: 'SCOUT'));
      apiService.setCachedSettingsForTesting(AppSettingsModel(
        scoutPages: ['analytics', 'match-scout', 'all-data', 'history'],
      ));

      // Aliases mapped
      expect(apiService.hasPageAccess('graphs'), isTrue); // mapped to analytics
      expect(
          apiService.hasPageAccess('scout'), isTrue); // mapped to match-scout
      expect(
          apiService.hasPageAccess('match-data'), isTrue); // mapped to all-data
      expect(apiService.hasPageAccess('scout-history'),
          isTrue); // mapped to history
    });

    test('CUSTOM users follow their own page list, never admin pages', () {
      apiService.setCachedUserForTesting(UserModel(
          id: '1d', username: 'custom', teamNumber: 1234, role: 'CUSTOM'));
      apiService.setCachedSettingsForTesting(AppSettingsModel(
        scoutPages: ['scout', 'chat'],
        customPages: ['dashboard', 'my-assignments', 'matches', 'analytics'],
      ));

      expect(apiService.hasPageAccess('matches'), isTrue);
      expect(apiService.hasPageAccess('graphs'), isTrue); // alias of analytics
      expect(apiService.hasPageAccess('scout'), isFalse,
          reason: 'scout role pages do not apply');
      expect(apiService.hasPageAccess('users'), isFalse);
      expect(apiService.hasPageAccess('admin-settings'), isFalse);
    });

    test('CUSTOM users can be given team admin pages, never superadmin pages',
        () {
      apiService.setCachedUserForTesting(UserModel(
          id: '1f', username: 'custom', teamNumber: 1234, role: 'CUSTOM'));
      apiService.setCachedSettingsForTesting(AppSettingsModel(
        customPages: [
          'dashboard',
          'my-assignments',
          'users',
          'admin-settings',
          'assignments',
          'logs'
        ],
      ));

      expect(apiService.hasPageAccess('users'), isTrue);
      expect(apiService.hasPageAccess('config-editor'),
          isTrue); // app id for admin-settings
      expect(apiService.hasPageAccess('scout-assignments'),
          isTrue); // app id for assignments
      expect(apiService.hasPageAccess('banners'), isFalse,
          reason: 'not picked');
      expect(apiService.hasPageAccess('logs'), isFalse,
          reason: 'superadmin-only even if listed');
      expect(apiService.canUseAdminPage('users'), isTrue);
      expect(apiService.canUseAdminPage('banners'), isFalse);
    });

    test('CUSTOM users without a page list get only the base pages', () {
      apiService.setCachedUserForTesting(UserModel(
          id: '1e', username: 'custom', teamNumber: 1234, role: 'CUSTOM'));
      apiService
          .setCachedSettingsForTesting(AppSettingsModel(scoutPages: ['scout']));

      expect(apiService.hasPageAccess('my-assignments'), isTrue);
      expect(apiService.hasPageAccess('scout'), isFalse);
    });

    test('Settings and user models carry custom pages', () {
      final settings = AppSettingsModel.fromJson({
        'settings': {
          'customPages': ['dashboard', 'matches']
        }
      });
      expect(settings.customPages, ['dashboard', 'matches']);
      expect(
          AppSettingsModel.fromJson({'settings': <String, dynamic>{}})
              .customPages,
          isNull);

      final user = UserModel.fromJson({
        'id': 'x',
        'username': 'c',
        'teamNumber': 1,
        'role': 'CUSTOM',
        'customPages': ['teams']
      });
      expect(user.isCustom, isTrue);
      expect(user.customPages, ['teams']);
    });

    test('SUPERADMIN has access to all pages unconditionally', () {
      apiService.setCachedUserForTesting(UserModel(
          id: '1', username: 'root', teamNumber: 1234, role: 'SUPERADMIN'));
      apiService.setCachedSettingsForTesting(AppSettingsModel(
        chatEnabled: false,
        scoutPages: [],
        analyticsPages: [],
        adminPages: [],
      ));

      expect(apiService.hasPageAccess('dashboard'), isTrue);
      expect(apiService.hasPageAccess('scout'), isTrue);
      expect(apiService.hasPageAccess('pit-scout'), isTrue);
      expect(apiService.hasPageAccess('graphs'), isTrue);
      expect(apiService.hasPageAccess('alliance-selection'), isTrue);
      expect(apiService.hasPageAccess('chat'), isTrue);
      expect(apiService.hasPageAccess('admin-settings'), isTrue);
      expect(apiService.hasPageAccess('config-editor'), isTrue);
      expect(apiService.hasPageAccess('backup'), isTrue);
      expect(apiService.hasPageAccess('logs'), isTrue);
      expect(apiService.hasPageAccess('users'), isTrue);
    });

    test(
        'ADMIN has access to admin, analytics, scout, but not superadmin-only pages',
        () {
      apiService.setCachedUserForTesting(UserModel(
          id: '2', username: 'team_admin', teamNumber: 1234, role: 'ADMIN'));
      apiService
          .setCachedSettingsForTesting(AppSettingsModel(chatEnabled: true));

      expect(apiService.hasPageAccess('scout'), isTrue);
      expect(apiService.hasPageAccess('graphs'), isTrue);
      expect(apiService.hasPageAccess('teams'), isTrue);
      expect(apiService.hasPageAccess('chat'), isTrue);
      expect(apiService.hasPageAccess('admin-settings'), isTrue);
      expect(apiService.hasPageAccess('config-editor'), isTrue);
      expect(apiService.hasPageAccess('users'), isTrue);
      expect(apiService.hasPageAccess('default-configs'), isTrue);
      expect(apiService.hasPageAccess('banners'), isTrue);
      expect(apiService.hasPageAccess('scout-history'), isTrue);
      expect(apiService.hasPageAccess('cache-manager'), isTrue);

      // SuperAdmin only pages are denied
      expect(apiService.hasPageAccess('logs'), isFalse);
      expect(apiService.hasPageAccess('cluster-management'), isFalse);
      expect(apiService.hasPageAccess('load-profiler'), isFalse);
      expect(apiService.hasPageAccess('fcm-settings'), isFalse);
    });

    test(
        'ANALYTICS has access to analytics and scouting pages, but not admin pages',
        () {
      apiService.setCachedUserForTesting(UserModel(
          id: '3',
          username: 'data_analyst',
          teamNumber: 1234,
          role: 'ANALYTICS'));
      apiService
          .setCachedSettingsForTesting(AppSettingsModel(chatEnabled: true));

      expect(apiService.hasPageAccess('dashboard'), isTrue);
      expect(apiService.hasPageAccess('scout'), isTrue);
      expect(apiService.hasPageAccess('pit-scout'), isTrue);
      expect(apiService.hasPageAccess('graphs'), isTrue);
      expect(apiService.hasPageAccess('teams'), isTrue);
      expect(apiService.hasPageAccess('matches'), isTrue);
      expect(apiService.hasPageAccess('alliance-selection'), isTrue);
      expect(apiService.hasPageAccess('scout-history'), isTrue);
      expect(apiService.hasPageAccess('cache-manager'), isTrue);
      expect(apiService.hasPageAccess('chat'), isTrue);

      // Admin pages are denied
      expect(apiService.hasPageAccess('admin-settings'), isFalse);
      expect(apiService.hasPageAccess('config-editor'), isFalse);
      expect(apiService.hasPageAccess('users'), isFalse);
      expect(apiService.hasPageAccess('backup'), isFalse);
    });

    test(
        'SCOUT default pages allow scouting but deny analytics and admin pages',
        () {
      apiService.setCachedUserForTesting(UserModel(
          id: '4', username: 'scout_member', teamNumber: 1234, role: 'SCOUT'));
      apiService
          .setCachedSettingsForTesting(AppSettingsModel(chatEnabled: true));

      expect(apiService.hasPageAccess('dashboard'), isTrue);
      expect(apiService.hasPageAccess('scout'), isTrue);
      expect(apiService.hasPageAccess('pit-scout'), isTrue);
      expect(apiService.hasPageAccess('qual-scout'), isTrue);
      expect(apiService.hasPageAccess('scout-history'), isTrue);
      expect(apiService.hasPageAccess('cache-manager'), isTrue);
      expect(apiService.hasPageAccess('chat'), isTrue);

      // Denied analytics and admin pages
      expect(apiService.hasPageAccess('graphs'), isFalse);
      expect(apiService.hasPageAccess('teams'), isFalse);
      expect(apiService.hasPageAccess('matches'), isFalse);
      expect(apiService.hasPageAccess('alliance-selection'), isFalse);
      expect(apiService.hasPageAccess('admin-settings'), isFalse);
      expect(apiService.hasPageAccess('config-editor'), isFalse);
    });

    test('Custom team settings restrict SCOUT role to specific scoutPages', () {
      apiService.setCachedUserForTesting(UserModel(
          id: '5',
          username: 'restricted_scout',
          teamNumber: 1234,
          role: 'SCOUT'));
      apiService.setCachedSettingsForTesting(AppSettingsModel(
        chatEnabled: false,
        scoutPages: [
          'scout',
          'qr-scanner'
        ], // pit-scout and qual-scout disabled
      ));

      expect(apiService.hasPageAccess('dashboard'), isTrue);
      expect(apiService.hasPageAccess('scout'), isTrue);
      expect(apiService.hasPageAccess('qr-scanner'), isTrue);

      // Excluded from custom scoutPages
      expect(apiService.hasPageAccess('pit-scout'), isFalse);
      expect(apiService.hasPageAccess('qual-scout'), isFalse);

      // Chat disabled for team
      expect(apiService.hasPageAccess('chat'), isFalse);
    });

    test(
        'Disabling chat in team settings disables chat for SCOUT and ANALYTICS',
        () {
      apiService
          .setCachedSettingsForTesting(AppSettingsModel(chatEnabled: false));

      apiService.setCachedUserForTesting(UserModel(
          id: '6', username: 'scout_1', teamNumber: 1234, role: 'SCOUT'));
      expect(apiService.hasPageAccess('chat'), isFalse);

      apiService.setCachedUserForTesting(UserModel(
          id: '7', username: 'analyst_1', teamNumber: 1234, role: 'ANALYTICS'));
      expect(apiService.hasPageAccess('chat'), isFalse);

      apiService.setCachedUserForTesting(UserModel(
          id: '8', username: 'admin_1', teamNumber: 1234, role: 'ADMIN'));
      expect(apiService.hasPageAccess('chat'), isFalse);

      // SuperAdmin still gets chat
      apiService.setCachedUserForTesting(UserModel(
          id: '9', username: 'super_1', teamNumber: 1234, role: 'SUPERADMIN'));
      expect(apiService.hasPageAccess('chat'), isTrue);
    });

    test(
        'Disabling qr-scanner in team scoutPages removes access for SCOUT role',
        () {
      apiService.setCachedUserForTesting(UserModel(
          id: '10', username: 'no_qr_scout', teamNumber: 1234, role: 'SCOUT'));
      apiService.setCachedSettingsForTesting(AppSettingsModel(
        scoutPages: ['scout', 'pit-scout'], // qr-scanner excluded
      ));

      expect(apiService.hasPageAccess('qr-scanner'), isFalse);
      expect(apiService.hasPageAccess('scout'), isTrue);
      expect(apiService.hasPageAccess('pit-scout'), isTrue);
    });

    test(
        'Disabling scout-history in permissions removes access for all non-superadmin roles',
        () {
      final settings = AppSettingsModel(
        scoutPages: ['scout'],
        analyticsPages: ['graphs'],
        adminPages: ['users'],
      );
      apiService.setCachedSettingsForTesting(settings);

      apiService.setCachedUserForTesting(UserModel(
          id: '11', username: 'scout_user', teamNumber: 1234, role: 'SCOUT'));
      expect(apiService.hasPageAccess('scout-history'), isFalse);
      expect(apiService.hasPageAccess('cache-manager'), isFalse);

      apiService.setCachedUserForTesting(UserModel(
          id: '12',
          username: 'analytics_user',
          teamNumber: 1234,
          role: 'ANALYTICS'));
      expect(apiService.hasPageAccess('scout-history'), isFalse);
      expect(apiService.hasPageAccess('cache-manager'), isFalse);

      apiService.setCachedUserForTesting(UserModel(
          id: '13', username: 'admin_user', teamNumber: 1234, role: 'ADMIN'));
      expect(apiService.hasPageAccess('scout-history'), isFalse);
      expect(apiService.hasPageAccess('cache-manager'), isFalse);

      // SuperAdmin still has access
      apiService.setCachedUserForTesting(UserModel(
          id: '14',
          username: 'super_user',
          teamNumber: 1234,
          role: 'SUPERADMIN'));
      expect(apiService.hasPageAccess('scout-history'), isTrue);
      expect(apiService.hasPageAccess('cache-manager'), isTrue);
    });

    test('alliance-selection and alliances are not aliased to each other', () {
      apiService.setCachedUserForTesting(UserModel(
          id: '15', username: 'analytics_user', teamNumber: 1234, role: 'ANALYTICS'));

      apiService.setCachedSettingsForTesting(AppSettingsModel(
        analyticsPages: ['alliance-selection'],
      ));
      expect(apiService.hasPageAccess('alliance-selection'), isTrue);
      expect(apiService.hasPageAccess('alliances'), isFalse);

      apiService.setCachedSettingsForTesting(AppSettingsModel(
        analyticsPages: ['alliances'],
      ));
      expect(apiService.hasPageAccess('alliances'), isTrue);
      expect(apiService.hasPageAccess('alliance-selection'), isFalse);
    });
  });
}
