import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/obsidian_tokens.dart';
import '../../theme/obsidian_ui_theme.dart';
import '../ported_page_kit.dart';
import '../simple_markdown.dart';

/// Draws the preview the server built for a drafted change, like the website's proposal-preview.js: a plain summary,
/// Added / Changed / Removed counts, warnings first, then the change. A change is never shown by colour alone: every
/// marker has an icon and a word for screen readers. [compact] is the chat card (first rows only).
class ProposalPreview extends StatelessWidget {
  final Map<String, dynamic>? preview;
  final String error;
  final bool compact;

  const ProposalPreview({super.key, required this.preview, this.error = '', this.compact = false});

  static const Set<String> knownViews = {
    'assignment_grid',
    'ranked_list_diff',
    'document',
    'field_table',
    'checklist_diff',
    'schedule_timeline',
    'notification',
  };

  /// Whether this version of the app can show everything the reviewer has to see. A newer server may send a view it
  /// doesn't know; then the change must be approved on the website, not blind.
  static bool canDraw(Map<String, dynamic>? preview) => preview != null && knownViews.contains(jsonStr(preview['view']));

  @override
  Widget build(BuildContext context) {
    final p = preview;
    if (p == null) {
      return Text(error.isNotEmpty ? error : context.tr('agent.pv.unavailable', 'Preview unavailable.'),
          style: const TextStyle(color: ObsidianUITheme.errorRed));
    }
    final counts = jsonMap(p['counts']);
    final warnings = jsonMaps(p['warnings']);
    final chips = <Widget>[
      for (final (key, icon, change, label) in [
        ('added', Icons.add_rounded, 'add', context.tr('agent.pv.added', 'Added')),
        ('changed', Icons.edit_rounded, 'change', context.tr('agent.pv.changed', 'Changed')),
        ('removed', Icons.remove_rounded, 'remove', context.tr('agent.pv.removed', 'Removed')),
      ])
        if ((jsonInt(counts[key]) ?? 0) > 0) _Pill(icon: icon, text: '${jsonInt(counts[key])} $label', color: changeColor(context, change)),
    ];
    final data = jsonMap(p['data']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(jsonStr(p['summary']), style: TextStyle(fontWeight: FontWeight.w600, color: ObsidianUITheme.getPrimaryTextColor(context))),
        if (chips.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Wrap(spacing: 6, runSpacing: 6, children: chips)),
        for (final w in warnings) _Warning(level: jsonStr(w['level']), text: jsonStr(w['text'])),
        const SizedBox(height: 10),
        switch (jsonStr(p['view'])) {
          'assignment_grid' => _AssignmentGrid(data, compact),
          'ranked_list_diff' => _RankedList(data, compact),
          'document' => _Documents(data, compact),
          'field_table' => _FieldTable(data, compact),
          'checklist_diff' => _Checklist(data, compact),
          'schedule_timeline' => _Timeline(data, compact),
          'notification' => _Notification(data, compact),
          _ => _Note(context.tr('agent.app.unknown_view', 'This app version can\'t show this kind of change. Open it on the website to review it.')),
        },
      ],
    );
  }
}

Color changeColor(BuildContext context, String change) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return switch (change) {
    'add' => dark ? const Color(0xFF5FD39A) : const Color(0xFF14734A),
    'change' => dark ? const Color(0xFFF2B95C) : const Color(0xFF8A5300),
    'remove' => dark ? const Color(0xFFFF8F8F) : const Color(0xFFB3261E),
    _ => ObsidianUITheme.getPrimaryTextColor(context),
  };
}

IconData? _changeIcon(String change) => switch (change) {
      'add' => Icons.add_rounded,
      'change' => Icons.swap_horiz_rounded,
      'remove' => Icons.remove_rounded,
      _ => null,
    };

String _changeWord(BuildContext context, String change) => switch (change) {
      'add' => context.tr('agent.pv.sr_added', 'added'),
      'change' => context.tr('agent.pv.sr_changed', 'changed'),
      'remove' => context.tr('agent.pv.sr_removed', 'removed'),
      _ => '',
    };

