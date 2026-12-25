import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obsidianscout_app/data/local_store.dart';
import 'package:obsidianscout_app/screens/assistant_screen.dart';
import 'package:obsidianscout_app/services/assistant_engine.dart';
import 'package:obsidianscout_app/services/screen_control.dart';
import 'package:obsidianscout_app/shell/shell_screen_registry.dart';
import 'package:obsidianscout_app/widgets/agent/screen_control_panel.dart';
import 'package:obsidianscout_app/theme/obsidian_page_transitions.dart';
import 'package:obsidianscout_app/widgets/obsidian_feedback.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'agent_test.dart' show FakeApi, FakeHost;

class _OpenApi extends FakeApi {
  _OpenApi(super.answers);
  @override
  bool hasPageAccess(String pageId) => true;
}

class _Nav implements AppScreenNavigator {
  @override
  String currentPath = '/dashboard';
  final List<String> opened = [];
  @override
  String get currentTitle => 'Test page';
  @override
  Future<void> open(String path) async {
    opened.add(path);
    currentPath = path;
  }
}

class _Page extends StatefulWidget {
  final List<String> did;
  const _Page(this.did);
  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  bool on = false;
  String color = 'Red';
  double level = 2;
  @override
  Widget build(BuildContext context) => Scaffold(
        body: Row(children: [
          SizedBox(width: 150, child: TextButton(onPressed: () => widget.did.add('menu'), child: const Text('Rankings'))),
          Expanded(
            child: Semantics(
              identifier: kAppPageSemantics,
              container: true,
              explicitChildNodes: true,
              child: ListView(children: [
                Semantics(header: true, child: const Text('Team list')),
                const Text('148 Robowranglers'),
                TextButton(onPressed: () => widget.did.add('details'), child: const Text('Details')),
                TextButton(
                    onPressed: () => showDialog<void>(
                        context: context, builder: (_) => AlertDialog(content: const Text('Really?'), actions: [TextButton(onPressed: () => widget.did.add('dialog'), child: const Text('Yes, go'))])),
                    child: const Text('Open dialog')),
                TextButton(onPressed: () => widget.did.add('save'), child: const Text('Save')),
                TextButton(onPressed: () => widget.did.add('approve'), child: const Text('Approve')),
                TextButton(onPressed: () => widget.did.add('out'), child: const Text('Sign Out')),
                const TextButton(onPressed: null, child: Text('Locked')),
                IconButton(onPressed: () => widget.did.add('icon'), icon: const Icon(Icons.star)),
                TextField(decoration: const InputDecoration(labelText: 'Notes'), onChanged: (v) => widget.did.add('typed $v')),
                const TextField(obscureText: true, decoration: InputDecoration(labelText: 'Secret')),
                CheckboxListTile(value: on, onChanged: (v) => setState(() => on = v!), title: const Text('Playoffs')),
                DropdownButton<String>(
                    value: color, items: [for (final c in ['Red', 'Blue']) DropdownMenuItem(value: c, child: Text(c))], onChanged: (v) => setState(() => color = v!)),
                PopupMenuButton<String>(
                    tooltip: 'More', onSelected: (v) => widget.did.add('menu $v'), itemBuilder: (_) => const [PopupMenuItem(value: 'x', child: Text('Delete'))]),
                Slider(value: level, max: 10, divisions: 10, label: '$level', semanticFormatterCallback: (v) => '${v.round()}', onChanged: (v) => setState(() => level = v)),
                const SizedBox(height: 900),
                TextButton(onPressed: () => widget.did.add('bottom'), child: const Text('Far below')),
              ]),
            ),
          ),
        ]),
      );
}

