import 'dart:convert';

import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../data/local_store.dart';
import '../models/team_match_models.dart';
import '../services/api_service.dart';
import '../services/live_refresh.dart';
import '../services/playoff_bracket.dart';
import '../theme/obsidian_tokens.dart';
import '../theme/obsidian_ui_theme.dart';
import '../widgets/obsidian_feedback.dart';
import '../widgets/ported_page_kit.dart';

/// "62%", without ever rounding an open match to certain.
String chanceText(double p) => p > 0 && p < 0.01 ? '<1%' : (p < 1 && p > 0.99 ? '>99%' : '${(p * 100).round()}%');

/// A match time from the server (epoch seconds) in this device's time zone.
String matchTimeText(BuildContext context, int seconds) {
  final time = DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
  final words = MaterialLocalizations.of(context);
  return '${words.formatShortMonthDay(time)}, ${TimeOfDay.fromDateTime(time).format(context)}';
}

/// The double-elimination playoffs with predictions: the event's playoff schedule once it has synced, or the Alliance
/// Selection board until then. Same data as the website's playoff-bracket.html; winners picked here are only a what-if,
/// kept on this device.
class PlayoffBracketScreen extends StatefulWidget {
  final ApiService apiService;
  final bool isVisible;
  final bool isBarsVisible;
  final String? initialEventKey;

  const PlayoffBracketScreen({super.key, required this.apiService, this.isVisible = true, this.isBarsVisible = true, this.initialEventKey});

  /// Opens it over the current page, for links from other pages.
  static void open(BuildContext context, ApiService apiService, {String? eventKey}) => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (ctx) => Scaffold(
            appBar: AppBar(title: Text(ctx.tr('nav.playoff_bracket', 'Playoff Bracket'))),
            body: PlayoffBracketScreen(apiService: apiService, isBarsVisible: false, initialEventKey: eventKey),
          ),
        ),
      );

  @override
  State<PlayoffBracketScreen> createState() => _PlayoffBracketScreenState();
}

class _PlayoffBracketScreenState extends State<PlayoffBracketScreen> with LiveRefresh<PlayoffBracketScreen> {
  @override
  ApiService get liveApi => widget.apiService;
  @override
  bool get liveVisible => widget.isVisible;
  @override
  Set<String> get liveTopics => const {'alliance-selection', 'schedule', 'scouting'};
  @override
  String? get liveEventKey => _eventKey;
  @override
  Future<void> liveReload() => _load();

