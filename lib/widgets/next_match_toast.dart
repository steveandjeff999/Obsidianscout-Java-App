import 'dart:async';
import 'package:flutter/material.dart';
import '../models/assignment_models.dart';
import '../models/team_match_models.dart';
import '../services/api_service.dart';
import '../theme/obsidian_tokens.dart';
import '../theme/obsidian_ui_theme.dart';

/// Floating next-match reminder toast pill (mirrored from website `js/components/next-match-toast.js`).
/// Shows the scout's next open assignment with a one-tap link into the pre-filled scouting form.
/// Respects [ApiService.nextMatchToastEnabledNotifier] and is hidden on scouting forms by the caller.
class NextMatchToast extends StatefulWidget {
  final ApiService apiService;
  final bool hidden;
  final void Function(ScoutingAssignment assignment) onOpenAssignment;

  const NextMatchToast({
    super.key,
    required this.apiService,
    required this.hidden,
    required this.onOpenAssignment,
  });

  @override
  State<NextMatchToast> createState() => _NextMatchToastState();
}

class _NextMatchToastState extends State<NextMatchToast> {
  final Set<String> _dismissedIds = {};
  ScoutingAssignment? _assignment;
  MatchModel? _match;
  Timer? _initialTimer;
  Timer? _refreshTimer;
  Timer? _etaTimer;
  bool _loading = false;

  static const Map<String, int> _compLevelRank = {
    'practice': 0,
    'prac': 0,
    'pr': 0,
    'prc': 0,
    'p': 0,
    'qm': 1,
    'q': 1,
    'qual': 1,
    'quals': 1,
    'qualification': 1,
    'qf': 2,
    'quarterfinal': 2,
    'quarterfinals': 2,
    'sf': 3,
    'semifinal': 3,
    'semifinals': 3,
    'f': 4,
    'final': 4,
    'finals': 4,
    'ef': 5,
    'einstein': 5,
    'playoff': 6,
    'playoffs': 6,
  };

