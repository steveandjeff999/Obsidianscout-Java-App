import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:obsidianscout_app/models/api_response.dart';
import 'package:obsidianscout_app/screens/guest_link_screen.dart';
import 'package:obsidianscout_app/screens/guest_scout_screen.dart';
import 'package:obsidianscout_app/screens/login_screen.dart';
import 'package:obsidianscout_app/services/api_service.dart';
import 'package:obsidianscout_app/services/guest_service.dart';
import 'package:obsidianscout_app/widgets/guest_links_card.dart';
import 'package:obsidianscout_app/widgets/obsidian_feedback.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/guest_fakes.dart';

class _AdminApi extends ApiService {
  final List<(String, String, Object?)> calls = [];
  bool offered = true;
  List<Map<String, dynamic>> links = [];

  @override
  bool hasFeature(String key) => true;

  @override
  Future<ApiResponse<dynamic>> requestJson( String method, String path, { Map<String, String>? query, Object? body, String? cacheKey, }) async {
    calls.add((method, path, body));
    if (!offered) return const ApiResponse.error(statusCode: 404, message: 'Not found');
    if (path == '/api/guest-links/fields') {
      return const ApiResponse.success({
        'match': [
          {'id': 'auto', 'label': 'Auto pieces', 'type': 'counter', 'options': [], 'available': true},
          {'id': 'driver', 'label': 'Driver', 'type': 'select', 'options': ['Alex', 'Sam'], 'available': true},
          {'id': 'notes', 'label': 'Notes', 'type': 'textarea', 'options': [], 'available': false},
        ],
        'pit': [],
        'qual': [],
      });
    }
    if (method == 'GET') {
      return ApiResponse.success({'links': links, 'pages': ['graphs', 'team'], 'maxDays': 120, 'defaultDays': 7, 'maxActive': 20});
    }
    final link = {
      'id': 'l1',
      'token': guestToken,
      'title': 'Guest link',
      'role': 'SCOUT',
      'forms': ['match'],
      'pages': [],
      'excludedFields': {},
      'hasPin': true,
      'qrOnly': false,
      'createdBy': 'admin',
      'expiresAt': '2030-01-01T00:00:00Z',
      'active': true,
      'revoked': false,
      'entryCount': 0,
    };
    links = [link];
    return ApiResponse.success(link);
  }
}

