import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../models/insight_models.dart';
import '../services/api_service.dart';
import '../theme/obsidian_tokens.dart';
import '../theme/obsidian_ui_theme.dart';
import 'obsidian_glass_card.dart';

/// Season tab on the team screen: season-long stats from every data source (GET /api/team-season).
/// It loads the first time it is shown, since the server calls external APIs for it.
class TeamSeasonSection extends StatefulWidget {
  final ApiService apiService;
  final int teamNumber;

  const TeamSeasonSection({super.key, required this.apiService, required this.teamNumber});

  @override
  State<TeamSeasonSection> createState() => _TeamSeasonSectionState();
}

class _TeamSeasonSectionState extends State<TeamSeasonSection> with AutomaticKeepAliveClientMixin {
  final Map<int, TeamSeasonResponse> _byYear = {};
  late int _baseYear;
  late int _year;
  bool _loading = false;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  bool get _isFtc => widget.apiService.currentProgram.toUpperCase() == 'FTC';

  @override
  void initState() {
    super.initState();
    _baseYear = widget.apiService.currentSettings?.year ?? DateTime.now().year;
    _year = _baseYear;
    _load(_year);
  }

  Future<void> _load(int year, {bool force = false}) async {
    if (!force && _byYear.containsKey(year)) {
      setState(() {
        _year = year;
        _error = null;
      });
      return;
    }
    setState(() {
      _year = year;
      _loading = true;
      _error = null;
    });
    try {
      final data = await widget.apiService.fetchTeamSeason(widget.teamNumber, year: year);
      if (!mounted) return;
      setState(() {
        _byYear[year] = data;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e is TeamSeasonException ? e.reason : e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final data = _byYear[_year];
    return RefreshIndicator(
      onRefresh: () => _load(_year, force: true),
      child: ListView(
        physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: [
          _header(context),
          const SizedBox(height: 8),
          if (_loading)
            _message(context, Icons.travel_explore_rounded,
                context.tr('team_details.season_loading', 'Gathering the season from every data source...'),
                spinner: true)
          else if (_error != null && data == null)
            _errorCard(context, _error!)
          else if (data != null) ...[
            if (data.sources.isNotEmpty) _sources(context, data.sources),
            const SizedBox(height: 12),
            if (!data.hasAnything)
              _message(context, Icons.event_busy_rounded,
                  context.tr('team_details.season_empty', 'No season data found for this team and year.'))
            else ...[
              _summary(context, data),
              if (data.ranks.isNotEmpty) _ranks(context, data.ranks),
              if (data.events.isNotEmpty) _events(context, data),
              if (data.awards.isNotEmpty) _awards(context, data),
            ],
          ],
        ],
      ),
    );
  }

  Widget _header(BuildContext context) {
    final primary = ObsidianUITheme.getPrimaryTextColor(context);
    return Row(
      children: [
        Icon(Icons.timeline_rounded, color: ObsidianUITheme.primaryAccent, size: 20),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            context.tr('team_details.season_stats', 'Season Stats'),
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: primary),
          ),
        ),
        DropdownButton<int>(
          value: _year,
          underline: const SizedBox.shrink(),
          borderRadius: BorderRadius.circular(ObsidianTokens.radius),
          items: [
            for (var y = _baseYear; y >= _baseYear - 4; y--)
              DropdownMenuItem(value: y, child: Text(seasonYearLabel(y, isFtc: _isFtc))),
          ],
          onChanged: _loading ? null : (y) => y == null ? null : _load(y),
        ),
        IconButton(
          tooltip: context.tr('team_details.season_refresh', 'Load again'),
          icon: const Icon(Icons.refresh_rounded),
          onPressed: _loading ? null : () => _load(_year, force: true),
        ),
      ],
    );
  }

