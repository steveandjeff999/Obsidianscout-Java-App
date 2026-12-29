import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:obsidianscout_app/main.dart';
import 'package:obsidianscout_app/models/api_response.dart';
import 'package:obsidianscout_app/models/chat_models.dart';
import 'package:obsidianscout_app/models/config_models.dart';
import 'package:obsidianscout_app/models/team_match_models.dart';
import 'package:obsidianscout_app/screens/chat_screen.dart';
import 'package:obsidianscout_app/screens/contact_screen.dart';
import 'package:obsidianscout_app/screens/login_screen.dart';
import 'package:obsidianscout_app/services/age_check.dart';
import 'package:obsidianscout_app/services/api_service.dart';
import 'package:obsidianscout_app/services/net/net_client.dart' as net;
import 'package:obsidianscout_app/widgets/obsidian_glass_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Api extends ApiService {
  bool loggedIn = true;
  bool acceptWorks = true;
  int registrations = 0;
  final checked = <String>[];
  final refused = <String>[];
  bool ftc = true;
  DateTime? accepted;
  DateTime? registeredBirthDate;
  final codes = <String>[];
  String? lastAdminCode;
  ApiResponse<void> registerResult = const ApiResponse.success(null);
  final reports = <List<String>>[];

  @override
  bool get isLoggedIn => loggedIn;
  @override
  bool get isOnline => true;
  @override
  bool hasPageAccess(String pageId) => true;
  @override
  Future<String?> fetchCurrentEventKey() async => '2026test';
  @override
  Future<ScoutingConfigModel?> fetchMatchConfig() async => ScoutingConfigModel(version: 1, title: 'Test', fields: []);
  @override
  Future<List<TeamModel>> fetchTeams(String? eventKey) async => [];
  @override
  Future<List<MatchModel>> fetchMatches(String? eventKey) async => [];
  @override
  Future<List<EventModel>> fetchEvents({int? year}) async => [];
  @override
  Future<List<EventModel>> getCachedEvents({int? year}) async => [];

  @override
  Future<bool?> checkBirthDate(DateTime date, {required String serverUrl}) async {
    checked.add(AgeCheck.format(date));
    return date.year < 2014;
  }

  @override
  Future<void> reportRefusedBirthDate(DateTime date) async => refused.add(AgeCheck.format(date));

  @override
  Future<bool> isFtcOffered({required String serverUrl}) async => ftc;

  @override
  Future<bool> acceptTerms({DateTime? birthDate}) async {
    accepted = birthDate;
    if (acceptWorks) termsRequiredNotifier.value = false;
    return acceptWorks;
  }

  @override
  Future<ApiResponse<void>> useReactivationCode(String code, {required String serverUrl}) async {
    codes.add(code);
    return code == 'GOOD' ? const ApiResponse.success(null) : const ApiResponse.error(message: 'wrong code');
  }

  @override
  Future<void> logout() async {
    loggedIn = false;
    termsRequiredNotifier.value = false;
  }

  @override
  Future<ApiResponse<void>> register(String username, String password,
      {required int teamNumber, String program = 'FRC', String? email, String role = 'SCOUT', bool keepMeLoggedIn = false, String? adminApprovalCode, DateTime? birthDate}) async {
    registrations++;
    registeredBirthDate = birthDate;
    lastAdminCode = adminApprovalCode;
    return registerResult;
  }

  @override
  Future<bool> fetchChatEnabled() async => true;
  @override
  Future<List<String>> fetchChatGroups() async => ['general'];
  @override
  Future<List<ChatMessageModel>> fetchChatMessages(String groupName) async =>
      [ChatMessageModel.fromJson({'id': 'm1', 'userId': 'u2', 'username': 'someone', 'content': 'a rude message', 'createdAt': '2026-01-01T00:00:00Z'})];
  @override
  Future<List<String>> fetchChatTeamUsers() async => [];
  @override
  Future<Map<String, ChatGroupUnreadModel>> fetchChatUnreadStatus() async => {};
  @override
  Future<bool> markChatGroupRead(String groupName) async => true;
  @override
  Future<bool> reportChatMessage(String messageId, String reason, String details) async {
    reports.add([messageId, reason, details]);
    return true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  Widget app(Widget home) => MaterialApp(
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: home,
      );

  void size(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  const gate = 'Please accept our terms';

  group('signed-in users', () {
    testWidgets('must accept before going on, and are told when saving failed', (tester) async {
      size(tester, const Size(390, 844));
      final api = _Api()..acceptWorks = false;
      await tester.pumpWidget(app(MainShell(apiService: api)));
      await tester.pumpAndSettle();
      expect(find.text(gate), findsNothing);

      api.termsRequiredNotifier.value = true;
      await tester.pumpAndSettle();
      expect(find.text(gate), findsOneWidget);
      expect(find.widgetWithText(TextButton, 'Terms of Service'), findsOneWidget);
      expect(find.widgetWithText(TextButton, 'Privacy Policy'), findsOneWidget);

      // Neither the back button nor a tap outside gets past it.
      await tester.binding.handlePopRoute();
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(find.text(gate), findsOneWidget);

      final accept = find.widgetWithText(FilledButton, 'Accept and continue');
      expect(tester.widget<FilledButton>(accept).onPressed, isNull);
      await tester.ensureVisible(find.byType(CheckboxListTile));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(accept).onPressed, isNull, reason: 'the birth date is needed too');
      final birthDate = find.byKey(const Key('terms-birth-date'));
      Future<void> born(String date) async {
        await tester.ensureVisible(birthDate);
        await tester.pumpAndSettle();
        await tester.enterText(birthDate, date);
        await tester.pumpAndSettle();
      }

      await born('02/30/2010');
      expect(tester.widget<FilledButton>(accept).onPressed, isNull, reason: 'not a real date');

      // Too young: another date doesn't help, a reactivation code does.
      await born('05172020');
      await tester.tap(accept);
      await tester.pumpAndSettle();
      expect(find.textContaining("You can't use this account"), findsOneWidget);
      expect(api.accepted, isNull);
      expect(api.refused, ['2020-05-17'], reason: 'the server has to lock the account');
      await born('05/17/2010');
      await tester.tap(accept);
      await tester.pumpAndSettle();
      expect(api.refused, hasLength(1));
      expect(find.textContaining("You can't use this account"), findsOneWidget);
      expect(find.text('Contact Us'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('age-block-code')), 'GOOD');
      await tester.ensureVisible(find.text('Reactivate'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reactivate'));
      await tester.pumpAndSettle();
      expect(find.textContaining("You can't use this account"), findsNothing);

      expect(tester.widget<FilledButton>(accept).onPressed, isNull, reason: 'the refused date is cleared');
      await born('05/17/2010');
      await tester.tap(accept);
      await tester.pumpAndSettle();
      expect(api.accepted, DateTime(2010, 5, 17));
      expect(find.textContaining("That didn't save"), findsOneWidget);

      api.acceptWorks = true;
      await tester.tap(accept);
      await tester.pumpAndSettle();
      expect(find.text(gate), findsNothing);
      expect(find.byType(MainShell), findsOneWidget);
    });

    testWidgets('can sign out instead', (tester) async {
      size(tester, const Size(390, 844));
      final api = _Api();
      await tester.pumpWidget(app(MainShell(apiService: api)));
      await tester.pumpAndSettle();
      api.termsRequiredNotifier.value = true;
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Sign out'));
      // Signing out also clears stored data, which needs real time to finish.
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 500)));
      await tester.pumpAndSettle();
      expect(find.text(gate), findsNothing);
      expect(find.byType(LoginScreen), findsOneWidget);
    });
  });

  group('server answers', () {
    setUp(() => net.NetClient.instance.resetForTesting());
    tearDown(() => net.NetClient.instance.resetForTesting());

    test('the prompt follows the server, and accepting sends the current version', () async {
      Map<String, dynamic> me = {'user': {'username': 'a', 'teamNumber': 1}};
      Object? sent;
      Object? ageSent;
      var ageCheck = http.Response('{"passed":false}', 200);
      var status = '{"loggedIn":false}';
      net.NetClient.instance.client = MockClient((request) async {
        switch (request.url.path) {
          case '/api/auth/me':
            return http.Response(jsonEncode(me), 200);
          case '/api/auth/age-check':
            ageSent = jsonDecode(request.body);
            return ageCheck;
          case '/api/auth/status':
            return http.Response(status, 200);
          case '/api/auth/terms':
            return http.Response('{"version":"v2","accepted":false}', 200);
          case '/api/auth/terms/accept':
            sent = jsonDecode(request.body);
            return http.Response('{"version":"v2","accepted":true}', 200);
        }
        return http.Response('{}', 404);
      });
      final api = ApiService();
      await api.fetchCurrentUser();
      expect(api.termsRequiredNotifier.value, isFalse, reason: 'an older server has no terms');
      me = {...me, 'termsAccepted': false};
      await api.fetchCurrentUser();
      expect(api.termsRequiredNotifier.value, isTrue);
      expect(await api.acceptTerms(birthDate: DateTime(2010, 5, 7)), isTrue);
      expect(sent, {'version': 'v2', 'birthDate': '2010-05-07'});

      // Only a server that refuses the date itself gets it with the terms: an older one would count it as accepting.
      sent = null;
      await api.reportRefusedBirthDate(DateTime(2020, 5, 7));
      expect(sent, {'version': 'v2', 'birthDate': '2020-05-07'});
      sent = null;
      ageCheck = http.Response('{}', 404);
      await api.reportRefusedBirthDate(DateTime(2020, 5, 7));
      expect(sent, isNull);
      ageCheck = http.Response('{"passed":false}', 200);

      expect(ApiService.cleanServerUrl(' scout.example/ '), 'https://scout.example');
      expect(ApiService.cleanServerUrl('http://10.0.0.2:8080'), 'http://10.0.0.2:8080');

      Future<bool?> check(DateTime date) => api.checkBirthDate(date, serverUrl: 'https://scout.example/');
      expect(await check(DateTime(2010, 5, 7)), isFalse);
      expect(ageSent, {'birthDate': '2010-05-07'});
      ageCheck = http.Response('{"passed":true}', 200);
      expect(await check(DateTime(2010, 5, 7)), isTrue);
      ageCheck = http.Response('{"error":"Enter a valid birth date."}', 400);
      expect(await check(DateTime(2010, 5, 7)), isNull);
      ageCheck = http.Response('{}', 404);
      expect(await check(DateTime(2010, 5, 7)), isTrue, reason: 'an older server: checked here');
      expect(await check(DateTime.now()), isFalse);

      expect(await api.isFtcOffered(serverUrl: 'scout.example'), isTrue, reason: 'an older server');
      status = '{"loggedIn":false,"ftc":false}';
      expect(await api.isFtcOffered(serverUrl: 'scout.example'), isFalse);
      expect(api.termsRequiredNotifier.value, isFalse);
    });
  });

  testWidgets('someone can report a message in chat', (tester) async {
    size(tester, const Size(390, 844));
    final api = _Api();
    await tester.pumpWidget(app(Scaffold(body: ChatScreen(apiService: api))));
    // Loading the chat reads stored data, which needs real time to finish.
    final message = find.textContaining('a rude message', findRichText: true);
    for (var i = 0; i < 50 && message.evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.longPress(message.first);
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Report this message'));
    await tester.pump(const Duration(seconds: 1));
    await tester.enterText(find.widgetWithText(TextField, 'Details (optional)'), 'not ok');
    await tester.tap(find.text('Send report'));
    await tester.pump(const Duration(seconds: 1));
    expect(api.reports, [
      ['m1', 'harassment', 'not ok']
    ]);
    expect(find.text('Report sent. Thank you.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the contact page links to the terms', (tester) async {
    size(tester, const Size(700, 1800));
    await tester.pumpWidget(app(Scaffold(body: ContactScreen(apiService: _Api()))));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextButton, 'Terms of Service'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Privacy Policy'), findsOneWidget);
  });

  testWidgets('picking FTC greys out both forms when the server has it off', (tester) async {
    size(tester, const Size(390, 1800));
    final api = _Api()
      ..loggedIn = false
      ..ftc = false;
    await tester.pumpWidget(app(Scaffold(body: LoginScreen(apiService: api, onLoginSuccess: () {}))));
    await tester.pumpAndSettle();
    final notice = find.byKey(const Key('ftc-off-notice'));
    ObsidianGlassCard submit(IconData icon) => tester.widget<ObsidianGlassCard>(find.widgetWithIcon(ObsidianGlassCard, icon));
    Future<void> pick(String from, String to) async {
      await tester.tap(find.textContaining('$from (FIRST'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('$to (FIRST').last);
      await tester.pumpAndSettle();
    }

    await tester.enterText(find.byType(TextFormField).first, 'root');
    expect(notice, findsNothing);
    await pick('FRC', 'FTC');
    expect(notice, findsOneWidget);
    expect(submit(Icons.login_rounded).onTap, isNull);
    expect(find.byType(TextFormField).first.hitTestable(), findsNothing);
    await pick('FTC', 'FRC');
    expect(notice, findsNothing);
    expect(submit(Icons.login_rounded).onTap, isNotNull);
    expect(find.text('root'), findsOneWidget, reason: 'what was typed is kept');

    // A superadmin can still get in.
    await pick('FRC', 'FTC');
    await tester.tap(find.text('Superadmin sign-in'));
    await tester.pumpAndSettle();
    expect(notice, findsNothing);
    expect(submit(Icons.login_rounded).onTap, isNotNull);

    await tester.tap(find.text('Create Account'));
    await tester.pumpAndSettle();
    expect(notice, findsNothing);
    await pick('FRC', 'FTC');
    expect(notice, findsOneWidget);
    expect(find.text('Superadmin sign-in'), findsNothing);
    expect(submit(Icons.person_add_rounded).onTap, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sign-up needs a birth date and agreement, and under 13 is refused', (tester) async {
    size(tester, const Size(390, 1800));
    final api = _Api()..loggedIn = false;
    var signedIn = false;
    await tester.pumpWidget(app(Scaffold(body: LoginScreen(apiService: api, onLoginSuccess: () => signedIn = true))));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextButton, 'Terms of Service'), findsOneWidget);
    await tester.tap(find.text('Create Account'));
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'newscout');
    await tester.enterText(fields.at(2), '9999');
    await tester.enterText(fields.at(3), 'secret123');
    await tester.enterText(fields.at(4), 'secret123');

    Future<void> submit() async {
      final button = find.widgetWithIcon(ObsidianGlassCard, Icons.person_add_rounded);
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    Future<void> born(String date) async {
      await tester.enterText(find.byKey(const Key('register-birth-date')), date);
      await tester.pumpAndSettle();
    }

    await submit();
    expect(find.text('Enter your birth date'), findsOneWidget);
    expect(api.checked, isEmpty);
    await born('05172000');
    expect(find.text('05/17/2000'), findsOneWidget);
    await submit();
    expect(find.text('Please agree to the Terms of Service and Privacy Policy'), findsOneWidget);
    expect(api.registrations, 0);
    await tester.tap(find.byKey(const Key('register-terms')));
    await tester.pumpAndSettle();
    await submit();
    expect(api.registrations, 1);
    expect(signedIn, isTrue);
    expect(api.registeredBirthDate, DateTime(2000, 5, 17));

    await born('05/17/2020');
    await submit();
    expect(api.registrations, 1);
    expect(find.textContaining('would violate our Terms of Service'), findsOneWidget);
    // Another date doesn't get past it. A wrong code doesn't either; a good one does.
    await born('05/17/2010');
    await submit();
    expect(api.registrations, 1);
    Future<void> useCode(String code) async {
      await tester.enterText(find.byKey(const Key('age-block-code')), code);
      await tester.ensureVisible(find.text('Reactivate'));
      await tester.tap(find.text('Reactivate'));
      await tester.pumpAndSettle();
    }

    await useCode('BAD');
    expect(find.text('wrong code'), findsOneWidget);
    await submit();
    expect(api.registrations, 1);
    await useCode('GOOD');
    expect(find.textContaining('would violate our Terms of Service'), findsNothing);
    // The refused date is gone, so pressing the button again can't block the device a second time.
    await submit();
    expect(find.text('Enter your birth date'), findsOneWidget);
    expect(api.registrations, 1);
    await born('05/17/2010');
    await submit();
    expect(api.registrations, 2);
    expect(api.codes, ['BAD', 'GOOD']);
    expect(api.lastAdminCode, isEmpty);

    expect(find.text('FRC (FIRST Robotics Competition)'), findsOneWidget);

    // Every role can enter an approval code.
    expect(find.byKey(const Key('register-admin-code')), findsOneWidget);
    await tester.tap(find.text('Scout'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Admin').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('register-admin-code')), ' ABCD-EFGH-JKMN ');
    await submit();
    expect(api.lastAdminCode, 'ABCD-EFGH-JKMN');

    // Without the other admin's help, they can contact us.
    api.registerResult = const ApiResponse.error(statusCode: 400, message: 'This team already has an admin.', errorCode: 'ADMIN_APPROVAL_NEEDED');
    ScaffoldMessenger.of(tester.element(find.byType(LoginScreen))).clearSnackBars();
    await submit();
    expect(find.text('This team already has an admin.'), findsOneWidget);
    expect(find.widgetWithText(SnackBarAction, 'Contact Us'), findsOneWidget);
  });
}
