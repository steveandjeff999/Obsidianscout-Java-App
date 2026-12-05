import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../models/insight_models.dart';
import '../theme/obsidian_tokens.dart';
import '../theme/obsidian_ui_theme.dart';
import 'obsidian_glass_card.dart';

typedef WhyTr = String Function(String key, String fallback);

/// "Why this prediction" card: the server's explanation of a match prediction (which sources favor
/// which alliance, the robots that drive it, and what to be wary of).
class PredictionWhyCard extends StatelessWidget {
  final PredictionExplanation explanation;

  /// The predictor's data source picker value: all, scouted, epa, xP or opr.
  final String selectedSource;
  final bool isFtc;

  const PredictionWhyCard({
    super.key,
    required this.explanation,
    required this.selectedSource,
    required this.isFtc,
  });

  @override
  Widget build(BuildContext context) {
    String t(String k, String f) => context.tr(k, f);
    final exp = explanation;
    final primary = ObsidianUITheme.getPrimaryTextColor(context);
    final secondary = ObsidianUITheme.getSecondaryTextColor(context);
    final tokens = ObsidianTokens.of(context);

    final source = whyDriverSource(exp, selectedSource);
    final drivers = source == null ? const <PredictionTeamDriver>[] : (exp.drivers[source] ?? const []);
    final top = [
      ...drivers.where((d) => d.alliance == 'red').take(2),
      ...drivers.where((d) => d.alliance == 'blue').take(2),
    ];
    final cautions = whyCautionLines(exp, isFtc, t);

    final (confIcon, confColor, confLabel) = switch (exp.confidence) {
      'high' => (Icons.verified_rounded, ObsidianUITheme.success(context), t('predictor.why_conf_high', 'High confidence')),
      'low' => (Icons.warning_amber_rounded, ObsidianUITheme.warning(context), t('predictor.why_conf_low', 'Low confidence')),
      _ => (Icons.info_outline_rounded, secondary, t('predictor.why_conf_medium', 'Medium confidence')),
    };

    Color sideColor(String side) => side == 'red' ? tokens.allianceRed : (side == 'blue' ? tokens.allianceBlue : secondary);

    Widget sectionTitle(String text, [String? note]) => Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 6),
          child: Text.rich(TextSpan(children: [
            TextSpan(text: text, style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: primary)),
            if (note != null) TextSpan(text: '  ($note)', style: TextStyle(fontSize: 12, color: secondary)),
          ])),
        );

    return ObsidianGlassCard(
      borderRadius: 16.0,
      margin: const EdgeInsets.only(bottom: 16.0),
      padding: const EdgeInsets.all(20.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.psychology_alt_rounded, color: ObsidianUITheme.primaryAccent, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(t('predictor.why_title', 'Why this prediction'),
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: primary)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: confColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(ObsidianTokens.radiusPill),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(confIcon, size: 14, color: confColor),
                  const SizedBox(width: 4),
                  Text(confLabel, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: confColor)),
                ]),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(whyHeadline(exp, isFtc, t), style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: primary)),
          if (exp.sources.isNotEmpty) ...[
            const SizedBox(height: 8),
            ...exp.sources.map((s) => Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  // The verdict wraps under itself on a narrow phone rather than overflowing.
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      flex: 2,
                      child: Text(whySourceName(s.source, isFtc, t), style: TextStyle(fontSize: 13, color: primary)),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 3,
                      child: Text.rich(
                        TextSpan(children: [
                          TextSpan(
                            text: whySideName(s.favored, t),
                            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: sideColor(s.favored)),
                          ),
                          TextSpan(
                            text: '  ${s.favored == 'tie' ? '' : '${t('predictor.why_by', 'by')} ${whyPct(s.marginPct)} '}'
                                '(${s.red.toStringAsFixed(1)} – ${s.blue.toStringAsFixed(1)})',
                            style: TextStyle(fontSize: 12, color: secondary),
                          ),
                        ]),
                        textAlign: TextAlign.end,
                      ),
                    ),
                  ]),
                )),
          ],
          if (top.isNotEmpty) ...[
            sectionTitle(t('predictor.why_key_robots', 'Key robots'), whySourceName(source!, isFtc, t)),
            ...top.map((d) {
              final vs = d.vsOpponentAverage;
              return Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: sideColor(d.alliance).withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: sideColor(d.alliance).withValues(alpha: 0.3)),
                      ),
                      child: Text('#${d.teamNumber}',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5, color: sideColor(d.alliance))),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${d.value.toStringAsFixed(1)} · ${whyPct(d.shareOfAlliance)} ${t('predictor.why_of_alliance', 'of alliance')}',
                        style: TextStyle(fontSize: 13, color: primary),
                      ),
                    ),
                    Flexible(
                      child: Text(
                        '${vs >= 0 ? '+' : ''}${vs.toStringAsFixed(1)} ${t('predictor.why_vs_avg', 'vs. average opponent')}',
                        textAlign: TextAlign.end,
                        style: TextStyle(fontSize: 11.5, color: secondary),
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
          if (cautions.isNotEmpty) ...[
            sectionTitle(t('predictor.why_watch', 'Watch out for')),
            ...cautions.map((line) => Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.error_outline_rounded, size: 16, color: ObsidianUITheme.warning(context)),
                      const SizedBox(width: 6),
                      Expanded(child: Text(line, style: TextStyle(fontSize: 12.5, color: primary))),
                    ],
                  ),
                )),
          ],
        ],
      ),
    );
  }
}

String whyPct(double? value) => '${((value ?? 0) * 100).toStringAsFixed(0)}%';

