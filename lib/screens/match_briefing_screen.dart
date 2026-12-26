import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../l10n/app_localizations.dart';
import '../services/api_service.dart';
import '../services/live_refresh.dart';
import '../theme/obsidian_tokens.dart';
import '../theme/obsidian_ui_theme.dart';
import '../widgets/obsidian_feedback.dart';
import '../widgets/ported_page_kit.dart';
import 'playoff_bracket_screen.dart' show chanceText, matchTimeText;

/// One match on one page for the drive team: partners, opponents, strengths, climb, reliability, notes and the
/// predicted score. Opens on the team's next match. Same data as the website's match-briefing.html.
class MatchBriefingScreen extends StatefulWidget {
  final ApiService apiService;
  final bool isVisible;
  final bool isBarsVisible;
  final String? initialMatchKey;

  const MatchBriefingScreen({super.key, required this.apiService, this.isVisible = true, this.isBarsVisible = true, this.initialMatchKey});

  /// Opens it over the current page, for links from other pages.
  static void open(BuildContext context, ApiService apiService, {String? matchKey}) => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (ctx) => Scaffold(
            appBar: AppBar(title: Text(ctx.tr('nav.match_briefing', 'Match Briefing'))),
            body: MatchBriefingScreen(apiService: apiService, isBarsVisible: false, initialMatchKey: matchKey),
          ),
        ),
      );

  @override
  State<MatchBriefingScreen> createState() => _MatchBriefingScreenState();
}

class _MatchBriefingScreenState extends State<MatchBriefingScreen> with LiveRefresh<MatchBriefingScreen> {
  @override
  ApiService get liveApi => widget.apiService;
  @override
  bool get liveVisible => widget.isVisible;
  @override
  Set<String> get liveTopics => const {'scouting', 'schedule'};
  @override
  Future<void> liveReload() => _load();

  bool _loading = true;
  bool _saved = false;
  String? _error;
  String _eventKey = '';

