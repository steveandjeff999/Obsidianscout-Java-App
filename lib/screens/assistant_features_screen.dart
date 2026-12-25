import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../l10n/app_localizations.dart';
import '../models/agent_models.dart';
import '../services/agent_service.dart';
import '../services/api_service.dart';
import '../theme/obsidian_ui_theme.dart';
import '../widgets/agent/proposal_preview.dart';
import '../widgets/obsidian_glass_card.dart';
import '../widgets/ported_page_kit.dart';

/// One thing the assistant can do. [kind] is set for the ones that draft a change.
class AssistantFeature {
  final String group;
  final String icon;
  final String name;
  final String body;
  final List<String> examples;
  final AgentKind? kind;
  const AssistantFeature({required this.group, required this.icon, required this.name, required this.body, required this.examples, this.kind});
}

/// What the Assistant Can Do (assistant-features.html). Drafting features come from the server, so only what is on for
/// the team is listed; the answer-only ones and the sample previews are in assets/agent/assistant_features.json.
class AssistantFeaturesScreen extends StatefulWidget {
  final ApiService apiService;
  final bool isVisible;
  final bool isBarsVisible;
  final VoidCallback? onOpenAssistant;
  final VoidCallback? onOpenReviews;

  const AssistantFeaturesScreen({super.key, required this.apiService, this.isVisible = true, this.isBarsVisible = true, this.onOpenAssistant, this.onOpenReviews});

  @override
  State<AssistantFeaturesScreen> createState() => _AssistantFeaturesScreenState();
}

class _AssistantFeaturesScreenState extends State<AssistantFeaturesScreen> {
  static const Map<String, String> _groups = {
    'ops': 'Scouting operations',
    'picks': 'Alliance selection',
    'strategy': 'Match strategy',
    'quality': 'Data quality',
    'comms': 'Communication',
    'reports': 'Reports and setup',
    'teams': 'Team analysis',
    'visual': 'Charts, tables and documents',
    'notes': 'Notes and pit data',
    'help': 'Help',
  };

