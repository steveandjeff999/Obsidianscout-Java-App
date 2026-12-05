import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obsidianscout_app/models/insight_models.dart';
import 'package:obsidianscout_app/models/predictor_models.dart';
import 'package:obsidianscout_app/services/api_service.dart';
import 'package:obsidianscout_app/theme/obsidian_ui_theme.dart';
import 'package:obsidianscout_app/widgets/event_readiness_card.dart';
import 'package:obsidianscout_app/widgets/prediction_why_card.dart';
import 'package:obsidianscout_app/widgets/team_season_section.dart';

String _t(String key, String fallback) => fallback;

final _explanationJson = <String, dynamic>{
  'consensus': 'red',
  'confidence': 'medium',
  'primarySource': 'scouted',
  'sources': [
    {'source': 'scouted', 'red': 100.0, 'blue': 60.0, 'favored': 'red', 'marginPct': 0.25},
    {'source': 'epa', 'red': 90.0, 'blue': 70.0, 'favored': 'red', 'marginPct': 0.125},
  ],
  'drivers': {
    'scouted': [
      {'teamNumber': 254, 'teamKey': 'frc254', 'alliance': 'red', 'value': 60.0, 'shareOfAlliance': 0.6, 'vsOpponentAverage': 40.0},
      {'teamNumber': 1678, 'alliance': 'blue', 'value': 30.0, 'shareOfAlliance': 0.5, 'vsOpponentAverage': 0.0},
    ],
    'epa': [
      {'teamNumber': 254, 'alliance': 'red', 'value': 30.0, 'shareOfAlliance': 0.33, 'vsOpponentAverage': 7.0},
    ],
  },
  'cautions': [
    {'kind': 'no_scouted_data', 'teamNumber': 3, 'teamKey': 'frc3'},
    {'kind': 'no_scouted_data', 'teamNumber': 4},
    {'kind': 'few_scouted_matches', 'teamNumber': 5, 'value': 2.0},
    {'kind': 'missing_source_data', 'teamNumber': 6, 'source': 'epa'},
    {'kind': 'scouting_vs_external', 'teamNumber': 254, 'source': 'epa', 'value': 0.27},
    {'kind': 'close_margin', 'source': 'epa', 'value': 0.04},
  ],
};

final _seasonJson = <String, dynamic>{
  'teamNumber': 254,
  'program': 'FRC',
  'year': 2025,
  'nickname': 'The Cheesy Poofs',
  'rookieYear': 1999,
  'summary': {
    'eventsPlayed': 2,
    'eventsScheduled': 3,
    'wins': 20,
    'losses': 4,
    'ties': 1,
    'winRate': 0.8,
    'bestRank': 1,
    'averageRank': 2.5,
    'scoutedMatches': 1,
    'scoutedEvents': 1,
    'scoutedAveragePoints': 88.4,
    'awardCount': 1,
  },
  'ratings': [
    {'source': 'statbotics', 'metric': 'epa', 'value': 75.3, 'rank': 3, 'outOf': 3700},
    {'source': 'statbotics', 'metric': 'epa_auto', 'value': 20.0},
  ],
  'ranks': [
    {'scope': 'world', 'rank': 3, 'teamCount': 3700, 'percentile': 0.999},
  ],
  'events': [
    {
      'eventKey': '2025casj',
      'name': 'Silicon Valley Regional',
      'startDate': '2025-03-20',
      'type': 'regional',
      'week': 3,
      'status': 'completed',
      'qualRank': 1,
      'numTeams': 40,
      'qualWins': 10,
      'qualLosses': 1,
      'allianceNumber': 1,
      'alliancePick': 0,
      'playoffLevel': 'f',
      'playoffStatus': 'won',
      'epa': 70.1,
      'scoutedMatches': 1,
      'scoutedAveragePoints': 88.4,
      'isCurrentEvent': true,
    },
  ],
  'awards': [
    {'name': 'Regional Winners', 'eventKey': '2025CASJ'},
  ],
  'sources': [
    {'id': 'tba', 'status': 'ok'},
    {'id': 'match13', 'status': 'skipped', 'detail': 'no_key'},
    {'id': 'first', 'status': 'skipped', 'detail': 'tba_used'},
  ],
  'generatedAt': 1,
};

