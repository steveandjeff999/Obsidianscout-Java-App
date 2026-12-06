import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../services/api_service.dart';
import '../services/live_refresh.dart';
import '../theme/obsidian_ui_theme.dart';
import '../widgets/ported_page_kit.dart';

/// My Stats (#14): the signed-in user's own scouting record for one event, a season or all time.
/// Same data as the website's my-stats.html (GET /api/user/my-stats).
class MyStatsScreen extends StatefulWidget {
  final ApiService apiService;
  final bool isVisible;
  final bool isBarsVisible;

  const MyStatsScreen({super.key, required this.apiService, this.isVisible = true, this.isBarsVisible = true});

  @override
  State<MyStatsScreen> createState() => _MyStatsScreenState();
}

class _MyStatsScreenState extends State<MyStatsScreen> with LiveRefresh<MyStatsScreen> {
  @override
  ApiService get liveApi => widget.apiService;

  @override
  bool get liveVisible => widget.isVisible;

  @override
  Set<String> get liveTopics => const {'scouting', 'pit-scouting', 'qual-scouting', 'assignments'};

  @override
  Future<void> liveReload() => _load();

  @override
  Duration get liveMinInterval => const Duration(seconds: 20);

  bool _loading = true;
  String _scope = 'event';
  String? _eventKey;
  int? _year;
  List<Map<String, dynamic>> _events = [];
  List<int> _years = [];
  Map<String, dynamic>? _stats;
  String? _error;

  @override
  void initState() {
    super.initState();
    final settings = widget.apiService.currentSettings;
    final current = (settings?.eventKey ?? '').toLowerCase();
    _eventKey = current.isEmpty ? null : current;
    _year = settings?.year;
    _load();
  }

