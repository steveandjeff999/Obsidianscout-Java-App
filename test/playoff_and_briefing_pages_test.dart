import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obsidianscout_app/data/local_store.dart';
import 'package:obsidianscout_app/models/team_match_models.dart';
import 'package:obsidianscout_app/screens/match_briefing_screen.dart';
import 'package:obsidianscout_app/screens/playoff_bracket_screen.dart';
import 'package:obsidianscout_app/models/api_response.dart';
import 'package:obsidianscout_app/services/api_service.dart';
import 'package:obsidianscout_app/shell/shell_screen_registry.dart';
import 'package:obsidianscout_app/widgets/calendar_sheet.dart';
import 'package:obsidianscout_app/widgets/obsidian_feedback.dart';
import 'package:obsidianscout_app/widgets/undoable_delete.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Answers from a map of path to JSON instead of a server.
class _FakeApi extends ApiService {
  final Map<String, Object?> answers;
  final List<String> asked = [];
  _FakeApi(this.answers);

  @override
  Future<List<EventModel>> fetchEvents({int? year}) async => [];

  @override
  Future<String?> fetchCurrentEventKey() async => '2026test';

  @override
  Future<ApiResponse<dynamic>> requestJson(String method, String path, {Map<String, String>? query, Object? body, String? cacheKey}) async {
    asked.add('$method $path ${query ?? ''}');
    final answer = answers[path];
    return answer == null ? const ApiResponse.error(message: 'no answer') : ApiResponse.success(jsonDecode(jsonEncode(answer)));
  }
}

Map<String, dynamic> _alliance(int seed) => {
      'seed': seed,
      'score': 100 - seed * 5,
      'scoreSd': 20,
      'teams': [for (var i = 1; i <= 3; i++) {'teamNumber': seed * 10 + i, 'role': 'member', 'playing': true}],
    };

Map<String, dynamic> _team(int n, {bool us = false}) => {
      'teamNumber': n,
      'nickname': 'Robots $n',
      'isUs': us,
      'points': 41.5,
      'pointsRank': 2,
      'matchesScouted': 3,
      'scoutedAverage': 40,
      'low': 38,
      'high': 43,
      'consistency': 'steady',
      'climb': [{'label': 'Climb', 'value': 'Deep 3/3'}],
      'problems': [],
      'pit': [],
      'notes': [{'source': 'pit', 'text': 'neat wiring'}],
    };