/// Text with its change marker. For a change, [from] is shown struck through before the new text.
class _Change extends StatelessWidget {
  final String text;
  final String change;
  final String? from;
  final double size;
  const _Change(this.text, this.change, {this.from, this.size = 13});

  @override
  Widget build(BuildContext context) {
    final color = changeColor(context, change);
    final icon = _changeIcon(change);
    final word = _changeWord(context, change);
    final showFrom = from != null && from!.isNotEmpty && from != text;
    return Semantics(
      label: [if (word.isNotEmpty) word, if (showFrom) '$from,', text].join(' '),
      excludeSemantics: true,
      child: Text.rich(
        TextSpan(children: [
          if (icon != null) WidgetSpan(alignment: PlaceholderAlignment.middle, child: Icon(icon, size: size + 1, color: color)),
          if (icon != null) const TextSpan(text: ' '),
          if (showFrom)
            TextSpan(text: '$from ', style: TextStyle(decoration: TextDecoration.lineThrough, color: ObsidianUITheme.getSecondaryTextColor(context))),
          TextSpan(text: text, style: TextStyle(decoration: change == 'remove' ? TextDecoration.lineThrough : null)),
        ]),
        style: TextStyle(fontSize: size, color: color, fontWeight: change == 'same' || change.isEmpty ? FontWeight.w400 : FontWeight.w600),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;
  const _Pill({required this.icon, required this.text, required this.color});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(ObsidianTokens.radiusPill)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Text(text, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: color)),
        ]),
      );
}

class _Warning extends StatelessWidget {
  final String level;
  final String text;
  const _Warning({required this.level, required this.text});

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (level) {
      'error' => (Icons.error_outline_rounded, changeColor(context, 'remove')),
      'info' => (Icons.info_outline_rounded, ObsidianUITheme.getSecondaryTextColor(context)),
      _ => (Icons.warning_amber_rounded, changeColor(context, 'change')),
    };
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: TextStyle(fontSize: 13, color: ObsidianUITheme.getPrimaryTextColor(context)))),
      ]),
    );
  }
}

class _Note extends StatelessWidget {
  final String text;
  const _Note(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(text, style: TextStyle(fontSize: 12.5, color: ObsidianUITheme.getSecondaryTextColor(context))),
      );
}

class _Heading extends StatelessWidget {
  final String text;
  final IconData? icon;
  const _Heading(this.text, {this.icon});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 6),
        child: Row(children: [
          if (icon != null) ...[Icon(icon, size: 16, color: ObsidianUITheme.getSecondaryTextColor(context)), const SizedBox(width: 6)],
          Expanded(child: Text(text, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5, color: ObsidianUITheme.getPrimaryTextColor(context)))),
        ]),
      );
}

String _more(BuildContext context, String key, String fallback, int n) => context.trArgs(key, fallback, {'n': '$n'});

/// A table that scrolls sideways instead of squeezing its columns on a phone.
class AgentScrollTable extends StatelessWidget {
  final List<String> columns;
  final List<List<Widget>> rows;
  final double maxCell;
  const AgentScrollTable({super.key, required this.columns, required this.rows, this.maxCell = 220});

