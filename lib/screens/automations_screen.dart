import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../models/agent_models.dart';
import '../models/api_response.dart';
import '../services/agent_service.dart';
import '../services/api_service.dart';
import '../services/live_refresh.dart';
import '../theme/obsidian_ui_theme.dart';
import '../widgets/obsidian_glass_card.dart';
import '../widgets/ported_page_kit.dart';

/// Agent Automations (automations.html): background rules that ask the assistant to do something on a schedule or when
/// the event changes. They run on the server; this screen manages them and shows what they did.
class AutomationsScreen extends StatefulWidget {
  final ApiService apiService;
  final bool isVisible;
  final bool isBarsVisible;
  final VoidCallback? onOpenReviews;

  const AutomationsScreen({super.key, required this.apiService, this.isVisible = true, this.isBarsVisible = true, this.onOpenReviews});

  @override
  State<AutomationsScreen> createState() => _AutomationsScreenState();
}

/// The website's quick-start templates.
const List<Map<String, dynamic>> kAutomationTemplates = [
  {
    'name': 'Assign scouts to new matches',
    'triggerType': 'new_matches',
    'cooldownMinutes': 2,
    'instruction': 'When new matches are added to the schedule, check unassigned seats and assign available scouts evenly.',
  },
  {
    'name': 'Scouting coverage check',
    'triggerType': 'schedule',
    'intervalMinutes': 30,
    'cooldownMinutes': 5,
    'instruction':
        'Check scouting coverage on played matches. If any played matches are missing scouting entries, notify admins or post a summary in team chat.',
  },
  {
    'name': 'Match completed recap',
    'triggerType': 'match_completed',
    'cooldownMinutes': 3,
    'instruction': 'After a match finishes, check if any upcoming unassigned matches need scouts and draft assignments if needed.',
  },
  {
    'name': 'Event readiness & reminder',
    'triggerType': 'schedule',
    'intervalMinutes': 120,
    'cooldownMinutes': 10,
    'instruction': 'Check for unassigned upcoming matches and send a reminder notification to scouts if coverage gaps remain.',
  },
];

class _AutomationsScreenState extends State<AutomationsScreen> with LiveRefresh<AutomationsScreen> {
  late final AgentService _service = AgentService(widget.apiService);

  @override
  ApiService get liveApi => widget.apiService;
  @override
  bool get liveVisible => widget.isVisible;
  @override
  Set<String> get liveTopics => const {'agent-automations'};
  @override
  String? get liveEventKey => null;
  @override
  Duration get liveSettle => const Duration(milliseconds: 600);
  @override
  Duration get liveSpread => const Duration(seconds: 1);
  @override
  Future<void> liveReload() => _load();

