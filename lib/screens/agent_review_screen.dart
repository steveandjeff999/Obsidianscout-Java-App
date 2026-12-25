import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_localizations.dart';
import '../models/agent_models.dart';
import '../services/agent_service.dart';
import '../services/api_service.dart';
import '../services/live_refresh.dart';
import '../theme/obsidian_ui_theme.dart';
import '../widgets/agent/proposal_card.dart';
import '../widgets/obsidian_feedback.dart';
import '../widgets/obsidian_glass_card.dart';
import '../widgets/ported_page_kit.dart';

/// Opens a page of the connected server in the browser. [path] is always a path on that server.
Future<void> openServerPath(ApiService api, String path) async {
  final base = api.currentServerUrl.replaceAll(RegExp(r'/+$'), '');
  final uri = Uri.parse('$base$path');
  if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
    await launchUrl(uri, mode: LaunchMode.platformDefault);
  }
}

/// Assistant Reviews: changes the assistant drafted, waiting for someone to approve them (agent-review.html).
class AgentReviewScreen extends StatefulWidget {
  final ApiService apiService;
  final bool isVisible;
  final bool isBarsVisible;
  final VoidCallback? onOpenAssistant;
  final VoidCallback? onOpenFeatures;

  const AgentReviewScreen({
    super.key,
    required this.apiService,
    this.isVisible = true,
    this.isBarsVisible = true,
    this.onOpenAssistant,
    this.onOpenFeatures,
  });

  @override
  State<AgentReviewScreen> createState() => _AgentReviewScreenState();
}

enum _Tab { review, mine, history }

class _AgentReviewScreenState extends State<AgentReviewScreen> with LiveRefresh<AgentReviewScreen> {
  late final AgentService _service = AgentService(widget.apiService);

  @override
  ApiService get liveApi => widget.apiService;
  @override
  bool get liveVisible => widget.isVisible;
  @override
  Set<String> get liveTopics => const {'agent-proposals'};
  @override
  String? get liveEventKey => null;
  // Few people see a team's proposals, so there is no crowd to spread out.
  @override
  Duration get liveSettle => const Duration(milliseconds: 600);
  @override
  Duration get liveSpread => const Duration(seconds: 1);
  @override
  Future<void> liveReload() async {
    await _load();
    if (_openId != null) await _open(_openId!, quiet: true);
  }

  bool _loading = true;
  String? _error;
  bool _off = false;
  List<AgentProposal> _items = [];
  List<AgentKind> _kinds = [];
  _Tab _tab = _Tab.review;
  bool _tabPicked = false;
  String _kind = '';
  String _person = '';
  String? _openId;
  AgentProposal? _opened;
  String? _openError;
  bool _editing = false;

  @override
  void initState() {
    super.initState();
    AgentLinks.proposal.addListener(_onLink);
    _load().then((_) => _onLink());
  }

  @override
  void dispose() {
    AgentLinks.proposal.removeListener(_onLink);
    super.dispose();
  }

  void _onLink() {
    final id = AgentLinks.proposal.value;
    if (id == null || !mounted || !widget.isVisible) return;
    AgentLinks.proposal.value = null;
    _open(id);
  }