class _InsightsApi extends ApiService {
  final TeamSeasonResponse? season;
  final EventReadinessResponse? readiness;
  int seasonCalls = 0;
  _InsightsApi({this.season, this.readiness});

  @override
  bool get isOnline => true;

  @override
  Future<TeamSeasonResponse> fetchTeamSeason(int teamNumber, {int? year}) async {
    seasonCalls++;
    if (season == null) throw const TeamSeasonException('unsupported');
    return season!;
  }

  @override
  Future<EventReadinessResponse?> fetchEventReadiness() async => readiness;
}

Future<void> _pump(WidgetTester tester, Widget child, {double width = 1000}) async {
  tester.view.physicalSize = Size(width, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
  await tester.pumpWidget(MaterialApp(theme: ObsidianUITheme.darkTheme, home: Scaffold(body: child)));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  group('Prediction explanation', () {
    test('parses from a prediction response and survives the cache round trip', () {
      final pred = MatchPredictionResponse.fromJson({
        'matchKey': '2025casj_qm1',
        'label': 'Q1',
        'explanation': _explanationJson,
      });
      final exp = pred.explanation!;
      expect(exp.consensus, 'red');
      expect(exp.sources.map((s) => s.source), ['scouted', 'epa']);
      expect(exp.drivers['scouted']!.first.teamNumber, 254);

      final again = MatchPredictionResponse.fromJson(pred.toJson()).explanation!;
      expect(again.cautions.length, exp.cautions.length);
      expect(again.drivers['epa']!.single.shareOfAlliance, closeTo(0.33, 1e-9));
    });

    test('an older server without an explanation leaves it null', () {
      expect(MatchPredictionResponse.fromJson({'matchKey': 'x', 'label': 'x'}).explanation, isNull);
    });

    test('headline names agreeing sources', () {
      final exp = PredictionExplanation.fromJson(_explanationJson);
      expect(whyHeadline(exp, false, _t), 'All 2 sources favor Red Alliance.');
      final split = PredictionExplanation.fromJson({
        ..._explanationJson,
        'consensus': 'split',
        'sources': [
          {'source': 'scouted', 'red': 1, 'blue': 0, 'favored': 'red', 'marginPct': 1},
          {'source': 'opr', 'red': 0, 'blue': 1, 'favored': 'blue', 'marginPct': 1},
        ],
      });
      expect(whyHeadline(split, true, _t), 'The sources disagree: Scouting → Red Alliance; FTC Scout OPR → Blue Alliance.');
      expect(whyHeadline(const PredictionExplanation(consensus: 'none', confidence: 'low'), false, _t),
          'Not enough data to explain this match yet.');
    });

    test('per-robot cautions group into one line each', () {
      final lines = whyCautionLines(PredictionExplanation.fromJson(_explanationJson), false, _t);
      expect(lines, [
        'Not scouted yet (scouted total counts as 0): #3, #4',
        'Fewer than 3 scouted matches: #5 (2)',
        'No value from Statbotics EPA: #6',
        "#254: scouting gives it 60% of its alliance's points; Statbotics EPA gives it 33%",
        'Close call: the margin is only 4% of the combined score (Statbotics EPA)',
      ]);
    });

    test('robots follow the picked source when the explanation has it', () {
      final exp = PredictionExplanation.fromJson(_explanationJson);
      expect(whyDriverSource(exp, 'epa'), 'epa');
      expect(whyDriverSource(exp, 'all'), 'scouted');
      expect(whyDriverSource(exp, 'opr'), 'scouted');
    });

    testWidgets('card shows the headline, key robots and cautions', (tester) async {
      await _pump(
        tester,
        SingleChildScrollView(
          child: PredictionWhyCard(
            explanation: PredictionExplanation.fromJson(_explanationJson),
            selectedSource: 'all',
            isFtc: false,
          ),
        ),
      );
      expect(find.text('Why this prediction'), findsOneWidget);
      expect(find.text('Medium confidence'), findsOneWidget);
      expect(find.text('All 2 sources favor Red Alliance.'), findsOneWidget);
      expect(find.text('#254'), findsOneWidget);
      expect(find.text('Watch out for'), findsOneWidget);
      expect(find.textContaining('Not scouted yet'), findsOneWidget);
    });
  });

  group('Season stats', () {
    test('parses the response', () {
      final s = TeamSeasonResponse.fromJson(_seasonJson);
      expect(s.summary.wins, 20);
      expect(s.rating('statbotics', 'epa')!.outOf, 3700);
      expect(s.events.single.isCurrentEvent, isTrue);
      expect(s.hasAnything, isTrue);
      expect(const TeamSeasonResponse(teamNumber: 1, program: 'FTC', year: 2025).hasAnything, isFalse);
    });

    test('text helpers match the website', () {
      expect(seasonYearLabel(2025, isFtc: true), '2025-26');
      expect(seasonYearLabel(2025, isFtc: false), '2025');
      expect(recordText(10, 2, 0), '10-2');
      expect(recordText(10, 2, 1), '10-2-1');
      final e = TeamSeasonResponse.fromJson(_seasonJson).events.single;
      expect(seasonPlayoffText(e), 'A1 Captain · Won event');
      expect(seasonPlayoffText(const TeamSeasonEvent(eventKey: 'x', allianceNumber: 4, alliancePick: 2, playoffLevel: 'sf', playoffStatus: 'eliminated')),
          'A4 2nd pick · Out in Semifinals');
      expect(seasonPlayoffText(const TeamSeasonEvent(eventKey: 'x', playoffWins: 3, playoffLosses: 2)), '3-2 playoffs');
      expect(seasonSourceNote(const TeamSeasonSource(id: 'match13', status: 'skipped', detail: 'no_key'), _t), 'no API key set');
      expect(seasonEventTypeName('district_cmp'), 'District Champs');
    });

    testWidgets('section renders summary, events and awards', (tester) async {
      final api = _InsightsApi(season: TeamSeasonResponse.fromJson(_seasonJson));
      await _pump(tester, TeamSeasonSection(apiService: api, teamNumber: 254));
      expect(api.seasonCalls, 1);
      expect(find.text('20-4-1'), findsOneWidget);
      expect(find.text('75.3'), findsOneWidget);
      expect(find.text('Silicon Valley Regional'), findsWidgets);
      expect(find.text('Current event'), findsOneWidget);
      // Awards name the event they came from (keys are matched case-insensitively).
      expect(find.text('Regional Winners · Silicon Valley Regional', findRichText: true), findsOneWidget);
      expect(find.textContaining('Match 13 (no API key set)'), findsOneWidget);
    });

    testWidgets('explanation card and season section fit a small phone', (tester) async {
      // Long source names and status pills used to overflow at phone width.
      await _pump(
        tester,
        SingleChildScrollView(
          child: Column(children: [
            PredictionWhyCard(explanation: PredictionExplanation.fromJson(_explanationJson), selectedSource: 'all', isFtc: true),
            SizedBox(
              height: 1800,
              child: TeamSeasonSection(apiService: _InsightsApi(season: TeamSeasonResponse.fromJson(_seasonJson)), teamNumber: 254),
            ),
          ]),
        ),
        width: 320,
      );
      expect(find.text('Event by Event'), findsOneWidget);
    });

    testWidgets('older server shows an update notice without a retry button', (tester) async {
      await _pump(tester, TeamSeasonSection(apiService: _InsightsApi(), teamNumber: 254));
      expect(find.textContaining("doesn't have season stats yet"), findsOneWidget);
      expect(find.text('Retry'), findsNothing);
    });
  });

  group('Event readiness', () {
    final now = DateTime.fromMillisecondsSinceEpoch(1772366400000); // 2026-03-01 12:00 UTC

    test('fills params into the check text', () {
      final sel = readinessText(
          const ReadinessCheck(id: 'event_selected', status: 'ok', params: {'name': 'Houston', 'eventKey': '2026txhou', 'daysUntil': '4'}),
          _t,
          now);
      expect(sel.title, 'Event selected');
      expect(sel.detail, 'Houston (2026txhou), starts in 4 days');

      final sync = readinessText(
          ReadinessCheck(id: 'last_sync', status: 'warn', params: {'syncedAt': '${now.millisecondsSinceEpoch - 3 * 86400000}'}),
          _t,
          now);
      expect(sync.detail, "Event data hasn't synced recently (last 3 days ago). Run a sync so the schedule and teams are current.");

      final scouts = readinessText(const ReadinessCheck(id: 'scouts', status: 'warn', params: {'count': '3', 'needed': '4'}), _t, now);
      expect(scouts.detail, '3 of the 4 accounts needed to scout every robot in a match.');

      expect(readinessText(const ReadinessCheck(id: 'new_check', status: 'warn'), _t, now).title, 'new_check');
    });

    test('summary counts problems and warnings', () {
      expect(readinessSummary(const EventReadinessResponse(eventKey: 'x', failCount: 1, warnCount: 2), _t), '1 problem, 2 to check');
      expect(readinessSummary(const EventReadinessResponse(eventKey: 'x', failCount: 2), _t), '2 problems');
      expect(readinessSummary(const EventReadinessResponse(eventKey: 'x', warnCount: 1), _t), '1 to check');
      expect(readinessSummary(const EventReadinessResponse(eventKey: 'x', okCount: 5), _t), 'All set');
    });

    testWidgets('card lists checks and opens when something needs attention', (tester) async {
      final readiness = EventReadinessResponse.fromJson({
        'eventKey': '2026txhou',
        'eventName': 'Houston',
        'checks': [
          {'id': 'teams_synced', 'status': 'ok', 'params': {'count': 40}},
          {'id': 'scouts', 'status': 'warn', 'params': {'count': '3', 'needed': '6'}, 'link': '/users'},
        ],
        'okCount': 1,
        'warnCount': 1,
        'failCount': 0,
        'generatedAt': 5,
      });
      await _pump(tester, SingleChildScrollView(child: EventReadinessCard(apiService: _InsightsApi(readiness: readiness))));
      expect(find.text('Event readiness'), findsOneWidget);
      expect(find.text('Houston · 1 to check'), findsOneWidget);
      expect(find.text('40 teams synced.'), findsOneWidget);
      expect(find.text('3 of the 6 accounts needed to scout every robot in a match.'), findsOneWidget);
    });

    testWidgets('card fits a small phone', (tester) async {
      final readiness = EventReadinessResponse.fromJson({
        'eventKey': '2026txhou',
        'eventName': 'FIRST in Texas District Championship presented by Phillips 66',
        'checks': [
          {'id': 'shared_keys_rate_limited', 'status': 'warn', 'params': {'sources': 'The Blue Alliance, FIRST API'}},
        ],
        'warnCount': 1,
        'failCount': 2,
      });
      await _pump(tester, SingleChildScrollView(child: EventReadinessCard(apiService: _InsightsApi(readiness: readiness))), width: 320);
      expect(find.text('Shared API keys'), findsOneWidget);
    });

    testWidgets('card stays hidden without an answer', (tester) async {
      await _pump(tester, EventReadinessCard(apiService: _InsightsApi()));
      expect(find.text('Event readiness'), findsNothing);
    });
  });
}