  Widget _message(BuildContext context, IconData icon, String text, {bool spinner = false}) {
    final secondary = ObsidianUITheme.getSecondaryTextColor(context);
    return ObsidianGlassCard(
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.all(32),
      child: Column(
        children: [
          if (spinner)
            CircularProgressIndicator(color: ObsidianUITheme.primaryAccent)
          else
            Icon(icon, size: 40, color: secondary.withValues(alpha: 0.6)),
          const SizedBox(height: 12),
          Text(text, textAlign: TextAlign.center, style: TextStyle(color: secondary)),
        ],
      ),
    );
  }

  Widget _errorCard(BuildContext context, String reason) {
    final secondary = ObsidianUITheme.getSecondaryTextColor(context);
    final text = switch (reason) {
      'offline' => context.tr('team_details.season_offline', "You're offline and this season hasn't been loaded on this device yet."),
      'unsupported' => context.tr('team_details.season_unsupported', "This server doesn't have season stats yet. Update the server to use them."),
      'rate_limited' => context.tr('team_details.season_rate_limited', 'Too many season lookups for your team right now. Try again in a minute.'),
      _ => '${context.tr('team_details.season_failed', "Couldn't load season stats:")} $reason',
    };
    return ObsidianGlassCard(
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          Icon(Icons.cloud_off_rounded, size: 40, color: secondary.withValues(alpha: 0.6)),
          const SizedBox(height: 12),
          Text(text, textAlign: TextAlign.center, style: TextStyle(color: secondary)),
          if (reason != 'unsupported') ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: Text(context.tr('common.retry', 'Retry')),
              onPressed: () => _load(_year, force: true),
            ),
          ],
        ],
      ),
    );
  }

  Widget _sources(BuildContext context, List<TeamSeasonSource> sources) {
    final secondary = ObsidianUITheme.getSecondaryTextColor(context);
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: sources.map((s) {
        final (icon, color) = switch (s.status) {
          'ok' => (Icons.check_circle_rounded, ObsidianUITheme.success(context)),
          'empty' => (Icons.radio_button_unchecked_rounded, secondary),
          'skipped' => (Icons.remove_circle_outline_rounded, secondary),
          _ => (Icons.error_rounded, ObsidianUITheme.danger(context)),
        };
        final note = seasonSourceNote(s, (k, f) => context.tr(k, f));
        final chip = Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(ObsidianTokens.radiusPill),
            border: Border.all(color: ObsidianUITheme.getBorderColor(context)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 4),
              // Flexible so a long note wraps inside the chip on a phone.
              Flexible(
                child: Text(
                  note.isEmpty ? seasonSourceName(s.id, (k, f) => context.tr(k, f)) : '${seasonSourceName(s.id, (k, f) => context.tr(k, f))} ($note)',
                  style: TextStyle(fontSize: 11.5, color: secondary),
                ),
              ),
            ],
          ),
        );
        return s.status == 'error' && (s.detail ?? '').isNotEmpty
            ? Tooltip(message: s.detail!, triggerMode: TooltipTriggerMode.tap, child: chip)
            : chip;
      }).toList(),
    );
  }

  Widget _summary(BuildContext context, TeamSeasonResponse data) {
    final s = data.summary;
    String t(String k, String f) => context.tr(k, f);
    final tiles = <_Tile>[];

    if (s.wins != null) {
      tiles.add(_Tile(
        t('team_details.season_record', 'Record'),
        recordText(s.wins, s.losses, s.ties),
        s.winRate != null ? '${(s.winRate! * 100).toStringAsFixed(0)}% ${t('team_details.season_win_rate', 'win rate')}' : null,
      ));
    }
    tiles.add(_Tile(
      t('team_details.season_events', 'Events'),
      '${s.eventsPlayed}',
      s.eventsScheduled > s.eventsPlayed ? '${s.eventsScheduled - s.eventsPlayed} ${t('team_details.season_upcoming', 'upcoming')}' : null,
    ));
    if (s.bestRank != null) {
      tiles.add(_Tile(
        t('team_details.season_best_rank', 'Best Qual Rank'),
        '#${s.bestRank}',
        s.averageRank != null ? '${t('team_details.season_avg', 'avg')} ${_num(s.averageRank)}' : null,
      ));
    }
    final epa = data.rating('statbotics', 'epa');
    if (epa != null) {
      final parts = _phaseParts(data, 'statbotics', 'epa');
      final range = s.epaStart != null && s.epaMax != null
          ? '${_num(s.epaStart)} → ${_num(s.epaMax)} ${t('team_details.season_peak', 'peak')}'
          : null;
      tiles.add(_Tile(t('team_details.season_epa', 'Season EPA'), _num(epa.value),
          [ratingRankText(epa), parts, range].whereType<String>().where((x) => x.isNotEmpty).join(' · '),
          source: 'Statbotics'));
    }
    final xp = data.rating('match13', 'xp');
    if (xp != null) {
      tiles.add(_Tile(t('team_details.season_xp', 'Season xP'), _num(xp.value), ratingRankText(xp), source: 'Match 13'));
    }
    final ftcOpr = data.rating('ftcscout', 'opr');
    if (ftcOpr != null) {
      tiles.add(_Tile(t('team_details.season_opr', 'Season OPR'), _num(ftcOpr.value),
          [ratingRankText(ftcOpr), _phaseParts(data, 'ftcscout', 'opr')].where((x) => x.isNotEmpty).join(' · '),
          source: 'FTC Scout'));
    }
    if (s.bestOpr != null) {
      tiles.add(_Tile(
        t('team_details.season_best_opr', 'Best Event OPR'),
        _num(s.bestOpr),
        s.averageOpr != null ? '${t('team_details.season_avg', 'avg')} ${_num(s.averageOpr)}' : null,
        source: data.isFtc ? 'FTC Scout' : 'The Blue Alliance',
      ));
    }
    tiles.add(_Tile(
      t('team_details.season_scouted', 'Scouted Avg'),
      s.scoutedAveragePoints != null ? _num(s.scoutedAveragePoints) : '--',
      '${s.scoutedMatches} ${s.scoutedMatches == 1 ? t('team_details.season_match', 'match') : t('team_details.season_matches', 'matches')}'
          ' · ${s.scoutedEvents} ${s.scoutedEvents == 1 ? t('team_details.season_event_lower', 'event') : t('team_details.season_events_lower', 'events')}',
      source: t('team_details.season_our_scouting', 'Our scouting'),
    ));
    if (s.awardCount > 0) tiles.add(_Tile(t('team_details.season_awards', 'Awards'), '${s.awardCount}', null));

    final meta = [
      data.nickname,
      if (data.rookieYear != null) '${t('team_details.season_rookie', 'Rookie year')} ${data.rookieYear}',
    ].whereType<String>().where((x) => x.isNotEmpty).join(' · ');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (meta.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(meta, style: TextStyle(color: ObsidianUITheme.getSecondaryTextColor(context), fontSize: 13)),
          ),
        LayoutBuilder(builder: (context, box) {
          final columns = box.maxWidth >= 900 ? 4 : (box.maxWidth >= 560 ? 3 : 2);
          final width = (box.maxWidth - (columns - 1) * 8) / columns;
          return Wrap(
            spacing: 8,
            runSpacing: 8,
            children: tiles.map((tile) => SizedBox(width: width, child: _tileCard(context, tile))).toList(),
          );
        }),
      ],
    );
  }

  String _phaseParts(TeamSeasonResponse data, String source, String prefix) {
    final auto = data.rating(source, '${prefix}_auto');
    final tele = data.rating(source, '${prefix}_teleop');
    final end = data.rating(source, '${prefix}_endgame');
    return [
      if (auto != null) 'Auto ${_num(auto.value)}',
      if (tele != null) 'Tele ${_num(tele.value)}',
      if (end != null) 'End ${_num(end.value)}',
    ].join(' · ');
  }

  Widget _tileCard(BuildContext context, _Tile tile) {
    final primary = ObsidianUITheme.getPrimaryTextColor(context);
    final secondary = ObsidianUITheme.getSecondaryTextColor(context);
    return ObsidianGlassCard(
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tile.label.toUpperCase(),
              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: 0.4, color: secondary)),
          const SizedBox(height: 4),
          Text(tile.value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: primary)),
          if ((tile.sub ?? '').isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(tile.sub!, style: TextStyle(fontSize: 11.5, color: secondary)),
          ],
          if (tile.source != null) ...[
            const SizedBox(height: 4),
            Text(tile.source!, style: TextStyle(fontSize: 10.5, color: secondary.withValues(alpha: 0.75))),
          ],
        ],
      ),
    );
  }

  Widget _card(BuildContext context, {required IconData icon, required String title, String? description, required List<Widget> children}) {
    final primary = ObsidianUITheme.getPrimaryTextColor(context);
    final secondary = ObsidianUITheme.getSecondaryTextColor(context);
    return ObsidianGlassCard(
      margin: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(icon, color: ObsidianUITheme.primaryAccent, size: 20),
            const SizedBox(width: 8),
            Expanded(child: Text(title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: primary))),
          ]),
          if (description != null) ...[
            const SizedBox(height: 4),
            Text(description, style: TextStyle(fontSize: 12, color: secondary)),
          ],
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }

  Widget _ranks(BuildContext context, List<TeamSeasonRank> ranks) {
    final secondary = ObsidianUITheme.getSecondaryTextColor(context);
    final primary = ObsidianUITheme.getPrimaryTextColor(context);
    String t(String k, String f) => context.tr(k, f);
    return _card(
      context,
      icon: Icons.public_rounded,
      title: t('team_details.season_epa_ranks', 'EPA Rankings'),
      description: t('team_details.season_epa_ranks_desc', "Where this team's season EPA ranks among all teams, from Statbotics."),
      children: ranks.map((r) {
        final scope = seasonScopeName(r.scope, t);
        final label = (r.label ?? '').isNotEmpty ? '$scope (${r.label})' : scope;
        final top = r.percentile != null ? '${t('team_details.season_top', 'top')} ${((1 - r.percentile!) * 100).clamp(0.1, 100).toStringAsFixed(1)}%' : '';
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Semantics(
            label: '$label: #${r.rank}${r.teamCount != null ? ' of ${r.teamCount}' : ''}',
            excludeSemantics: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Expanded(child: Text(label, style: TextStyle(fontSize: 13, color: primary))),
                  Text('#${r.rank}${r.teamCount != null ? ' / ${r.teamCount}' : ''}',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: primary)),
                  if (top.isNotEmpty) Text('  $top', style: TextStyle(fontSize: 12, color: secondary)),
                ]),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: (r.percentile ?? 0).clamp(0.0, 1.0),
                    minHeight: 6,
                    color: ObsidianUITheme.primaryAccent,
                    backgroundColor: ObsidianUITheme.getBorderColor(context),
                  ),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _events(BuildContext context, TeamSeasonResponse data) {
    String t(String k, String f) => context.tr(k, f);
    return _card(
      context,
      icon: Icons.event_note_rounded,
      title: t('team_details.season_event_by_event', 'Event by Event'),
      description: t('team_details.season_event_by_event_desc',
          'In date order, so you can see how the team trended through the season. Scouted is our average scouted points (matches scouted).'),
      children: data.events.map((e) => _eventRow(context, e, data.isFtc)).toList(),
    );
  }

  Widget _eventRow(BuildContext context, TeamSeasonEvent e, bool isFtc) {
    final primary = ObsidianUITheme.getPrimaryTextColor(context);
    final secondary = ObsidianUITheme.getSecondaryTextColor(context);
    final isDark = ObsidianUITheme.isDark(context);
    String t(String k, String f) => context.tr(k, f);

    final meta = [
      e.eventKey,
      if (e.type != null) seasonEventTypeName(e.type!),
      if (e.week != null) '${t('team_details.season_week', 'Week')} ${e.week}',
      if (e.startDate != null) e.startDate!.length >= 10 ? e.startDate!.substring(0, 10) : e.startDate!,
    ].join(' · ');

    final stats = <String>[
      if (e.qualRank != null) '${t('team_details.season_rank', 'Rank')} #${e.qualRank}${e.numTeams != null ? ' / ${e.numTeams}' : ''}',
      if (e.qualWins != null) '${t('team_details.season_qual_record', 'Qual W-L-T')} ${recordText(e.qualWins, e.qualLosses, e.qualTies)}',
      if (e.rankingScore != null)
        '${isFtc ? t('team_details.season_rp', 'Avg RP') : t('team_details.season_ranking_score', 'Ranking Score')} ${e.rankingScore!.toStringAsFixed(2)}',
      if (seasonPlayoffText(e).isNotEmpty) seasonPlayoffText(e),
      if (e.epa != null) 'EPA ${_num(e.epa)}',
      if (e.opr != null) 'OPR ${_num(e.opr)}',
      if (e.scoutedMatches > 0) '${t('team_details.season_scouted_col', 'Scouted')} ${_num(e.scoutedAveragePoints)} (${e.scoutedMatches})',
    ];

    final statusColor = switch (e.status) {
      'completed' => ObsidianUITheme.success(context),
      'ongoing' => ObsidianUITheme.warning(context),
      _ => secondary,
    };
    final statusLabel = switch (e.status) {
      'completed' => t('team_details.season_completed', 'Completed'),
      'ongoing' => t('team_details.season_ongoing', 'Ongoing'),
      'upcoming' => t('team_details.season_upcoming_status', 'Upcoming'),
      _ => null,
    };

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? Colors.black26 : Colors.black.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(ObsidianTokens.radius),
        border: Border.all(
          color: e.isCurrentEvent ? ObsidianUITheme.primaryAccent : ObsidianUITheme.getBorderColor(context),
          width: e.isCurrentEvent ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // A Wrap, so the status pills drop under a long event name on a phone.
          Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(e.name ?? e.eventKey, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: primary)),
              if (e.isCurrentEvent)
                _pill(context, t('team_details.season_current', 'Current event'), ObsidianUITheme.primaryAccent),
              if (statusLabel != null) _pill(context, statusLabel, statusColor),
            ],
          ),
          const SizedBox(height: 2),
          Text(meta, style: TextStyle(fontSize: 11.5, color: secondary)),
          if (stats.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: stats.map((s) => _pill(context, s, null)).toList(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _pill(BuildContext context, String text, Color? color) {
    final isDark = ObsidianUITheme.isDark(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color?.withValues(alpha: 0.14) ?? (isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.06)),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: color != null ? FontWeight.w700 : FontWeight.normal,
          color: color ?? (isDark ? Colors.white70 : Colors.black87),
        ),
      ),
    );
  }

  Widget _awards(BuildContext context, TeamSeasonResponse data) {
    final primary = ObsidianUITheme.getPrimaryTextColor(context);
    final secondary = ObsidianUITheme.getSecondaryTextColor(context);
    final names = {for (final e in data.events) e.eventKey.toLowerCase(): e.name};
    return _card(
      context,
      icon: Icons.emoji_events_rounded,
      title: context.tr('team_details.season_awards', 'Awards'),
      children: data.awards.map((a) {
        final where = a.eventKey == null ? null : (names[a.eventKey!.toLowerCase()] ?? a.eventKey);
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.emoji_events_outlined, size: 18, color: ObsidianUITheme.warning(context)),
              const SizedBox(width: 8),
              Expanded(
                child: Text.rich(TextSpan(children: [
                  TextSpan(text: a.name, style: TextStyle(fontWeight: FontWeight.w600, color: primary)),
                  if (where != null) TextSpan(text: ' · $where', style: TextStyle(color: secondary)),
                ])),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}

class _Tile {
  final String label;
  final String value;
  final String? sub;
  final String? source;
  _Tile(this.label, this.value, this.sub, {this.source});
}

String _num(double? v, [int digits = 1]) => v == null || !v.isFinite ? '--' : v.toStringAsFixed(digits);

typedef SeasonTr = String Function(String key, String fallback);

/// '2025' for FRC, '2025-26' for FTC.
String seasonYearLabel(int year, {required bool isFtc}) =>
    isFtc ? '$year-${(year + 1).toString().substring(2)}' : '$year';

String recordText(int? wins, int? losses, int? ties) =>
    '${wins ?? 0}-${losses ?? 0}${(ties ?? 0) > 0 ? '-$ties' : ''}';

String ratingRankText(TeamSeasonRating r) {
  if (r.rank == null) return '';
  return r.outOf != null ? '#${r.rank} of ${r.outOf}' : '#${r.rank}';
}

String seasonSourceName(String id, SeasonTr t) => switch (id) {
      'tba' => 'The Blue Alliance',
      'first' => 'FIRST API',
      'statbotics' => 'Statbotics',
      'match13' => 'Match 13',
      'ftcscout' => 'FTC Scout',
      'scouting' => t('team_details.season_our_scouting', 'Our scouting'),
      _ => id,
    };

/// The note after a source's name: why it was skipped, or that it had nothing.
String seasonSourceNote(TeamSeasonSource s, SeasonTr t) => switch (s.status) {
      'ok' => '',
      'empty' => t('team_details.season_src_empty', 'no data'),
      'skipped' => switch (s.detail) {
          'no_key' => t('team_details.season_src_no_key', 'no API key set'),
          'disabled' => t('team_details.season_src_disabled', 'turned off in Admin Settings'),
          'tba_used' => t('team_details.season_src_tba_used', 'TBA already answered'),
          _ => t('team_details.season_src_skipped', 'not used'),
        },
      _ => t('team_details.season_src_error', 'unavailable'),
    };

String seasonScopeName(String scope, SeasonTr t) => switch (scope) {
      'world' => t('team_details.season_world', 'World'),
      'country' => t('team_details.season_country', 'Country'),
      'state' => t('team_details.season_state', 'State/Province'),
      'district' => t('team_details.season_district', 'District'),
      _ => scope,
    };

const _eventTypes = {
  'regional': 'Regional',
  'district': 'District',
  'district_cmp': 'District Champs',
  'district_cmp_division': 'District Champs Division',
  'cmp_division': 'Champs Division',
  'cmp_finals': 'Champs',
  'champs_div': 'Champs Division',
  'einstein': 'Einstein',
  'offseason': 'Offseason',
  'preseason': 'Preseason',
  'foc': 'Festival of Champions',
  'qualifier': 'Qualifier',
  'league_meet': 'League Meet',
  'league_tournament': 'League Tournament',
  'championship': 'Championship',
  'firstchampionship': 'FIRST Championship',
  'scrimmage': 'Scrimmage',
};

String seasonEventTypeName(String type) => _eventTypes[type.toLowerCase()] ?? type;

const _playoffLevels = {'ef': 'Eighthfinals', 'qf': 'Quarterfinals', 'sf': 'Semifinals', 'f': 'Finals'};
const _pickLabels = ['Captain', '1st pick', '2nd pick', '3rd pick'];

/// Alliance and playoff result, e.g. 'A2 1st pick · Out in Semifinals'.
String seasonPlayoffText(TeamSeasonEvent e) {
  final parts = <String>[];
  if (e.allianceNumber != null) {
    final pick = e.alliancePick == null
        ? ''
        : ' ${e.alliancePick! < _pickLabels.length ? _pickLabels[e.alliancePick!] : '${e.alliancePick}th pick'}';
    parts.add('A${e.allianceNumber}$pick');
  }
  if (e.playoffLevel != null) {
    final level = _playoffLevels[e.playoffLevel] ?? e.playoffLevel!.toUpperCase();
    parts.add(switch (e.playoffStatus) {
      'won' => e.playoffLevel == 'f' ? 'Won event' : 'Won $level',
      'eliminated' => 'Out in $level',
      'playing' => 'Playing $level',
      _ => level,
    });
  } else if (e.playoffWins != null) {
    parts.add('${recordText(e.playoffWins, e.playoffLosses, e.playoffTies)} playoffs');
  }
  return parts.join(' · ');
}