  @override
  void didUpdateWidget(covariant AgentReviewScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isVisible && !oldWidget.isVisible) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _onLink());
    }
  }

  Future<void> _load() async {
    final quiet = isLiveRefreshing;
    if (!quiet && _items.isEmpty) setState(() => _loading = true);
    if (_kinds.isEmpty) {
      final kinds = await _service.kinds();
      if (!mounted) return;
      if (kinds.success) {
        _kinds = kinds.data!;
      } else if (kinds.statusCode == 404) {
        setState(() {
          _loading = false;
          _off = true;
        });
        return;
      }
    }
    final res = await _service.proposals();
    if (!mounted || (quiet && !res.success)) return;
    setState(() {
      _loading = false;
      _off = false;
      _error = res.success ? null : (res.message ?? context.tr('agent.app.load_failed', 'Could not load this. Check your connection.'));
      if (!res.success) return;
      _items = res.data!.proposals;
      if (!_items.any((p) => p.createdBy == _person)) _person = '';
      // With nothing to review, someone coming from "your draft" wants their own tab.
      if (!_tabPicked && !_items.any((p) => p.isReviewItem) && _items.any((p) => p.isMineOpen)) _tab = _Tab.mine;
    });
  }

  Future<void> _open(String id, {bool quiet = false}) async {
    setState(() {
      _openId = id;
      if (!quiet) {
        _opened = null;
        _openError = null;
        _editing = false;
      }
    });
    final res = await _service.proposal(id);
    if (!mounted || _openId != id) return;
    // Don't swap the proposal under someone who is editing it; the server rejects an outdated save anyway.
    if (quiet && (!res.success || _editing)) return;
    setState(() {
      _opened = res.data;
      _openError = res.success ? null : (res.message ?? context.tr('agent.app.load_failed', 'Could not load this. Check your connection.'));
    });
  }

  void _close() => setState(() {
        _openId = null;
        _opened = null;
        _openError = null;
        _editing = false;
      });

  void _changed(AgentProposal p) {
    setState(() {
      final i = _items.indexWhere((x) => x.id == p.id);
      i >= 0 ? _items[i] = p : _items.insert(0, p);
      _opened = p;
      _editing = false;
    });
    final message = proposalToast(context, p.status);
    if (message != null) ObsidianFeedback.showSuccess(context, message: message);
  }

  List<AgentProposal> get _visible => _items
      .where((p) => switch (_tab) { _Tab.review => p.isReviewItem, _Tab.mine => p.isMineOpen, _Tab.history => p.isHistory })
      .where((p) => _kind.isEmpty || p.kind == _kind)
      .where((p) => _person.isEmpty || p.createdBy == _person)
      .toList();

  @override
  Widget build(BuildContext context) {
    if (_openId != null) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && widget.isVisible) _close();
        },
        child: _detail(context),
      );
    }
    final items = _visible;
    return PortedPageList(
      onRefresh: _load,
      isBarsVisible: widget.isBarsVisible,
      children: [
        PortedSection(
          title: context.tr('agent.review.title', 'Assistant Reviews'),
          subtitle: context.tr('agent.review.notice',
              'Changes the assistant drafted. Nothing here has changed your data yet: approving applies the change with the access of the person who asked.'),
          child: _off ? null : _filters(context),
        ),
        if (_loading)
          const PortedLoading()
        else if (_off)
          PortedNotice(context.tr('agent.off', 'The assistant agent is not turned on for your team.'), icon: Icons.block_rounded)
        else if (_error != null)
          PortedError(message: _error!, onRetry: _load)
        else if (items.isEmpty) ...[
          PortedNotice(
            switch (_tab) {
              _Tab.review => context.tr('agent.empty.review',
                  'Nothing waiting for review. When someone asks the assistant for a change that your role can make, it shows up here.'),
              _Tab.mine => context.tr('agent.empty.mine', 'You have no open drafts. Ask the assistant for a change, like "assign quals 1-20".'),
              _Tab.history => context.tr('agent.empty.history', 'No decided proposals yet.'),
            },
            icon: Icons.inbox_outlined,
          ),
          if (widget.onOpenFeatures != null)
            Align(
                alignment: AlignmentDirectional.centerStart,
                child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: TextButton(
                        onPressed: widget.onOpenFeatures, child: Text(context.tr('agent.link.features', 'What the assistant can do'))))),
        ] else
          for (final p in items) _tile(context, p),
      ],
    );
  }

  Widget _filters(BuildContext context) {
    final waiting = _items.where((p) => p.isReviewItem).length;
    final people = {for (final p in _items) p.createdBy: p.createdByName};
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final (tab, label) in [
          (_Tab.review, '${context.tr('agent.tab.review', 'Needs review')}${waiting > 0 ? ' ($waiting)' : ''}'),
          (_Tab.mine, context.tr('agent.tab.mine', 'My drafts')),
          (_Tab.history, context.tr('agent.tab.history', 'History')),
        ])
          ChoiceChip(
              label: Text(label),
              selected: _tab == tab,
              onSelected: (_) => setState(() {
                    _tab = tab;
                    _tabPicked = true;
                  })),
      ]),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(
          child: DropdownButtonFormField<String>(
            initialValue: _kind,
            isExpanded: true,
            decoration: InputDecoration(labelText: context.tr('agent.filter.kind', 'Kind')),
            items: [
              DropdownMenuItem(value: '', child: Text(context.tr('agent.filter.all', 'All kinds'))),
              for (final k in _kinds) DropdownMenuItem(value: k.id, child: Text(k.label, overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (v) => setState(() => _kind = v ?? ''),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: DropdownButtonFormField<String>(
            key: ValueKey('people-${people.length}-$_person'),
            initialValue: _person,
            isExpanded: true,
            decoration: InputDecoration(labelText: context.tr('agent.filter.person', 'Asked by')),
            items: [
              DropdownMenuItem(value: '', child: Text(context.tr('agent.filter.anyone', 'Anyone'))),
              for (final e in people.entries) DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (v) => setState(() => _person = v ?? ''),
          ),
        ),
      ]),
    ]);
  }

  Widget _tile(BuildContext context, AgentProposal p) {
    final muted = ObsidianUITheme.getSecondaryTextColor(context);
    final summary = p.preview != null ? jsonStr(p.preview!['summary']) : p.previewError;
    final notes = [
      if (p.warningCount > 0) context.trArgs('agent.warn_count', '{n} warning(s)', {'n': '${p.warningCount}'}),
      if (p.stale) context.tr('agent.stale_short', 'Data changed since drafted'),
    ];
    return ObsidianGlassCard(
      onTap: () => _open(p.id),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(agentIcon(p.icon), size: 20, color: muted),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(p.title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5)),
            const SizedBox(height: 2),
            Text(
                [proposalAskedBy(context, p), agentTimeAgo(context, p.createdAt), p.eventKey].where((s) => s.isNotEmpty).join(' · '),
                style: TextStyle(fontSize: 12, color: muted)),
            if (summary.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(summary, style: TextStyle(fontSize: 13, color: muted))),
            const SizedBox(height: 6),
            ProposalStatusChip(p.status),
            for (final n in notes)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(children: [
                  const Icon(Icons.warning_amber_rounded, size: 15),
                  const SizedBox(width: 5),
                  Expanded(child: Text(n, style: const TextStyle(fontSize: 12.5))),
                ]),
              ),
          ]),
        ),
      ]),
    );
  }

  // ------------------------------------------------------------------ one proposal

  Widget _detail(BuildContext context) {
    final p = _opened;
    return PortedPageList(
      onRefresh: () => _open(_openId!, quiet: true),
      isBarsVisible: widget.isBarsVisible,
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: TextButton.icon(
                onPressed: _close, icon: const BackButtonIcon(), label: Text(context.tr('agent.back', 'Back to the list'))),
          ),
        ),
        if (_openError != null)
          PortedError(message: _openError!, onRetry: () => _open(_openId!))
        else if (p == null)
          const PortedLoading()
        else ...[
          ObsidianGlassCard(
            child: ProposalCard(
              key: ValueKey('${p.id}-${p.status}-${p.fingerprint}'),
              proposal: p,
              service: _service,
              onChanged: _changed,
              onLink: (path) => openServerPath(widget.apiService, path),
              extraActions: [
                if (p.canEdit && (p.kind == 'assignments' || p.kind == 'picklist.rank'))
                  TextButton(onPressed: () => setState(() => _editing = !_editing), child: Text(context.tr('agent.btn.edit', 'Edit'))),
                if (p.mine && p.threadId.isNotEmpty && widget.onOpenAssistant != null)
                  TextButton(
                      onPressed: () {
                        AgentLinks.thread.value = p.threadId;
                        widget.onOpenAssistant!();
                      },
                      child: Text(context.tr('agent.open_thread', 'Open chat thread'))),
              ],
            ),
          ),
          if (_editing)
            ObsidianGlassCard(
              child: p.kind == 'assignments'
                  ? _AssignmentsEditor(key: ValueKey('edit-${p.id}'), proposal: p, service: _service, onSaved: _saved)
                  : _PickListEditor(key: ValueKey('edit-${p.id}'), proposal: p, service: _service, onSaved: _saved),
            ),
          if (p.history.isNotEmpty) _history(context, p),
        ],
      ],
    );
  }

  void _saved(AgentProposal p) {
    _changed(p);
    ObsidianFeedback.showSuccess(context, message: context.tr('agent.toast.saved', 'Draft updated. Check the preview, then approve.'));
  }

  Widget _history(BuildContext context, AgentProposal p) {
    final muted = ObsidianUITheme.getSecondaryTextColor(context);
    String label(String action) => switch (action) {
          'created' => context.tr('agent.h.created', 'drafted'),
          'edited' => context.tr('agent.h.edited', 'edited'),
          'submitted' => context.tr('agent.h.submitted', 'submitted for review'),
          'applied' => context.tr('agent.h.applied', 'approved and applied'),
          'failed' => context.tr('agent.h.failed', 'approved, but it failed'),
          'rejected' => context.tr('agent.h.rejected', 'rejected'),
          'withdrawn' => context.tr('agent.h.withdrawn', 'withdrawn'),
          _ => action,
        };
    return PortedSection(
      title: context.tr('agent.history', 'History'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final h in p.history)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(
                '${fmtDateTime(context, h.at)}: ${h.actorName} ${label(h.action)}${h.detail.isNotEmpty && h.action != 'created' ? ' (${h.detail})' : ''}',
                style: const TextStyle(fontSize: 13)),
          ),
        if (p.model.isNotEmpty)
          Text(context.trArgs('agent.drafted_with', 'Drafted with {model}', {'model': p.model}), style: TextStyle(fontSize: 12, color: muted)),
      ]),
    );
  }
}

