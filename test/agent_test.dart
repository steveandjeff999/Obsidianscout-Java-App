import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:obsidianscout_app/widgets/agent/ai_settings_card.dart';
import 'package:obsidianscout_app/data/local_store.dart';
import 'package:obsidianscout_app/models/agent_models.dart';
import 'package:obsidianscout_app/models/api_response.dart';
import 'package:obsidianscout_app/models/config_models.dart';
import 'package:obsidianscout_app/screens/assistant_features_screen.dart';
import 'package:obsidianscout_app/screens/assistant_screen.dart';
import 'package:obsidianscout_app/screens/automations_screen.dart';
import 'package:obsidianscout_app/services/agent_service.dart';
import 'package:obsidianscout_app/services/api_service.dart';
import 'package:obsidianscout_app/services/assistant_engine.dart';
import 'package:obsidianscout_app/services/assistant_engine_host.dart';
import 'package:obsidianscout_app/services/voice_scout.dart';
import 'package:obsidianscout_app/widgets/agent/assistant_visuals.dart';
import 'package:obsidianscout_app/widgets/agent/proposal_card.dart';
import 'package:obsidianscout_app/widgets/agent/proposal_preview.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeApi extends ApiService {
  final Map<String, dynamic> answers;
  final List<(String, String, Object?)> calls = [];
  FakeApi([this.answers = const {}]);

  @override
  bool get localAiEnabled => true;

  @override
  Future<ApiResponse<dynamic>> requestJson(String method, String path, {Map<String, String>? query, Object? body, String? cacheKey}) async {
    calls.add((method, path, body));
    final a = answers['$method $path'];
    if (a is ApiResponse) return a;
    return a == null ? const ApiResponse.error(statusCode: 404, message: 'missing') : ApiResponse.success(a);
  }
}

/// Stands in for the hidden page: records what the app sends and lets a test answer as the page.
class FakeHost implements AssistantEngineHost {
  final List<Map<String, dynamic>> sent = [];
  late void Function(Map<String, dynamic>) toApp;
  late void Function(String) fail;
  bool disposed = false;
  void Function(Map<String, dynamic> message)? onSent;
  Uri? page;

  void say(Map<String, dynamic> m) => toApp({'v': kEngineBridgeVersion, ...m});

  @override
  Widget? get view => null;
  @override
  Future<void> start(Uri page, void Function(Map<String, dynamic>) onMessage, void Function(String) onFailed) async {
    this.page = page;
    toApp = onMessage;
    fail = onFailed;
    scheduleMicrotask(() => say({'type': 'ready'}));
  }

  @override
  Future<void> runScript(String script) async {
    final arg = script.substring(script.indexOf('receive(') + 8, script.lastIndexOf(')'));
    final m = Map<String, dynamic>.from(jsonDecode(jsonDecode(arg) as String) as Map);
    sent.add(m);
    onSent?.call(m);
  }

  @override
  Future<void> dispose() async => disposed = true;
}

Widget host(Widget child) => MaterialApp(home: Scaffold(body: child));

