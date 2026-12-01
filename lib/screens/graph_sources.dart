// Data model for the non-scouted graph sources (Statbotics EPA, Match 13 xP, TBA/FTC Scout OPR,
// and scouted data when it is combined with them under "All Sources").
// Mirrors the website's js/graph-sources.js so both plot exactly the same values.
//
// Rule: a value is plotted only when the source actually has it. Missing values are null and
// are left out, never drawn as 0.
import '../models/graph_models.dart';
import '../models/team_match_models.dart';

class SourcePoint {
  final String label;
  final int sortWeight;
  final double value;
  const SourcePoint(this.label, this.sortWeight, this.value);
}

class SourceSeries {
  final String name;
  final String source;
  final List<SourcePoint> points;
  const SourceSeries(this.name, this.source, this.points);
}

class SourceRow {
  final int team;
  final Map<String, double?> values;
  double? key;
  SourceRow(this.team, this.values, this.key);
}

class GraphSourceContext {
  final String datasource;
  final String dataView;
  final String sort;
  final GraphMetric metric;
  final List<int> teams;
  final Map<int, TeamModel> teamMap;
  final StatsHistoryModel? statsHistory;
  final bool isFtc;
  final bool enableEpa;
  final bool enablexP;
  final bool enableOpr;
  final List<SourcePoint> Function(int team, GraphMetric metric) scoutedMatches;
  final double? Function(int team, GraphMetric metric) scoutedAverage;

  const GraphSourceContext({
    required this.datasource,
    required this.dataView,
    required this.sort,
    required this.metric,
    required this.teams,
    required this.teamMap,
    required this.statsHistory,
    required this.isFtc,
    required this.enableEpa,
    required this.enablexP,
    required this.enableOpr,
    required this.scoutedMatches,
    required this.scoutedAverage,
  });

  GraphSourceContext withMetric(GraphMetric m) => GraphSourceContext(
        datasource: datasource,
        dataView: dataView,
        sort: sort,
        metric: m,
        teams: teams,
        teamMap: teamMap,
        statsHistory: statsHistory,
        isFtc: isFtc,
        enableEpa: enableEpa,
        enablexP: enablexP,
        enableOpr: enableOpr,
        scoutedMatches: scoutedMatches,
        scoutedAverage: scoutedAverage,
      );
}

double? _num(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.isFinite ? v.toDouble() : null;
  final d = double.tryParse(v.toString());
  return (d != null && d.isFinite) ? d : null;
}

double? _first(Iterable<dynamic> values) {
  for (final v in values) {
    final n = _num(v);
    if (n != null) return n;
  }
  return null;
}

class GraphSources {
  /// The phase a metric asks for: total / auto / teleop / endgame. "ext_*" metrics are totals.
  /// Null when the metric has no phase (a scouting field), so external sources have nothing for it.
  static String? scopeOf(GraphMetric m) {
    if (m.id.startsWith('ext_')) return 'total';
    switch (m.id) {
      case 'score_total':
        return 'total';
      case 'score_auto':
        return 'auto';
      case 'score_teleop':
        return 'teleop';
      case 'score_endgame':
        return 'endgame';
    }
    const scopes = ['total', 'auto', 'teleop', 'endgame'];
    return scopes.contains(m.scope) ? m.scope : null;
  }

  static String sourceLabel(String source, bool isFtc) {
    switch (source) {
      case 'epa':
        return 'Statbotics EPA';
      case 'xP':
        return 'Match 13 xP';
      case 'opr':
        return isFtc ? 'FTC Scout OPR' : 'TBA OPR';
      default:
        return 'Scouted Data';
    }
  }

  static bool hasPerMatch(String source) => source == 'scouted' || source == 'xP' || source == 'epa';

  /// Which sources a graph draws for this datasource and metric.
  static List<String> sourcesFor(GraphSourceContext ctx) {
    final ds = ctx.datasource == 'exp' ? 'xP' : ctx.datasource;
    if (ds == 'epa' || ds == 'xP' || ds == 'opr') return [ds];
    if (ds != 'all') return const [];
    final id = ctx.metric.id;
    if (id == 'ext_epa') return ['epa'];
    if (id == 'ext_xP' || id == 'ext_exp') return ['xP'];
    if (id == 'ext_opr') return ['opr'];
    return [
      'scouted',
      if (ctx.enableEpa) 'epa',
      if (ctx.enablexP) 'xP',
      if (ctx.enableOpr) 'opr',
    ];
  }

  /// A played match's xP. "Post" is the value after the match; matches that only carry a "Pre"
  /// prediction have not been played, so they give null.
  static double? xPValue(dynamic td, String? scope) {
    if (td is! Map) return null;
    switch (scope) {
      case 'auto':
        return _first([td['xAutoPost'], td['xAuto'], td['auto'], td['auto_xP'], td['auto_exp'], td['autoExp']]);
      case 'teleop':
        return _first([td['xTelePost'], td['xTele'], td['teleop'], td['teleop_xP'], td['teleop_exp'], td['teleopExp']]);
      case 'endgame':
        return _first([td['xEndPost'], td['xEnd'], td['endgame'], td['endgame_xP'], td['endgame_exp'], td['endgameExp']]);
      case 'total':
        return _first([td['xpPost'], td['xp'], td['xP'], td['exp'], td['total'], td['total_points']]);
    }
    return null;
  }