  @override
  void initState() {
    super.initState();
    widget.apiService.nextMatchToastEnabledNotifier.addListener(_onPrefChanged);
    widget.apiService.dataSyncedNotifier.addListener(_refresh);
    // Slight initial delay so page content renders first
    // Cancellable (unlike Future.delayed) so disposing the shell never leaves it pending.
    _initialTimer = Timer(const Duration(milliseconds: 1200), () {
      if (mounted) _refresh();
    });
    _refreshTimer = Timer.periodic(const Duration(minutes: 2), (_) => _refresh());
    _etaTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted && _assignment != null) setState(() {});
    });
  }

  @override
  void didUpdateWidget(covariant NextMatchToast oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.hidden && !widget.hidden) {
      _refresh();
    }
  }

  @override
  void dispose() {
    widget.apiService.nextMatchToastEnabledNotifier.removeListener(_onPrefChanged);
    widget.apiService.dataSyncedNotifier.removeListener(_refresh);
    _initialTimer?.cancel();
    _refreshTimer?.cancel();
    _etaTimer?.cancel();
    super.dispose();
  }

  void _onPrefChanged() {
    if (!widget.apiService.nextMatchToastEnabled) {
      if (mounted) {
        setState(() {
          _assignment = null;
          _match = null;
        });
      }
    } else {
      _refresh();
    }
  }

  Future<void> _refresh() async {
    if (!mounted ||
        _loading ||
        widget.hidden ||
        !widget.apiService.isLoggedIn ||
        !widget.apiService.nextMatchToastEnabled) {
      return;
    }
    _loading = true;
    try {
      final eventKey = widget.apiService.currentSettings?.eventKey ??
          await widget.apiService.getCachedEventKey() ??
          '';
      if (eventKey.isEmpty) {
        if (mounted) setState(() { _assignment = null; _match = null; });
        return;
      }

      List<ScoutingAssignment> assignments =
          await widget.apiService.getCachedMyAssignments(eventKey);
      List<MatchModel> matches = await widget.apiService.getCachedMatches(eventKey);

      if (widget.apiService.isOnline) {
        try {
          final fetched = await widget.apiService.fetchMyAssignments(eventKey);
          if (fetched.isNotEmpty) assignments = fetched;
        } catch (_) {}
        if (matches.isEmpty) {
          try {
            matches = await widget.apiService.fetchMatches(eventKey);
          } catch (_) {}
        }
      }

      final matchByKey = <String, MatchModel>{
        for (final m in matches)
          if (m.matchKey.isNotEmpty) m.matchKey.toLowerCase().trim(): m,
      };

      final open = assignments.where((a) {
        if (a.eventKey.isNotEmpty &&
            a.eventKey.toLowerCase().trim() != eventKey.toLowerCase().trim()) {
          return false;
        }
        final status = a.status.toUpperCase();
        if (status == 'COMPLETED' || status == 'SKIPPED') return false;
        if (_dismissedIds.contains(a.id)) return false;
        return true;
      }).toList();

      if (open.isEmpty) {
        if (mounted) setState(() { _assignment = null; _match = null; });
        return;
      }

      final matchLike = open
          .where((a) => a.assignmentType == 'MATCH' || a.assignmentType == 'QUALITATIVE')
          .toList();

      ScoutingAssignment chosen;
      MatchModel? chosenMatch;

      if (matchLike.isNotEmpty) {
        matchLike.sort((a, b) => _compareOrder(a, b, matchByKey));
        ScoutingAssignment? unplayed;
        for (final a in matchLike) {
          final m = a.matchKey != null
              ? matchByKey[a.matchKey!.toLowerCase().trim()]
              : null;
          if (!_isMatchPlayed(m)) {
            unplayed = a;
            break;
          }
        }
        chosen = unplayed ?? matchLike.first;
        chosenMatch = chosen.matchKey != null
            ? matchByKey[chosen.matchKey!.toLowerCase().trim()]
            : null;
      } else {
        open.sort((a, b) => (a.targetTeamNumber ?? 0).compareTo(b.targetTeamNumber ?? 0));
        chosen = open.first;
      }

      if (mounted) {
        setState(() {
          _assignment = chosen;
          _match = chosenMatch;
        });
      }
    } catch (_) {
      // Progressive enhancement: never interrupt the user with toast fetch errors.
    } finally {
      _loading = false;
    }
  }

  bool _isMatchPlayed(MatchModel? m) {
    if (m == null) return false;
    if (m.assumedPlayed || (m.actualTime != null && m.actualTime! > 0)) {
      return true;
    }
    return (m.redScore != null && m.redScore! >= 0) &&
        (m.blueScore != null && m.blueScore! >= 0);
  }

  List<int> _orderKey(ScoutingAssignment a, Map<String, MatchModel> matchByKey) {
    final m = a.matchKey != null ? matchByKey[a.matchKey!.toLowerCase().trim()] : null;
    final key = (a.matchKey ?? '').toLowerCase().split('_').last;
    final parsed = RegExp(r'^([a-z]+?)(\d+)(?:m(\d+))?$').firstMatch(key);
    final level = (a.compLevel ?? m?.compLevel ?? parsed?.group(1) ?? 'qm').toLowerCase();
    final rank = _compLevelRank[level] ?? 7;
    final setNum = parsed?.group(3) != null ? int.tryParse(parsed!.group(2) ?? '') ?? 0 : 0;
    final matchNum = a.matchNumber ??
        m?.matchNumber ??
        int.tryParse(parsed?.group(3) ?? parsed?.group(2) ?? '') ??
        0;
    return [rank, setNum, matchNum];
  }

  int _compareOrder(
    ScoutingAssignment a,
    ScoutingAssignment b,
    Map<String, MatchModel> matchByKey,
  ) {
    final ka = _orderKey(a, matchByKey);
    final kb = _orderKey(b, matchByKey);
    for (var i = 0; i < 3; i++) {
      if (ka[i] != kb[i]) return ka[i].compareTo(kb[i]);
    }
    return 0;
  }

  String _formatEta(ScoutingAssignment a, MatchModel? m) {
    final epoch = m?.predictedTime ?? m?.scheduledTime ?? a.effectiveScheduledTime;
    if (epoch == null || epoch <= 0) return '';
    final diffSec = epoch - (DateTime.now().millisecondsSinceEpoch ~/ 1000);
    final absMin = (diffSec.abs() / 60).round();
    if (diffSec.abs() < 90) return 'Starting soon';
    if (diffSec > 0) {
      if (absMin < 60) return 'in ~${absMin}m';
      final h = absMin ~/ 60;
      final min = absMin % 60;
      return min > 0 ? 'in ~${h}h ${min}m' : 'in ~${h}h';
    }
    if (absMin < 60) return '${absMin}m ago';
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final a = _assignment;
    if (widget.hidden || a == null || !widget.apiService.nextMatchToastEnabled) {
      return const SizedBox.shrink();
    }

    final tokens = ObsidianTokens.of(context);
    final accent = tokens.accent;
    final allianceRaw = (a.allianceColor ?? a.targetAlliance ?? '').toLowerCase();
    final indicatorColor = allianceRaw == 'red'
        ? tokens.allianceRed
        : (allianceRaw == 'blue' ? tokens.allianceBlue : accent);

    final label = a.assignmentType == 'PIT'
        ? (a.targetTeamNumber != null ? 'Pit · Team ${a.targetTeamNumber}' : 'Pit Scout')
        : a.formattedMatchName;
    final parts = <String>[];
    if (a.assignmentType != 'PIT' && a.targetTeamNumber != null) {
      parts.add('Team ${a.targetTeamNumber}');
    }
    if (allianceRaw == 'red' || allianceRaw == 'blue') {
      parts.add(allianceRaw[0].toUpperCase() + allianceRaw.substring(1));
    }
    final detail = parts.join(' · ');
    final eta = _formatEta(a, _match);
    final actionLabel = a.assignmentType == 'PIT'
        ? 'Pit Scout'
        : (a.assignmentType == 'QUALITATIVE' ? 'Qual Scout' : 'Scout');

    final onPrimary = ObsidianUITheme.contrastOn(accent);

    return Material(
      color: Colors.transparent,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 400),
        padding: const EdgeInsets.fromLTRB(10, 9, 8, 9),
        decoration: BoxDecoration(
          color: tokens.surface.withValues(alpha: ObsidianTokens.isFrosted ? 0.90 : 0.98),
          borderRadius: BorderRadius.circular(ObsidianTokens.isFrosted ? 18 : 10),
          border: Border.all(color: tokens.border),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.28),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: IntrinsicHeight(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 4,
                decoration: BoxDecoration(
                  color: indicatorColor,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'UP NEXT',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.5,
                            color: tokens.muted,
                          ),
                        ),
                        if (eta.isNotEmpty) ...[
                          const SizedBox(width: 7),
                          Text(
                            eta,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: accent,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 1),
                    Text.rich(
                      TextSpan(
                        text: label,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: tokens.ink,
                        ),
                        children: [
                          if (detail.isNotEmpty)
                            TextSpan(
                              text: ' · $detail',
                              style: TextStyle(
                                fontWeight: FontWeight.w400,
                                color: tokens.muted,
                              ),
                            ),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: () => widget.onOpenAssignment(a),
                style: FilledButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: onPrimary,
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(ObsidianTokens.isFrosted ? 999 : 6),
                  ),
                  textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
                child: Text(actionLabel),
              ),
              const SizedBox(width: 2),
              IconButton(
                onPressed: () {
                  setState(() {
                    _dismissedIds.add(a.id);
                    _assignment = null;
                    _match = null;
                  });
                },
                icon: const Icon(Icons.close_rounded, size: 17),
                color: tokens.muted,
                tooltip: 'Dismiss',
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                padding: EdgeInsets.zero,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
