import 'dart:convert';
import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../models/graph_models.dart';
import '../../screens/graphs_screen.dart' show ObsidianDistributionChart;
import '../../services/file_download_helper.dart';
import '../../theme/obsidian_ui_theme.dart';
import '../obsidian_feedback.dart';
import '../ported_page_kit.dart';
import '../simple_markdown.dart';
import 'proposal_preview.dart' show AgentScrollTable;

/// Rows shown before "Show all".
const int _kTableRows = 12;

String _cellText(dynamic v) => v == null ? '' : (v is num ? fmtNum(v) : (v is List ? v.join(', ') : '$v'));

/// A table one of the assistant's tools returned: `{columns, rows}`.
class AssistantTable extends StatefulWidget {
  final String title;
  final Map<String, dynamic> table;
  const AssistantTable({super.key, required this.table, this.title = ''});

  @override
  State<AssistantTable> createState() => _AssistantTableState();
}

class _AssistantTableState extends State<AssistantTable> {
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final columns = [for (final c in jsonList(widget.table['columns'])) c is Map ? jsonStr(c['label']) : '$c'];
    final rows = [for (final r in jsonList(widget.table['rows'])) if (r is List) r];
    if (columns.isEmpty || rows.isEmpty) return const SizedBox.shrink();
    final shown = _all ? rows : rows.take(_kTableRows).toList();
    final text = ObsidianUITheme.getPrimaryTextColor(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (widget.title.isNotEmpty)
        Padding(padding: const EdgeInsets.only(bottom: 4), child: Text(widget.title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14))),
      AgentScrollTable(columns: columns, rows: [
        for (final r in shown)
          // A short or long row must not break the whole table.
          [for (var i = 0; i < columns.length; i++) Text(i < r.length ? _cellText(r[i]) : '', style: TextStyle(fontSize: 13, color: text))],
      ]),
      if (rows.length > _kTableRows)
        TextButton(
          onPressed: () => setState(() => _all = !_all),
          child: Text(_all
              ? context.tr('agent.app.show_less', 'Show less')
              : context.trArgs('agent.app.show_all', 'Show all {n}', {'n': '${rows.length}'})),
        ),
    ]);
  }
}

/// One named list of values. A null is a missing match and leaves a gap.
class ChartSeries {
  final String name;
  final List<String> x;
  final List<double?> y;
  const ChartSeries(this.name, this.x, this.y);
}

/// The site's chart description, read into one shape however old the saved message is.
class ChartSpec {
  final String type;
  final String title;
  final String xTitle;
  final String yTitle;
  final List<String> categories;
  final List<ChartSeries> series;
  final List<({double x, double y, String name})> points;
  const ChartSpec(this.type, this.title, this.xTitle, this.yTitle, this.categories, this.series, this.points);

  static List<double?> _nums(dynamic v) => [for (final n in jsonList(v)) (jsonDouble(n)?.isFinite ?? false) ? jsonDouble(n) : null];
  static List<String> _strings(dynamic v) => [for (final s in jsonList(v)) _cellText(s)];