/// What to say after a proposal's status changed, or null when it only moved between drafts.
String? proposalToast(BuildContext context, String status) => switch (status) {
      'applied' => context.tr('agent.toast.applied', 'Change applied.'),
      'pending' => context.tr('agent.toast.submitted', 'Sent for review.'),
      'withdrawn' => context.tr('agent.toast.withdrawn', 'Draft discarded.'),
      'rejected' => context.tr('agent.toast.rejected', 'Proposal rejected.'),
      _ => null,
    };

// ------------------------------------------------------------------ editing before approval

class _AssignmentsEditor extends StatefulWidget {
  final AgentProposal proposal;
  final AgentService service;
  final ValueChanged<AgentProposal> onSaved;
  const _AssignmentsEditor({super.key, required this.proposal, required this.service, required this.onSaved});

  @override
  State<_AssignmentsEditor> createState() => _AssignmentsEditorState();
}

/// One line of a drafted assignment change: which payload list it is in, and whether it stays.
class AssignmentEditRow {
  final String list;
  final dynamic value;
  bool keep = true;
  AssignmentEditRow(this.list, this.value);

  String? get userId => value is Map ? jsonStr((value as Map)['assignedUserId']) : null;
  set userId(String? id) {
    if (value is Map) (value as Map)['assignedUserId'] = id;
  }