  late final AgentService _service = AgentService(widget.apiService);
  bool _loading = true;
  String? _error;
  String _filter = 'all';
  String _query = '';
  List<AgentKind> _kinds = [];
  AiExternalConfig? _external;
  List<Map<String, dynamic>> _reads = [];
  Map<String, dynamic> _samples = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final (kinds, external, raw) =
        await (_service.kinds(), _service.externalConfig(), rootBundle.loadString('assets/agent/assistant_features.json')).wait;
    if (!mounted) return;
    final asset = jsonMap(jsonDecode(raw));
    setState(() {
      _loading = false;
      _kinds = kinds.data ?? [];
      // Answer-only features still work without the drafting feature (404).
      _error = kinds.success || kinds.statusCode == 404
          ? null
          : (kinds.message ?? context.tr('agent.app.load_failed', 'Could not load this. Check your connection.'));
      _external = external.data;
      _reads = jsonMaps(asset['reads']);
      _samples = jsonMap(asset['samples']);
    });
  }

  List<AssistantFeature> _features(BuildContext context) => [
        for (final k in _kinds)
          AssistantFeature(
              group: _groups.containsKey(k.group) ? k.group : (k.id == 'picklist.rank' ? 'picks' : 'ops'),
              icon: k.icon,
              name: k.label,
              body: k.description,
              examples: k.examples,
              kind: k),
        for (final f in _reads)
          AssistantFeature(
              group: jsonStr(f['group']),
              icon: jsonStr(f['icon']),
              name: context.tr(jsonStr(f['key']), jsonStr(f['name'])),
              body: context.tr('${jsonStr(f['key'])}_b', jsonStr(f['body'])),
              examples: [for (final e in jsonList(f['examples'])) '$e']),
      ].where((f) {
        if (_filter == 'drafts' && f.kind == null || _filter == 'reads' && f.kind != null) return false;
        return _query.isEmpty || '${f.name} ${f.body} ${f.examples.join(' ')}'.toLowerCase().contains(_query);
      }).toList();

  @override
  Widget build(BuildContext context) {
    final features = _features(context);
    final external = _external;
    final ready = external != null && external.configured;
    return PortedPageList(
      onRefresh: _load,
      isBarsVisible: widget.isBarsVisible,
      children: [
        PortedSection(
          title: context.tr('af.title', 'What the Assistant Can Do'),
          subtitle: context.tr('agent.app.features.notice',
              'The assistant answers questions from your scouting data and can draft changes for you. Drafts wait for a person to approve them, and it can only draft what your own role may change.'),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (!_loading)
              PortedNotice(
                  ready
                      ? context.trArgs('af.model.ready', 'Your External API ({provider}, {model}) is set up, so the assistant can draft changes for you.',
                          {'provider': external.provider, 'model': external.model})
                      : context.tr('agent.app.chat.no_key',
                          "The assistant in the app uses your own API key. Add one in Settings. Your question and the scouting data needed to answer it are sent to that provider."),
                  icon: ready ? Icons.check_circle_outline_rounded : Icons.info_outline_rounded),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              if (widget.onOpenAssistant != null)
                FilledButton(onPressed: widget.onOpenAssistant, child: Text(context.tr('agent.link.assistant', 'Open the assistant'))),
              if (widget.onOpenReviews != null)
                OutlinedButton(onPressed: widget.onOpenReviews, child: Text(context.tr('agent.link.reviews', 'Assistant Reviews'))),
            ]),
            const SizedBox(height: 12),
            TextField(
              decoration: InputDecoration(prefixIcon: const Icon(Icons.search_rounded), labelText: context.tr('af.search', 'Search features')),
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
            ),
            const SizedBox(height: 10),
            Wrap(spacing: 8, children: [
              for (final (id, label) in [
                ('all', context.tr('af.filter.all', 'All')),
                ('drafts', context.tr('af.tag.drafts', 'Drafts for review')),
                ('reads', context.tr('af.tag.reads', 'Answers only')),
              ])
                ChoiceChip(label: Text(label), selected: _filter == id, onSelected: (_) => setState(() => _filter = id)),
            ]),
          ]),
        ),
        if (_loading)
          const PortedLoading()
        else ...[
          if (_error != null) PortedError(message: _error!, onRetry: _load),
          if (features.isEmpty) PortedNotice(context.tr('af.none', 'No features match.'), icon: Icons.search_off_rounded),
          for (final MapEntry(key: id, value: label) in _groups.entries)
            if (features.any((f) => f.group == id)) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 4),
                child: Semantics(
                    header: true, child: Text(context.tr('af.group.$id', label), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600))),
              ),
              for (final f in features.where((f) => f.group == id)) _card(context, f),
            ],
        ],
      ],
    );
  }

  Widget _card(BuildContext context, AssistantFeature f) {
    final muted = ObsidianUITheme.getSecondaryTextColor(context);
    final kind = f.kind;
    final sample = kind == null ? null : _samples[kind.id];
    return ObsidianGlassCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(agentIcon(f.icon), size: 20, color: muted),
          const SizedBox(width: 10),
          Expanded(child: Text(f.name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600))),
        ]),
        const SizedBox(height: 6),
        Text(f.body, style: const TextStyle(fontSize: 13.5, height: 1.4)),
        const SizedBox(height: 6),
        Text(
            [
              kind == null ? context.tr('af.tag.reads', 'Answers only') : context.tr('af.tag.drafts', 'Drafts for review'),
              if (kind != null && kind.access.isNotEmpty) kind.access,
            ].join(' · '),
            style: TextStyle(fontSize: 12.5, color: muted)),
        if (kind != null && !kind.canDraft)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
                '${context.tr('af.tag.locked', 'Not available to your role')}. ${context.tr('af.locked_body', 'The assistant acts with your access, so it can only draft this for people who can make the change themselves.')}',
                style: TextStyle(fontSize: 12.5, color: muted)),
          ),
        if (f.examples.isNotEmpty) const SizedBox(height: 8),
        for (final e in f.examples) Padding(padding: const EdgeInsets.only(bottom: 3), child: Text('"$e"', style: TextStyle(fontSize: 13, color: muted))),
        if (sample is Map)
          TextButton(
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              useSafeArea: true,
              backgroundColor: ObsidianUITheme.getSurfaceColor(context),
              builder: (ctx) => DraggableScrollableSheet(
                expand: false,
                initialChildSize: 0.7,
                maxChildSize: 0.95,
                builder: (ctx, scroll) => ListView(controller: scroll, padding: const EdgeInsets.all(20), children: [
                  Text(f.name, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: ObsidianUITheme.getPrimaryTextColor(ctx))),
                  const SizedBox(height: 12),
                  ProposalPreview(preview: jsonMap(sample)),
                ]),
              ),
            ),
            child: Text(context.tr('af.sample', 'See an example')),
          ),
      ]),
    );
  }
}