  bool _loading = true;
  bool _off = false;
  String? _error;
  String _filter = 'all';
  List<AgentAutomation> _items = [];
  List<AgentTrigger> _triggers = [];
  final Set<String> _busy = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final quiet = isLiveRefreshing;
    if (_triggers.isEmpty) {
      final t = await _service.triggers();
      if (t.success) _triggers = t.data!;
    }
    final res = await _service.automations();
    if (!mounted || (quiet && !res.success)) return;
    setState(() {
      _loading = false;
      _off = res.statusCode == 404;
      _error = res.success ? null : (res.message ?? context.tr('agent.app.load_failed', 'Could not load this. Check your connection.'));
      if (res.success) _items = res.data!;
    });
  }

  Future<void> _run(AgentAutomation a, Future<ApiResponse<dynamic>> Function() call, String action, {String? success}) async {
    setState(() => _busy.add(a.id));
    final res = await call();
    if (!mounted) return;
    setState(() => _busy.remove(a.id));
    if (reportResult(context, res, action: action, success: success)) await _load();
  }

  Future<void> _dryRun(AgentAutomation a) async {
    setState(() => _busy.add(a.id));
    final res = await _service.runAutomation(a.id, dryRun: true);
    if (!mounted) return;
    setState(() => _busy.remove(a.id));
    if (!res.success) {
      reportResult(context, res, action: context.tr('agent.app.auto.dry_run', 'Dry run'));
      return;
    }
    await _sheet(context.tr('agent.app.auto.dry_run', 'Dry run'), (_) => _RunTile(jsonMap(res.data), open: true));
  }

  Future<void> _sheet(String title, WidgetBuilder body) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: ObsidianUITheme.getSurfaceColor(context),
        builder: (ctx) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.7,
          maxChildSize: 0.95,
          builder: (ctx, scroll) => ListView(controller: scroll, padding: const EdgeInsets.all(20), children: [
            Text(title, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: ObsidianUITheme.getPrimaryTextColor(ctx))),
            const SizedBox(height: 12),
            body(ctx),
          ]),
        ),
      );

  Future<void> _edit(AgentAutomation? a, {Map<String, dynamic>? template}) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: ObsidianUITheme.getSurfaceColor(context),
      builder: (_) => AutomationEditor(
        service: _service,
        triggers: _triggers,
        initial: a ?? AgentAutomation({'eventKey': '', ...?template}),
        isNew: a == null,
        canAutonomous: widget.apiService.currentUser?.canAccessAnalytics ?? false,
      ),
    );
    if (saved == true && mounted) await _load();
  }

  Future<void> _delete(AgentAutomation a) async {
    final ok = await confirmPortedAction(context,
        title: context.tr('common.delete', 'Delete'),
        message: context.tr('agent.auto.confirm_delete', 'Delete this automation and its run history?'),
        confirmLabel: context.tr('common.delete', 'Delete'),
        destructive: true);
    if (ok && mounted) await _run(a, () => _service.deleteAutomation(a.id), context.tr('common.delete', 'Delete'));
  }

  String _when(BuildContext context, AgentAutomation a) {
    if (a.triggerType == 'schedule') {
      if (a.scheduleMode == 'daily_utc' && a.scheduleTimesUtc.isNotEmpty) {
        return context.trArgs('agent.app.auto.daily_at', 'Daily at {times}', {'times': a.scheduleTimesUtc.map((t) => utcTimeLabel(context, t)).join(', ')});
      }
      return context.trArgs('agent.auto.trigger.schedule_every', 'Every {n} min', {'n': '${a.intervalMinutes}'});
    }
    final label = _triggers.where((t) => t.id == a.triggerType).firstOrNull?.label ?? a.triggerType.replaceAll('_', ' ');
    return a.triggerType == 'our_match_upcoming' ? '$label (${a.leadMinutes} min)' : label;
  }

  @override
  Widget build(BuildContext context) {
    final items = _items.where((a) => _filter == 'all' || a.enabled == (_filter == 'active')).toList();
    return PortedPageList(
      onRefresh: _load,
      isBarsVisible: widget.isBarsVisible,
      children: [
        PortedSection(
          title: context.tr('agent.auto.title', 'Agent Automations'),
          subtitle: context.tr('agent.auto.notice',
              'Background agent rules that run automatically on a schedule or when live event updates happen. Choose whether changes wait in Assistant Reviews or apply right away.'),
          child: _off
              ? null
              : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    FilledButton.icon(
                        onPressed: _loading ? null : () => _edit(null),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: Text(context.tr('agent.auto.new', 'New Automation'))),
                    if (widget.onOpenReviews != null)
                      OutlinedButton(onPressed: widget.onOpenReviews, child: Text(context.tr('agent.link.reviews', 'Assistant Reviews'))),
                  ]),
                  const SizedBox(height: 14),
                  Text(context.tr('agent.auto.templates', 'Quick-start templates'), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  Wrap(spacing: 8, runSpacing: 4, children: [
                    for (final t in kAutomationTemplates)
                      ActionChip(label: Text(t['name'] as String), onPressed: _loading ? null : () => _edit(null, template: t)),
                  ]),
                  const SizedBox(height: 12),
                  Wrap(spacing: 8, children: [
                    for (final (id, label) in [
                      ('all', context.tr('agent.auto.filter.all', 'All')),
                      ('active', context.tr('agent.auto.filter.active', 'Active')),
                      ('paused', context.tr('agent.auto.filter.paused', 'Paused')),
                    ])
                      ChoiceChip(label: Text(label), selected: _filter == id, onSelected: (_) => setState(() => _filter = id)),
                  ]),
                ]),
        ),
        if (_loading)
          const PortedLoading()
        else if (_off)
          PortedNotice(context.tr('agent.off', 'The assistant agent is not turned on for your team.'), icon: Icons.block_rounded)
        else if (_error != null)
          PortedError(message: _error!, onRetry: _load)
        else if (items.isEmpty)
          PortedNotice(
              _items.isEmpty
                  ? context.tr('agent.auto.empty', 'No automations yet. Click New Automation or pick a template above to get started.')
                  : context.tr('agent.app.auto.none_here', 'No automations match this filter.'),
              icon: Icons.bolt_outlined)
        else
          for (final a in items) _card(context, a),
      ],
    );
  }

  Widget _card(BuildContext context, AgentAutomation a) {
    final muted = ObsidianUITheme.getSecondaryTextColor(context);
    final busy = _busy.contains(a.id);
    final last = a.json['lastRunAt'];
    final next = a.json['nextRunAt'];
    final facts = [
      context.trArgs('agent.auto.runs_count', '{n} runs', {'n': '${a.runCount}'}),
      if (last != null) context.trArgs('agent.auto.last_at', 'Last: {t}', {'t': fmtDateTime(context, last)}),
      if (next != null && a.enabled) context.trArgs('agent.app.auto.next_at', 'Next: {t}', {'t': fmtDateTime(context, next)}),
    ].join(' · ');
    return ObsidianGlassCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(a.name, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600)),
              const SizedBox(height: 2),
              Text(
                  [_when(context, a), a.eventKey.isEmpty ? context.tr('agent.auto.active_event', 'Active event') : a.eventKey, a.createdByName]
                      .where((s) => s.isNotEmpty)
                      .join(' · '),
                  style: TextStyle(fontSize: 12.5, color: muted)),
            ]),
          ),
          Semantics(
            label: a.name,
            child: Switch.adaptive(
              value: a.enabled,
              onChanged: !a.canEdit || busy
                  ? null
                  : (v) => _run(a, () => _service.toggleAutomation(a.id, v), a.name),
            ),
          ),
        ]),
        const SizedBox(height: 8),
        Text(a.instruction, style: const TextStyle(fontSize: 13.5, height: 1.4)),
        const SizedBox(height: 8),
        Row(children: [
          Icon(a.autonomous ? Icons.bolt_rounded : Icons.rate_review_outlined, size: 15, color: muted),
          const SizedBox(width: 5),
          Expanded(
              child: Text(
                  a.autonomous ? context.tr('agent.auto.mode.autonomous', 'Fully autonomous') : context.tr('agent.auto.mode.approval', 'Requires approval'),
                  style: TextStyle(fontSize: 12.5, color: muted))),
        ]),
        Text(facts, style: TextStyle(fontSize: 12.5, color: muted)),
        if (a.lastSummary.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('${context.tr('agent.auto.last_run', 'Last run')}: ${a.lastSummary}', maxLines: 4, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
          ),
        const SizedBox(height: 8),
        if (busy)
          const LinearProgressIndicator()
        else
          Wrap(spacing: 4, runSpacing: 4, children: [
            if (a.canEdit) ...[
              TextButton(
                  onPressed: () => _run(a, () => _service.runAutomation(a.id), context.tr('agent.auto.run_now', 'Run now'),
                      success: context.tr('agent.app.auto.started', 'Automation ran. See its history for what it did.')),
                  child: Text(context.tr('agent.auto.run_now', 'Run now'))),
              TextButton(onPressed: () => _dryRun(a), child: Text(context.tr('agent.app.auto.dry_run', 'Dry run'))),
            ],
            TextButton(
                onPressed: () => _sheet(context.tr('agent.auto.history.title', 'Run History'), (_) => _RunHistory(service: _service, id: a.id)),
                child: Text(context.tr('agent.auto.history_btn', 'History'))),
            if (a.canEdit) ...[
              TextButton(onPressed: () => _edit(a), child: Text(context.tr('common.edit', 'Edit'))),
              TextButton(
                  style: TextButton.styleFrom(foregroundColor: ObsidianUITheme.errorRed),
                  onPressed: () => _delete(a),
                  child: Text(context.tr('common.delete', 'Delete'))),
            ],
          ]),
      ]),
    );
  }
}