  bool _loading = true;
  bool _saved = false;
  String? _error;
  List<EventModel> _events = [];
  String _eventKey = '';
  Map<String, dynamic>? _data;
  Map<String, int> _picks = {};
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final events = await widget.apiService.fetchEvents();
    if (!mounted) return;
    _events = events;
    _eventKey = widget.initialEventKey ?? widget.apiService.currentSettings?.eventKey ?? '';
    if (_eventKey.isEmpty && events.isNotEmpty) _eventKey = events.first.eventKey;
    await _load();
  }

  String get _picksKey => 'bracket_picks_${widget.apiService.currentUser?.teamNumber ?? 0}_$_eventKey';

  static Map<String, int> _seeds(Object? byMatch) => {
        for (final e in jsonMap(byMatch).entries)
          if (jsonInt(e.value) case final seed?) e.key: seed,
      };

  Future<Map<String, int>> _readPicks(String key) async {
    try {
      final saved = await LocalStore.instance.getString(key);
      return saved == null ? {} : _seeds(jsonDecode(saved));
    } catch (_) {
      return {};
    }
  }

  Future<void> _load() async {
    final id = ++_requestId;
    if (_eventKey.isEmpty) {
      setState(() => _loading = false);
      return;
    }
    if (!isLiveRefreshing) {
      setState(() {
        _loading = _data == null;
        _error = null;
      });
    }
    final picks = await _readPicks(_picksKey);
    final res = await widget.apiService
        .requestJson('GET', '/api/playoff-bracket', query: {'eventKey': _eventKey}, cacheKey: 'cache_playoff_bracket_$_eventKey');
    if (!mounted || id != _requestId || (isLiveRefreshing && !res.success)) return;
    setState(() {
      _loading = false;
      _picks = picks;
      _data = res.success ? jsonMap(res.data) : null;
      _saved = res.success && res.message == 'cached';
      _error = res.success ? null : (res.message ?? 'Request failed');
    });
  }

  void _setPicks(Map<String, int> picks) {
    setState(() => _picks = picks);
    LocalStore.instance.setString(_picksKey, jsonEncode(picks));
  }

  void _pick(BracketMatch m, BracketAlliance alliance) {
    final next = Map.of(_picks);
    if (next[m.id] == alliance.seed) {
      next.remove(m.id);
    } else {
      next[m.id] = alliance.seed;
    }
    _setPicks(next);
  }

  void _clearPicks() {
    final before = _picks, key = _picksKey;
    _setPicks({});
    ObsidianFeedback.showUndo(context, message: context.tr('bracket.picks_cleared', 'Picks cleared'), onUndo: () {
      LocalStore.instance.setString(key, jsonEncode(before));
      if (mounted && key == _picksKey) setState(() => _picks = before);
    });
  }

  PlayoffBracket _bracket(Map<String, dynamic> d) => PlayoffBracket(
        alliances: [for (final a in jsonMaps(d['alliances'])) BracketAlliance.fromJson(a)],
        results: [for (final r in jsonMaps(d['results'])) BracketResult.fromJson(r)],
        winners: _seeds(d['winners']),
        size: jsonInt(d['size']),
        picks: _picks,
        isFtc: jsonBool(d['isFtc']),
      );

  String _sourceText(BracketSource s) => s.winnerOf != null
      ? context.trArgs('bracket.winner_of', 'Winner of match {match}', {'match': s.winnerOf!})
      : s.loserOf != null
          ? context.trArgs('bracket.loser_of', 'Loser of match {match}', {'match': s.loserOf!})
          : context.tr('bracket.bye', 'Bye');

  Widget _side(BracketMatch m, bool isA) {
    final alliance = isA ? m.a : m.b;
    final muted = ObsidianUITheme.getSecondaryTextColor(context);
    const padding = EdgeInsets.symmetric(horizontal: 12, vertical: 6);
    if (alliance == null) {
      final text = m.bye && m.winner != null ? context.tr('bracket.bye', 'Bye') : _sourceText(isA ? m.spec.a : m.spec.b);
      return Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: padding,
        alignment: AlignmentDirectional.centerStart,
        child: Text(text, style: TextStyle(color: muted, fontSize: 13)),
      );
    }
    final wins = m.winner?.seed == alliance.seed && !m.bye;
    final chance = m.chance == null ? null : (isA ? m.chance! : 1 - m.chance!);
    final String right;
    if (m.bye) {
      right = '';
    } else if (m.status == BracketStatus.played || m.games.isNotEmpty) {
      right = m.games.isEmpty ? (wins ? '✓' : '') : m.games.map((g) => isA ? g.a : g.b).join(' · ');
    } else {
      right = chanceText(chance!);
    }
    final style = TextStyle(
        fontWeight: wins ? FontWeight.w700 : FontWeight.w400, fontSize: 13.5, color: ObsidianUITheme.getPrimaryTextColor(context));
    final row = Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: padding,
      color: m.status == BracketStatus.picked && wins ? ObsidianUITheme.getPrimaryAccent(context).withValues(alpha: 0.18) : null,
      child: Row(children: [
        SizedBox(width: 20, child: Text('${alliance.seed}', style: style.copyWith(fontWeight: FontWeight.w700))),
        Expanded(child: Text(alliance.teams.map((t) => t.teamNumber).join(' '), style: style)),
        const SizedBox(width: 8),
        Text(right, style: style),
      ]),
    );
    if (m.bye || m.projected || m.status == BracketStatus.played) return row;
    return Semantics(
      button: true,
      selected: m.status == BracketStatus.picked && wins,
      label: context.trArgs('bracket.pick_label', 'Alliance {seed} wins, {chance} chance', {'seed': '${alliance.seed}', 'chance': chanceText(chance!)}),
      excludeSemantics: true,
      child: InkWell(onTap: () => _pick(m, alliance), child: row),
    );
  }

  Widget _match(BracketMatch m, Map<String, dynamic> times) {
    final muted = ObsidianUITheme.getSecondaryTextColor(context);
    final line = ObsidianUITheme.getBorderColor(context);
    final tag = switch (m.status) {
      BracketStatus.played => context.tr('bracket.played', 'Played'),
      BracketStatus.picked => context.tr('bracket.your_pick', 'Your pick'),
      BracketStatus.open => m.projected && !m.bye ? context.tr('bracket.projected', 'If favourites win') : '',
    };
    final time = m.status == BracketStatus.played || m.bye ? null : jsonInt(times[m.id]);
    return Container(
      width: 236,
      margin: const EdgeInsets.symmetric(vertical: 8),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: ObsidianUITheme.getSurfaceColor(context),
        border: Border.all(color: m.projected ? line.withValues(alpha: line.a * 0.5) : line),
        borderRadius: BorderRadius.circular(ObsidianTokens.radius),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(children: [
            Text(
              m.side == BracketSide.finals ? context.tr('bracket.final', 'Final') : context.trArgs('bracket.match', 'Match {match}', {'match': m.id}),
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: muted),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                [if (tag.isNotEmpty) tag, if (time != null) matchTimeText(context, time)].join(' · '),
                textAlign: TextAlign.end,
                style: TextStyle(fontSize: 12, color: muted),
              ),
            ),
          ]),
        ),
        Divider(height: 1, color: line),
        _side(m, true),
        Divider(height: 1, color: line),
        _side(m, false),
      ]),
    );
  }

  Widget _rounds(Iterable<BracketMatch> matches, Map<String, dynamic> times) {
    final rounds = <int, List<BracketMatch>>{};
    for (final m in matches) {
      (rounds[m.spec.round] ??= []).add(m);
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (i, list) in rounds.values.indexed) ...[
            if (i > 0) const SizedBox(width: 20),
            Column(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [for (final m in list) _match(m, times)]),
          ],
        ]),
      ),
    );
  }

  Widget _odds(PlayoffBracket bracket) {
    final muted = ObsidianUITheme.getSecondaryTextColor(context);
    final bySeed = {for (final a in bracket.alliances) a.seed: a};
    final reserve = context.tr('bracket.reserve', 'reserve');
    return Column(children: [
      for (final o in bracket.odds())
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(width: 24, child: Text('${o.seed}', style: const TextStyle(fontWeight: FontWeight.w700))),
              Expanded(child: Text(bySeed[o.seed]!.teams.map((t) => t.playing ? '${t.teamNumber}' : '${t.teamNumber} ($reserve)').join(', '))),
              const SizedBox(width: 8),
              Text(chanceText(o.title), style: const TextStyle(fontWeight: FontWeight.w700)),
            ]),
            const SizedBox(height: 6),
            LinearProgressIndicator(value: o.title.clamp(0.0, 1.0), minHeight: 6, borderRadius: BorderRadius.circular(3)),
            const SizedBox(height: 4),
            Text(
              '${context.tr('bracket.reach_final', 'Reaches final')}: ${chanceText(o.reachesFinal)} · '
              '${context.tr('bracket.expected_score', 'Expected score')}: ${bySeed[o.seed]!.score.round()}',
              style: TextStyle(fontSize: 12, color: muted),
            ),
          ]),
        ),
    ]);
  }

  List<Widget> _body(Map<String, dynamic> d) {
    final bracket = _bracket(d);
    if (bracket.alliances.length < 2) {
      return [
        PortedSection(
          title: context.tr('bracket.empty_title', 'No alliances yet'),
          subtitle: context.tr('bracket.empty',
              'The bracket fills in when the playoff schedule is published. Until then, put at least two alliances on the Alliance Selection board.'),
        ),
      ];
    }
    final times = jsonMap(d['times']);
    final lower = bracket.matches.where((m) => m.side == BracketSide.lower);
    final fromSchedule = d['source'] == 'schedule';
    final metrics = jsonList(d['metrics']);
    final robots = bracket.isFtc ? 2 : 3;
    final short = [for (final a in bracket.alliances) if (a.teams.where((t) => t.playing).length < robots) a.seed];
    final top = bracket.alliances.fold<int>(0, (most, a) => a.seed > most ? a.seed : most);
    final fullSizes = bracket.isFtc ? const [2, 4, 6, 8] : const [4, 8];
    final notes = [
      metrics.isNotEmpty
          ? context.trArgs('bracket.basis', "Predicted from {sources}, scaled to this event's real scores.", {'sources': metrics.join(', ')})
          : context.tr('bracket.no_strengths',
              "There's no scouting, statistics or results for these teams yet, so every match is shown as even."),
      if (short.isNotEmpty)
        context.trArgs('bracket.short', 'Not full yet: alliance {seeds}. Its score counts only the robots picked so far.', {'seeds': short.join(', ')}),
      if (!fullSizes.contains(bracket.alliances.length) || top != bracket.alliances.length)
        context.tr('bracket.byes', "Alliances that don't exist count as byes."),
      if (bracket.isFtc && top > 2)
        context.tr('bracket.ftc_final', 'In the final, the alliance from the lower bracket has to win twice and the other only once.'),
    ];
    return [
      PortedNotice(
        fromSchedule
            ? context.tr('bracket.from_schedule', "Alliances, seeds and results come from the event's playoff schedule.")
            : context.tr('bracket.from_board',
                "The playoff schedule hasn't synced yet, so this uses your Alliance Selection board. It switches over by itself."),
        icon: fromSchedule ? Icons.event_available_rounded : Icons.edit_note_rounded,
      ),
      PortedSection(
        title: context.tr('bracket.upper', 'Upper bracket'),
        actions: [
          if (_picks.isNotEmpty) TextButton(onPressed: _clearPicks, child: Text(context.tr('bracket.clear_picks', 'Clear my picks'))),
        ],
        child: _rounds(bracket.matches.where((m) => m.side != BracketSide.lower), times),
      ),
      if (lower.isNotEmpty) PortedSection(title: context.tr('bracket.lower', 'Lower bracket'), child: _rounds(lower, times)),
      PortedSection(title: context.tr('bracket.wins_event', 'Wins event'), child: _odds(bracket)),
      PortedNotice(notes.join(' ')),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    return PortedPageList(
      onRefresh: _load,
      isBarsVisible: widget.isBarsVisible,
      children: [
        PortedSection(
          title: context.tr('nav.playoff_bracket', 'Playoff Bracket'),
          subtitle: context.tr('bracket.notice',
              'The double-elimination playoffs with predictions. Pick a winner in any open match to see how the rest changes.'),
          child: DropdownButtonFormField<String>(
            key: ValueKey('$_eventKey-${_events.length}'),
            isExpanded: true,
            initialValue: _eventKey.isEmpty ? null : _eventKey,
            dropdownColor: ObsidianUITheme.getSurfaceColor(context),
            decoration: InputDecoration(labelText: context.tr('bracket.event', 'Event'), isDense: true),
            items: [
              for (final e in _events)
                DropdownMenuItem(value: e.eventKey, child: Text('${e.name} (${e.eventKey})', overflow: TextOverflow.ellipsis)),
              if (_eventKey.isNotEmpty && !_events.any((e) => e.eventKey == _eventKey)) DropdownMenuItem(value: _eventKey, child: Text(_eventKey)),
            ],
            onChanged: (v) {
              _eventKey = v ?? '';
              _data = null;
              _load();
            },
          ),
        ),
        if (_saved) PortedNotice(context.tr('briefing.saved_copy', "You're offline. This is the last copy saved on this device."), icon: Icons.cloud_off_rounded),
        if (_loading)
          const PortedLoading()
        else if (_error != null)
          PortedError(message: context.trArgs('bracket.load_failed', "Couldn't load the bracket: {error}", {'error': _error!}), onRetry: _load)
        else if (d == null)
          PortedNotice(context.tr('bracket.no_event', 'Choose an event to see its bracket.'))
        else
          ..._body(d),
      ],
    );
  }
}
