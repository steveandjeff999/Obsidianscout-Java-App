import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../models/agent_models.dart';
import '../../services/agent_service.dart';
import '../../theme/obsidian_ui_theme.dart';
import '../ported_page_kit.dart';
import 'proposal_preview.dart';

(IconData, String) proposalStatusMeta(BuildContext context, String status) => switch (status) {
      'draft' => (Icons.edit_note_rounded, context.tr('agent.status.draft', 'Draft')),
      'pending' => (Icons.hourglass_top_rounded, context.tr('agent.status.pending', 'Waiting for review')),
      'applying' => (Icons.sync_rounded, context.tr('agent.status.applying', 'Applying')),
      'applied' => (Icons.check_circle_outline_rounded, context.tr('agent.status.applied', 'Applied')),
      'rejected' => (Icons.cancel_outlined, context.tr('agent.status.rejected', 'Rejected')),
      'failed' => (Icons.error_outline_rounded, context.tr('agent.status.failed', 'Failed')),
      'expired' => (Icons.timer_off_outlined, context.tr('agent.status.expired', 'Expired')),
      'withdrawn' => (Icons.undo_rounded, context.tr('agent.status.withdrawn', 'Withdrawn')),
      _ => (Icons.help_outline_rounded, status),
    };

class ProposalStatusChip extends StatelessWidget {
  final String status;
  const ProposalStatusChip(this.status, {super.key});

  @override
  Widget build(BuildContext context) {
    final (icon, label) = proposalStatusMeta(context, status);
    final color = switch (status) {
      'applied' => changeColor(context, 'add'),
      'pending' || 'applying' => changeColor(context, 'change'),
      'rejected' || 'failed' => changeColor(context, 'remove'),
      _ => ObsidianUITheme.getSecondaryTextColor(context),
    };
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 15, color: color),
      const SizedBox(width: 4),
      Flexible(child: Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: color))),
    ]);
  }
}

String agentTimeAgo(BuildContext context, dynamic at) {
  final ms = at is num ? at.toInt() : DateTime.tryParse('${at ?? ''}')?.millisecondsSinceEpoch;
  if (ms == null) return '';
  final s = ((DateTime.now().millisecondsSinceEpoch - ms) / 1000).round();
  if (s < 60) return context.tr('agent.time.now', 'just now');
  if (s < 3600) return context.trArgs('agent.time.min', '{n} min ago', {'n': '${(s / 60).round()}'});
  if (s < 86400) return context.trArgs('agent.time.hour', '{n} h ago', {'n': '${(s / 3600).round()}'});
  return MaterialLocalizations.of(context).formatMediumDate(DateTime.fromMillisecondsSinceEpoch(ms));
}

String proposalAskedBy(BuildContext context, AgentProposal p) => p.mine
    ? context.tr('agent.meta.you_asked', 'You asked')
    : context.trArgs('agent.meta.asked_by', 'Asked by {name}', {'name': p.createdByName});

/// One drafted change with its preview, reasons and the actions this user may take. Used in the chat ([compact]) and
/// on Assistant Reviews. The server checks every decision against the user's own access again.
class ProposalCard extends StatefulWidget {
  final AgentProposal proposal;
  final AgentService service;
  final bool compact;
  final ValueChanged<AgentProposal> onChanged;
  final ValueChanged<AgentProposal>? onOpen;
  final void Function(AgentProposal p, String instructions)? onRevise;
  final ValueChanged<String>? onLink;
  final List<Widget> extraActions;

  const ProposalCard({
    super.key,
    required this.proposal,
    required this.service,
    required this.onChanged,
    this.compact = false,
    this.onOpen,
    this.onRevise,
    this.onLink,
    this.extraActions = const [],
  });

  @override
  State<ProposalCard> createState() => _ProposalCardState();
}

enum _Box { none, reject, revise }

class _ProposalCardState extends State<ProposalCard> {
  final _text = TextEditingController();
  bool _busy = false;
  bool? _whyOpen;
  _Box _box = _Box.none;

