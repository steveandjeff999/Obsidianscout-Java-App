import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obsidianscout_app/models/team_match_models.dart';
import 'package:obsidianscout_app/services/watch_scout_bridge.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('obsidianscout/watch_scout');

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
  });
  const now = 1000000;
  final config = {
    'title': 'Match form',
    'fields': [
      {'id': 'auto_notes', 'label': 'Auto notes', 'type': 'counter', 'phase': 'auto'},
    ],
  };
  MatchModel match(String key, {int? time, int? redScore}) => MatchModel(
        matchKey: key,
        eventKey: 'ev',
        compLevel: 'qm',
        matchNumber: int.parse(key.substring(1)),
        label: key,
        redTeams: const ['frc254', 'frc1678', 'frc118'],
        blueTeams: const ['frc971', 'frc973', 'frc1323'],
        predictedTime: time,
        redScore: redScore,
      );

  test('no form for a role that may not scout', () {
    expect(
      WatchScoutBridge.buildForm(canScout: false, eventKey: 'ev', config: config, matches: [match('q1')], nowSeconds: now),
      isNull,
    );
  });

  test('no form without an event or fields', () {
    expect(WatchScoutBridge.buildForm(canScout: true, eventKey: null, config: config, matches: const [], nowSeconds: now), isNull);
    expect(
      WatchScoutBridge.buildForm(canScout: true, eventKey: 'ev', config: {'fields': []}, matches: const [], nowSeconds: now),
      isNull,
    );
  });

  test('sends upcoming matches in time order with bare team numbers', () {
    final form = WatchScoutBridge.buildForm(
      canScout: true,
      eventKey: 'ev',
      config: config,
      matches: [
        match('q3', time: now + 600),
        match('q1', time: now - 3600, redScore: 50), // played
        match('q2', time: now - 60), // just started: still offered
        match('q0', time: now - 3600), // long over
      ],
      nowSeconds: now,
    )!;
    final matches = form['matches'] as List;
    expect(matches.map((m) => m['key']), ['q2', 'q3']);
    expect(matches.first['red'], ['254', '1678', '118']);
    expect(form['eventKey'], 'ev');
    expect((form['fields'] as List).single['id'], 'auto_notes');
  });

  test('falls back to played matches when no upcoming matches remain', () {
    final form = WatchScoutBridge.buildForm(
      canScout: true,
      eventKey: 'ev',
      config: config,
      matches: [
        match('q2', time: now - 1800, redScore: 60),
        match('q1', time: now - 3600, redScore: 50),
      ],
      nowSeconds: now,
    )!;
    final matches = form['matches'] as List;
    expect(matches.map((m) => m['key']), ['q1', 'q2']);
  });

  test('remoteActions parses incoming JSON actions from watch', () async {
    final received = <Map<String, dynamic>>[];
    final sub = WatchScoutBridge.instance.remoteActions.listen(received.add);
    WatchScoutBridge.instance.handleRemoteActionMessage('{"action":"increment","fieldId":"auto_notes"}');
    WatchScoutBridge.instance.handleRemoteActionMessage('not-json');
    await Future<void>.delayed(Duration.zero);
    await sub.cancel();

    expect(received.length, 1);
    expect(received.single['action'], 'increment');
    expect(received.single['fieldId'], 'auto_notes');
  });

  test('sendRemoteState and notifyWatch deduplicate repeated payloads', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (call) async {
        calls.add(call);
        return true;
      },
    );

    await WatchScoutBridge.instance.sendRemoteState({'active': true, 'fieldIndex': 0});
    await WatchScoutBridge.instance.sendRemoteState({'active': true, 'fieldIndex': 0});
    await WatchScoutBridge.instance.sendRemoteState({'active': true, 'fieldIndex': 0}, force: true);
    expect(calls.where((c) => c.method == 'sendRemoteState').length, 2);

    await WatchScoutBridge.instance.notifyWatch(id: 'n1', title: 'Chat', body: 'Hello');
    await WatchScoutBridge.instance.notifyWatch(id: 'n1', title: 'Chat', body: 'Hello');
    await WatchScoutBridge.instance.notifyWatch(id: 'n2', title: 'Slack', body: 'World');
    expect(calls.where((c) => c.method == 'notifyWatch').length, 2);
  });
}