  static double? epaValue(dynamic rec, String? scope) {
    if (rec is! Map) return null;
    final e = rec['epa'];
    if (e is! Map) return null;
    switch (scope) {
      case 'auto':
        return _first([e['auto_points'], e['auto_epa']]);
      case 'teleop':
        return _first([e['teleop_points'], e['teleop_epa']]);
      case 'endgame':
        return _first([e['endgame_points'], e['endgame_epa']]);
      case 'total':
        return _first([e['total_points'], e['epa']]);
    }
    return null;
  }

  static List<Map> _epaRecords(StatsHistoryModel? h, int team) {
    final out = <Map>[];
    for (final r in h?.epaHistory ?? const []) {
      if (r is! Map) continue;
      final raw = r['team'] ?? r['teamNumber'] ?? r['teamKey'];
      final n = raw is num ? raw.toInt() : int.tryParse(raw.toString().replaceAll(RegExp(r'[^0-9]'), ''));
      if (n == team) out.add(r);
    }
    return out;
  }

  static String _matchKeyOf(Map m) => (m['key'] ?? m['matchKey'] ?? m['match_key'] ?? m['match'] ?? '').toString();

  /// Per-match points for one team, played matches only, in match order.
  static List<SourcePoint> perMatch(GraphSourceContext ctx, String source, int team) {
    final scope = scopeOf(ctx.metric);
    final pts = <SourcePoint>[];
    if (source == 'scouted') {
      pts.addAll(ctx.scoutedMatches(team, ctx.metric));
    } else if (source == 'xP') {
      for (final matchObj in ctx.statsHistory?.match13History ?? const []) {
        if (matchObj is! Map) continue;
        final v = xPValue(extractTeamxPData(matchObj, team), scope);
        if (v == null) continue;
        final label = formatMatchKeyToLabel(_matchKeyOf(matchObj));
        pts.add(SourcePoint(label, getMatchSortWeightFromLabel(label), v));
      }
    } else if (source == 'epa') {
      for (final rec in _epaRecords(ctx.statsHistory, team)) {
        final v = epaValue(rec, scope);
        if (v == null) continue;
        final label = formatMatchKeyToLabel(_matchKeyOf(rec));
        pts.add(SourcePoint(label, getMatchSortWeightFromLabel(label), v));
      }
    }
    // OPR is one number per team for the whole event: it has no per-match points.
    pts.sort((a, b) => a.sortWeight.compareTo(b.sortWeight));
    return pts;
  }

  /// One value per team, or null when the source has nothing for this team and metric.
  static double? teamValue(GraphSourceContext ctx, String source, int team) {
    final scope = scopeOf(ctx.metric);
    final tm = ctx.teamMap[team];
    switch (source) {
      case 'scouted':
        return ctx.scoutedAverage(team, ctx.metric);
      case 'xP':
        final pts = perMatch(ctx, 'xP', team);
        if (pts.isNotEmpty) return pts.map((p) => p.value).reduce((a, b) => a + b) / pts.length;
        return scope == 'total' ? _first([tm?.xP, tm?.match13xP]) : null;
      case 'epa':
        // EPA is a running estimate: the team's value is its latest one, not an average.
        if (scope == 'total' && tm?.epa != null) return tm!.epa;
        final recs = _epaRecords(ctx.statsHistory, team)
          ..sort((a, b) => getMatchSortWeightFromLabel(formatMatchKeyToLabel(_matchKeyOf(a)))
              .compareTo(getMatchSortWeightFromLabel(formatMatchKeyToLabel(_matchKeyOf(b)))));
        for (final rec in recs.reversed) {
          final v = epaValue(rec, scope);
          if (v != null) return v;
        }
        return null;
      case 'opr':
        if (scope != 'total') return null;
        final oprs = ctx.statsHistory?.oprs ?? const {};
        return _first([tm?.opr, oprs['$team'], oprs['frc$team'], oprs['ftc$team']]);
    }
    return null;
  }

  static List<SourceRow> _sortRows(List<SourceRow> rows, String sort) {
    rows.sort((a, b) {
      if (sort == 'team_asc') return a.team.compareTo(b.team);
      if (sort == 'team_desc') return b.team.compareTo(a.team);
      final av = a.key, bv = b.key;
      if (av == null && bv == null) return a.team.compareTo(b.team);
      if (av == null) return 1;
      if (bv == null) return -1;
      return sort == 'value_asc' ? av.compareTo(bv) : bv.compareTo(av);
    });
    return rows;
  }