  static ChartSpec? parse(dynamic raw) {
    if (raw is! Map) return null;
    final m = jsonMap(raw);
    final type = jsonStr(m['type'], 'bar');
    final titles = (jsonStr(m['title']), jsonStr(m['xTitle']), jsonStr(m['yTitle']));
    final rawSeries = jsonMaps(m['series']);
    final x = _strings(m['x']);

    if (type == 'pie' || type == 'donut') {
      final values = _nums(m['values'] ?? (rawSeries.isEmpty ? m['y'] : rawSeries.first['y']));
      final labels = _strings(m['labels'] ?? m['x'] ?? (rawSeries.isEmpty ? null : rawSeries.first['x']));
      if (values.isEmpty) return null;
      return ChartSpec(type, titles.$1, titles.$2, titles.$3, labels, [ChartSeries(titles.$1, labels, values)], const []);
    }

    if (type == 'scatter') {
      final points = <({double x, double y, String name})>[];
      void add(dynamic px, dynamic py, String name) {
        final dx = jsonDouble(px), dy = jsonDouble(py);
        if (dx != null && dy != null && dx.isFinite && dy.isFinite) points.add((x: dx, y: dy, name: name));
      }

      for (final p in jsonMaps(m['points'])) {
        add(p['x'], p['y'], jsonStr(p['name'], jsonStr(p['team'])));
      }
      if (points.isEmpty) {
        for (final s in rawSeries.isEmpty ? [m] : rawSeries) {
          final xs = jsonList(s['x']), ys = jsonList(s['y']), names = _strings(s['text']);
          for (var i = 0; i < math.min(xs.length, ys.length); i++) {
            add(xs[i], ys[i], i < names.length ? names[i] : jsonStr(s['name']));
          }
        }
      }
      return points.isEmpty ? null : ChartSpec(type, titles.$1, titles.$2, titles.$3, const [], const [], points);
    }

    final series = [
      for (final s in rawSeries)
        ChartSeries(jsonStr(s['name']), _strings(s['x'] ?? s['theta'] ?? m['theta'] ?? m['x']), _nums(s['y'] ?? s['r'])),
      if (rawSeries.isEmpty) ChartSeries(titles.$3, x, _nums(m['y'])),
    ].where((s) => s.y.any((v) => v != null)).toList();
    if (series.isEmpty) return null;

    // Series can cover different matches: line them up on every label that appears.
    var categories = type == 'radar' || type == 'scatterpolar' ? _strings(m['theta']) : x;
    if (type != 'box') {
      if (categories.isEmpty || series.any((s) => s.x.any((l) => !categories.contains(l)))) {
        categories = <String>{for (final s in series) ...s.x}.toList();
        final number = RegExp(r'^\D*(\d+)$');
        if (type == 'line' && categories.every(number.hasMatch)) {
          int at(String l) => int.parse(number.firstMatch(l)!.group(1)!);
          categories.sort((a, b) => at(a).compareTo(at(b)));
        }
      }
      if (categories.isEmpty) categories = [for (var i = 0; i < series.map((s) => s.y.length).reduce(math.max); i++) '${i + 1}'];
    }
    return ChartSpec(type, titles.$1, titles.$2, titles.$3, categories, [
      for (final s in series) type == 'box' ? s : ChartSeries(s.name, categories, _aligned(s, categories)),
    ], const []);
  }

  static List<double?> _aligned(ChartSeries s, List<String> categories) {
    // Labels that repeat ("?") can't be looked up, so a series that already fits keeps its order.
    if (s.x.isEmpty || (s.x.length == categories.length && s.x.toSet().length != s.x.length)) {
      return [for (var i = 0; i < categories.length; i++) i < s.y.length ? s.y[i] : null];
    }
    final by = {for (var i = 0; i < math.min(s.x.length, s.y.length); i++) s.x[i]: s.y[i]};
    return [for (final c in categories) by[c]];
  }
}

/// Draws a chart the assistant made. Kinds the app can't draw are listed as a table, so no data goes missing.
class AssistantChart extends StatelessWidget {
  final ChartSpec spec;
  const AssistantChart({super.key, required this.spec});

  static List<Color> _palette() => [
        ObsidianUITheme.primaryAccent,
        ObsidianUITheme.secondaryAccent,
        ObsidianUITheme.successGreen,
        ObsidianUITheme.warningOrange,
        const Color(0xFF8B5CF6),
        const Color(0xFFEC4899),
        const Color(0xFF06B6D4),
        const Color(0xFFF59E0B),
      ];

  Color _color(int i) => _palette()[i % _palette().length];