  Future<void> _load() async {
    final quiet = isLiveRefreshing;
    if (!quiet) setState(() => _loading = true);
    final res = await widget.apiService.requestJson('GET', '/api/user/my-stats', query: {
      if (_scope == 'event' && _eventKey != null) 'eventKey': _eventKey!,
      if (_scope == 'year' && _year != null) 'year': '$_year',
    });
    if (!mounted) return;
    if (quiet && !res.success) return;
    setState(() {
      _loading = false;
      if (!res.success) {
        _error = res.message ?? context.tr('mystats.load_failed', 'Could not load your stats');
        return;
      }
      _error = null;
      _stats = jsonMap(res.data);
      final opts = jsonMap(_stats!['options']);
      if (_events.isEmpty) {
        _events = jsonMaps(opts['events']);
        if (_eventKey != null && !_events.any((e) => e['eventKey'] == _eventKey)) {
          _events.insert(0, {'eventKey': _eventKey, 'name': null});
        }
        _eventKey ??= _events.isNotEmpty ? jsonStr(_events.first['eventKey']) : null;
      }
      if (_years.isEmpty) {
        final ys = jsonList(opts['years']).map(jsonInt).whereType<int>().toSet();
        if (_year != null) ys.add(_year!);
        if (ys.isEmpty) ys.add(DateTime.now().year);
        _years = ys.toList()..sort((a, b) => b.compareTo(a));
        _year ??= _years.first;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return PortedPageList(
      onRefresh: _load,
      isBarsVisible: widget.isBarsVisible,
      children: [
        _controls(context),
        if (_loading)
          const PortedLoading()
        else if (_error != null)
          PortedError(message: _error!, onRetry: _load)
        else if (_stats != null) ...[
          _summary(context, _stats!),
          _accuracy(context, _stats!),
          _byEvent(context, _stats!),
          _recent(context, _stats!),
        ],
      ],
    );
  }

  Widget _controls(BuildContext context) {
    final surface = ObsidianUITheme.getSurfaceColor(context);
    return PortedSection(
      title: context.tr('nav.my_stats', 'My Stats'),
      subtitle: context.tr('mystats.notice', 'Your own scouting record: what you scouted, how many assignments you finished, and how accurate your counts are.'),
      child: Column(
        children: [
          DropdownButtonFormField<String>(
            initialValue: _scope,
            dropdownColor: surface,
            decoration: InputDecoration(labelText: context.tr('mystats.scope', 'Show'), isDense: true),
            items: [
              DropdownMenuItem(value: 'event', child: Text(context.tr('mystats.scope_event', 'One event'))),
              DropdownMenuItem(value: 'year', child: Text(context.tr('mystats.scope_year', 'Whole season'))),
              DropdownMenuItem(value: 'all', child: Text(context.tr('mystats.scope_all', 'All time'))),
            ],
            onChanged: (v) {
              _scope = v ?? 'event';
              _load();
            },
          ),
          if (_scope == 'event' && _events.isNotEmpty) ...[
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _eventKey,
              isExpanded: true,
              dropdownColor: surface,
              decoration: InputDecoration(labelText: context.tr('mystats.event', 'Event'), isDense: true),
              items: [
                for (final e in _events)
                  DropdownMenuItem(
                    value: jsonStr(e['eventKey']),
                    child: Text(e['name'] != null ? '${e['name']} (${e['eventKey']})' : jsonStr(e['eventKey']), overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (v) {
                _eventKey = v;
                _load();
              },
            ),
          ],
          if (_scope == 'year' && _years.isNotEmpty) ...[
            const SizedBox(height: 10),
            DropdownButtonFormField<int>(
              initialValue: _year,
              dropdownColor: surface,
              decoration: InputDecoration(labelText: context.tr('mystats.year', 'Season'), isDense: true),
              items: [for (final y in _years) DropdownMenuItem(value: y, child: Text('$y'))],
              onChanged: (v) {
                _year = v;
                _load();
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _summary(BuildContext context, Map<String, dynamic> s) {
    final total = jsonInt(s['assignmentsTotal']) ?? 0;
    final done = jsonInt(s['assignmentsCompleted']) ?? 0;
    return PortedSection(
      title: context.tr('mystats.summary', 'Summary'),
      icon: Icons.insights_rounded,
      child: PortedStatGrid(stats: [
        PortedStat(context.tr('mystats.match_entries', 'Match entries'), '${s['matchEntries'] ?? 0}'),
        PortedStat(context.tr('mystats.matches_scouted', 'Matches scouted'), '${s['matchesScouted'] ?? 0}'),
        PortedStat(context.tr('mystats.pit_entries', 'Pit entries'), '${s['pitEntries'] ?? 0}'),
        PortedStat(context.tr('mystats.qual_entries', 'Qual entries'), '${s['qualEntries'] ?? 0}'),
        PortedStat(context.tr('mystats.prescout_entries', 'Prescout entries'), '${s['prescoutEntries'] ?? 0}'),
        PortedStat(context.tr('mystats.teams_scouted', 'Teams scouted'), '${s['teamsScouted'] ?? 0}'),
        PortedStat(context.tr('mystats.assignments_done', 'Assignments done'), '$done/$total'),
        PortedStat(context.tr('mystats.completion', 'Completion'), total == 0 ? '–' : '${(done * 100 / total).round()}%'),
        PortedStat(context.tr('mystats.missed', 'Missed'), '${s['assignmentsMissed'] ?? 0}'),
        PortedStat(context.tr('mystats.streak', 'Completed in a row'), '${s['onTimeStreak'] ?? 0}'),
      ]),
    );
  }

  Widget _accuracy(BuildContext context, Map<String, dynamic> s) {
    if (jsonBool(s['accuracyHidden'])) {
      return PortedNotice(context.tr('mystats.accuracy_hidden', 'Your team admin has turned off accuracy numbers for scouts.'), icon: Icons.visibility_off_rounded);
    }
    final a = s['accuracy'] is Map ? jsonMap(s['accuracy']) : null;
    if (a == null) {
      return PortedNotice(context.tr('mystats.accuracy_none', 'Accuracy shows up once alliances you scouted have an official score.'), icon: Icons.info_outline_rounded);
    }
    final bias = jsonDouble(a['bias']);
    var tip = context.tr('mystats.tip_good', 'Your counts are close to the official scores. Keep it up.');
    if (bias != null && bias.abs() >= 2) {
      tip = (bias > 0
              ? context.tr('mystats.tip_over', 'You tend to over-count by about {n} points per alliance. Double-check before tapping.')
              : context.tr('mystats.tip_under', 'You tend to under-count by about {n} points per alliance. Watch for actions you might miss.'))
          .replaceAll('{n}', bias.abs().toStringAsFixed(1));
    }
    final pct = jsonDouble(a['accuracyPct']);
    final err = jsonDouble(a['avgError']);
    return PortedSection(
      title: context.tr('mystats.accuracy', 'Accuracy'),
      icon: Icons.track_changes_rounded,
      subtitle: context
          .tr('mystats.accuracy_notice', 'Based on {n} alliances with an official score (season {y}), fouls removed.')
          .replaceAll('{n}', '${a['alliances'] ?? 0}')
          .replaceAll('{y}', '${a['season'] ?? ''}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PortedStatGrid(stats: [
            PortedStat(context.tr('mystats.accuracy_pct', 'Accuracy'), pct == null ? '–' : '${pct.toStringAsFixed(1)}%'),
            PortedStat(context.tr('mystats.avg_error', 'Average points off'), err == null ? '–' : err.toStringAsFixed(1)),
            PortedStat(context.tr('mystats.bias', 'Over (+) or under (−)'), bias == null ? '–' : '${bias > 0 ? '+' : ''}${bias.toStringAsFixed(1)}'),
          ]),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.lightbulb_outline_rounded, size: 18, color: ObsidianUITheme.primaryAccent),
              const SizedBox(width: 8),
              Expanded(child: Text(tip, style: TextStyle(fontSize: 13, color: ObsidianUITheme.getPrimaryTextColor(context)))),
            ],
          ),
        ],
      ),
    );
  }

  Widget _byEvent(BuildContext context, Map<String, dynamic> s) {
    final events = jsonMaps(s['events']);
    return PortedSection(
      title: context.tr('mystats.by_event', 'Entries by event'),
      icon: Icons.bar_chart_rounded,
      child: PortedBarSeries(series: [
        for (final e in events)
          MapEntry(
            jsonStr(e['eventName'], jsonStr(e['eventKey'])),
            ((jsonInt(e['matchEntries']) ?? 0) + (jsonInt(e['pitEntries']) ?? 0) + (jsonInt(e['qualEntries']) ?? 0)).toDouble(),
          ),
      ]),
    );
  }

  Widget _recent(BuildContext context, Map<String, dynamic> s) {
    final rows = jsonMaps(s['recent']);
    final muted = ObsidianUITheme.getSecondaryTextColor(context);
    final kinds = {
      'match': context.tr('mystats.match', 'Match'),
      'pit': context.tr('mystats.pit', 'Pit'),
      'qual': context.tr('mystats.qual', 'Qual'),
    };
    return PortedSection(
      title: context.tr('mystats.recent', 'Recent entries'),
      icon: Icons.history_rounded,
      child: rows.isEmpty
          ? Text(context.tr('mystats.recent_empty', 'No entries yet.'), style: TextStyle(color: muted))
          : Column(
              children: [
                for (final r in rows)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      '${kinds[r['kind']] ?? r['kind']}${jsonBool(r['isPrescout']) ? ' (${context.tr('mystats.prescout', 'prescout')})' : ''}'
                      '${r['targetTeamNumber'] != null ? ' · ${r['targetTeamNumber']}' : ''}'
                      '${r['matchNumber'] != null ? ' · ${context.tr('mystats.match', 'Match')} ${r['matchNumber']}' : ''}',
                    ),
                    subtitle: Text('${jsonStr(r['eventKey'], '–')} · ${fmtDateTime(context, r['createdAt'])}', style: TextStyle(color: muted)),
                  ),
              ],
            ),
    );
  }
}
