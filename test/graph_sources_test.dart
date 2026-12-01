import 'package:flutter_test/flutter_test.dart';
import 'package:obsidianscout_app/models/graph_models.dart';
import 'package:obsidianscout_app/models/team_match_models.dart';
import 'package:obsidianscout_app/screens/graph_sources.dart';

const _total = GraphMetric(id: 'score_total', label: 'Total', kind: 'score', scope: 'total');
const _auto = GraphMetric(id: 'score_auto', label: 'Auto', kind: 'score', scope: 'auto');

final _history = StatsHistoryModel(
  oprs: {'frc254': 80.5},
  match13History: [
    {
      'key': '2026test_qm1',
      'teams': {
        '254': {'xpPost': 100.0, 'xAutoPost': 20.0, 'xTelePost': 80.0, 'xEndPost': 0.0},
        '1678': {'xpPost': 60.0, 'xAutoPost': 10.0, 'xTelePost': 50.0, 'xEndPost': 0.0},
      },
    },
    {
      'key': '2026test_qm2',
      'teams': {
        '254': {'xpPost': 120.0, 'xAutoPost': 30.0, 'xTelePost': 90.0, 'xEndPost': 0.0},
        // Not played yet: only a prediction.
        '1678': {'xpPre': 70.0, 'xAutoPre': 12.0},
      },
    },
  ],
  epaHistory: [
    {'team': 254, 'match': '2026test_qm1', 'epa': {'total_points': 90.0, 'auto_points': 25.0}},
    {'team': 254, 'match': '2026test_qm2', 'epa': {'total_points': 95.0, 'auto_points': 27.0}},
  ],
);

GraphSourceContext _ctx(String ds, {GraphMetric metric = _total, String view = 'averages'}) => GraphSourceContext(
      datasource: ds,
      dataView: view,
      sort: 'value_desc',
      metric: metric,
      teams: const [254, 1678, 9999],
      teamMap: const <int, TeamModel>{},
      statsHistory: _history,
      isFtc: false,
      enableEpa: true,
      enablexP: true,
      enableOpr: true,
      scoutedMatches: (_, __) => const [],
      scoutedAverage: (_, __) => null,
    );

void main() {
  test('xP per-match skips unplayed matches and teams without data', () {
    final series = GraphSources.perMatchSeries(_ctx('xP', view: 'matches'));
    expect(series.map((s) => s.name), ['Team 254', 'Team 1678']);
    expect(series.first.points.map((p) => p.value), [100.0, 120.0]);
    expect(series.last.points.map((p) => p.value), [60.0]);
  });

  test('averages leave out teams with no value instead of drawing 0', () {
    final r = GraphSources.averageRows(_ctx('xP'));
    expect(r.rows.map((x) => x.team), [254, 1678]);
    expect(r.rows.first.values['xP'], 110.0);
  });

  test('EPA uses per-match history for phases and latest value per team', () {
    expect(GraphSources.perMatch(_ctx('epa', metric: _auto), 'epa', 254).map((p) => p.value), [25.0, 27.0]);
    expect(GraphSources.teamValue(_ctx('epa', metric: _auto), 'epa', 254), 27.0);
    expect(GraphSources.teamValue(_ctx('epa'), 'epa', 1678), isNull);
  });

  test('OPR has team totals only, no per-match data or phases', () {
    expect(GraphSources.teamValue(_ctx('opr'), 'opr', 254), 80.5);
    expect(GraphSources.teamValue(_ctx('opr', metric: _auto), 'opr', 254), isNull);
    expect(GraphSources.perMatchSeries(_ctx('opr', view: 'matches')), isEmpty);
    expect(GraphSources.noPerMatchNotice(_ctx('opr')), contains('no per-match data'));
  });

  test('3D keeps only points with all three axes', () {
    final series = GraphSources.build3D(_ctx('xP'), const [_auto, _total, _total], true);
    expect(series.map((s) => s['name']), ['Team 254', 'Team 1678']);
    expect((series.first['points'] as List).length, 2);
    expect((series.last['points'] as List).length, 1);
  });
}