  @override
  Widget build(BuildContext context) {
    final border = ObsidianUITheme.getBorderColor(context);
    final muted = ObsidianUITheme.getSecondaryTextColor(context);
    Widget cell(Widget child) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
        child: ConstrainedBox(constraints: BoxConstraints(maxWidth: maxCell), child: child));
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Table(
        defaultColumnWidth: const IntrinsicColumnWidth(),
        border: TableBorder(horizontalInside: BorderSide(color: border), bottom: BorderSide(color: border)),
        children: [
          TableRow(children: [
            for (final c in columns) cell(Text(c, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: muted))),
          ]),
          for (final r in rows) TableRow(children: [for (final c in r) cell(c)]),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ assignment_grid

class _AssignmentGrid extends StatelessWidget {
  final Map<String, dynamic> data;
  final bool compact;
  const _AssignmentGrid(this.data, this.compact);

  static const List<String> _seats = ['R1', 'R2', 'R3', 'B1', 'B2', 'B3'];

  Widget _scouts(BuildContext context, Map<String, dynamic> cell) {
    final scouts = jsonMaps(cell['scouts']);
    final muted = ObsidianUITheme.getSecondaryTextColor(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(jsonStr(cell['team']), style: ObsidianTokens.mono(base: TextStyle(color: muted), size: 11.5, weight: FontWeight.w400)),
      if (scouts.isEmpty)
        Text(context.tr('agent.pv.open_seat', 'No scout'), style: TextStyle(fontSize: 12.5, fontStyle: FontStyle.italic, color: muted)),
      for (final s in scouts) ...[
        _Change(jsonStr(s['name']), jsonStr(s['change'], 'same'), from: s['from']?.toString()),
        if (jsonBool(s['double'])) Text(context.tr('agent.pv.double', 'planned double'), style: TextStyle(fontSize: 11, color: muted)),
      ],
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final matches = jsonMaps(data['matches']);
    final shown = compact ? matches.take(4).toList() : matches;
    final others = jsonMaps(data['others']);
    final load = jsonMaps(data['load']);
    Map<String, dynamic>? cellOf(Map<String, dynamic> m, String seat) => jsonMaps(m['cells']).where((c) => c['seat'] == seat).firstOrNull;
    final seats = _seats.where((s) => shown.any((m) => cellOf(m, s) != null)).toList();
    final hasOther = shown.any((m) => jsonMaps(m['cells']).any((c) => !_seats.contains(c['seat'])));
    final primary = ObsidianUITheme.getPrimaryTextColor(context);
    final muted = ObsidianUITheme.getSecondaryTextColor(context);
    if (matches.isEmpty && others.isEmpty) return _Note(context.tr('agent.pv.nothing', 'Nothing to show.'));
    final maxLoad = load.fold<int>(1, (m, l) => [m, jsonInt(l['before']) ?? 0, jsonInt(l['after']) ?? 0].reduce((a, b) => a > b ? a : b));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (shown.isNotEmpty)
        AgentScrollTable(
          maxCell: 150,
          columns: [
            context.tr('agent.pv.match', 'Match'),
            for (final s in seats) '${s.startsWith('R') ? context.tr('agent.pv.red', 'Red') : context.tr('agent.pv.blue', 'Blue')} ${s[1]}',
            if (hasOther) context.tr('agent.pv.other_seat', 'Other'),
          ],
          rows: [
            for (final m in shown)
              [
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(jsonStr(m['label']), style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: primary)),
                  if (jsonBool(m['played'])) Text(context.tr('agent.pv.played', 'Played'), style: TextStyle(fontSize: 11, color: muted)),
                ]),
                for (final s in seats) cellOf(m, s) == null ? const SizedBox.shrink() : _scouts(context, cellOf(m, s)!),
                if (hasOther)
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    for (final c in jsonMaps(m['cells']).where((c) => !_seats.contains(c['seat']))) _scouts(context, c),
                  ]),
              ],
          ],
        ),
      if (matches.length > shown.length)
        _Note(_more(context, 'agent.pv.more_matches', '+ {n} more matches in the full preview', matches.length - shown.length)),
      if (others.isNotEmpty && compact) _Note(_more(context, 'agent.pv.others_count', '{n} pit / qualitative changes', others.length)),
      if (others.isNotEmpty && !compact) ...[
        _Heading(context.tr('agent.pv.pit_qual', 'Pit and qualitative')),
        for (final o in others)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Wrap(spacing: 6, children: [
              Text('${jsonStr(o['label'])}:', style: TextStyle(fontSize: 13, color: primary)),
              _Change(jsonStr(o['name']), jsonStr(o['change'], 'same'), from: o['from']?.toString()),
            ]),
          ),
      ],
      if (load.isNotEmpty && !compact) ...[
        _Heading(context.tr('agent.pv.workload', 'Workload (match assignments at this event)')),
        for (final l in load) _loadRow(context, l, maxLoad),
      ],
    ]);
  }

  Widget _loadRow(BuildContext context, Map<String, dynamic> l, int max) {
    final streak = jsonInt(l['streak']) ?? 0;
    final hot = streak >= 6;
    final color = hot ? changeColor(context, 'change') : ObsidianUITheme.getPrimaryAccent(context);
    final numbers = context.trArgs('agent.pv.load_row', '{before} to {after}', {'before': jsonStr(l['before']), 'after': jsonStr(l['after'])}) +
        (streak > 1 ? ' · ${context.trArgs('agent.pv.streak', '{n} in a row', {'n': '$streak'})}' : '');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          if (hot) ...[Icon(Icons.local_fire_department_rounded, size: 14, color: color), const SizedBox(width: 4)],
          Expanded(child: Text(jsonStr(l['name']), style: TextStyle(fontSize: 13, color: ObsidianUITheme.getPrimaryTextColor(context)))),
          Text(numbers, style: TextStyle(fontSize: 12, color: ObsidianUITheme.getSecondaryTextColor(context))),
        ]),
        const SizedBox(height: 3),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
              value: ((jsonInt(l['after']) ?? 0) / max).clamp(0.0, 1.0),
              minHeight: 6,
              color: color,
              backgroundColor: ObsidianUITheme.getBorderColor(context)),
        ),
      ]),
    );
  }
}