  static List<AssignmentEditRow> of(Map<String, dynamic> payload) {
    final copy = jsonMap(jsonDecode(jsonEncode(payload)));
    return [
      for (final list in const ['add', 'change', 'remove'])
        for (final v in jsonList(copy[list])) AssignmentEditRow(list, v),
    ];
  }

  static Map<String, dynamic> apply(Map<String, dynamic> payload, List<AssignmentEditRow> rows) => {
        ...payload,
        for (final list in const ['add', 'change', 'remove']) list: [for (final r in rows) if (r.keep && r.list == list) r.value],
      };
}

class _AssignmentsEditorState extends State<_AssignmentsEditor> {
  late final List<AssignmentEditRow> _rows = AssignmentEditRow.of(widget.proposal.payload);
  List<AgentMember>? _members;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final res = await widget.service.members();
    if (!mounted) return;
    setState(() {
      _members = res.data;
      _error = res.success ? null : (res.message ?? 'Error');
    });
  }

  String _what(BuildContext context, AssignmentEditRow r) {
    if (r.list == 'change') return context.tr('agent.edit.reassign', 'Reassign');
    if (r.list == 'remove') return context.tr('agent.edit.remove', 'Remove an assignment');
    final a = jsonMap(r.value);
    final team = jsonStr(a['targetTeamNumber']);
    final label = a['assignmentType'] == 'PIT'
        ? '${context.tr('agent.edit.pit', 'Pit')} $team'
        : [jsonStr(a['matchKey']).split('_').last.toUpperCase(), team, jsonStr(a['allianceColor'])].where((s) => s.isNotEmpty).join(' · ');
    return '${context.tr('agent.edit.new', 'New')}: $label';
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final res = await widget.service.edit(widget.proposal.id, AssignmentEditRow.apply(widget.proposal.payload, _rows));
    if (!mounted) return;
    setState(() => _saving = false);
    res.success ? widget.onSaved(res.data!) : reportResult(context, res, action: context.tr('agent.btn.save', 'Save changes'));
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) return PortedError(message: _error!, onRetry: _load);
    final members = _members;
    if (members == null) return const PortedLoading();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(context.tr('agent.edit.title', 'Edit the draft'), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
      const SizedBox(height: 4),
      Text(context.tr('agent.edit.hint', 'Change who scouts, or untick a line to leave it out. Saving re-checks everything.'),
          style: TextStyle(fontSize: 13, color: ObsidianUITheme.getSecondaryTextColor(context))),
      for (final r in _rows)
        Row(children: [
          Checkbox(value: r.keep, semanticLabel: context.tr('agent.edit.keep', 'Keep'), onChanged: (v) => setState(() => r.keep = v ?? true)),
          Expanded(child: Text(_what(context, r), style: const TextStyle(fontSize: 13.5))),
          if (r.userId != null)
            Expanded(
              child: DropdownButton<String>(
                isExpanded: true,
                value: members.any((m) => m.id == r.userId) ? r.userId : null,
                items: [for (final m in members) DropdownMenuItem(value: m.id, child: Text(m.name, overflow: TextOverflow.ellipsis))],
                onChanged: r.keep ? (v) => setState(() => r.userId = v) : null,
              ),
            ),
        ]),
      const SizedBox(height: 10),
      FilledButton(onPressed: _saving ? null : _save, child: Text(context.tr('agent.btn.save', 'Save changes'))),
    ]);
  }
}