  AgentProposal get p => widget.proposal;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _act(String action, {String? note}) async {
    if (_busy) return;
    setState(() => _busy = true);
    final res = await widget.service.act(p, action, note: note);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (res.success) _box = _Box.none;
    });
    if (res.success) {
      widget.onChanged(res.data!);
      return;
    }
    reportResult(context, res, action: p.kindLabel);
    // A conflict usually means the data moved on: reload, so the reviewer sees what would change now.
    if (res.statusCode == 409) {
      final fresh = await widget.service.proposal(p.id);
      if (mounted && fresh.success) widget.onChanged(fresh.data!);
    }
  }

  Future<void> _approve({required bool ownDraft}) async {
    final ok = await confirmPortedAction(
      context,
      title: ownDraft ? context.tr('agent.btn.apply_now', 'Apply now') : context.tr('agent.btn.approve', 'Approve and apply'),
      message: ownDraft
          ? context.tr('agent.confirm.apply_now', 'Apply this change now? It\'s made with your own access, the same as doing it on the page.')
          : context.trArgs('agent.confirm.approve', 'Apply this change for {name}?', {'name': p.mine ? context.tr('agent.meta.you', 'you') : p.createdByName}),
      confirmLabel: context.tr('agent.btn.apply_now', 'Apply now'),
    );
    if (ok && mounted) await _act('approve');
  }

  void _toggle(_Box box, {String initial = ''}) => setState(() {
        _box = _box == box ? _Box.none : box;
        _text.text = initial;
      });

  @override
  Widget build(BuildContext context) {
    final primary = ObsidianUITheme.getPrimaryTextColor(context);
    final muted = ObsidianUITheme.getSecondaryTextColor(context);
    final meta = [
      proposalAskedBy(context, p),
      agentTimeAgo(context, p.createdAt),
      if (p.reviewedByName.isNotEmpty)
        p.status == 'rejected'
            ? context.trArgs('agent.meta.rejected_by', 'rejected by {name}', {'name': p.reviewedByName})
            : context.trArgs('agent.meta.reviewed_by', 'reviewed by {name}', {'name': p.reviewedByName}),
    ].where((s) => s.isNotEmpty).join(' · ');
    final link = p.resultPath;
    final error = jsonStr(p.result['error']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(agentIcon(p.icon), size: 22, color: muted),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.kindLabel, style: TextStyle(fontSize: 12, color: muted)),
              Text(p.title, style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600, color: primary)),
              const SizedBox(height: 2),
              Text(meta, style: TextStyle(fontSize: 12, color: muted)),
              const SizedBox(height: 4),
              ProposalStatusChip(p.status),
            ]),
          ),
        ]),
        const SizedBox(height: 12),
        if (p.stale && p.isOpen)
          _line(Icons.sync_problem_rounded,
              context.tr('agent.stale', 'The data changed since this was drafted. The preview below shows the change against today\'s data.'),
              color: changeColor(context, 'change')),
        ProposalPreview(preview: p.preview, error: p.previewError, compact: widget.compact),
        if (p.rationale.isNotEmpty) ...[
          const SizedBox(height: 6),
          InkWell(
            onTap: () => setState(() => _whyOpen = !(_whyOpen ?? !widget.compact)),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(children: [
                Icon((_whyOpen ?? !widget.compact) ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: 18, color: muted),
                const SizedBox(width: 4),
                Expanded(
                    child: Text(context.tr('agent.why', 'Why the assistant suggests this'),
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: primary))),
              ]),
            ),
          ),
          if (_whyOpen ?? !widget.compact) Text(p.rationale, style: TextStyle(fontSize: 13.5, height: 1.45, color: primary)),
        ],
        if (p.reviewNote.isNotEmpty) _line(Icons.comment_outlined, '${context.tr('agent.review_note', 'Reviewer\'s note:')} ${p.reviewNote}'),
        if (p.status == 'applied') ...[
          _line(Icons.check_circle_outline_rounded, context.tr('agent.applied_msg', 'Applied.'), color: changeColor(context, 'add')),
          if (link != null && widget.onLink != null)
            TextButton(onPressed: () => widget.onLink!(link), child: Text(context.tr('agent.view_result', 'View the change'))),
        ],
        if (p.status == 'failed' && error.isNotEmpty) _line(Icons.error_outline_rounded, error, color: changeColor(context, 'remove')),
        ..._actions(context),
        if (_box != _Box.none) _textBox(context),
        if (widget.compact && p.status == 'pending' && !p.canReview)
          _line(Icons.send_outlined, context.tr('agent.sent_note', 'Sent to reviewers. You\'ll get a notification when it\'s decided.')),
      ],
    );
  }

  Widget _line(IconData icon, String text, {Color? color}) {
    final c = color ?? ObsidianUITheme.getSecondaryTextColor(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 17, color: c),
        const SizedBox(width: 7),
        Expanded(child: Text(text, style: TextStyle(fontSize: 13, color: c))),
      ]),
    );
  }

  List<Widget> _actions(BuildContext context) {
    // Nothing may be approved here that this version of the app can't show.
    final canDecide = ProposalPreview.canDraw(p.preview);
    final buttons = <Widget>[
      if (p.canSubmit)
        FilledButton.icon(
            onPressed: _busy ? null : () => _act('submit'),
            icon: const Icon(Icons.send_rounded, size: 17),
            label: Text(context.tr('agent.btn.submit', 'Submit for review'))),
      if (p.canApplyOwnDraft && canDecide)
        OutlinedButton.icon(
            onPressed: _busy ? null : () => _approve(ownDraft: true),
            icon: const Icon(Icons.bolt_rounded, size: 17),
            label: Text(context.tr('agent.btn.apply_now', 'Apply now'))),
      if (p.canApprove && canDecide)
        FilledButton.icon(
            onPressed: _busy ? null : () => _approve(ownDraft: false),
            icon: const Icon(Icons.check_rounded, size: 17),
            label: Text(context.tr('agent.btn.approve', 'Approve and apply'))),
      if (p.canReject)
        OutlinedButton(onPressed: _busy ? null : () => _toggle(_Box.reject), child: Text(context.tr('agent.btn.reject', 'Reject'))),
      if (p.canWithdraw)
        TextButton(
            onPressed: _busy ? null : () => _act('withdraw'),
            child: Text(p.status == 'draft' ? context.tr('agent.btn.discard', 'Discard') : context.tr('agent.btn.withdraw', 'Withdraw'))),
      if (widget.onRevise != null && p.canRevise)
        TextButton(
            onPressed: _busy ? null : () => _toggle(_Box.revise, initial: p.reviewNote),
            child: Text(p.isOpen
                ? context.tr('agent.btn.ask_edit', 'Ask assistant to edit')
                : context.tr('agent.btn.revise_rejected', 'Revise & re-draft'))),
      if (widget.compact && widget.onOpen != null)
        TextButton(onPressed: () => widget.onOpen!(p), child: Text(context.tr('agent.btn.full', 'Full preview'))),
      ...widget.extraActions,
    ];
    if (buttons.isEmpty) return const [];
    return [const SizedBox(height: 10), Wrap(spacing: 8, runSpacing: 8, children: buttons)];
  }

  Widget _textBox(BuildContext context) {
    final reject = _box == _Box.reject;
    final quick = [
      context.tr('agent.reject.q1', 'Wrong people'),
      context.tr('agent.reject.q2', 'Too many matches for one scout'),
      context.tr('agent.reject.q3', 'Wrong matches'),
      context.tr('agent.reject.q4', 'Not needed'),
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (reject)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Wrap(spacing: 6, runSpacing: 6, children: [
              for (final q in quick)
                ActionChip(label: Text(q), onPressed: () => _text.text = _text.text.isEmpty ? q : '${_text.text}; $q'),
            ]),
          ),
        TextField(
          controller: _text,
          maxLength: 500,
          minLines: 2,
          maxLines: 5,
          decoration: InputDecoration(
            labelText: reject ? context.tr('agent.reject.reason', 'Reason') : context.tr('agent.revise.label', 'Changes for the assistant'),
            hintText: reject
                ? context.tr('agent.reject.placeholder', 'Tell the assistant what to fix (optional). It sees this if asked to try again.')
                : context.tr('agent.app.revise_hint', 'Tell the assistant what to change (e.g. change wording, skip Q12)...'),
          ),
        ),
        reject
            ? FilledButton(
                style: FilledButton.styleFrom(backgroundColor: ObsidianUITheme.errorRed),
                onPressed: _busy ? null : () => _act('reject', note: _text.text),
                child: Text(context.tr('agent.btn.confirm_reject', 'Reject')))
            : FilledButton(
                onPressed: () {
                  final text = _text.text.trim();
                  if (text.isEmpty) return;
                  setState(() => _box = _Box.none);
                  widget.onRevise!(p, text);
                },
                child: Text(context.tr('agent.btn.send_revise', 'Send to assistant'))),
      ]),
    );
  }
}