// ------------------------------------------------------------------ ranked_list_diff

class _RankedList extends StatelessWidget {
  final Map<String, dynamic> data;
  final bool compact;
  const _RankedList(this.data, this.compact);

  Widget _move(BuildContext context, Map<String, dynamic> item) {
    final from = jsonInt(item['from']);
    final rank = jsonInt(item['rank']) ?? 0;
    final muted = ObsidianUITheme.getSecondaryTextColor(context);
    if (from == null) return _Change(context.tr('agent.pv.new', 'New'), 'add', size: 12);
    final d = from - rank;
    if (d == 0) return Text('=', semanticsLabel: context.tr('agent.pv.same', 'Same place'), style: TextStyle(color: muted));
    final up = d > 0;
    final color = changeColor(context, up ? 'add' : 'change');
    return Semantics(
      label: '${d.abs()} ${up ? context.tr('agent.pv.sr_up', 'places up') : context.tr('agent.pv.sr_down', 'places down')}',
      excludeSemantics: true,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(up ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded, size: 14, color: color),
        Text('${d.abs()}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: color)),
      ]),
    );
  }

  Widget _row(BuildContext context, Map<String, dynamic> t, {Widget? trailing}) {
    final primary = ObsidianUITheme.getPrimaryTextColor(context);
    final muted = ObsidianUITheme.getSecondaryTextColor(context);
    final reason = jsonStr(t['reason']);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (t['rank'] != null) SizedBox(width: 28, child: Text(jsonStr(t['rank']), style: TextStyle(fontSize: 13, color: muted))),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text.rich(TextSpan(children: [
              TextSpan(text: jsonStr(t['team']), style: TextStyle(fontWeight: FontWeight.w700, color: primary)),
              if (jsonStr(t['name']).isNotEmpty) TextSpan(text: '  ${jsonStr(t['name'])}', style: TextStyle(color: muted)),
            ]), style: const TextStyle(fontSize: 13)),
            if (reason.isNotEmpty) Text(reason, style: TextStyle(fontSize: 12.5, color: muted)),
          ]),
        ),
        if (trailing != null) ...[const SizedBox(width: 8), trailing],
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final allCurrent = jsonMaps(data['current']);
    final allProposed = jsonMaps(data['proposed']);
    final current = compact ? allCurrent.take(8).toList() : allCurrent;
    final proposed = compact ? allProposed.take(8).toList() : allProposed;
    final longest = allCurrent.length > allProposed.length ? allCurrent.length : allProposed.length;
    final after = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _Heading(context.tr('agent.pv.proposed', 'Proposed')),
      for (final p in proposed) _row(context, p, trailing: _move(context, p)),
    ]);
    final before = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _Heading(context.tr('agent.pv.now', 'Now')),
      if (current.isEmpty) _Note(context.tr('agent.pv.empty_list', 'Empty')),
      for (final c in current) _row(context, c),
    ]);
    return LayoutBuilder(builder: (context, box) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // The arrows already say what moved, so a phone shows the proposed order alone in the chat card.
        if (box.maxWidth >= 520)
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: before), const SizedBox(width: 20), Expanded(child: after)])
        else ...[
          after,
          if (!compact) before,
        ],
        if (compact && longest > 8) _Note(_more(context, 'agent.pv.more_teams', '+ {n} more teams in the full preview', longest - 8)),
        for (final (key, icon, label) in [
          ('dnpAdd', Icons.block_rounded, context.tr('agent.pv.dnp_add', 'Added to Do Not Pick')),
          ('dnpRemove', Icons.undo_rounded, context.tr('agent.pv.dnp_remove', 'Taken off Do Not Pick')),
          ('dropped', Icons.remove_rounded, context.tr('agent.pv.dropped', 'Leaving the ranking')),
        ])
          if (jsonMaps(data[key]).isNotEmpty) ...[
            _Heading(label, icon: icon),
            for (final x in jsonMaps(data[key])) _row(context, x),
          ],
      ]);
    });
  }
}