void main() {
  setUp(() {
    LocalStore.debugForcePrefsBackend = true;
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(() => LocalStore.debugForcePrefsBackend = false);

  test('labels that need a yes, in every language', () {
    for (final l in ['Save', 'Save changes', 'Eliminar', 'מחק', 'Gönder', 'Approve', 'Onayla', '']) {
      expect(isWriteLabel(l), isTrue, reason: l);
    }
    for (final l in ['Details', 'Saved views', 'Rankings', 'Scroll down']) {
      expect(isWriteLabel(l), isFalse, reason: l);
    }
    for (final l in ['Sign Out', 'Log out', 'Cerrar Sesión', 'התנתק', 'Çıkış Yap']) {
      expect(isSignOutLabel(l), isTrue, reason: l);
    }
  });

  group('the app\'s own labels', () {
    final languages = {
      for (final l in ['en', 'es', 'he', 'tr']) l: (jsonDecode(File('assets/i18n/$l.json').readAsStringSync()) as Map).cast<String, dynamic>(),
    };

    test('risky buttons need a yes in every language', () {
      const keys = [
        'storage.btn_wipe_team', 'security.block', 'security.unblock', 'security.unblock_all', 'security.deny', 'shares.revoke', 'shares.create_share', //
        'alliances.leave', 'alliances.accept', 'alliances.decline', 'alliances.invite_team', 'import.merge_short', 'import.replace', 'import.replace_short', //
        'rollover.title', 'rollover.undo', 'migration.btn_start', 'config_migration.btn_execute', 'agent.btn.discard', 'agent.auto.run_now', 'ai.threads.rename', //
        'app_update.update', 'assignments.auto_pit', 'bluetooth.forget', 'dv.undo', 'event_info.btn_post', 'slack.disconnect', 'share_modal.share_button', 'redis.install_btn', //
      ];
      final missed = [
        for (final MapEntry(key: lang, value: words) in languages.entries)
          for (final k in keys)
            if (!isWriteLabel(words[k] as String)) '$lang $k: ${words[k]}',
      ];
      expect(missed, isEmpty);
      for (final l in ['Revoke All Others', 'Regenerate Cluster Keys', 'Force Reinstall', 'WIPE', 'İPTAL ET', 'Şimdi çalıştır']) {
        expect(isWriteLabel(l), isTrue, reason: l);
      }
    });

    test('page names, Cancel and other harmless labels do not', () {
      final asked = [
        for (final MapEntry(key: lang, value: words) in languages.entries)
          for (final k in [...ShellScreenRegistry.titleKeys, 'common.cancel', 'rollover.season', 'config_migration.title'])
            if (words[k] case final String label when isWriteLabel(label)) '$lang $k: $label',
      ];
      // Same word as a real action (share, create), and the assistant opens pages without tapping the menu.
      expect(asked, ['es nav.backup: Compartir Datos', 'he nav.contact: צור קשר']);
      for (final l in ['Post-Match', 'Post Match', 'Cancel', 'İptal', 'Cancelar', 'ביטול', 'Season', 'Migration', 'Blocked teams', 'Assignments', 'Refresh']) {
        expect(isWriteLabel(l), isFalse, reason: l);
      }
    });
  });

  test('website addresses open the matching page', () {
    expect(ShellScreenRegistry.indexForPath('/config'), 5);
    expect(ShellScreenRegistry.indexForPath('/pick-list'), 35);
    expect(ShellScreenRegistry.indexForPath('/assignments'), 30);
    expect(ShellScreenRegistry.indexForPath('/team?team=254'), 8);
    expect(ShellScreenRegistry.indexForPath('/feature-flags'), isNull);
    for (var i = 0; i < ShellScreenRegistry.screenCount; i++) {
      expect(ShellScreenRegistry.indexForPath(ShellScreenRegistry.pathForIndex(i)), i);
    }
  });

  group('on a real page', () {
    late _Nav nav;
    late List<String> did;
    late List<bool> active;
    late ScreenControl control;

    /// Lets time pass until the call finishes, answering a confirmation when one comes up.
    Future<Map<String, dynamic>> run(WidgetTester t, String op, Map<String, dynamic> args, {bool? confirm, Future<Object?>? started}) async {
      Object? result, error;
      var done = false;
      unawaited((started ?? control.handle(op, args)).then((r) => result = r, onError: (Object e) => error = e).whenComplete(() => done = true));
      for (var i = 0; i < 400 && !done; i++) {
        await t.pump(const Duration(milliseconds: 50));
        if (control.confirming != null && confirm != null) control.answerConfirm(confirm);
      }
      expect(done, isTrue, reason: '$op did not finish');
      if (error != null) throw error!;
      return Map<String, dynamic>.from(result! as Map);
    }

    Future<void> refused(Future<Object?> call) async {
      try {
        await call;
      } on ScreenControlException {
        return;
      }
      fail('this should have been refused');
    }

    Future<Map<String, dynamic>> allow(WidgetTester t, {bool confirmWrites = true, Size size = const Size(1000, 900)}) async {
      t.view.physicalSize = size * 2;
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.reset);
      nav = _Nav();
      did = [];
      active = [];
      control = ScreenControl(nav, onActive: active.add);
      await t.pumpWidget(MaterialApp(home: _Page(did)));
      await expectLater(control.handle('click', {'target': 'Details'}), throwsA(isA<ScreenControlException>()), reason: 'nothing before permission');
      final asked = control.handle('request', {'reason': 'Look', 'path': '/teams'});
      expect(control.permission!.path, '/teams');
      expect(active, isEmpty);
      control.answerPermission(true, confirmWrites: confirmWrites);
      final res = await run(t, 'request', const {}, started: asked);
      expect(active, [true]);
      return res;
    }

    List<Map<String, dynamic>> elements(Map<String, dynamic> snapshot) => List<Map<String, dynamic>>.from(snapshot['elements'] as List);
    Map<String, dynamic> named(Map<String, dynamic> snapshot, String label) => elements(snapshot).firstWhere((e) => (e['label'] as String).contains(label));

    testWidgets('reads headings, text and controls, inside the pane only', (t) async {
      final res = await allow(t);
      final s = Map<String, dynamic>.from(res['snapshot'] as Map);
      expect(res['granted'], isTrue);
      expect(nav.opened, ['/teams']);
      expect(s['headings'], contains('Team list'));
      expect(s['text'], contains('148 Robowranglers'));
      expect(elements(s).any((e) => e['label'] == 'Rankings'), isFalse, reason: 'only the pane');
      expect(named(s, 'Locked')['disabled'], isTrue);
      expect(named(s, 'Playoffs'), containsPair('checked', false));
      expect(named(s, 'Notes')['tag'], 'input');
      expect(named(s, 'Secret')['type'], 'password');
      expect(elements(s).any((e) => e['label'] == 'Scroll down'), isTrue);
      control.dispose();
    });

    testWidgets('taps, types, ticks, chooses, slides and scrolls', (t) async {
      final s = Map<String, dynamic>.from((await allow(t))['snapshot'] as Map);
      await run(t, 'click', {'target': named(s, 'Details')['ref']});
      expect(did, ['details']);
      var r = await run(t, 'type', {'target': 'Notes', 'text': 'fast'});
      expect(did.last, 'typed fast');
      r = await run(t, 'type', {'target': 'Notes', 'text': ' robot', 'clear': false});
      expect(did.last, 'typed fast robot');
      r = await run(t, 'type', {'target': 'Secret', 'text': 'hunter2'});
      expect('$r ${control.log}', isNot(contains('hunter2')));
      expect(named(Map<String, dynamic>.from(r['snapshot'] as Map), 'Secret')['value'], '[redacted]');
      r = await run(t, 'click', {'target': 'Playoffs'});
      expect(named(Map<String, dynamic>.from(r['snapshot'] as Map), 'Playoffs')['checked'], isTrue);
      r = await run(t, 'select', {'target': 'Red', 'value': 'blue'});
      expect(r['selected'], 'Blue');
      expect(t.state<_PageState>(find.byType(_Page)).color, 'Blue');
      final range = elements(Map<String, dynamic>.from((await run(t, 'wait', {'ms': 200}))['snapshot'] as Map)).firstWhere((e) => e['type'] == 'range');
      await run(t, 'type', {'target': range['ref'], 'text': '7'});
      expect(t.state<_PageState>(find.byType(_Page)).level, 7);
      for (var i = 0; i < 6 && did.last != 'bottom'; i++) {
        try {
          await run(t, 'click', {'target': 'Far below'});
        } on ScreenControlException {
          await run(t, 'click', {'target': 'Scroll down'});
        }
      }
      expect(did.last, 'bottom');
      control.dispose();
    });

    testWidgets('saving, deleting and nameless buttons wait for a yes; sign-out is blocked', (t) async {
      final s = Map<String, dynamic>.from((await allow(t))['snapshot'] as Map);
      expect((await run(t, 'click', {'target': 'Save'}, confirm: false))['clicked'], isFalse);
      expect(did, isEmpty);
      expect((await run(t, 'click', {'target': 'Save'}, confirm: true))['clicked'], isTrue);
      expect(did, ['save']);
      final nameless = elements(s).firstWhere((e) => e['label'] == '');
      await run(t, 'click', {'target': nameless['ref']}, confirm: false);
      expect(did, ['save']);
      await refused(run(t, 'click', {'target': 'Sign Out'}));
      await refused(run(t, 'click', {'target': 'Locked'}));
      expect((await run(t, 'select', {'target': 'More', 'value': 'Delete'}, confirm: false))['skipped'], isTrue, reason: 'a menu is no way around the question');
      expect(did, ['save']);
      control.dispose();
    });

    testWidgets('hands-free saves without asking but never approves a draft alone', (t) async {
      await allow(t, confirmWrites: false);
      await run(t, 'click', {'target': 'Save'});
      expect(did, ['save']);
      await run(t, 'click', {'target': 'Approve'}, confirm: false);
      expect(did, ['save']);
      control.dispose();
    });

    testWidgets('stop ends a waiting tap and everything after it', (t) async {
      await allow(t);
      final waiting = control.handle('click', {'target': 'Save'});
      final ended = expectLater(waiting, throwsA(isA<ScreenControlException>()));
      for (var i = 0; i < 40 && control.confirming == null; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
      expect(control.highlight, isNotNull);
      expect(control.highlight!.rect.center.dx, closeTo(t.getCenter(find.text('Save')).dx, 1));
      expect(control.highlight!.rect.center.dy, closeTo(t.getCenter(find.text('Save')).dy, 1));
      control.stop();
      await ended;
      expect(did, isEmpty);
      expect(active, [true, false]);
      await expectLater(control.handle('click', {'target': 'Details'}), throwsA(isA<ScreenControlException>()));
      await t.pump(const Duration(seconds: 1));
      control.dispose();
    });

    testWidgets('goes on in a dialog its own tap opened, but not in one of the user', (t) async {
      await allow(t);
      unawaited(showDialog<void>(context: t.element(find.byType(_Page)), builder: (_) => AlertDialog(actions: [TextButton(onPressed: () => did.add('mine'), child: const Text('Mine'))])));
      await t.pump(const Duration(seconds: 1));
      await refused(run(t, 'click', {'target': 'Mine'}));
      await refused(run(t, 'snapshot', {}));
      t.state<NavigatorState>(find.byType(Navigator)).pop();
      await t.pumpAndSettle();
      final r = await run(t, 'click', {'target': 'Open dialog'});
      expect((r['snapshot'] as Map)['text'], contains('Really?'));
      await run(t, 'click', {'target': 'Yes, go'});
      expect(did, ['dialog']);
      await refused(run(t, 'navigate', {'path': '//evil.example'}));
      control.dispose();
    });
  });

  /// The Assistant in the app's real page stack, answered by a scripted engine page.
  Future<(FakeHost, AssistantEngine, Future<Map<String, dynamic>> Function(String op, Map<String, dynamic> args), void Function(int))> chat(WidgetTester t,
      {required Size size, required Widget Function(int, AssistantPane) buildPage, FakeApi? using}) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final h = FakeHost();
    final api = using ?? _OpenApi({'GET /api/auth/me': {}, 'GET /api/local-ai/external': {'configured': true}, 'GET /api/assistant/threads': []});
    final results = <Map<String, dynamic>>[];
    h.onSent = (m) {
      switch (m['type']) {
        case 'models': h.say({'type': 'models', 'callId': m['callId'], 'selected': 'external', 'models': [{'id': 'external', 'name': 'Mine', 'external': true}]});
        case 'load': h.say({'type': 'loaded', 'callId': m['callId'], 'context': {}, 'suggestions': []});
        case 'ui_result': results.add(m);
      }
    };
    final engine = AssistantEngine(api, host: () => h);
    var page = kAssistantScreen;
    late void Function(int) show;
    await t.pumpWidget(MaterialApp(
      navigatorKey: ObsidianFeedback.navigatorKey,
      home: StatefulBuilder(builder: (context, setState) {
        show = (i) => setState(() => page = i);
        return Scaffold(
          body: ObsidianAnimatedIndexedStack(
            index: page,
            itemCount: ShellScreenRegistry.screenCount,
            keepState: const {kAssistantScreen},
            itemBuilder: (_, i) => i == kAssistantScreen
                ? AssistantScreen(apiService: api, engine: engine, isVisible: page == i, isBarsVisible: false, buildPage: buildPage)
                : Text('Main page $i'),
          ),
        );
      }),
    ));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, 'Show me the teams');
    await t.tap(find.byIcon(Icons.arrow_upward_rounded));
    await t.pump(const Duration(milliseconds: 400));
    final ask = h.sent.lastWhere((m) => m['type'] == 'ask');
    expect(ask['screens'], isTrue);
    var seq = 0;
    Future<Map<String, dynamic>> ui(String op, Map<String, dynamic> args) async {
      final id = 'u${++seq}';
      h.say({'type': 'ui', 'callId': ask['callId'], 'uiId': id, 'op': op, 'args': args});
      if (op == 'request') {
        await t.pump(const Duration(milliseconds: 400));
        await t.ensureVisible(find.text('Allow'));
        await t.pump();
        await t.tap(find.text('Allow'));
      }
      for (var i = 0; i < 200 && !results.any((r) => r['uiId'] == id); i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
      return results.firstWhere((r) => r['uiId'] == id);
    }

    return (h, engine, ui, show);
  }

  for (final (name, size) in [('wide', const Size(1400, 900)), ('phone', const Size(400, 860))]) {
    testWidgets('the page opens in a pane and the answer arrives in the same chat ($name)', (t) async {
      var tapped = 0;
      final (h, engine, ui, show) = await chat(t,
          size: size,
          buildPage: (i, pane) => Scaffold(
              body: Column(children: [Text('Pane page $i'), TextButton(onPressed: () => tapped++, child: const Text('Team 148')), TextButton(onPressed: () => pane.page(9), child: const Text('Go to matches'))])));
      final granted = await ui('request', {'reason': 'Check the teams', 'path': '/teams'});
      expect('$granted', contains('Pane page 8'));
      expect('$granted', isNot(contains('Show me the teams')), reason: 'the chat is not visible to the assistant');
      expect('$granted', isNot(contains('Stop')));
      expect(find.text('Main page 8'), findsNothing);
      expect(find.text('Show me the teams'), findsOneWidget, reason: 'the chat never went away');
      await ui('click', {'target': 'Team 148'});
      expect(tapped, 1);
      final moved = await ui('click', {'target': 'Go to matches'});
      expect('$moved', contains('/matches'));
      expect((await ui('navigate', {'path': '/assistant'}))['error'], isNotNull);

      // Looking at another page doesn't end the answer.
      show(3);
      await t.pump(const Duration(seconds: 1));
      final ask = h.sent.lastWhere((m) => m['type'] == 'ask')['callId'];
      h.say({'type': 'answer', 'callId': ask, 'context': {}, 'message': {'role': 'assistant', 'content': 'Opened the teams.'}});
      await t.pump(const Duration(seconds: 1));
      show(kAssistantScreen);
      await t.pumpAndSettle();
      expect(find.textContaining('Opened the teams.', findRichText: true), findsOneWidget);
      expect(find.text('Pane page 9'), findsOneWidget);
      await t.tap(find.text('Stop'));
      await t.pumpAndSettle();
      expect(h.sent.last, containsPair('active', false));
      expect(find.text('Pane page 9'), findsOneWidget, reason: 'the page stays until it is closed');
      await t.tap(find.byTooltip('Close'));
      await t.pumpAndSettle();
      expect(find.text('Pane page 9'), findsNothing);
      await engine.stop();
      await t.pumpWidget(const SizedBox());
    });
  }

  testWidgets('real app pages open in the pane', (t) async {
    final api = _OpenApi({'GET /api/auth/me': {}, 'GET /api/local-ai/external': {'configured': true}, 'GET /api/assistant/threads': []});
    final real = ShellScreenRegistry.buildScreenByIndex(
        screenIndex: kAssistantScreen, apiService: api, isTabActive: true, currentIndex: kAssistantScreen, isBarsVisible: false, onNavigateScreen: (_) {}, onOpenQrScanner: () {},
        onLogout: () async {}, onNavigateToMatchScout: ({matchKey, matchNumber, targetTeamNumber, sourceAssignmentId}) {}, onNavigateToPitScout: ({targetTeamNumber, sourceAssignmentId}) {},
        onNavigateToQualScout: ({matchKey, matchNumber, allianceColor, targetTeamNumber, sourceAssignmentId}) {}) as AssistantScreen;
    final (_, engine, ui, _) = await chat(t, size: const Size(1500, 950), using: api, buildPage: real.buildPage!);
    await ui('request', {'reason': 'Look', 'path': '/config'});
    for (final path in ['/config', '/pick-list', '/teams', '/match-checklist', '/assistant-features', '/contact']) {
      final r = await ui('navigate', {'path': path});
      final snap = r['result'] as Map?;
      debugPrint('$path: ${r['error'] ?? '${(snap!['elements'] as List).length} controls, ${(snap['text'] as List).length} lines'}');
      expect(snap?['path'], path);
      expect([...snap!['elements'] as List, ...snap['text'] as List, ...snap['headings'] as List], isNotEmpty, reason: path);
    }
    await engine.stop();
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));
  });
}