  /// Per-match series for every selected team and source that has match data, teams ordered by sort.
  static List<SourceSeries> perMatchSeries(GraphSourceContext ctx) {
    final sources = sourcesFor(ctx);
    final multi = sources.length > 1;
    double? keyOf(int team) {
      for (final s in sources) {
        final v = teamValue(ctx, s, team);
        if (v != null) return v;
      }
      return null;
    }

    final ordered = _sortRows(ctx.teams.map((t) => SourceRow(t, const {}, keyOf(t))).toList(), ctx.sort);
    final out = <SourceSeries>[];
    for (final row in ordered) {
      for (final source in sources) {
        final pts = perMatch(ctx, source, row.team);
        if (pts.isEmpty) continue;
        final name = multi ? 'Team ${row.team} (${sourceLabel(source, ctx.isFtc)})' : 'Team ${row.team}';
        out.add(SourceSeries(name, source, pts));
      }
    }
    return out;
  }

  /// One row per team that has a value from at least one source, sorted by the first source with data.
  static ({List<SourceRow> rows, List<String> sources}) averageRows(GraphSourceContext ctx) {
    final sources = sourcesFor(ctx);
    final rows = ctx.teams
        .map((t) => SourceRow(t, {for (final s in sources) s: teamValue(ctx, s, t)}, null))
        .where((r) => r.values.values.any((v) => v != null))
        .toList();
    final used = sources.where((s) => rows.any((r) => r.values[s] != null)).toList();
    if (used.isNotEmpty) {
      for (final r in rows) {
        r.key = r.values[used.first];
      }
    }
    return (rows: _sortRows(rows, ctx.sort), sources: used);
  }

  static String noPerMatchNotice(GraphSourceContext ctx) {
    final sources = sourcesFor(ctx);
    final noHistory = sources.where((s) => !hasPerMatch(s)).map((s) => sourceLabel(s, ctx.isFtc)).toList();
    if (noHistory.isNotEmpty && noHistory.length == sources.length) {
      return '${noHistory.join(', ')} is one value per team for the whole event, so it has no per-match data. Use Team averages with a Bar or Scatter graph.';
    }
    return 'No ${sources.map((s) => sourceLabel(s, ctx.isFtc)).join(', ')} match data for the selected teams.';
  }

  static String noAverageNotice(GraphSourceContext ctx, String metricLabel) {
    final names = sourcesFor(ctx).map((s) => sourceLabel(s, ctx.isFtc)).join(', ');
    final phase = scopeOf(ctx.metric);
    return 'No $names data for the selected teams${phase != null && phase != 'total' ? ' and $metricLabel' : ''}.';
  }

  /// 3D points from non-scouted sources. Each axis metric names its own source; a point is kept only
  /// when all three axes have a real value.
  static List<Map<String, dynamic>> build3D(GraphSourceContext ctx, List<GraphMetric> axes, bool perMatchWanted) {
    final ds = ctx.datasource == 'exp' ? 'xP' : ctx.datasource;
    String axisSource(GraphMetric m) {
      if (m.id == 'ext_epa') return 'epa';
      if (m.id == 'ext_xP' || m.id == 'ext_exp') return 'xP';
      if (m.id == 'ext_opr') return 'opr';
      return ds == 'all' ? 'scouted' : ds;
    }

    final srcs = axes.map(axisSource).toList();
    final sameMatchSource = srcs[0] == srcs[1] && srcs[1] == srcs[2] && srcs[0] != 'scouted' && hasPerMatch(srcs[0]);
    final out = <({int team, double z, Map<String, dynamic> series})>[];

    for (final team in ctx.teams) {
      if (perMatchWanted && sameMatchSource) {
        final lists = axes
            .map((m) => {for (final p in perMatch(ctx.withMetric(m), srcs[0], team)) p.label: p})
            .toList();
        final pts = <Map<String, dynamic>>[];
        final weights = <int>[];
        double zSum = 0;
        lists[0].forEach((label, p) {
          final y = lists[1][label];
          final z = lists[2][label];
          if (y == null || z == null) return;
          pts.add({'x': p.value, 'y': y.value, 'z': z.value, 'label': '$team', 'matchLabel': label});
          weights.add(p.sortWeight);
          zSum += z.value;
        });
        if (pts.isEmpty) continue;
        final idx = List.generate(pts.length, (i) => i)..sort((a, b) => weights[a].compareTo(weights[b]));
        out.add((team: team, z: zSum / pts.length, series: {'name': 'Team $team', 'points': idx.map((i) => pts[i]).toList()}));
        continue;
      }
      final vals = List.generate(3, (i) => teamValue(ctx.withMetric(axes[i]), srcs[i], team));
      if (vals.any((v) => v == null)) continue;
      out.add((
        team: team,
        z: vals[2]!,
        series: {
          'name': 'Team $team',
          'points': [
            {'x': vals[0], 'y': vals[1], 'z': vals[2], 'label': '$team'}
          ],
        }
      ));
    }
    out.sort((a, b) {
      switch (ctx.sort) {
        case 'team_asc':
          return a.team.compareTo(b.team);
        case 'team_desc':
          return b.team.compareTo(a.team);
        case 'value_asc':
          return a.z.compareTo(b.z);
        default:
          return b.z.compareTo(a.z);
      }
    });
    return out.map((e) => e.series).toList();
  }
}