// ------------------------------------------------------------------ document

/// One run of text in a word diff: change is 'same', 'add' or 'remove'.
typedef DiffRun = ({String text, String change});

/// Word-level changes between two texts. Very long texts show as one removal and one addition, like the website.
List<DiffRun> wordDiff(String before, String after) {
  List<String> words(String s) => [
        for (final m in RegExp(r'\s+|\S+').allMatches(s)) m.group(0)!,
      ];
  final a = words(before);
  final b = words(after);
  if (a.length * b.length > 400000) return [(text: before, change: 'remove'), (text: '\n$after', change: 'add')];
  final dp = List.generate(a.length + 1, (_) => List<int>.filled(b.length + 1, 0));
  for (var i = a.length - 1; i >= 0; i--) {
    for (var j = b.length - 1; j >= 0; j--) {
      dp[i][j] = a[i] == b[j] ? dp[i + 1][j + 1] + 1 : (dp[i + 1][j] > dp[i][j + 1] ? dp[i + 1][j] : dp[i][j + 1]);
    }
  }
  final out = <DiffRun>[];
  void push(String text, String change) {
    if (out.isNotEmpty && out.last.change == change) {
      out[out.length - 1] = (text: out.last.text + text, change: change);
    } else {
      out.add((text: text, change: change));
    }
  }

  var i = 0, j = 0;
  while (i < a.length || j < b.length) {
    if (i < a.length && j < b.length && a[i] == b[j]) {
      push(a[i], 'same');
      i++;
      j++;
    } else if (j < b.length && (i >= a.length || dp[i][j + 1] >= dp[i + 1][j])) {
      push(b[j++], 'add');
    } else {
      push(a[i++], 'remove');
    }
  }
  return out;
}

class _Documents extends StatelessWidget {
  final Map<String, dynamic> data;
  final bool compact;
  const _Documents(this.data, this.compact);

  @override
  Widget build(BuildContext context) {
    final docs = jsonMaps(data['docs']);
    if (docs.isEmpty) return _Note(context.tr('agent.pv.nothing', 'Nothing to show.'));
    final shown = compact ? docs.take(1) : docs;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final d in shown) _Document(d, compact),
      if (compact && docs.length > 1) _Note(_more(context, 'agent.pv.more_docs', '+ {n} more in the full preview', docs.length - 1)),
    ]);
  }
}

class _Document extends StatefulWidget {
  final Map<String, dynamic> doc;
  final bool compact;
  const _Document(this.doc, this.compact);

  @override
  State<_Document> createState() => _DocumentState();
}

class _DocumentState extends State<_Document> {
  bool _diff = false;