Future<void> _show(WidgetTester tester, Widget page) async {
  tester.view.physicalSize = const Size(400, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: page)));
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50))); // the device's own storage
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStore.instance.getString('open'); // outside the tests' fake clock
  });

  testWidgets('the bracket says where it comes from and takes picks', (tester) async {
    final api = _FakeApi({
      '/api/playoff-bracket': {
        'eventKey': '2026test',
        'isFtc': false,
        'source': 'schedule',
        'size': 8,
        'alliances': [for (var s = 1; s <= 8; s++) _alliance(s)],
        'results': [],
        'winners': {'1': 8},
        'times': {'2': 1777729693},
        'metrics': ['EPA'],
      },
    });
    await _show(tester, PlayoffBracketScreen(apiService: api, initialEventKey: '2026test'));
    expect(find.textContaining("event's playoff schedule"), findsOneWidget);
    expect(find.text('Match 13'), findsOneWidget);
    expect(find.text('Played'), findsOneWidget);
    expect(find.textContaining('Your pick'), findsNothing);

    await tester.tap(find.text('51 52 53').first);
    await tester.pump();
    expect(find.textContaining('Your pick'), findsOneWidget);
    expect(find.text('Clear my picks'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('without a schedule the bracket says it uses the board', (tester) async {
    final api = _FakeApi({
      '/api/playoff-bracket': {'isFtc': true, 'source': 'board', 'alliances': [_alliance(1), _alliance(2)], 'results': [], 'metrics': []},
    });
    await _show(tester, PlayoffBracketScreen(apiService: api, initialEventKey: '2026test'));
    expect(find.textContaining("hasn't synced yet"), findsOneWidget);
    expect(find.text('Lower bracket'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the briefing shows partners, opponents and the prediction', (tester) async {
    final match = {'matchKey': '2026test_qm5', 'label': 'QM 5', 'compLevel': 'qm', 'time': 1777729693, 'played': false};
    final api = _FakeApi({
      '/api/matches/briefing': {
        'matches': [match],
        'match': match,
        'ourAlliance': 'blue',
        'red': {'color': 'red', 'score': 88.2, 'scoreSd': 20, 'winChance': 0.3, 'teams': [_team(4), _team(5), _team(6)]},
        'blue': {'color': 'blue', 'score': 104.6, 'scoreSd': 20, 'winChance': 0.7, 'teams': [_team(1, us: true), _team(2), _team(3)]},
        'metrics': ['Scouted'],
        'hasStrengths': true,
        'teamsRanked': 30,
        'tracksClimb': true,
        'tracksProblems': true,
      },
    });
    await _show(tester, MatchBriefingScreen(apiService: api));
    expect(find.text('Partners (Blue)'), findsOneWidget);
    expect(find.text('Opponents (Red)'), findsOneWidget);
    expect(find.text('105'), findsOneWidget);
    expect(find.text('70% to win'), findsOneWidget);
    expect(find.text('Steady (38–43)'), findsNWidgets(6));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a small deletion can be undone, and otherwise goes through', (tester) async {
    late BuildContext context;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (c) {
      context = c;
      return const SizedBox();
    }))));
    var deleted = 0;
    void start(String key) => UndoableDelete.start(context, key: key, message: 'Comment deleted', commit: () async {
          deleted++;
          return null;
        }, onChanged: () {});

    start('a');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(UndoableDelete.isPending('a'), isTrue);
    await tester.tap(find.text('Undo'));
    await tester.pump(const Duration(seconds: 9));
    expect(deleted, 0);
    expect(UndoableDelete.isPending('a'), isFalse);

    start('b');
    await tester.pump(const Duration(seconds: 9));
    expect(deleted, 1);
    expect(UndoableDelete.isPending('b'), isFalse);

    // Signing out doesn't wait for the message to go away.
    start('c');
    await UndoableDelete.flush();
    expect(deleted, 2);
    await tester.pump(const Duration(seconds: 9));
    expect(deleted, 2);

    // An ended session can't delete anything, and the next account must not do it instead.
    start('d');
    UndoableDelete.cancelAll('Session expired');
    expect(UndoableDelete.isPending('d'), isFalse);
    await tester.pump(const Duration(seconds: 9));
    expect(deleted, 2);
  });

  testWidgets('tapping Undo twice undoes once', (tester) async {
    late BuildContext context;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (c) {
      context = c;
      return const SizedBox();
    }))));
    var undone = 0;
    ObsidianFeedback.showUndo(context, message: 'Removed', onUndo: () => undone++);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Undo'));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text('Undo'), warnIfMissed: false);
    await tester.pump(const Duration(seconds: 9));
    expect(undone, 1);
  });

  test('pages are reachable by name, and refusals have a reason', () {
    expect(ShellScreenRegistry.indexForPath('/playoff-bracket'), 63);
    expect(ShellScreenRegistry.indexForPath('/match-briefing'), 64);
    final api = ApiService();
    expect(api.pageDenialReason('playoff-bracket'), PageDenial.role);
    expect(api.pageDenialReason('match-checklist'), PageDenial.personal);
    expect(api.pageDenialReason('cluster-management'), PageDenial.superadmin);
  });

  test("addresses Google can't reach", () {
    for (final host in ['localhost', '192.168.1.5', '10.0.0.2', '172.20.1.1', '100.64.0.1', 'scout.local', 'server']) {
      expect(isPrivateHost(host), isTrue, reason: host);
    }
    for (final host in ['obsidianscout.com', '8.8.8.8', '172.32.0.1', 'scout.example.org']) {
      expect(isPrivateHost(host), isFalse, reason: host);
    }
  });
}