/// "HH:MM" UTC as the device's local time, with the UTC time beside it (automations are stored in UTC).
String utcTimeLabel(BuildContext context, String utc) {
  final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(utc.trim());
  if (m == null) return utc;
  final now = DateTime.now().toUtc();
  final local = DateTime.utc(now.year, now.month, now.day, int.parse(m.group(1)!), int.parse(m.group(2)!)).toLocal();
  return '${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(local))} ($utc UTC)';
}

String localTimeToUtc(TimeOfDay t, [DateTime? on]) {
  final day = on ?? DateTime.now();
  final utc = DateTime(day.year, day.month, day.day, t.hour, t.minute).toUtc();
  return '${utc.hour.toString().padLeft(2, '0')}:${utc.minute.toString().padLeft(2, '0')}';
}

// ------------------------------------------------------------------ run history

class _RunHistory extends StatefulWidget {
  final AgentService service;
  final String id;
  const _RunHistory({required this.service, required this.id});

  @override
  State<_RunHistory> createState() => _RunHistoryState();
}

class _RunHistoryState extends State<_RunHistory> {
  late Future<ApiResponse<List<Map<String, dynamic>>>> _runs = widget.service.automationRuns(widget.id);

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _runs,
        builder: (context, snap) {
          final res = snap.data;
          if (res == null) return const PortedLoading();
          if (!res.success) {
            return PortedError(
                message: res.message ?? context.tr('agent.app.load_failed', 'Could not load this. Check your connection.'),
                onRetry: () => setState(() => _runs = widget.service.automationRuns(widget.id)));
          }
          if (res.data!.isEmpty) return Text(context.tr('agent.auto.history.empty', 'No runs recorded yet.'));
          return Column(children: [for (final r in res.data!) _RunTile(r)]);
        },
      );
}