  @override
  Widget build(BuildContext context) {
    final d = widget.doc;
    final primary = ObsidianUITheme.getPrimaryTextColor(context);
    final muted = ObsidianUITheme.getSecondaryTextColor(context);
    final before = jsonStr(d['before']);
    final after = jsonStr(d['after']);
    Widget body;
    if (_diff) {
      body = Text.rich(TextSpan(children: [
        for (final r in wordDiff(before, after))
          TextSpan(
            text: r.text,
            semanticsLabel: r.change == 'same' ? null : '${_changeWord(context, r.change)} ${r.text}',
            style: r.change == 'same'
                ? null
                : TextStyle(
                    color: changeColor(context, r.change),
                    decoration: r.change == 'remove' ? TextDecoration.lineThrough : TextDecoration.underline),
          ),
      ]), style: TextStyle(fontSize: 14, height: 1.45, color: primary));
    } else if (jsonStr(d['format']) == 'text') {
      body = Text(after, maxLines: widget.compact ? 8 : null, overflow: widget.compact ? TextOverflow.fade : null, style: TextStyle(fontSize: 14, height: 1.45, color: primary));
    } else {
      // Links and images in a draft aren't followed or loaded from the preview.
      body = SimpleMarkdown(data: after, resolveImage: (_) => '', onLink: (_) {});
      if (widget.compact) {
        body = ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 180),
          child: ClipRect(child: SingleChildScrollView(physics: const NeverScrollableScrollPhysics(), child: body)),
        );
      }
    }
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(border: Border.all(color: ObsidianUITheme.getBorderColor(context)), borderRadius: BorderRadius.circular(8)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.description_outlined, size: 15, color: muted),
          const SizedBox(width: 5),
          Expanded(child: Text(jsonStr(d['target']), style: TextStyle(fontSize: 12, color: muted))),
        ]),
        const SizedBox(height: 2),
        Text(jsonStr(d['heading']), style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: primary)),
        for (final m in jsonMaps(d['meta'])) Text('${jsonStr(m['label'])}: ${jsonStr(m['value'])}', style: TextStyle(fontSize: 12.5, color: muted)),
        const Divider(height: 18),
        body,
        if (before.isNotEmpty && widget.compact) _Note(context.tr('agent.pv.replaces_text', 'Replaces the current text')),
        if (before.isNotEmpty && !widget.compact)
          TextButton(
            onPressed: () => setState(() => _diff = !_diff),
            child: Text(_diff ? context.tr('agent.pv.show_result', 'Show result') : context.tr('agent.pv.show_changes', 'Show changes')),
          ),
      ]),
    );
  }
}

// ------------------------------------------------------------------ field_table

class _FieldTable extends StatefulWidget {
  final Map<String, dynamic> data;
  final bool compact;
  const _FieldTable(this.data, this.compact);

  @override
  State<_FieldTable> createState() => _FieldTableState();
}

class _FieldTableState extends State<_FieldTable> {
  bool _showSame = false;

  @override
  Widget build(BuildContext context) {
    final rows = jsonMaps(widget.data['rows']);
    if (rows.isEmpty) return _Note(context.tr('agent.pv.nothing', 'Nothing to show.'));
    final changed = rows.where((r) => r['change'] != 'same').toList();
    final list = _showSame || changed.isEmpty ? rows : changed;
    final shown = widget.compact ? list.take(6).toList() : list;
    final primary = ObsidianUITheme.getPrimaryTextColor(context);
    final muted = ObsidianUITheme.getSecondaryTextColor(context);
    String? group;
    final children = <Widget>[];
    for (final r in shown) {
      final g = jsonStr(r['group']);
      if (g != group) children.add(_Heading(g));
      group = g;
      final label = jsonStr(r['label']);
      final before = r['before'];
      final reason = jsonStr(r['reason']);
      children.add(Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 7),
        decoration: BoxDecoration(border: Border(top: BorderSide(color: ObsidianUITheme.getBorderColor(context)))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label.isEmpty ? jsonStr(r['field']) : '${jsonStr(r['field'])} · $label', style: TextStyle(fontSize: 12.5, color: muted)),
          const SizedBox(height: 2),
          if (before != null)
            Text('${context.tr('agent.pv.now', 'Now')}: $before', style: TextStyle(fontSize: 13, color: muted)),
          r['after'] == null
              ? _Change(context.tr('agent.pv.removed_value', '(removed)'), 'remove')
              : _Change(jsonStr(r['after']), jsonStr(r['change'], 'same'), size: 13.5),
          if (reason.isNotEmpty) Text(reason, style: TextStyle(fontSize: 12.5, color: primary)),
        ]),
      ));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ...children,
      if (list.length > shown.length) _Note(_more(context, 'agent.pv.more_rows', '+ {n} more rows in the full preview', list.length - shown.length)),
      if (!widget.compact && changed.isNotEmpty && changed.length < rows.length)
        TextButton(
          onPressed: () => setState(() => _showSame = !_showSame),
          child: Text(_showSame
              ? context.tr('agent.pv.hide_unchanged', 'Hide unchanged')
              : _more(context, 'agent.pv.show_unchanged', 'Show unchanged ({n})', rows.length - changed.length)),
        ),
    ]);
  }
}