class _PickListEditor extends StatefulWidget {
  final AgentProposal proposal;
  final AgentService service;
  final ValueChanged<AgentProposal> onSaved;
  const _PickListEditor({super.key, required this.proposal, required this.service, required this.onSaved});

  @override
  State<_PickListEditor> createState() => _PickListEditorState();
}

class _PickListEditorState extends State<_PickListEditor> {
  late final _ranking = TextEditingController(text: jsonList(widget.proposal.payload['ranking']).join('\n'));
  late final _dnp = TextEditingController(text: jsonList(widget.proposal.payload['dnpAdd']).join(', '));
  bool _saving = false;

  @override
  void dispose() {
    _ranking.dispose();
    _dnp.dispose();
    super.dispose();
  }

  static List<int> _numbers(String s) => s.split(RegExp(r'[\s,]+')).map(int.tryParse).whereType<int>().where((n) => n > 0).toList();

  Future<void> _save() async {
    setState(() => _saving = true);
    final res = await widget.service.edit(
        widget.proposal.id, {...widget.proposal.payload, 'ranking': _numbers(_ranking.text), 'dnpAdd': _numbers(_dnp.text)});
    if (!mounted) return;
    setState(() => _saving = false);
    res.success ? widget.onSaved(res.data!) : reportResult(context, res, action: context.tr('agent.btn.save', 'Save changes'));
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(context.tr('agent.edit.title', 'Edit the draft'), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
        const SizedBox(height: 10),
        Text(context.tr('agent.edit.order', 'Teams in order, best first (one per line or comma separated)'), style: const TextStyle(fontSize: 13)),
        TextField(controller: _ranking, minLines: 5, maxLines: 12, keyboardType: TextInputType.multiline),
        const SizedBox(height: 10),
        TextField(controller: _dnp, decoration: InputDecoration(labelText: context.tr('agent.edit.dnp', 'Add to Do Not Pick'))),
        const SizedBox(height: 10),
        FilledButton(onPressed: _saving ? null : _save, child: Text(context.tr('agent.btn.save', 'Save changes'))),
      ]);
}