Future<void> bigScreen(WidgetTester t) async {
  t.view.physicalSize = const Size(1000, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

Map<String, dynamic> proposal({String status = 'pending', bool mine = false, bool canReview = true, String view = 'field_table'}) => {
      'id': 'p1', 'kind': 'assignments', 'title': 'Cover quals', 'status': status, 'mine': mine, 'canReview': canReview, 'fingerprint': 'fp',
      'preview': {'summary': 'Adds 1', 'counts': {'added': 1}, 'warnings': [], 'view': view, 'data': {'rows': [{'field': 'A', 'after': 'B', 'change': 'add'}]}},
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    LocalStore.debugForcePrefsBackend = true;
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(() => LocalStore.debugForcePrefsBackend = false);

  group('engine request list', () {
    test('allows what the tools use', () {
      for (final (m, p) in [
        ('GET', '/api/settings'), ('GET', '/api/teams?eventKey=2026test'), ('GET', '/api/matches/predict?matchKey=a&eventKey=b'),
        ('GET', '/api/assignments/shifts?eventKey=x'), ('GET', '/api/auth/me'), ('GET', '/api/local-ai/manifest'), ('POST', '/api/local-ai/model-pass'), ('POST', '/api/agent/turn/stream'), ('POST', '/api/agent/proposals'),
        ('PUT', '/api/agent/proposals/0b7d-12'), ('POST', '/api/agent/proposals/0b7d-12/withdraw'), ('get', '/api/events?year=2026&cached=1'), //
      ]) {
        expect(engineRequestAllowed(m, p), isTrue, reason: '$m $p');
      }
    });
    test('refuses everything else', () {
      for (final (m, p) in [
        ('POST', '/api/agent/proposals/0b7d-12/approve'), ('POST', '/api/agent/proposals/0b7d-12/submit'), ('PUT', '/api/settings'), ('GET', '/api/users'),
        ('PUT', '/api/local-ai/external'), ('POST', '/api/local-ai/external/voice-token'), ('GET', '/api/teams/../users'), ('GET', '/api/teams%2f..%2fusers'),
        ('GET', '//evil.example/api/teams'), ('GET', 'https://evil.example/api/teams'), ('GET', '@evil.example/api/teams'), ('GET', '/api/teams\n'), ('GET', '/api/teams#x'),
        ('DELETE', '/api/agent/proposals/0b7d-12'), ('PUT', '/api/agent/proposals/../../users'), //
      ]) {
        expect(engineRequestAllowed(m, p), isFalse, reason: '$m $p');
      }
    });
  });

  testWidgets('an outside AI key needs the user to say they are 18 or older', (t) async {
    await bigScreen(t);
    final api = FakeApi({
      'GET /api/local-ai/external': {'configured': false, 'adultConfirmed': false},
      'PUT /api/local-ai/external/adult': {'adultConfirmed': true},
    });
    await t.pumpWidget(host(SingleChildScrollView(child: AiConfigForm(service: AgentService(api)))));
    await t.pumpAndSettle();
    final save = find.widgetWithText(FilledButton, 'Save');
    expect(t.widget<FilledButton>(save).onPressed, isNull);
    await t.tap(find.byKey(const Key('ai-adult')));
    await t.pumpAndSettle();
    expect(api.calls.last.$2, '/api/local-ai/external/adult');
    expect(t.widget<FilledButton>(save).onPressed, isNotNull);
  });

  test('chunks never split a character', () {
    const text = 'ab😀cd😀';
    final parts = engineChunks(text, 3).toList();
    expect(parts.join(), text);
    for (final p in parts) {
      expect(utf8.decode(utf8.encode(p)), p);
    }
  });

  group('engine', () {
    test('loads, forwards requests with the session, asks and answers', () async {
      final h = FakeHost();
      final requests = <http.BaseRequest>[];
      final api = FakeApi({'GET /api/auth/me': {'user': {'userId': 'u'}}});
      final engine = AssistantEngine(api, host: () => h, client: () => MockClient.streaming((r, body) async {
            requests.add(r);
            return http.StreamedResponse(Stream.fromIterable([utf8.encode('{"a":"é'), utf8.encode('"}')]), 200, headers: {'content-type': 'application/json'});
          }));
      h.onSent = (m) {
        if (m['type'] == 'load') {
          h.say({'type': 'http', 'id': 'r1', 'method': 'GET', 'path': '/api/settings'});
          h.say({'type': 'http', 'id': 'r2', 'method': 'GET', 'path': '/api/users'});
        }
        if (m['type'] == 'end') h.say({'type': 'loaded', 'callId': 'c1', 'context': {'eventKey': '2026test', 'teams': 3}, 'suggestions': [{'text': 'Hi', 'route': {'tool': 'x'}}]});
        if (m['type'] == 'ask') {
          h.say({'type': 'event', 'callId': m['callId'], 'event': {'type': 'status', 'text': 'Working'}});
          h.say({'type': 'ask', 'callId': m['callId'], 'askId': 'q1', 'question': 'Which?', 'options': ['a']});
        }
        if (m['type'] == 'reply') h.say({'type': 'answer', 'callId': 'c2', 'message': {'role': 'assistant', 'content': m['answer']}, 'context': {}});
      };
      final loaded = await engine.load(lang: 'en', kinds: []);
      expect(h.page!.path, '/assistant-engine');
      expect(loaded.context.eventKey, '2026test');
      expect(loaded.suggestions.single.route, {'tool': 'x'});
      expect(requests.single.url.path, '/api/settings');
      expect(requests.single.headers['X-Requested-With'], 'XMLHttpRequest');
      expect(h.sent.where((m) => m['type'] == 'chunk').map((m) => m['text']).join(), '{"a":"é"}');
      expect(h.sent.any((m) => m['type'] == 'fail' && m['id'] == 'r2'), isTrue);

      final events = <String>[];
      final answer = await engine.ask(question: 'q', history: [], onEvent: (e) => events.add('${e['text']}'), onQuestion: (q) => engine.reply(q.askId, 'a'));
      expect(events, ['Working']);
      expect(answer.message['content'], 'a');
      await engine.stop();
      expect(h.disposed, isTrue);
    });

    test('a page that dies ends the question instead of hanging', () async {
      final h = FakeHost();
      final engine = AssistantEngine(FakeApi({'GET /api/auth/me': {}}), host: () => h);
      await engine.start();
      final pending = engine.ask(question: 'q', history: [], onEvent: (_) {}, onQuestion: (_) {});
      final check = expectLater(pending, throwsA(isA<EngineException>().having((e) => e.engineDown, 'engineDown', true)));
      h.fail('crashed');
      await check;
      expect(engine.running, isFalse);
    });

    test('a page that never answers times out', () async {
      final h = FakeHost();
      final engine = AssistantEngine(FakeApi(), host: () => _SilentHost(h), startTimeout: const Duration(milliseconds: 20));
      await expectLater(engine.start(), throwsA(isA<EngineException>()));
    });
  });

  test('push taps open the right page', () {
    expect(agentPushTarget({'type': 'agent_proposal', 'url': '/agent-review?id=abc'})!.proposalId, 'abc');
    expect(agentPushTarget({'type': 'agent_proposal_decided', 'url': '/agent-review'})!.proposalId, isNull);
    expect(agentPushTarget({'type': 'agent_digest', 'url': '/automations'})!.automations, isTrue);
    expect(agentPushTarget({'type': 'chat', 'groupName': 'general'}), isNull);
  });

  test('answers split from their reasoning; refresh questions', () {
    expect(splitThought('<thought>hm</thought>Yes').thought, 'hm');
    expect(splitThought('<thought>hm</thought>Yes').answer, 'Yes');
    expect(splitThought('<thought>still going').answer, '');
    expect(splitThought('Yes').answer, 'Yes');
    expect(asksForRefresh('check again'), isTrue);
    expect(asksForRefresh('Who is best?'), isFalse);
  });

  test('chart specs of every age read into one shape', () {
    final old = ChartSpec.parse({'type': 'bar', 'x': [254, 148], 'y': [3, 4], 'yTitle': 'Auto'})!;
    expect(old.series.single.y, [3, 4]);
    expect(old.categories, ['254', '148']);
    final gaps = ChartSpec.parse({'type': 'line', 'series': [
      {'name': 'a', 'x': ['Q1', 'Q10'], 'y': [1, 2]},
      {'name': 'b', 'x': ['Q2'], 'y': [5]},
    ]})!;
    expect(gaps.categories, ['Q1', 'Q2', 'Q10']);
    expect(gaps.series[0].y, [1, null, 2]);
    expect(gaps.series[1].y, [null, 5, null]);
    expect(ChartSpec.parse({'type': 'scatter', 'series': [{'x': [1], 'y': [2], 'text': ['254']}]})!.points.single.name, '254');
    expect(ChartSpec.parse({'type': 'pie', 'labels': ['a'], 'values': [1]})!.series.single.y, [1]);
    expect(ChartSpec.parse({'type': 'bar'}), isNull);
    expect(ChartSpec.parse('x'), isNull);
  });

  testWidgets('every chart kind draws', (t) async {
    await bigScreen(t);
    final series = [for (final n in ['a', 'b']) {'name': n, 'x': ['p', 'q', 'r'], 'y': [1, -2, 3]}];
    for (final spec in [
      for (final type in ['bar', 'groupedBar', 'stackedBar', 'line', 'box', 'unknownKind']) {'type': type, 'title': type, 'series': series},
      {'type': 'line', 'series': [{'name': 'one', 'x': ['Q1'], 'y': [1]}]},
      {'type': 'scatter', 'points': [{'x': 1, 'y': 2, 'name': '254'}]},
      {'type': 'radar', 'theta': ['p', 'q', 'r'], 'series': [{'name': 'a', 'r': [1, 2, 3]}]},
      {'type': 'pie', 'labels': ['a', 'b'], 'values': [1, 2]},
      {'type': 'donut', 'labels': ['a', 'b'], 'values': [1, 2]},
    ]) {
      await t.pumpWidget(host(SingleChildScrollView(child: AssistantChart(spec: ChartSpec.parse(spec)!))));
      await t.pump(const Duration(milliseconds: 300));
      expect(t.takeException(), isNull, reason: '${spec['type']}');
    }
  });

  testWidgets('a long, uneven table folds and does not break', (t) async {
    await bigScreen(t);
    await t.pumpWidget(host(SingleChildScrollView(
        child: AssistantTable(title: 'T', table: {'columns': ['Team', 'Avg'], 'rows': [for (var i = 0; i < 20; i++) i.isEven ? ['row$i', 1.5, 'extra'] : ['row$i']]}))));
    expect(find.text('row11'), findsOneWidget);
    expect(find.text('row12'), findsNothing);
    await t.tap(find.text('Show all 20'));
    await t.pump();
    expect(find.text('row19'), findsOneWidget);
  });

  group('proposal cards', () {
    test('who may do what', () {
      final reviewer = AgentProposal(proposal());
      expect([reviewer.canApprove, reviewer.canReject, reviewer.canWithdraw], [true, true, false]);
      final owner = AgentProposal(proposal(mine: true, canReview: false));
      expect([owner.canApprove, owner.canReject, owner.canWithdraw], [false, false, true]);
      final done = AgentProposal(proposal(status: 'applied'));
      expect([done.canApprove, done.canReject, done.canWithdraw], [false, false, false]);
    });

    testWidgets('no approve button for a change this version cannot show', (t) async {
      await bigScreen(t);
      final service = AgentService(FakeApi());
      Future<int> buttons(Map<String, dynamic> p) async {
        await t.pumpWidget(host(SingleChildScrollView(child: ProposalCard(key: UniqueKey(), proposal: AgentProposal(p), service: service, onChanged: (_) {}))));
        await t.pump();
        return find.textContaining('Approve').evaluate().length;
      }

      expect(await buttons(proposal()), greaterThan(0));
      expect(await buttons(proposal(view: 'something_new')), 0);
    });

    test('approving sends the preview that was on screen', () async {
      final api = FakeApi({'POST /api/agent/proposals/p1/approve': proposal(status: 'applied')});
      final res = await AgentService(api).act(AgentProposal(proposal()), 'approve');
      expect(res.data!.status, 'applied');
      expect(api.calls.single.$3, {'fingerprint': 'fp'});
    });
  });

  testWidgets('the features page lists drafts and answers, and every sample previews', (t) async {
    await bigScreen(t);
    final api = FakeApi({
      'GET /api/agent/kinds': [{'id': 'assignments', 'label': 'Assign scouts', 'canDraft': false, 'group': 'ops', 'examples': ['Cover Q1']}],
      'GET /api/local-ai/external': {'configured': true, 'provider': 'gemini', 'model': 'm'},
    });
    await t.runAsync(() async {
      await t.pumpWidget(host(AssistantFeaturesScreen(apiService: api)));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await t.pump();
    expect(find.text('Assign scouts'), findsOneWidget);
    expect(find.textContaining('Not available to your role'), findsOneWidget);
    expect(find.text('Scouting coverage'), findsOneWidget);

    late Map<String, dynamic> samples;
    await t.runAsync(() async {
      samples = (jsonDecode(await DefaultAssetBundle.of(t.element(find.byType(AssistantFeaturesScreen))).loadString('assets/agent/assistant_features.json')) as Map)['samples'] as Map<String, dynamic>;
    });
    for (final MapEntry(:key, :value) in samples.entries) {
      final preview = Map<String, dynamic>.from(value as Map);
      expect(ProposalPreview.knownViews, contains(preview['view']), reason: key);
      await t.pumpWidget(host(SingleChildScrollView(child: ProposalPreview(key: UniqueKey(), preview: preview))));
      expect(t.takeException(), isNull, reason: key);
    }
  });

  testWidgets('automations: list, filter and save', (t) async {
    await bigScreen(t);
    final api = FakeApi({
      'GET /api/agent/automations/triggers': [{'id': 'schedule', 'label': 'On a schedule'}, {'id': 'new_matches', 'label': 'New matches'}],
      'GET /api/agent/automations': [{'id': 'a1', 'name': 'Coverage', 'instruction': 'Check', 'triggerType': 'schedule', 'intervalMinutes': 30, 'enabled': true, 'canEdit': true}],
      'POST /api/agent/automations': {'id': 'a2'},
    });
    await t.pumpWidget(host(AutomationsScreen(apiService: api)));
    await t.pumpAndSettle();
    expect(find.text('Coverage'), findsOneWidget);
    await t.tap(find.text('Paused'));
    await t.pump();
    expect(find.text('Coverage'), findsNothing);
    await t.tap(find.text('Assign scouts to new matches'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Save'));
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    final body = api.calls.firstWhere((c) => c.$1 == 'POST').$3! as Map;
    expect(body['triggerType'], 'new_matches');
    expect(body['executionMode'], 'approval');
    expect(body['cooldownMinutes'], 2);
    expect(body['eventKey'], '', reason: 'null would keep the old event');
  });

  test('daily times are stored in UTC', () {
    final day = DateTime(2026, 3, 1);
    final utc = DateTime(2026, 3, 1, 8, 5).toUtc();
    expect(localTimeToUtc(const TimeOfDay(hour: 8, minute: 5), day), '${'${utc.hour}'.padLeft(2, '0')}:${'${utc.minute}'.padLeft(2, '0')}');
  });

  group('chat', () {
    testWidgets('asks through the engine and saves the thread', (t) async {
      await bigScreen(t);
      final h = FakeHost();
      final api = FakeApi({
        'GET /api/auth/me': {'user': {}},
        'GET /api/local-ai/external': {'configured': true, 'provider': 'gemini', 'model': 'm'},
        'GET /api/agent/kinds': [],
        'GET /api/assistant/threads': [],
        'POST /api/assistant/threads': {'id': 't1', 'updatedAt': 1},
        'PUT /api/assistant/threads/t1': {'id': 't1', 'updatedAt': 2},
      });
      h.onSent = (m) {
        if (m['type'] == 'models') h.say({'type': 'models', 'callId': m['callId'], 'selected': 'external', 'models': [{'id': 'external', 'name': 'External API (Gemini)', 'external': true, 'status': 'supported', 'downloaded': true}]});
        if (m['type'] == 'load') h.say({'type': 'loaded', 'callId': m['callId'], 'context': {'eventKey': '2026test', 'teams': 2, 'entries': 5}, 'suggestions': []});
        if (m['type'] == 'ask') {
          h.say({'type': 'answer', 'callId': m['callId'], 'context': {'eventKey': '2026test'}, 'message': {
            'role': 'assistant', 'content': '<thought>secret</thought>Team 148 leads.', 'steps': [{'name': 'top_teams', 'status': 'done'}],
            'display': [{'tool': 'top_teams', 'title': 'Top', 'table': {'columns': ['Team'], 'rows': [[148]]}}, {'tool': 'p', 'proposal': proposal(status: 'draft', mine: true)}],
          }});
        }
      };
      final engine = AssistantEngine(api, host: () => h);
      await t.pumpWidget(host(AssistantScreen(apiService: api, engine: engine)));
      await t.pumpAndSettle();
      expect(find.textContaining('2 teams with data'), findsOneWidget);
      await t.enterText(find.byType(TextField).last, 'Who is best?');
      await t.tap(find.byIcon(Icons.arrow_upward_rounded));
      await t.pumpAndSettle();
      expect(find.text('Who is best?'), findsOneWidget);
      expect(find.textContaining('Team 148 leads.', findRichText: true), findsOneWidget);
      expect(find.text('Cover quals'), findsOneWidget);
      final saved = api.calls.lastWhere((c) => c.$1 == 'PUT').$3! as Map;
      expect(jsonDecode(saved['messagesJson'] as String), hasLength(2));
      await engine.stop();
    });

    testWidgets('without a key or a usable model it points to settings', (t) async {
      await bigScreen(t);
      final h = FakeHost();
      h.onSent = (m) => h.say({'type': 'models', 'callId': m['callId'], 'models': [{'id': 'big', 'name': 'Big', 'status': 'unsupported', 'reason': 'No GPU'}], 'selected': null});
      final api = FakeApi({'GET /api/local-ai/external': {'configured': false}});
      final engine = AssistantEngine(api, host: () => h);
      await t.pumpWidget(host(AssistantScreen(apiService: api, engine: engine, onOpenSettings: () {})));
      await t.pumpAndSettle();
      expect(find.text('Add an AI provider'), findsOneWidget);
      expect(find.text('Big: No GPU'), findsOneWidget);
      await engine.stop();
    });

    testWidgets('without a key, an on-device model downloads after a yes and then answers', (t) async {
      await bigScreen(t);
      final h = FakeHost();
      var saved = false;
      String? using;
      final api = FakeApi({'GET /api/auth/me': {}, 'GET /api/local-ai/external': {'configured': false}, 'GET /api/assistant/threads': []});
      void models(Map<String, dynamic> m) => h.say({'type': 'models', 'callId': m['callId'], 'selected': 'lite', 'models': [
            {'id': 'lite', 'name': 'Lite', 'detail': '1B', 'status': 'supported', 'downloadBytes': 1610612736, 'downloaded': saved}]});
      h.onSent = (m) {
        switch (m['type']) {
          case 'models': models(m);
          case 'load': h.say({'type': 'loaded', 'callId': m['callId'], 'context': {}, 'suggestions': []});
          case 'use':
            using = m['callId'] as String;
            h.say({'type': 'event', 'callId': using, 'event': {'type': 'progress', 'name': 'Lite', 'ratio': 0.5, 'loaded': 805306368, 'total': 1610612736}});
          case 'ask': h.say({'type': 'answer', 'callId': m['callId'], 'context': {}, 'message': {'role': 'assistant', 'content': 'Local answer'}});
        }
      };
      final engine = AssistantEngine(api, host: () => h);
      await t.pumpWidget(host(AssistantScreen(apiService: api, engine: engine)));
      await t.pumpAndSettle();
      expect(find.text('Choose a model'), findsOneWidget);

      await t.enterText(find.byType(TextField).last, 'Hello');
      await t.tap(find.byIcon(Icons.arrow_upward_rounded));
      await t.pumpAndSettle();
      expect(h.sent.any((m) => m['type'] == 'ask'), isFalse);
      await t.tap(find.text('Lite'));
      await t.pumpAndSettle();
      expect(find.textContaining('1.5 GB'), findsOneWidget);
      expect(using, isNull);
      await t.tap(find.text('Download'));
      await t.pump(const Duration(seconds: 1));
      expect(find.textContaining('768 MB / 1.5 GB'), findsOneWidget);

      saved = true;
      models({'callId': using});
      await t.pumpAndSettle();
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.text('Hello'), findsOneWidget, reason: 'the question waited in the box');
      await t.tap(find.byIcon(Icons.arrow_upward_rounded));
      await t.pumpAndSettle();
      expect(find.textContaining('Local answer', findRichText: true), findsOneWidget);
      await engine.stop();
    });

    testWidgets('when the page cannot start, the website is offered', (t) async {
      await bigScreen(t);
      final api = FakeApi({'GET /api/local-ai/external': {'configured': true}, 'GET /api/assistant/threads': []});
      final engine = AssistantEngine(api, host: () => _SilentHost(FakeHost()), startTimeout: const Duration(milliseconds: 20));
      await t.pumpWidget(host(AssistantScreen(apiService: api, engine: engine)));
      await t.pumpAndSettle(const Duration(milliseconds: 50));
      expect(find.text('Open in browser'), findsOneWidget);
    });

    testWidgets('a failed question stays in the box', (t) async {
      await bigScreen(t);
      final h = FakeHost();
      final api = FakeApi({'GET /api/auth/me': {}, 'GET /api/local-ai/external': {'configured': true}, 'GET /api/assistant/threads': []});
      h.onSent = (m) {
        if (m['type'] == 'load') h.say({'type': 'loaded', 'callId': m['callId'], 'context': {}, 'suggestions': []});
        if (m['type'] == 'ask') h.say({'type': 'failed', 'callId': m['callId'], 'message': 'Quota used up'});
      };
      final engine = AssistantEngine(api, host: () => h);
      await t.pumpWidget(host(AssistantScreen(apiService: api, engine: engine)));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField).last, 'Hello');
      await t.tap(find.byIcon(Icons.arrow_upward_rounded));
      await t.pumpAndSettle();
      expect(find.text('Quota used up'), findsOneWidget);
      expect(find.text('Hello'), findsOneWidget);
      await engine.stop();
    });
  });

  group('voice', () {
    ScoutingFieldModel field(String id, String type, {int? min, int? max, List<String> options = const []}) => ScoutingFieldModel(
        id: id, label: 'L$id', type: type, min: min, max: max, options: [for (final o in options) ScoutingOptionModel(label: 'Label $o', value: o)]);

    test('values follow the field', () {
      final counter = field('c', 'counter', min: 0, max: 10);
      expect(voiceFieldValue(counter, 4, '2', add: true).value, 6);
      expect(voiceFieldValue(counter, 9, '5', add: true).value, 10);
      expect(voiceFieldValue(counter, 4, 'two').error, isNotNull);
      expect(voiceFieldValue(field('b', 'checkbox'), false, 'Yes').value, true);
      expect(voiceFieldValue(field('s', 'select', options: ['l1']), null, 'label L1').value, 'l1');
      expect(voiceFieldValue(field('s', 'select', options: ['l1']), null, 'l9').error, isNotNull);
      expect(voiceFieldValue(field('m', 'multiselect', options: ['a', 'b']), null, 'a, Label b, z').value, ['a', 'b']);
      expect(voiceFieldValue(field('t', 'textarea'), 'fast', 'tippy', add: true).value, 'fast tippy');
    });

    test('calls fill the form, queue questions and keep a bounded log', () {
      final data = <String, Object?>{'c': 1};
      final fields = [field('c', 'counter'), field('photo', 'image')];
      final v = VoiceScout(
          service: AgentService(FakeApi()),
          form: VoiceScoutForm(fields: () => fields, read: (id) => data[id], write: (id, x) => data[id] = x, switchPhase: (p) => p == 'teleop', phases: const []));
      expect(v.handleCall('set_fields', {'updates': [{'field_id': 'c', 'value': '2', 'mode': 'add'}]})['ok'], isTrue);
      expect(data['c'], 3);
      expect(v.handleCall('set_fields', {'updates': [{'field_id': 'photo', 'value': 'x'}]})['ok'], isFalse);
      expect(v.handleCall('switch_phase', {'phase': 'TELEOP'})['ok'], isTrue);
      expect(v.handleCall('switch_phase', {'phase': 'lunch'})['ok'], isFalse);
      expect(v.handleCall('approve_everything', {})['ok'], isFalse);

      final id = v.handleCall('ask_question', {'question': 'How many?', 'field_id': 'c'})['question_id'];
      expect(v.openQuestions.single.id, id);
      expect(v.answer(v.openQuestions.single, 'lots'), isNotNull);
      expect(v.answer(v.openQuestions.single, '7'), isNull);
      expect(data['c'], 7);
      expect(v.openQuestions, isEmpty);

      v.handleMessage({'serverContent': {'inputTranscription': {'text': 'two '}}});
      v.handleMessage({'serverContent': {'inputTranscription': {'text': 'more'}}});
      expect(v.log.last['text'], 'two more');
      for (var i = 0; i < 400; i++) {
        v.handleCall('switch_phase', {'phase': 'x' * 900});
      }
      expect(v.log, hasLength(VoiceScout.maxLog));
      expect(v.log.every((r) => r['text']!.length <= VoiceScout.maxText), isTrue);
      v.reset();
      expect(v.log, isEmpty);

      // Undoing a cleared form.
      v.handleCall('ask_question', {'question': 'Which side?', 'field_id': 'c'});
      final before = v.log.length;
      final restore = v.snapshot();
      v.reset();
      expect(v.openQuestions, isEmpty);
      restore();
      expect(v.log, hasLength(before));
      expect(v.openQuestions.single.question, 'Which side?');
      v.dispose();
    });

    test('the session only describes fields it can fill', () {
      final setup = voiceSetup('gemini-live-1', [field('c', 'counter', min: 0)], const [{'id': 'auto', 'label': 'Auto'}]);
      final text = jsonEncode(setup);
      expect(text, contains('models/gemini-live-1'));
      expect(text, contains('set_fields'));
      expect(text, contains('switch_phase'));
    });
  });
}

class _SilentHost extends FakeHost {
  _SilentHost(FakeHost _);
  @override
  Future<void> start(Uri page, void Function(Map<String, dynamic>) onMessage, void Function(String) onFailed) async {}
}