// ------------------------------------------------------------------ checklist_diff

class _Checklist extends StatelessWidget {
  final Map<String, dynamic> data;
  final bool compact;
  const _Checklist(this.data, this.compact);

  String _priority(BuildContext context, String p) => switch (p) {
        'critical' => context.tr('agent.pv.pri_critical', 'Critical'),
        'high' => context.tr('agent.pv.pri_high', 'High'),
        'low' => context.tr('agent.pv.pri_low', 'Low'),
        _ => context.tr('agent.pv.pri_normal', 'Normal'),
      };

  @override
  Widget build(BuildContext context) {
    final muted = ObsidianUITheme.getSecondaryTextColor(context);
    final primary = ObsidianUITheme.getPrimaryTextColor(context);
    final notes = data['notes'] is Map ? jsonMap(data['notes']) : null;
    final batteries = jsonMaps(data['batteries']);
    final shownBatteries = compact ? batteries.take(6).toList() : batteries;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final list in jsonMaps(data['lists'])) ..._list(context, list, muted),
      if (notes != null) ...[
        _Heading(context.trArgs('agent.pv.match_notes', 'Notes for {match}', {'match': jsonStr(notes['label'])}), icon: Icons.sticky_note_2_outlined),
        if (jsonStr(notes['before']).isNotEmpty && !compact)
          Text(jsonStr(notes['before']), style: TextStyle(fontSize: 13, color: muted, decoration: TextDecoration.lineThrough)),
        Text(jsonStr(notes['after']), style: TextStyle(fontSize: 13.5, color: primary)),
      ],
      if (batteries.isNotEmpty)
        AgentScrollTable(
          columns: [context.tr('agent.pv.match', 'Match'), context.tr('agent.pv.now', 'Now'), context.tr('agent.pv.battery', 'Battery')],
          rows: [
            for (final b in shownBatteries)
              [
                Text(jsonStr(b['match']), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: primary)),
                Text(jsonStr(b['before']).isEmpty ? context.tr('agent.pv.auto_rotation', 'Automatic rotation') : jsonStr(b['before']),
                    style: TextStyle(fontSize: 13, color: muted)),
                _Change(jsonStr(b['after']), jsonStr(b['change'], 'same')),
              ],
          ],
        ),
      if (batteries.length > shownBatteries.length)
        _Note(_more(context, 'agent.pv.more_matches', '+ {n} more matches in the full preview', batteries.length - shownBatteries.length)),
    ]);
  }

  List<Widget> _list(BuildContext context, Map<String, dynamic> list, Color muted) {
    final items = jsonMaps(list['items']);
    final changed = items.where((i) => i['change'] != 'same').toList();
    final shown = compact ? changed.take(5).toList() : items;
    return [
      _Heading(jsonStr(list['title']), icon: Icons.checklist_rounded),
      for (final i in shown)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: _Change(jsonStr(i['text']), jsonStr(i['change'], 'same'), from: i['change'] == 'change' ? i['from']?.toString() : null)),
            const SizedBox(width: 8),
            Text(
              i['fromPriority'] != null && i['fromPriority'] != i['priority']
                  ? '${_priority(context, jsonStr(i['fromPriority']))} → ${_priority(context, jsonStr(i['priority']))}'
                  : _priority(context, jsonStr(i['priority'])),
              style: TextStyle(fontSize: 12, color: muted),
            ),
          ]),
        ),
      if (compact && changed.length > shown.length) _Note(_more(context, 'agent.pv.more_items', '+ {n} more items', changed.length - shown.length)),
    ];
  }
}

// ------------------------------------------------------------------ schedule_timeline

class _Timeline extends StatelessWidget {
  final Map<String, dynamic> data;
  final bool compact;
  const _Timeline(this.data, this.compact);

  static int _minutes(dynamic hhmm) {
    final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch('${hhmm ?? ''}');
    return m == null ? 0 : int.parse(m.group(1)!) * 60 + int.parse(m.group(2)!);
  }