/// The source whose robots are listed: the picked one when the explanation has it, else the
/// explanation's primary source.
String? whyDriverSource(PredictionExplanation exp, String selected) {
  if (selected != 'all' && exp.drivers.containsKey(selected)) return selected;
  return exp.primarySource;
}

String whySourceName(String source, bool isFtc, WhyTr t) => switch (source) {
      'scouted' => t('predictor.why_source_scouted', 'Scouting'),
      'epa' => 'Statbotics EPA',
      'xP' => 'Match 13 xP',
      'opr' => isFtc ? 'FTC Scout OPR' : 'TBA OPR',
      _ => source,
    };

String whySideName(String side, WhyTr t) => switch (side) {
      'red' => t('predictor.red_alliance', 'Red Alliance'),
      'blue' => t('predictor.blue_alliance', 'Blue Alliance'),
      _ => t('predictor.why_tie', 'Tie'),
    };

String whyHeadline(PredictionExplanation exp, bool isFtc, WhyTr t) {
  String names(Iterable<PredictionSourceVerdict> list) => list.map((s) => whySourceName(s.source, isFtc, t)).join(', ');
  switch (exp.consensus) {
    case 'red':
    case 'blue':
      final agreeing = exp.sources.where((s) => s.favored == exp.consensus);
      if (exp.sources.length > 1 && agreeing.length == exp.sources.length) {
        return '${t('predictor.why_all_agree', 'All')} ${exp.sources.length} ${t('predictor.why_sources_favor', 'sources favor')} ${whySideName(exp.consensus, t)}.';
      }
      return '${whySideName(exp.consensus, t)} ${t('predictor.why_favored_by', 'is favored by')} ${names(agreeing)}.';
    case 'split':
      final red = names(exp.sources.where((s) => s.favored == 'red'));
      final blue = names(exp.sources.where((s) => s.favored == 'blue'));
      return '${t('predictor.why_split', 'The sources disagree')}: $red → ${whySideName('red', t)}; $blue → ${whySideName('blue', t)}.';
    case 'tie':
      return t('predictor.why_dead_even', 'Every source has the alliances dead even.');
    default:
      return t('predictor.why_no_data', 'Not enough data to explain this match yet.');
  }
}

/// Cautions as display lines. Per-robot cautions of one kind collapse into one line listing the robots.
List<String> whyCautionLines(PredictionExplanation exp, bool isFtc, WhyTr t) {
  final cautions = exp.cautions;
  final lines = <String>[];
  Iterable<PredictionCaution> of(String kind, [String? source]) =>
      cautions.where((c) => c.kind == kind && (source == null || c.source == source));
  String list(Iterable<PredictionCaution> items, {bool withValue = false}) => items
      .map((c) => '#${c.teamNumber}${withValue && c.value != null ? ' (${c.value!.toStringAsFixed(0)})' : ''}')
      .join(', ');

  final unscouted = of('no_scouted_data');
  if (unscouted.isNotEmpty) {
    lines.add('${t('predictor.why_c_no_scouting', 'Not scouted yet (scouted total counts as 0)')}: ${list(unscouted)}');
  }
  final few = of('few_scouted_matches');
  if (few.isNotEmpty) lines.add('${t('predictor.why_c_few', 'Fewer than 3 scouted matches')}: ${list(few, withValue: true)}');
  final disagree = of('discrepancy');
  if (disagree.isNotEmpty) lines.add('${t('predictor.why_c_discrepancy', 'Scouts disagree on the numbers')}: ${list(disagree)}');

  final missingSources = <String>{for (final c in of('missing_source_data')) c.source ?? ''};
  for (final source in missingSources) {
    lines.add('${t('predictor.why_c_missing', 'No value from')} ${whySourceName(source, isFtc, t)}: ${list(of('missing_source_data', source))}');
  }

  const grouped = {'no_scouted_data', 'few_scouted_matches', 'discrepancy', 'missing_source_data'};
  for (final c in cautions.where((c) => !grouped.contains(c.kind))) {
    lines.add(_cautionText(c, exp, isFtc, t));
  }
  return lines;
}

double? _share(PredictionExplanation exp, String? source, int? teamNumber) {
  if (source == null || teamNumber == null) return null;
  for (final d in exp.drivers[source] ?? const <PredictionTeamDriver>[]) {
    if (d.teamNumber == teamNumber) return d.shareOfAlliance;
  }
  return null;
}

String _cautionText(PredictionCaution c, PredictionExplanation exp, bool isFtc, WhyTr t) {
  final team = c.teamNumber != null ? '#${c.teamNumber}' : '';
  switch (c.kind) {
    case 'scouting_vs_external':
      final scouted = _share(exp, 'scouted', c.teamNumber);
      final external = _share(exp, c.source, c.teamNumber);
      final name = whySourceName(c.source ?? '', isFtc, t);
      if (scouted != null && external != null) {
        return '$team: ${t('predictor.why_c_share_a', 'scouting gives it')} ${whyPct(scouted)} '
            '${t('predictor.why_c_share_b', "of its alliance's points;")} $name ${t('predictor.why_c_share_c', 'gives it')} ${whyPct(external)}';
      }
      return '$team: ${t('predictor.why_c_gap', 'scouting and')} $name ${t('predictor.why_c_gap_b', 'rate it very differently')}';
    case 'sources_disagree':
      return t('predictor.why_c_disagree', 'The data sources pick different winners');
    case 'close_margin':
      return '${t('predictor.why_c_close', 'Close call: the margin is only')} ${whyPct(c.value)} '
          '${t('predictor.why_c_close_of', 'of the combined score')} (${whySourceName(c.source ?? '', isFtc, t)})';
    default:
      return c.kind;
  }
}