  @override
  Widget build(BuildContext context) {
    final muted = ObsidianUITheme.getSecondaryTextColor(context);
    final Widget chart = switch (spec.type) {
      'bar' || 'groupedBar' || 'stackedBar' => _wide(spec.categories.length * (spec.type == 'groupedBar' ? 18.0 * spec.series.length + 24 : 46.0), _bars(context)),
      'line' => _wide(spec.categories.length * 40.0, _line(context)),
      'scatter' => _scatter(context),
      'radar' || 'scatterpolar' when spec.categories.length >= 3 => _radar(context),
      'pie' || 'donut' => _pie(context),
      'box' => ObsidianDistributionChart(statsList: [
          for (final s in spec.series) DistributionStats.fromValues(s.name, s.y.whereType<double>().toList()),
        ], isViolin: false, palette: _palette()),
      _ => _asTable(),
    };
    final isTable = !const {'bar', 'groupedBar', 'stackedBar', 'line', 'scatter', 'pie', 'donut', 'box'}.contains(spec.type) &&
        !(const {'radar', 'scatterpolar'}.contains(spec.type) && spec.categories.length >= 3);
    final legend = spec.type == 'pie' || spec.type == 'donut'
        ? spec.categories
        : (spec.series.length > 1 && !isTable && spec.type != 'box' ? [for (final s in spec.series) s.name] : const <String>[]);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (spec.title.isNotEmpty) Text(spec.title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
      if (spec.yTitle.isNotEmpty) Text(spec.yTitle, style: TextStyle(fontSize: 12, color: muted)),
      const SizedBox(height: 10),
      Semantics(label: _summary(), child: isTable ? chart : SizedBox(height: 240, child: chart)),
      if (spec.xTitle.isNotEmpty) Center(child: Text(spec.xTitle, style: TextStyle(fontSize: 12, color: muted))),
      if (legend.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Wrap(spacing: 12, runSpacing: 4, children: [
            for (var i = 0; i < legend.length; i++)
              Row(mainAxisSize: MainAxisSize.min, children: [
                Container(width: 10, height: 10, decoration: BoxDecoration(color: _color(i), borderRadius: BorderRadius.circular(2))),
                const SizedBox(width: 5),
                Flexible(child: Text(legend[i], style: const TextStyle(fontSize: 12))),
              ]),
          ]),
        ),
    ]);
  }

  String _summary() => [
        spec.title,
        for (final s in spec.series.take(6))
          '${s.name}: ${[for (var i = 0; i < math.min(s.y.length, 12); i++) '${i < s.x.length ? s.x[i] : i + 1} ${s.y[i] == null ? '-' : fmtNum(s.y[i]!)}'].join(', ')}',
        for (final p in spec.points.take(12)) '${p.name} ${fmtNum(p.x)}, ${fmtNum(p.y)}',
      ].where((s) => s.isNotEmpty).join('. ');

  Widget _asTable() => AssistantTable(table: {
        'columns': ['', for (final s in spec.series) s.name],
        'rows': [
          for (var i = 0; i < spec.categories.length; i++) [spec.categories[i], for (final s in spec.series) i < s.y.length ? s.y[i] : null],
        ],
      });

  /// Scrolls sideways once the labels wouldn't fit.
  Widget _wide(double content, Widget child) => LayoutBuilder(
        builder: (context, box) => content + 48 <= box.maxWidth
            ? child
            : SingleChildScrollView(scrollDirection: Axis.horizontal, child: SizedBox(width: content + 48, child: child)),
      );

  FlTitlesData _titles(BuildContext context, {bool categories = true}) {
    final style = TextStyle(fontSize: 10.5, color: ObsidianUITheme.getSecondaryTextColor(context));
    const none = AxisTitles(sideTitles: SideTitles(showTitles: false));
    return FlTitlesData(
      topTitles: none,
      rightTitles: none,
      leftTitles: AxisTitles(
          sideTitles: SideTitles(showTitles: true, reservedSize: 40, getTitlesWidget: (v, meta) => v == meta.max || v == meta.min && v != 0 ? const SizedBox.shrink() : Text(meta.formattedValue, style: style))),
      bottomTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          reservedSize: 26,
          interval: categories ? 1 : null,
          getTitlesWidget: (v, meta) {
            if (!categories) return v == meta.max || v == meta.min ? const SizedBox.shrink() : Text(meta.formattedValue, style: style);
            final i = v.round();
            if (i != v || i < 0 || i >= spec.categories.length) return const SizedBox.shrink();
            final label = spec.categories[i];
            return Padding(padding: const EdgeInsets.only(top: 6), child: Text(label.length > 8 ? '${label.substring(0, 7)}…' : label, style: style));
          },
        ),
      ),
    );
  }

  FlGridData _grid(BuildContext context) =>
      FlGridData(drawVerticalLine: false, getDrawingHorizontalLine: (_) => FlLine(color: ObsidianUITheme.getBorderColor(context), strokeWidth: 0.6));

  Color _tipBack(BuildContext context) => ObsidianUITheme.getSurfaceColor(context);
  TextStyle _tipText(BuildContext context) => TextStyle(fontSize: 12, color: ObsidianUITheme.getPrimaryTextColor(context));

  Widget _bars(BuildContext context) {
    final stacked = spec.type == 'stackedBar';
    BarChartRodData rod(int s, double? v) =>
        BarChartRodData(toY: v ?? 0, width: spec.series.length > 1 ? 14 : 20, color: _color(s), borderRadius: BorderRadius.circular(2));
    BarChartRodData stack(int i) {
      // Negative parts stack down from zero and positive ones up, so neither hides the other.
      var up = 0.0, down = 0.0;
      final items = <BarChartRodStackItem>[];
      for (var s = 0; s < spec.series.length; s++) {
        final v = spec.series[s].y[i] ?? 0;
        if (v >= 0) {
          items.add(BarChartRodStackItem(up, up += v, _color(s)));
        } else {
          items.add(BarChartRodStackItem(down + v, down, _color(s)));
          down += v;
        }
      }
      return BarChartRodData(fromY: down, toY: up, width: 22, rodStackItems: items, borderRadius: BorderRadius.circular(2), color: Colors.transparent);
    }

    return BarChart(BarChartData(
      barGroups: [
        for (var i = 0; i < spec.categories.length; i++)
          BarChartGroupData(x: i, barsSpace: 3, barRods: stacked ? [stack(i)] : [for (var s = 0; s < spec.series.length; s++) rod(s, spec.series[s].y[i])]),
      ],
      titlesData: _titles(context),
      gridData: _grid(context),
      borderData: FlBorderData(show: false),
      barTouchData: BarTouchData(
        touchTooltipData: BarTouchTooltipData(
          fitInsideHorizontally: true,
          fitInsideVertically: true,
          getTooltipColor: (_) => _tipBack(context),
          getTooltipItem: (group, _, rod, s) => BarTooltipItem(
              stacked
                  ? [spec.categories[group.x], for (final x in spec.series) '${x.name}: ${_cellText(x.y[group.x])}'].join('\n')
                  : '${spec.categories[group.x]}\n${spec.series.length > 1 ? '${spec.series[s].name}: ' : ''}${_cellText(spec.series[s].y[group.x])}',
              _tipText(context)),
        ),
      ),
    ));
  }

  Widget _line(BuildContext context) => LineChart(LineChartData(
        minX: spec.categories.length == 1 ? -0.5 : 0,
        maxX: spec.categories.length == 1 ? 0.5 : (spec.categories.length - 1).toDouble(),
        lineBarsData: [
          for (var s = 0; s < spec.series.length; s++)
            LineChartBarData(
              color: _color(s),
              barWidth: 2,
              dotData: FlDotData(getDotPainter: (_, __, ___, ____) => FlDotCirclePainter(radius: 3, color: _color(s), strokeWidth: 0)),
              spots: [for (var i = 0; i < spec.series[s].y.length; i++) if (spec.series[s].y[i] != null) FlSpot(i.toDouble(), spec.series[s].y[i]!)],
            ),
        ],
        titlesData: _titles(context),
        gridData: _grid(context),
        borderData: FlBorderData(show: false),
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            fitInsideHorizontally: true,
            fitInsideVertically: true,
            getTooltipColor: (_) => _tipBack(context),
            getTooltipItems: (spots) => [
              for (final p in spots) LineTooltipItem('${spec.categories[p.x.round()]} · ${spec.series[p.barIndex].name}: ${fmtNum(p.y)}', _tipText(context)),
            ],
          ),
        ),
      ));

  Widget _scatter(BuildContext context) {
    (double, double) range(Iterable<double> v) {
      final lo = v.reduce(math.min), hi = v.reduce(math.max);
      final pad = hi == lo ? 1.0 : (hi - lo) * 0.1;
      return (lo - pad, hi + pad);
    }

    final (minX, maxX) = range(spec.points.map((p) => p.x));
    final (minY, maxY) = range(spec.points.map((p) => p.y));
    return ScatterChart(ScatterChartData(
      minX: minX,
      maxX: maxX,
      minY: minY,
      maxY: maxY,
      scatterSpots: [
        for (final p in spec.points) ScatterSpot(p.x, p.y, dotPainter: FlDotCirclePainter(radius: 5, color: _color(0).withValues(alpha: 0.75), strokeWidth: 0)),
      ],
      scatterLabelSettings: ScatterLabelSettings(
        showLabel: spec.points.length <= 12,
        getLabelFunction: (i, _) => RegExp(r'\d+').firstMatch(spec.points[i].name)?.group(0) ?? spec.points[i].name,
        getLabelTextStyleFunction: (_, __) => TextStyle(fontSize: 10, color: ObsidianUITheme.getSecondaryTextColor(context)),
      ),
      titlesData: _titles(context, categories: false),
      gridData: _grid(context),
      borderData: FlBorderData(show: false),
      scatterTouchData: ScatterTouchData(
        touchTooltipData: ScatterTouchTooltipData(
          fitInsideHorizontally: true,
          fitInsideVertically: true,
          getTooltipColor: (_) => _tipBack(context),
          getTooltipItems: (spot) {
            final names = spec.points.where((p) => p.x == spot.x && p.y == spot.y).map((p) => p.name).join(', ');
            return ScatterTooltipItem('$names\n${fmtNum(spot.x)}, ${fmtNum(spot.y)}', textStyle: _tipText(context));
          },
        ),
      ),
    ));
  }

  Widget _radar(BuildContext context) => RadarChart(RadarChartData(
        radarShape: RadarShape.polygon,
        tickCount: 3,
        ticksTextStyle: TextStyle(fontSize: 9, color: ObsidianUITheme.getSecondaryTextColor(context)),
        titleTextStyle: TextStyle(fontSize: 11, color: ObsidianUITheme.getPrimaryTextColor(context)),
        gridBorderData: BorderSide(color: ObsidianUITheme.getBorderColor(context)),
        tickBorderData: BorderSide(color: ObsidianUITheme.getBorderColor(context)),
        radarBorderData: BorderSide(color: ObsidianUITheme.getBorderColor(context)),
        getTitle: (i, _) => RadarChartTitle(text: spec.categories[i]),
        dataSets: [
          for (var s = 0; s < spec.series.length; s++)
            RadarDataSet(
              borderColor: _color(s),
              fillColor: _color(s).withValues(alpha: 0.15),
              entryRadius: 2,
              dataEntries: [for (var i = 0; i < spec.categories.length; i++) RadarEntry(value: spec.series[s].y[i] ?? 0)],
            ),
        ],
      ));

  Widget _pie(BuildContext context) {
    final values = spec.series.first.y;
    return PieChart(PieChartData(
      centerSpaceRadius: spec.type == 'donut' ? 44 : 0,
      sectionsSpace: 1,
      sections: [
        for (var i = 0; i < values.length; i++)
          PieChartSectionData(
            value: math.max(0, values[i] ?? 0),
            color: _color(i),
            radius: spec.type == 'donut' ? 52 : 96,
            title: _cellText(values[i]),
            titleStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.white),
          ),
      ],
    ));
  }
}