  static String _day(BuildContext context, String day) {
    final d = DateTime.tryParse('${day}T12:00:00');
    if (d == null) return day;
    return MaterialLocalizations.of(context).formatMediumDate(d);
  }

  @override
  Widget build(BuildContext context) {
    final muted = ObsidianUITheme.getSecondaryTextColor(context);
    final primary = ObsidianUITheme.getPrimaryTextColor(context);
    final noScout = context.tr('agent.pv.open_seat', 'No scout');
    final out = <Widget>[];
    for (final day in jsonMaps(data['days'])) {
      final blocks = jsonMaps(day['blocks'])..sort((a, b) => _minutes(a['start']).compareTo(_minutes(b['start'])));
      if (blocks.isEmpty) continue;
      out.add(_Heading(_day(context, jsonStr(day['day'])), icon: Icons.calendar_today_rounded));
      final shown = compact ? blocks.where((b) => b['change'] != 'same').take(2).toList() : blocks;
      for (final b in shown) {
        final change = jsonStr(b['change'], 'same');
        final rows = jsonMaps(b['rows']).where((r) => !compact || r.containsKey('from') || change == 'add').take(compact ? 6 : 99);
        out.add(Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(border: Border.all(color: ObsidianUITheme.getBorderColor(context)), borderRadius: BorderRadius.circular(8)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: _Change(jsonStr(b['title']), change, size: 14)),
              Text('${jsonStr(b['start'])} - ${jsonStr(b['end'])}', style: TextStyle(fontSize: 12.5, color: muted)),
            ]),
            for (final r in rows)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(width: 90, child: Text(jsonStr(r['label']), style: TextStyle(fontSize: 12.5, color: muted))),
                  Expanded(
                    child: r.containsKey('from') && r['from'] != null
                        ? _Change(jsonStr(r['value']).isEmpty ? noScout : jsonStr(r['value']), 'change', from: jsonStr(r['from']).isEmpty ? noScout : jsonStr(r['from']))
                        : Text(jsonStr(r['value']).isEmpty ? noScout : jsonStr(r['value']), style: TextStyle(fontSize: 13, color: primary)),
                  ),
                ]),
              ),
          ]),
        ));
      }
    }
    return out.isEmpty ? _Note(context.tr('agent.pv.nothing', 'Nothing to show.')) : Column(crossAxisAlignment: CrossAxisAlignment.start, children: out);
  }
}

// ------------------------------------------------------------------ notification

class _Notification extends StatelessWidget {
  final Map<String, dynamic> data;
  final bool compact;
  const _Notification(this.data, this.compact);

  @override
  Widget build(BuildContext context) {
    final muted = ObsidianUITheme.getSecondaryTextColor(context);
    final primary = ObsidianUITheme.getPrimaryTextColor(context);
    final people = jsonMaps(data['recipients']);
    final shown = compact ? people.take(8).toList() : people;
    final url = jsonStr(data['url']);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Semantics(
        label: context.tr('agent.pv.notification_mock', 'How the notification looks'),
        container: true,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(border: Border.all(color: ObsidianUITheme.getBorderColor(context)), borderRadius: BorderRadius.circular(12)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(Icons.notifications_outlined, size: 14, color: muted),
              const SizedBox(width: 5),
              Expanded(child: Text(jsonStr(data['channel']), style: TextStyle(fontSize: 12, color: muted))),
            ]),
            const SizedBox(height: 4),
            Text(jsonStr(data['title']), style: TextStyle(fontWeight: FontWeight.w600, color: primary)),
            Text(jsonStr(data['body']), style: TextStyle(fontSize: 13.5, color: primary)),
            if (url.isNotEmpty) Text(url, style: TextStyle(fontSize: 12, color: muted)),
          ]),
        ),
      ),
      if (people.isNotEmpty) ...[
        _Heading(_more(context, 'agent.pv.recipients', 'Recipients ({n})', jsonInt(data['count']) ?? people.length)),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final r in shown) PortedBadge([jsonStr(r['name']), jsonStr(r['detail'])].where((s) => s.isNotEmpty).join(' · '), color: primary),
        ]),
      ],
      if (people.length > shown.length) _Note(_more(context, 'agent.pv.more_people', '+ {n} more people', people.length - shown.length)),
    ]);
  }
}
