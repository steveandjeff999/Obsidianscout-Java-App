import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../models/team_match_models.dart';
import '../services/api_service.dart';
import '../theme/obsidian_ui_theme.dart';
import '../widgets/ported_page_kit.dart';

/// Compare events (#50): how strong each field is, for up to 8 events. Same data as the website's Events page
/// Compare card (GET /api/events/compare): FRC uses Statbotics EPA, FTC uses FTC Scout OPR.
class EventCompareScreen extends StatefulWidget {
  final ApiService apiService;
  final List<EventModel> events;
  const EventCompareScreen({super.key, required this.apiService, required this.events});

  @override
  State<EventCompareScreen> createState() => _EventCompareScreenState();
}

class _EventCompareScreenState extends State<EventCompareScreen> {
  static const int _max = 8;
  final List<String> _picked = [];
  String _filter = '';
  bool _loading = false;
  String? _error;
  List<Map<String, dynamic>> _results = [];

  String _name(String key) {
    for (final e in widget.events) {
      if (e.eventKey == key) return e.name;
    }
    return key;
  }

  Future<void> _run() async {
    if (_picked.isEmpty) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final res = await widget.apiService.requestJson('GET', '/api/events/compare', query: {'keys': _picked.join(',')});
    if (!mounted) return;
    setState(() {
      _loading = false;
      _results = res.success ? jsonMaps(jsonMap(res.data)['events']) : [];
      _error = res.success ? null : (res.message ?? 'Request failed');
    });
  }

  String _n(dynamic v) {
    final d = jsonDouble(v);
    return d == null ? '–' : d.toStringAsFixed(1);
  }

  @override
  Widget build(BuildContext context) {
    final muted = ObsidianUITheme.getSecondaryTextColor(context);
    final shown = widget.events
        .where((e) => _filter.isEmpty || e.name.toLowerCase().contains(_filter) || e.eventKey.toLowerCase().contains(_filter))
        .take(40)
        .toList();
    // Shared scale for the range bars.
    final all = _results.expand((r) => jsonList(r['ratings']).map((v) => jsonDouble(v) ?? 0)).toList();
    final lo = all.isEmpty ? 0.0 : all.reduce((a, b) => a < b ? a : b);
    final hi = all.isEmpty ? 1.0 : all.reduce((a, b) => a > b ? a : b);
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('compare_events.title', 'Compare events'))),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          PortedNotice(context.tr('compare_events.notice',
              'Pick up to 8 events to compare how strong each field is. FRC uses Statbotics EPA; FTC uses FTC Scout OPR.')),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              decoration: InputDecoration(
                hintText: context.tr('compare_events.placeholder', 'Event key or name'),
                prefixIcon: const Icon(Icons.search_rounded, size: 18),
              ),
              onChanged: (v) => setState(() => _filter = v.trim().toLowerCase()),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final k in _picked)
                  InputChip(label: Text(_name(k)), selected: true, onDeleted: () => setState(() => _picked.remove(k))),
                for (final e in shown.where((e) => !_picked.contains(e.eventKey)))
                  ActionChip(
                    label: Text(e.name, overflow: TextOverflow.ellipsis),
                    onPressed: _picked.length >= _max ? null : () => setState(() => _picked.add(e.eventKey)),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: FilledButton.icon(
              onPressed: _picked.isEmpty || _loading ? null : _run,
              icon: const Icon(Icons.compare_arrows_rounded),
              label: Text(context.tr('compare_events.run', 'Compare')),
            ),
          ),
          if (_loading) const PortedLoading(),
          if (_error != null) PortedError(message: _error!, onRetry: _run),
          for (final r in _results)
            PortedSection(
              title: _name(jsonStr(r['eventKey'])),
              subtitle: '${jsonStr(r['eventKey'])} · ${jsonStr(r['metric'])}',
              child: jsonStr(r['error']).isNotEmpty
                  ? Text(jsonStr(r['error']), style: TextStyle(color: muted))
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        PortedStatGrid(stats: [
                          PortedStat(context.tr('compare_events.col.teams', 'Teams'), '${jsonInt(r['teamCount']) ?? 0}'),
                          PortedStat(context.tr('compare_events.col.avg', 'Average'), _n(r['average'])),
                          PortedStat(context.tr('compare_events.col.top8', 'Top 8 avg'), _n(r['top8Average'])),
                          PortedStat(context.tr('compare_events.col.top24', 'Top 24 avg'), _n(r['top24Average'])),
                          PortedStat(context.tr('compare_events.col.depth', 'Depth'), '${jsonInt(r['depth']) ?? 0}'),
                          PortedStat(
                            context.tr('compare_events.col.our_rank', 'Our rank'),
                            jsonInt(r['ourRank']) == null ? '–' : '${jsonInt(r['ourRank'])} / ${jsonInt(r['teamCount'])}',
                          ),
                          PortedStat(context.tr('compare_events.col.picks', 'Pick-list teams'), '${jsonList(r['pickListTeams']).length}',
                              jsonList(r['pickListTeams']).isEmpty ? null : jsonList(r['pickListTeams']).join(', ')),
                        ]),
                        const SizedBox(height: 8),
                        _RangeBar(ratings: jsonList(r['ratings']).map((v) => jsonDouble(v) ?? 0).toList(), lo: lo, hi: hi, ours: jsonDouble(r['ourRating'])),
                      ],
                    ),
            ),
        ],
      ),
    );
  }
}

/// Min-to-max line with the middle half shaded and a tick for our rating: a small box plot on a shared scale.
class _RangeBar extends StatelessWidget {
  final List<double> ratings;
  final double lo;
  final double hi;
  final double? ours;
  const _RangeBar({required this.ratings, required this.lo, required this.hi, this.ours});

  @override
  Widget build(BuildContext context) {
    if (ratings.isEmpty) return const SizedBox.shrink();
    final sorted = [...ratings]..sort();
    double q(double p) => sorted[((sorted.length - 1) * p).round()];
    final span = (hi - lo).abs() < 1e-9 ? 1.0 : hi - lo;
    double x(double v, double w) => ((v - lo) / span).clamp(0.0, 1.0) * w;
    final border = ObsidianUITheme.getBorderColor(context);
    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth;
      return SizedBox(
        height: 18,
        child: Stack(children: [
          Positioned(left: x(sorted.first, w), width: (x(sorted.last, w) - x(sorted.first, w)).clamp(1, w), top: 8, height: 2, child: Container(color: border)),
          Positioned(
            left: x(q(0.25), w),
            width: (x(q(0.75), w) - x(q(0.25), w)).clamp(2, w),
            top: 3,
            height: 12,
            child: Container(decoration: BoxDecoration(color: ObsidianUITheme.primaryAccent.withValues(alpha: 0.35), borderRadius: BorderRadius.circular(3))),
          ),
          Positioned(left: x(q(0.5), w) - 1, width: 2, top: 1, height: 16, child: Container(color: ObsidianUITheme.primaryAccent)),
          if (ours != null)
            Positioned(left: x(ours!, w) - 5, top: 0, child: Icon(Icons.arrow_drop_down_rounded, size: 18, color: ObsidianUITheme.getPrimaryTextColor(context))),
        ]),
      );
    });
  }
}
