import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../theme/obsidian_ui_theme.dart';
import 'ported_page_kit.dart';

/// Strength of schedule for one team (#21), as a folding card on the team's Matches tab. Same data as the website's
/// Team page card: whole, played and remaining SOS (0.50 is normal, higher is harder) and the 3 hardest and easiest
/// matches. Hidden when the role can't see Projected Rankings or there's no schedule.
class TeamSosCard extends StatefulWidget {
  final ApiService apiService;
  final int teamNumber;
  final String? eventKey;
  const TeamSosCard({super.key, required this.apiService, required this.teamNumber, this.eventKey});

  @override
  State<TeamSosCard> createState() => _TeamSosCardState();
}

class _TeamSosCardState extends State<TeamSosCard> {
  Map<String, dynamic>? _team;
  List<String> _metrics = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final eventKey = widget.eventKey ?? await widget.apiService.fetchCurrentEventKey();
    if (eventKey == null || eventKey.isEmpty) return;
    final res = await widget.apiService.requestJson('GET', '/api/matches/strength-of-schedule',
        query: {'eventKey': eventKey, 'teamNumber': '${widget.teamNumber}'}, cacheKey: 'cache_sos_${eventKey}_${widget.teamNumber}');
    if (!mounted || !res.success) return;
    final data = jsonMap(res.data);
    final teams = jsonMaps(data['teams']);
    setState(() {
      _team = teams.isEmpty ? null : teams.first;
      _metrics = jsonList(data['strengthMetrics']).map((e) => '$e').toList();
    });
  }

  String _sos(dynamic part) {
    final v = jsonDouble(jsonMap(part)['sos']);
    return v == null ? '–' : v.toStringAsFixed(2);
  }

  Color? _tone(dynamic part) {
    final v = jsonDouble(jsonMap(part)['sos']);
    if (v == null) return null;
    if (v >= 0.55) return ObsidianUITheme.errorRed;
    if (v <= 0.45) return ObsidianUITheme.successGreen;
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final t = _team;
    if (t == null) return const SizedBox.shrink();
    final primary = ObsidianUITheme.getPrimaryTextColor(context);
    final muted = ObsidianUITheme.getSecondaryTextColor(context);
    Widget stat(String label, dynamic part) => Column(
          children: [
            Text(_sos(part), style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: _tone(part) ?? primary)),
            Text(label, style: TextStyle(fontSize: 11, color: muted)),
          ],
        );
    Widget list(String title, dynamic items) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: TextStyle(fontWeight: FontWeight.w700, color: primary, fontSize: 12.5)),
              for (final m in jsonMaps(items))
                Text(
                  '${jsonStr(m['label'])}: ${context.trArgs('sos.avg_wins', 'avg robot wins {pct}%', {'pct': '${((jsonDouble(m['avgRobotWinProb']) ?? 0) * 100).round()}'})}',
                  style: TextStyle(fontSize: 12, color: muted),
                ),
            ],
          ),
        );
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: ExpansionTile(
        leading: const Icon(Icons.speed_rounded),
        title: Text(context.trArgs('sos.title', 'Strength of schedule')),
        subtitle: Text('${context.trArgs('sos.col', 'SOS')} ${_sos(t['full'])} · ${context.trArgs('sos.col_remaining', 'SOS Left')} ${_sos(t['remaining'])}',
            style: TextStyle(fontSize: 12, color: muted)),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        children: [
          Text(
            context.trArgs('sos.notice',
                "How hard this team's qualification schedule is: the chance an average robot in their slot would lose. 0.50 is normal; higher is harder."),
            style: TextStyle(fontSize: 12, color: muted),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              stat(context.trArgs('sos.full', 'Whole schedule'), t['full']),
              stat(context.trArgs('sos.played_part', 'Played'), t['played']),
              stat(context.trArgs('sos.remaining', 'Matches left'), t['remaining']),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              list(context.trArgs('sos.hardest', 'Hardest matches'), t['hardest']),
              const SizedBox(width: 12),
              list(context.trArgs('sos.easiest', 'Easiest matches'), t['easiest']),
            ],
          ),
          if (_metrics.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(context.trArgs('sos.source', 'Strength from {metrics}.', {'metrics': _metrics.join(' + ')}),
                  style: TextStyle(fontSize: 11, color: muted)),
            ),
        ],
      ),
    );
  }
}