void main() {
  late FakeGuestServer server;
  late GuestService service;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    server = FakeGuestServer();
    service = GuestService(client: MockClient(server.handle), storage: MemoryGuestStorage());
  });

  void tall(WidgetTester tester) {
    tester.view.physicalSize = const Size(900, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> showForms(WidgetTester tester) async {
    tall(tester);
    await service.open(GuestLinkAddress.parse('https://scout.example/guest#$guestToken')!);
    await tester.pumpWidget(MaterialApp(home: GuestScoutScreen(service: service)));
    await tester.pumpAndSettle();
  }

  Future<void> finish(WidgetTester tester) async {
    ObsidianFeedback.dismiss();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
  }

  Future<void> pick(WidgetTester tester, String label, String option) async {
    await tap(tester, find.widgetWithText(InputDecorator, label).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(option).last);
    await tester.pumpAndSettle();
  }

  testWidgets('shows the server first, then asks for the PIN, then opens the forms', (tester) async {
    tall(tester);
    server.pin = '123456';
    await tester.pumpWidget(MaterialApp(home: GuestLinkScreen(service: service)));
    await tester.enterText(find.byKey(const Key('guest-link')), 'http://scout.example/guest#$guestToken');
    await tap(tester, find.byKey(const Key('guest-link-next')));
    expect(find.byKey(const Key('guest-error')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('guest-link')), 'https://scout.example/guest#$guestToken');
    await tap(tester, find.byKey(const Key('guest-link-next')));
    expect(find.text('scout.example'), findsOneWidget);
    expect(server.requests, isEmpty);

    await tap(tester, find.byKey(const Key('guest-open')));
    await tester.enterText(find.byKey(const Key('guest-pin')), '000000');
    await tap(tester, find.byKey(const Key('guest-open')));
    expect(find.byKey(const Key('guest-error')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('guest-pin')), '123456');
    await tap(tester, find.byKey(const Key('guest-open')));
    await tester.pumpAndSettle();
    expect(find.byType(GuestScoutScreen), findsOneWidget);
    await finish(tester);
  });

  testWidgets('greys out text and photos and sends only the open fields', (tester) async {
    await showForms(tester);
    expect(find.byKey(const Key('guest-closed-notes')), findsOneWidget);
    expect(find.byKey(const Key('guest-closed-photo')), findsOneWidget);
    expect(find.byKey(const Key('guest-closed-climbed')), findsNothing);

    await tap(tester, find.byKey(const Key('guest-save')));
    expect(server.saved, isEmpty);
    ObsidianFeedback.dismiss();

    await pick(tester, 'Match', 'Qualification Match 1');
    await pick(tester, 'Team', '2 - Robots 2');
    await tap(tester, find.byKey(const Key('guest-save')));
    final (path, _, data) = server.saved.single;
    expect(path, 'scouting');
    expect(data, {
      'eventKey': '2026test',
      'targetTeamNumber': 2,
      'matchKey': '2026test_qm1',
      'matchNumber': 1,
      'auto_pieces': 0,
      'climbed': false,
    });
    await finish(tester);
  });

  testWidgets('a whole alliance sends one entry per team', (tester) async {
    server.forms = ['qual'];
    await showForms(tester);
    await tap(tester, find.byKey(const Key('guest-scope-red')));
    await pick(tester, 'Match', 'Qualification Match 1');
    await tap(tester, find.byKey(const Key('guest-save')));
    expect(server.saved.map((s) => s.$3['targetTeamNumber']), [1, 2, 3]);
    await finish(tester);
  });

  testWidgets('an unsent entry is listed until it is sent, and exit warns about it', (tester) async {
    server.forms = ['pit'];
    await showForms(tester);
    await pick(tester, 'Team', '4 - Robots 4');
    server.offline = true;
    await tap(tester, find.byKey(const Key('guest-save')));
    expect(find.byKey(const Key('guest-unsent')), findsOneWidget);
    ObsidianFeedback.dismiss();
    await tap(tester, find.byKey(const Key('guest-exit')));
    expect(find.byType(AlertDialog), findsOneWidget);
    await tap(tester, find.text('Cancel'));
    expect(service.entries, hasLength(1));

    server.offline = false;
    await tap(tester, find.text('Send now'));
    expect(find.byKey(const Key('guest-unsent')), findsNothing);
    await finish(tester);
  });

  testWidgets('a QR-only link has no save button', (tester) async {
    server.qrOnly = true;
    await showForms(tester);
    expect(find.byKey(const Key('guest-save')), findsNothing);
    expect(find.byKey(const Key('guest-qr')), findsOneWidget);
    await finish(tester);
  });

  testWidgets('the sign-in screen offers guest links, except when adding an account', (tester) async {
    tall(tester);
    final api = ApiService();
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: LoginScreen(apiService: api, onLoginSuccess: () {}, guestService: service))));
    await tester.pump(const Duration(seconds: 1));
    await tap(tester, find.byKey(const Key('guest-link-entry')));
    await tester.pumpAndSettle();
    expect(find.byType(GuestLinkScreen), findsOneWidget);

    await tester.pumpWidget(MaterialApp(
        key: UniqueKey(),
        home: Scaffold(body: LoginScreen(apiService: api, onLoginSuccess: () {}, addAccountMode: true, guestService: service))));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const Key('guest-link-entry')), findsNothing);
    await finish(tester);
  });

  testWidgets('admins confirm the fields before a link is created', (tester) async {
    tall(tester);
    final api = _AdminApi();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: GuestLinksCard(apiService: api)))));
    await tester.pumpAndSettle();
    await tap(tester, find.byKey(const Key('guest-link-create')));
    await tester.pumpAndSettle();
    expect(find.text('Driver (Alex, Sam)'), findsOneWidget);

    await tap(tester, find.byKey(const Key('guest-link-save')));
    expect(find.byKey(const Key('guest-link-error')), findsOneWidget);
    expect(api.calls.where((c) => c.$1 == 'POST'), isEmpty);

    await tap(tester, find.byKey(const Key('guest-field-match-driver')));
    await tap(tester, find.byKey(const Key('guest-link-confirm')));
    await tap(tester, find.byKey(const Key('guest-link-save')));
    await tester.pumpAndSettle();
    final body = api.calls.singleWhere((c) => c.$1 == 'POST').$3 as Map;
    expect(body['role'], 'SCOUT');
    expect(body['pin'], matches(r'^\d{6}$'));
    expect(body['excludedFields'], {'match': ['driver'], 'pit': [], 'qual': []});
    expect(body['confirmedNoPersonalDetails'], true);
    expect(find.byKey(const Key('guest-link-url')), findsOneWidget);
    await finish(tester);
  });

  testWidgets("the admin card stays hidden where guest links aren't offered", (tester) async {
    final api = _AdminApi()..offered = false;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: GuestLinksCard(apiService: api))));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('guest-link-create')), findsNothing);
  });

  testWidgets('fits a small phone, in both reading directions', (tester) async {
    tester.view.physicalSize = const Size(360, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    server.pages = ['graphs', 'projected-rankings'];
    await service.open(GuestLinkAddress.parse('https://scout.example/guest#$guestToken')!);
    server.offline = true;
    await service.save('match', [{'targetTeamNumber': 1, 'matchKey': '2026test_qm1'}]);
    server.offline = false;
    server.refuse = (410, 'GUEST_LINK_GONE');
    final api = _AdminApi();
    await api.requestJson('POST', '/api/guest-links');
    for (final direction in TextDirection.values) {
      Widget app(Widget home) => MaterialApp(
          key: UniqueKey(), builder: (_, child) => Directionality(textDirection: direction, child: child!), home: home);
      await tester.pumpWidget(app(GuestScoutScreen(service: service)));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -3000));
      await tester.pumpAndSettle();
      expect(find.byType(ActionChip), findsNWidgets(2));
      await tester.pumpWidget(app(GuestLinkScreen(service: service)));
      await tester.pumpAndSettle();
      await tester.pumpWidget(app(Scaffold(body: SingleChildScrollView(child: GuestLinksCard(apiService: api)))));
      await tester.pumpAndSettle();
      await tap(tester, find.text('Edit'));
      await tester.pumpAndSettle();
      expect(find.byType(GuestLinkEditor), findsOneWidget);
    }
    await finish(tester);
  });
}