class _RunTile extends StatelessWidget {
  final Map<String, dynamic> run;
  final bool open;
  const _RunTile(this.run, {this.open = false});

  @override
  Widget build(BuildContext context) {
    final muted = ObsidianUITheme.getSecondaryTextColor(context);
    final primary = ObsidianUITheme.getPrimaryTextColor(context);
    final logs = jsonMaps(run['logs']);
    final summary = jsonStr(run['summary']);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text([fmtDateTime(context, run['startedAt']), jsonStr(run['status']), jsonStr(run['triggerReason'])].where((s) => s.isNotEmpty).join(' · '),
            style: TextStyle(fontSize: 12.5, color: muted)),
        if (summary.isNotEmpty) Text(summary, style: TextStyle(fontSize: 14, color: primary)),
        if (logs.isNotEmpty)
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            initiallyExpanded: open,
            title: Text(context.trArgs('agent.auto.history.steps', 'Tool steps ({n})', {'n': '${logs.length}'}), style: const TextStyle(fontSize: 13)),
            children: [
              for (final l in logs)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text('${jsonStr(l['step'])}. ${jsonStr(l['tool']).replaceAll('_', ' ')}'),
                  subtitle: Text([jsonStr(l['status']), jsonStr(l['detail'])].where((s) => s.isNotEmpty).join(': ')),
                ),
            ],
          ),
        const Divider(height: 12),
      ]),
    );
  }
}

// ------------------------------------------------------------------ editor

/// Create or change one automation. Pops with true once it is saved.
class AutomationEditor extends StatefulWidget {
  final AgentService service;
  final List<AgentTrigger> triggers;
  final AgentAutomation initial;
  final bool isNew;

  /// Only Analytics and Admin accounts may let an automation apply changes by itself (the server checks too).
  final bool canAutonomous;

  const AutomationEditor(
      {super.key, required this.service, required this.triggers, required this.initial, required this.isNew, required this.canAutonomous});

  @override
  State<AutomationEditor> createState() => _AutomationEditorState();
}

