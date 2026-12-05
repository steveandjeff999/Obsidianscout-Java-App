import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../models/insight_models.dart';
import '../services/api_service.dart';
import '../theme/obsidian_ui_theme.dart';
import 'obsidian_glass_card.dart';

typedef ReadinessTr = String Function(String key, String fallback);

/// Pre-event checklist (GET /api/event-readiness). The server answers admins only, so the card hides
/// itself when there is no answer (not an admin, older server, offline).
class EventReadinessCard extends StatefulWidget {
  final ApiService apiService;

  const EventReadinessCard({super.key, required this.apiService});

  @override
  State<EventReadinessCard> createState() => _EventReadinessCardState();
}

class _EventReadinessCardState extends State<EventReadinessCard> {
  EventReadinessResponse? _data;
  bool _loading = true;
  bool? _expanded;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final data = await widget.apiService.fetchEventReadiness();
    if (!mounted) return;
    setState(() {
      _data = data;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    if (data == null) return const SizedBox.shrink();
    String t(String k, String f) => context.tr(k, f);
    final primary = ObsidianUITheme.getPrimaryTextColor(context);
    final secondary = ObsidianUITheme.getSecondaryTextColor(context);
    final overall = data.failCount > 0 ? 'fail' : (data.warnCount > 0 ? 'warn' : 'ok');
    final (icon, color) = readinessStatusStyle(context, overall);
    final where = data.eventName ?? (data.eventKey.isNotEmpty ? data.eventKey : null);

    return Padding(
      // Same spacing as the other Settings cards.
      padding: const EdgeInsets.only(bottom: 10),
      child: ObsidianGlassCard(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            key: ValueKey('readiness-${data.generatedAt}'),
            // Open when something needs attention, until the user toggles it.
            initiallyExpanded: _expanded ?? (data.failCount + data.warnCount > 0),
            onExpansionChanged: (open) => _expanded = open,
            leading: Icon(icon, color: color),
            title: Text(t('readiness.title', 'Event readiness'),
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: primary)),
            subtitle: Text(
              [if (where != null) where, readinessSummary(data, t)].join(' · '),
              style: TextStyle(fontSize: 12.5, color: secondary),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: t('readiness.refresh', 'Run checks again'),
                  icon: _loading
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.refresh_rounded),
                  onPressed: _loading ? null : _load,
                ),
                const Icon(Icons.expand_more_rounded),
              ],
            ),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            children: data.checks.map((c) => _checkRow(context, c)).toList(),
          ),
        ),
      ),
    );
  }

  Widget _checkRow(BuildContext context, ReadinessCheck c) {
    String t(String k, String f) => context.tr(k, f);
    final primary = ObsidianUITheme.getPrimaryTextColor(context);
    final secondary = ObsidianUITheme.getSecondaryTextColor(context);
    final (icon, color) = readinessStatusStyle(context, c.status);
    final text = readinessText(c, t, DateTime.now());
    return Semantics(
      label: '${text.title}, ${readinessStatusLabel(c.status, t)}. ${text.detail}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(text.title, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5, color: primary)),
                  if (text.detail.isNotEmpty)
                    Text(text.detail, style: TextStyle(fontSize: 12.5, color: secondary)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

(IconData, Color) readinessStatusStyle(BuildContext context, String status) => switch (status) {
      'ok' => (Icons.check_circle_rounded, ObsidianUITheme.success(context)),
      'warn' => (Icons.warning_amber_rounded, ObsidianUITheme.warning(context)),
      'fail' => (Icons.cancel_rounded, ObsidianUITheme.danger(context)),
      _ => (Icons.info_outline_rounded, ObsidianUITheme.getSecondaryTextColor(context)),
    };

String readinessStatusLabel(String status, ReadinessTr t) => switch (status) {
      'ok' => t('readiness.status_ok', 'Ready'),
      'warn' => t('readiness.status_warn', 'Check'),
      'fail' => t('readiness.status_fail', 'Problem'),
      _ => t('readiness.status_info', 'Note'),
    };

/// '2 problems, 1 to check', '1 to check' or 'All set'.
String readinessSummary(EventReadinessResponse data, ReadinessTr t) {
  final toCheck = '${data.warnCount} ${t('readiness.to_check', 'to check')}';
  if (data.failCount > 0) {
    final problems =
        '${data.failCount} ${data.failCount == 1 ? t('readiness.problem', 'problem') : t('readiness.problems', 'problems')}';
    return data.warnCount > 0 ? '$problems, $toCheck' : problems;
  }
  if (data.warnCount > 0) return toCheck;
  return t('readiness.all_ready', 'All set');
}

// [title, detail by status]. {name} placeholders come from the check's params. Same wording as the website.
const Map<String, (String, Map<String, String>)> _readinessText = {
  'event_selected': ('Event selected', {
    'ok': '{name} ({eventKey}){when}',
    'fail': "No event is set, or {eventKey} isn't in the event list. Pick the event under Settings.",
  }),
  'api_keys': ('Data source keys', {
    'ok': 'Using {sources}.',
    'fail': "No TBA key or FIRST API credentials. Teams and the match schedule can't sync without one.",
  }),
  'shared_keys_rate_limited': ('Shared API keys', {
    'warn': "The server's shared {sources} key is being rate limited. Add your team's own key so syncing keeps working at the event.",
  }),
  'teams_synced': ('Team list', {
    'ok': '{count} teams synced.',
    'fail': 'No teams synced for this event yet. Run a sync from Events.',
  }),
  'schedule_synced': ('Qualification schedule', {
    'ok': '{count} qualification matches synced.',
    'warn': 'No qualification matches yet. This is normal until the schedule is published, usually the night before quals.',
  }),
  'last_sync': ('Last sync', {
    'ok': 'Event data synced {ago}.',
    'warn': "Event data hasn't synced recently{agoSuffix}. Run a sync so the schedule and teams are current.",
  }),
  'stats_sources': ('Prediction sources', {
    'ok': '{sources} turned on.',
    'warn': 'A stats source is turned on but has no {missing} key, so its numbers will be empty.',
    'info': 'No EPA, xP or OPR source is turned on. Predictions will use scouting data only.',
  }),
  'match_config': ('Match scouting form', {
    'ok': '{fields} fields, {scoring} of them score points.',
    'warn': '{fields} fields, but none score points, so scouted totals and predictions will show 0.',
    'fail': 'The match scouting form has no fields.',
  }),
  'pit_config': ('Pit scouting form', {
    'ok': '{fields} fields.',
    'warn': 'The pit scouting form has no fields.',
  }),
  'scouts': ('Scouts', {
    'ok': '{count} accounts on your team.',
    'warn': '{count} of the {needed} accounts needed to scout every robot in a match.',
  }),
  'match_assignments': ('Match assignments', {
    'ok': 'Every qualification match is assigned ({assigned} of {total} robot slots).',
    'warn': '{assigned} of {total} robot slots in qualification matches are assigned ({percent}%).',
  }),
  'pit_assignments': ('Pit assignments', {
    'ok': '{count} pit assignments made.',
    'info': 'No pit scouting assignments yet.',
  }),
};

String _ago(int epochMs, DateTime now) {
  final minutes = (now.millisecondsSinceEpoch - epochMs) ~/ 60000;
  final m = minutes < 0 ? 0 : minutes;
  if (m < 60) return '$m min ago';
  final hours = (m / 60).round();
  if (hours < 48) return '$hours h ago';
  return '${(hours / 24).round()} days ago';
}

/// A check's title and detail line, with its params filled in.
({String title, String detail}) readinessText(ReadinessCheck c, ReadinessTr t, DateTime now) {
  final def = _readinessText[c.id];
  final params = Map<String, String>.of(c.params);
  if (c.id == 'event_selected' && params['daysUntil'] != null) {
    final d = int.tryParse(params['daysUntil']!) ?? 0;
    params['when'] = d > 1
        ? ', starts in $d days'
        : d == 1
            ? ', starts tomorrow'
            : d == 0
                ? ', starts today'
                : ', started ${params['startDate'] ?? ''}';
  }
  if (c.id == 'last_sync') {
    final at = int.tryParse(params['syncedAt'] ?? '');
    params['ago'] = at != null ? _ago(at, now) : '';
    params['agoSuffix'] = at != null ? ' (last ${_ago(at, now)})' : '';
  }
  final title = def == null ? c.id : t('readiness.${c.id}', def.$1);
  final template = def?.$2[c.status];
  final detail = template == null
      ? ''
      : t('readiness.${c.id}_${c.status}', template)
          .replaceAllMapped(RegExp(r'\{(\w+)\}'), (m) => params[m.group(1)!] ?? '');
  return (title: title, detail: detail);
}