  /// Empty for the team's next match.
  late String _chosen = widget.initialMatchKey ?? '';
  Map<String, dynamic>? _data;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final id = ++_requestId;
    if (!isLiveRefreshing) {
      setState(() {
        _loading = _data == null;
        _error = null;
      });
    }
    final event = widget.apiService.currentSettings?.eventKey ?? await widget.apiService.fetchCurrentEventKey() ?? '';
    if (!mounted || id != _requestId) return;
    _eventKey = event;
    if (event.isEmpty) {
      setState(() => _loading = false);
      return;
    }
    final res = await widget.apiService.requestJson('GET', '/api/matches/briefing',
        query: {'eventKey': event, if (_chosen.isNotEmpty) 'matchKey': _chosen},
        cacheKey: 'cache_match_briefing_${event}_${_chosen.isEmpty ? 'next' : _chosen}');
    if (!mounted || id != _requestId || (isLiveRefreshing && !res.success)) return;
    setState(() {
      _loading = false;
      _data = res.success ? jsonMap(res.data) : null;
      _saved = res.success && res.message == 'cached';
      _error = res.success ? null : (res.message ?? 'Request failed');
    });
  }

  void _choose(String matchKey) {
    _chosen = matchKey;
    _data = null;
    _load();
  }

  /// The website lays this page out for paper, so printing happens there.
  Future<void> _print() async {
    final match = jsonStr(jsonMap(_data?['match'])['matchKey']);
    final url = Uri.parse(widget.apiService.serverUrl).replace(path: '/match-briefing', queryParameters: match.isEmpty ? null : {'match': match});
    var opened = false;
    try {
      opened = await launchUrl(url, mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!opened && mounted) {
      ObsidianFeedback.showError(context, message: context.tr('briefing.print_failed', "Couldn't open the website to print."));
    }
  }

  String _num(dynamic v) => v == null ? '–' : fmtNum(v, digits: 1);
  TextStyle get _muted => TextStyle(color: ObsidianUITheme.getSecondaryTextColor(context), fontSize: 13);
  Color _color(String alliance) => alliance == 'red' ? ObsidianUITheme.errorRed : Colors.blue;
  String _colorName(String alliance) => alliance == 'red' ? context.tr('briefing.red', 'Red') : context.tr('briefing.blue', 'Blue');

  Widget _score(Map<String, dynamic> a, bool predicted) {
    final color = jsonStr(a['color']);
    return Expanded(
      child: Container(
        margin: const EdgeInsets.all(4),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: _color(color).withValues(alpha: 0.14), borderRadius: BorderRadius.circular(ObsidianTokens.radius)),
        child: Column(children: [
          Text(_colorName(color)),
          Text(predicted ? '${(jsonDouble(a['score']) ?? 0).round()}' : '–', style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w700)),
          if (predicted) Text(context.trArgs('briefing.win_chance', '{chance} to win', {'chance': chanceText(jsonDouble(a['winChance']) ?? 0)})),
        ]),
      ),
    );
  }

  Widget _heading(String text) => Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 2),
        child: Text(text, style: _muted.copyWith(fontWeight: FontWeight.w700)),
      );

  Widget _stats(List<Map<String, dynamic>> stats) => Wrap(spacing: 14, runSpacing: 2, children: [
        for (final s in stats)
          Text.rich(TextSpan(text: '${s['label']} ', children: [TextSpan(text: jsonStr(s['value']), style: const TextStyle(fontWeight: FontWeight.w700))])),
      ]);

  String _reliability(Map<String, dynamic> team) {
    final word = switch (team['consistency']) {
      'steady' => context.tr('briefing.steady', 'Steady'),
      'varies' => context.tr('briefing.varies', 'Varies'),
      'streaky' => context.tr('briefing.streaky', 'Very up and down'),
      _ => null,
    };
    if (word == null) return context.tr('briefing.too_few', 'Too few matches to tell');
    final range = team['low'] != null && (jsonInt(team['matchesScouted']) ?? 0) > 1 ? ' (${_num(team['low'])}–${_num(team['high'])})' : '';
    return '$word$range';
  }

  String _noteSource(String source) => switch (source) {
        'pro' => context.tr('briefing.source_pro', 'Pro'),
        'con' => context.tr('briefing.source_con', 'Con'),
        'note' => context.tr('briefing.source_note', 'Note'),
        'qual' => context.tr('briefing.source_qual', 'Qualitative'),
        'match' => context.tr('briefing.source_match', 'Match'),
        'pit' => context.tr('briefing.source_pit', 'Pit'),
        _ => source,
      };

  Widget _team(Map<String, dynamic> team, Map<String, dynamic> d) {
    final climb = jsonMaps(team['climb']), problems = jsonMaps(team['problems']), pit = jsonMaps(team['pit']), notes = jsonMaps(team['notes']);
    final rank = jsonInt(team['pointsRank']);
    final averages = [
      (context.tr('briefing.scouted_average', 'Scouted avg'), team['scoutedAverage']),
      (context.tr('briefing.last_three', 'Last 3'), team['recentAverage']),
      (context.tr('briefing.auto', 'Auto'), team['auto']),
      (context.tr('briefing.teleop', 'Teleop'), team['teleop']),
      (context.tr('briefing.endgame', 'Endgame'), team['endgame']),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text('${team['teamNumber']}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          if (jsonBool(team['isUs'])) ...[const SizedBox(width: 6), PortedBadge(context.tr('briefing.us', 'Us'))],
          const SizedBox(width: 8),
          Expanded(child: Text(jsonStr(team['nickname']), style: _muted)),
          Text(team['points'] == null ? '–' : context.trArgs('briefing.points', '{points} pts', {'points': _num(team['points'])}),
              style: const TextStyle(fontWeight: FontWeight.w700)),
          if (rank != null) Text(' ${context.trArgs('briefing.rank', '#{rank} of {count}', {'rank': '$rank', 'count': '${d['teamsRanked']}'})}', style: _muted),
        ]),
        const SizedBox(height: 6),
        if ((jsonInt(team['matchesScouted']) ?? 0) == 0)
          Text(context.tr('briefing.not_scouted', 'Not scouted at this event yet'), style: _muted)
        else
          Wrap(spacing: 18, runSpacing: 6, children: [
            for (final (label, value) in averages)
              if (value != null)
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(label, style: _muted.copyWith(fontSize: 12)),
                  Text(_num(value), style: const TextStyle(fontWeight: FontWeight.w700)),
                ]),
          ]),
        if (jsonBool(d['tracksClimb'])) ...[
          _heading(context.tr('briefing.climb', 'Climb')),
          climb.isEmpty ? Text(context.tr('briefing.no_data', 'No data'), style: _muted) : _stats(climb),
        ],
        _heading(context.tr('briefing.reliability', 'Reliability')),
        Text(_reliability(team)),
        if (problems.isNotEmpty) _stats(problems),
        if (pit.isNotEmpty) ...[_heading(context.tr('briefing.robot', 'Robot')), _stats(pit)],
        if (notes.isNotEmpty) ...[
          _heading(context.tr('briefing.notes', 'Notes')),
          for (final n in notes)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Text.rich(TextSpan(
                text: '${[_noteSource(jsonStr(n['source'])), if (n['match'] != null) jsonStr(n['match'])].join(', ')}: ',
                style: const TextStyle(fontWeight: FontWeight.w700),
                children: [TextSpan(text: jsonStr(n['text']), style: const TextStyle(fontWeight: FontWeight.w400))],
              )),
            ),
        ],
      ]),
    );
  }

  Widget _alliance(Map<String, dynamic> a, Map<String, dynamic> d) {
    final color = jsonStr(a['color']), ours = d['ourAlliance'];
    final role = ours == null ? null : (color == ours ? context.tr('briefing.partners', 'Partners') : context.tr('briefing.opponents', 'Opponents'));
    final teams = jsonMaps(a['teams']);
    return PortedSection(
      title: role == null ? _colorName(color) : '$role (${_colorName(color)})',
      child: Column(children: [
        for (final (i, team) in teams.indexed) ...[if (i > 0) const Divider(height: 1), _team(team, d)],
      ]),
    );
  }

  List<Widget> _body(Map<String, dynamic> d) {
    final match = jsonMap(d['match']);
    final red = jsonMap(d['red']), blue = jsonMap(d['blue']);
    final ordered = d['ourAlliance'] == 'blue' ? [blue, red] : [red, blue];
    final time = jsonInt(match['time']);
    final predicted = jsonBool(d['hasStrengths']);
    final spread = [red, blue].map((a) => jsonDouble(a['scoreSd']) ?? 0).reduce((x, y) => x > y ? x : y).round();
    final notes = [
      predicted
          ? context.trArgs('briefing.basis', 'Predicted from {sources}. Scores usually land within {spread} points of this.',
              {'sources': jsonList(d['metrics']).join(', '), 'spread': '$spread'})
          : context.tr('briefing.no_strengths', "There's no scouting, statistics or results to predict from yet."),
      if (!jsonBool(d['tracksClimb'])) context.tr('briefing.no_climb_field', "Your match form has no climb question, so climb isn't shown."),
      if (!jsonBool(d['tracksProblems']))
        context.tr('briefing.no_problem_field',
            "Your match form doesn't ask about breakdowns, so reliability only shows how steady the scoring is."),
    ];
    return [
      PortedSection(
        title: jsonStr(match['label']),
        subtitle: '${time == null ? context.tr('briefing.no_time', 'Time not published') : matchTimeText(context, time)} · ${_eventKey.toUpperCase()}',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [for (final a in ordered) _score(a, predicted)]),
          if (d['redScore'] != null && d['blueScore'] != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                context.trArgs('briefing.final_score', 'Final score: red {red}, blue {blue}', {'red': '${d['redScore']}', 'blue': '${d['blueScore']}'}),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          const SizedBox(height: 8),
          Text(notes.join(' '), style: _muted),
        ]),
      ),
      for (final a in ordered) _alliance(a, d),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    final matches = jsonMaps(d?['matches']);
    final hasMatch = d?['match'] != null;
    return PortedPageList(
      onRefresh: _load,
      isBarsVisible: widget.isBarsVisible,
      children: [
        PortedSection(
          title: context.tr('nav.match_briefing', 'Match Briefing'),
          subtitle: context.tr('briefing.notice', 'Everything the drive team needs for one match, on one page.'),
          actions: [
            if (hasMatch)
              IconButton(onPressed: _print, icon: const Icon(Icons.print_rounded), tooltip: context.tr('briefing.print_web', 'Print from the website')),
          ],
          child: DropdownButtonFormField<String>(
            key: ValueKey('$_chosen-${matches.length}'),
            isExpanded: true,
            initialValue: matches.any((m) => m['matchKey'] == _chosen) ? _chosen : '',
            dropdownColor: ObsidianUITheme.getSurfaceColor(context),
            decoration: InputDecoration(labelText: context.tr('briefing.match', 'Match'), isDense: true),
            items: [
              DropdownMenuItem(value: '', child: Text(context.tr('briefing.next_match', 'Our next match'))),
              for (final m in matches)
                DropdownMenuItem(
                  value: jsonStr(m['matchKey']),
                  child: Text(jsonBool(m['played']) ? '${m['label']} (${context.tr('briefing.played', 'played')})' : jsonStr(m['label'])),
                ),
            ],
            onChanged: (v) => _choose(v ?? ''),
          ),
        ),
        if (_saved) PortedNotice(context.tr('briefing.saved_copy', "You're offline. This is the last copy saved on this device."), icon: Icons.cloud_off_rounded),
        if (_loading)
          const PortedLoading()
        else if (_error != null)
          PortedError(message: context.trArgs('briefing.load_failed', "Couldn't load the briefing: {error}", {'error': _error!}), onRetry: _load)
        else if (d == null)
          PortedNotice(context.tr('briefing.no_event', "Your team hasn't set its current event yet. An admin can do that in Admin Settings."))
        else if (!hasMatch)
          PortedNotice(_chosen.isNotEmpty
              ? context.tr('briefing.not_found', "That match isn't on this event's schedule.")
              : context.tr('briefing.no_matches', 'No match schedule with your team on it yet. This fills in when the schedule is published.'))
        else
          ..._body(d),
      ],
    );
  }
}