class _AutomationEditorState extends State<AutomationEditor> {
  late final AgentAutomation a = widget.initial;
  late final _name = TextEditingController(text: a.name);
  late final _instruction = TextEditingController(text: a.instruction);
  late final _event = TextEditingController(text: a.eventKey);
  late final _filter = TextEditingController(text: a.filterText);
  late final _interval = TextEditingController(text: '${a.intervalMinutes}');
  late final _cooldown = TextEditingController(text: '${a.cooldownMinutes}');
  late final _lead = TextEditingController(text: '${a.leadMinutes}');
  late final _cap = TextEditingController(text: '${a.maxAutonomousPerHour}');
  late String _trigger = widget.isNew && a.json['triggerType'] == null ? 'new_matches' : a.triggerType;
  late String _mode = a.executionMode;
  late String _schedule = a.scheduleMode;
  late final List<String> _times = [...a.scheduleTimesUtc];
  bool _saving = false;
  String? _problem;

  @override
  void dispose() {
    for (final c in [_name, _instruction, _event, _filter, _interval, _cooldown, _lead, _cap]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _isSchedule => _trigger == 'schedule';
  bool get _daily => _isSchedule && _schedule == 'daily_utc';
  bool get _hasCooldown => !const {'schedule', 'manual', 'our_match_upcoming'}.contains(_trigger);

  static int _number(TextEditingController c, int fallback, int min, int max) => (int.tryParse(c.text.trim()) ?? fallback).clamp(min, max);

  Future<void> _save() async {
    final name = _name.text.trim();
    final instruction = _instruction.text.trim();
    if (name.isEmpty || instruction.isEmpty) {
      setState(() => _problem = context.tr('agent.app.auto.need_name', 'Enter a name and what the assistant should do.'));
      return;
    }
    if (_daily && _times.isEmpty) {
      setState(() => _problem = context.tr('agent.app.auto.need_time', 'Add at least one time of day.'));
      return;
    }
    if (_mode == 'autonomous' && a.executionMode != 'autonomous') {
      final ok = await confirmPortedAction(context,
          title: context.tr('agent.auto.mode.autonomous', 'Fully autonomous'),
          message: context.tr('agent.auto.mode.autonomous_desc',
              'Applies drafted changes immediately without waiting for manual approval (Analytics & Admin only).'));
      if (!ok || !mounted) return;
    }
    setState(() {
      _saving = true;
      _problem = null;
    });
    final res = await widget.service.saveAutomation(widget.isNew ? null : a.id, {
      'name': name,
      'instruction': instruction,
      'triggerType': _trigger,
      'scheduleMode': _schedule,
      'scheduleTimesUtc': _times,
      'intervalMinutes': _number(_interval, 60, 5, 10080),
      'cooldownMinutes': _number(_cooldown, 2, 0, 1440),
      'leadMinutes': _number(_lead, 15, 2, 120),
      'filterText': _filter.text.trim(),
      'maxAutonomousPerHour': _number(_cap, 10, 0, 1000),
      'executionMode': _mode,
      // Empty, not null: null would keep the event the automation had, and empty means the current one.
      'eventKey': _event.text.trim().toLowerCase(),
    });
    if (!mounted) return;
    if (res.success) {
      Navigator.pop(context, true);
      return;
    }
    setState(() {
      _saving = false;
      _problem = res.message ?? 'Error';
    });
  }

  Future<void> _addTime() async {
    final t = await showTimePicker(context: context, initialTime: const TimeOfDay(hour: 8, minute: 0));
    if (t == null || !mounted) return;
    final utc = localTimeToUtc(t);
    if (!_times.contains(utc)) setState(() => _times.add(utc));
  }

  Widget _num(TextEditingController c, String label) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: TextField(controller: c, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: label)),
      );

