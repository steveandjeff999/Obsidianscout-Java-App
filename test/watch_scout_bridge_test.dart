import 'package:flutter_test/flutter_test.dart';
import 'package:obsidianscout_app/models/team_match_models.dart';
import 'package:obsidianscout_app/services/watch_scout_bridge.dart';

void main() {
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
}