/// A brief or report the assistant wrote: opens full screen, and can be saved as Markdown.
class AssistantArtifactCard extends StatelessWidget {
  final Map<String, dynamic> artifact;
  final void Function(String href) onLink;
  final String Function(String src) resolveImage;
  const AssistantArtifactCard({super.key, required this.artifact, required this.onLink, required this.resolveImage});

  @override
  Widget build(BuildContext context) {
    final title = jsonStr(artifact['title'], context.tr('ai.artifact.document', 'Document'));
    final summary = jsonStr(artifact['summary']);
    final markdown = jsonStr(artifact['markdown']);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.description_outlined),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: summary.isEmpty ? null : Text(summary),
      trailing: const Icon(Icons.open_in_full_rounded, size: 18),
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (ctx) => Scaffold(
          backgroundColor: ObsidianUITheme.getSurfaceColor(ctx),
          appBar: AppBar(title: Text(title), actions: [
            IconButton(
              tooltip: ctx.tr('common.download', 'Download'),
              icon: const Icon(Icons.download_rounded),
              onPressed: () async {
                final name = title.replaceAll(RegExp(r'[^\w\- ]+'), '').trim().replaceAll(' ', '-');
                try {
                  await downloadOrSaveBytes(filename: '${name.isEmpty ? 'document' : name}.md', bytes: utf8.encode(markdown), mimeType: 'text/markdown');
                } catch (e) {
                  if (ctx.mounted) ObsidianFeedback.showError(ctx, message: '$e');
                }
              },
            ),
          ]),
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Center(
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 820),
                    child: SelectionArea(child: SimpleMarkdown(data: markdown, resolveImage: resolveImage, onLink: onLink))),
              ),
            ),
          ),
        ),
      )),
    );
  }
}