  @override
  Widget build(BuildContext context) {
    final muted = ObsidianUITheme.getSecondaryTextColor(context);
    // The current trigger stays listed even if this server doesn't describe it.
    final triggers = [
      ...widget.triggers,
      if (!widget.triggers.any((t) => t.id == _trigger)) AgentTrigger(id: _trigger, label: _trigger.replaceAll('_', ' ')),
    ];
    final description = triggers.firstWhere((t) => t.id == _trigger).description;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ListView(padding: const EdgeInsets.all(20), shrinkWrap: true, children: [
        Text(widget.isNew ? context.tr('agent.auto.modal.create', 'Create Automation') : context.tr('agent.auto.modal.edit', 'Edit Automation'),
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: ObsidianUITheme.getPrimaryTextColor(context))),
        const SizedBox(height: 12),
        TextField(controller: _name, maxLength: 120, decoration: InputDecoration(labelText: context.tr('agent.auto.field.name', 'Name'))),
        TextField(
            controller: _instruction,
            minLines: 3,
            maxLines: 8,
            decoration: InputDecoration(labelText: context.tr('agent.auto.field.instruction', 'Agent Instruction'), alignLabelWithHint: true)),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: _trigger,
          isExpanded: true,
          decoration: InputDecoration(labelText: context.tr('agent.auto.field.trigger', 'Trigger')),
          items: [for (final t in triggers) DropdownMenuItem(value: t.id, child: Text(t.label, overflow: TextOverflow.ellipsis))],
          onChanged: (v) => setState(() => _trigger = v ?? _trigger),
        ),
        if (description.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(description, style: TextStyle(fontSize: 12.5, color: muted))),
        if (_isSchedule) ...[
          const SizedBox(height: 12),
          SegmentedButton<String>(
            segments: [
              ButtonSegment(value: 'interval', label: Text(context.tr('agent.app.auto.repeat', 'Repeat'))),
              ButtonSegment(value: 'daily_utc', label: Text(context.tr('agent.app.auto.daily', 'Times of day'))),
            ],
            selected: {_schedule == 'daily_utc' ? 'daily_utc' : 'interval'},
            onSelectionChanged: (s) => setState(() => _schedule = s.first),
          ),
        ],
        if (_isSchedule && !_daily) _num(_interval, context.tr('agent.auto.field.interval', 'Every (minutes)')),
        if (_daily)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final t in _times) InputChip(label: Text(utcTimeLabel(context, t)), onDeleted: () => setState(() => _times.remove(t))),
              ActionChip(avatar: const Icon(Icons.add_rounded, size: 16), label: Text(context.tr('agent.app.auto.add_time', 'Add a time')), onPressed: _addTime),
            ]),
          ),
        if (_trigger == 'our_match_upcoming') _num(_lead, context.tr('agent.app.auto.lead', 'Minutes before our match')),
        if (_hasCooldown) _num(_cooldown, context.tr('agent.auto.field.cooldown', 'Cooldown (minutes)')),
        const SizedBox(height: 12),
        TextField(controller: _filter, decoration: InputDecoration(labelText: context.tr('agent.app.auto.filter', 'Keyword filter (optional)'))),
        const SizedBox(height: 12),
        TextField(controller: _event, autocorrect: false, decoration: InputDecoration(labelText: context.tr('agent.auto.field.event', 'Event key (optional)'))),
        const SizedBox(height: 16),
        Text(context.tr('agent.auto.field.mode', 'Execution Mode'), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
        RadioGroup<String>(
          groupValue: _mode,
          onChanged: (v) => setState(() => _mode = v ?? _mode),
          child: Column(children: [
            RadioListTile<String>(
              contentPadding: EdgeInsets.zero,
              value: 'approval',
              title: Text(context.tr('agent.auto.mode.approval', 'Requires approval')),
              subtitle: Text(context.tr('agent.auto.mode.approval_desc',
                  'Submits drafted changes to Assistant Reviews so a person approves before anything changes.')),
            ),
            RadioListTile<String>(
              contentPadding: EdgeInsets.zero,
              value: 'autonomous',
              enabled: widget.canAutonomous,
              title: Text(context.tr('agent.auto.mode.autonomous', 'Fully autonomous')),
              subtitle: Text(context.tr('agent.auto.mode.autonomous_desc',
                  'Applies drafted changes immediately without waiting for manual approval (Analytics & Admin only).')),
            ),
          ]),
        ),
        if (_mode == 'autonomous') _num(_cap, context.tr('agent.app.auto.cap', 'Most changes per hour (0 = no limit)')),
        if (_problem != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_problem!, style: const TextStyle(color: ObsidianUITheme.errorRed))),
        const SizedBox(height: 16),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          TextButton(onPressed: _saving ? null : () => Navigator.pop(context, false), child: Text(context.tr('common.cancel', 'Cancel'))),
          const SizedBox(width: 8),
          FilledButton(onPressed: _saving ? null : _save, child: Text(context.tr('common.save', 'Save'))),
        ]),
      ]),
    );
  }
}
