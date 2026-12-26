import 'package:flutter/material.dart';

import '../widgets/ported_page_kit.dart' show jsonBool, jsonInt, jsonList, jsonMap, jsonMaps, jsonStr;

/// Data of the assistant agent (`/api/agent/...`), read the way the website's agent pages read it.

/// Feature flag that turns on drafting, reviews and automations for a team (config/FeatureFlags.kt on the server).
const String kAgentFeature = 'agent_proposals';

/// Server API level that serves `/assistant-engine`, the page the app's assistant runs its data tools in.
const int kAssistantEngineServerApiLevel = 7;

/// The website names icons after Material Symbols; these are the ones the server and the assistant pages use.
IconData agentIcon(String? name) => _agentIcons[name] ?? Icons.smart_toy_outlined;

const Map<String, IconData> _agentIcons = {
  'assignment_ind': Icons.assignment_ind_outlined,
  'battery_charging_full': Icons.battery_charging_full_rounded,
  'battery_alert': Icons.battery_alert_rounded,
  'campaign': Icons.campaign_outlined,
  'checklist': Icons.checklist_rounded,
  'checklist_rtl': Icons.checklist_rtl_rounded,
  'dashboard_customize': Icons.dashboard_customize_outlined,
  'edit_note': Icons.edit_note_rounded,
  'event': Icons.event_outlined,
  'event_upcoming': Icons.upcoming_outlined,
  'flag': Icons.flag_outlined,
  'format_list_numbered': Icons.format_list_numbered_rounded,
  'forum': Icons.forum_outlined,
  'groups': Icons.groups_outlined,
  'groups_3': Icons.groups_3_outlined,
  'notification_important': Icons.notification_important_outlined,
  'notifications_active': Icons.notifications_active_outlined,
  'rate_review': Icons.rate_review_outlined,
  'rule': Icons.rule_rounded,
  'schedule': Icons.schedule_rounded,
  'send': Icons.send_outlined,
  'share': Icons.share_outlined,
  'strategy': Icons.extension_outlined,
  'verified': Icons.verified_outlined,
  'summarize': Icons.summarize_outlined,
  'monitoring': Icons.insights_rounded,
  'sticky_note_2': Icons.sticky_note_2_outlined,
  'help': Icons.help_outline_rounded,
  'fact_check': Icons.fact_check_outlined,
  'star': Icons.star_outline_rounded,
  'handshake': Icons.handshake_outlined,
  'live_help': Icons.live_help_outlined,
  'alt_route': Icons.alt_route_rounded,
  'troubleshoot': Icons.troubleshoot_rounded,
  'compare': Icons.compare_rounded,
  'photo_camera': Icons.photo_camera_outlined,
  'wb_sunny': Icons.wb_sunny_outlined,
  'history_edu': Icons.history_edu_rounded,
  'sports_score': Icons.sports_score_rounded,
  'description': Icons.description_outlined,
  'person_search': Icons.person_search_outlined,
  'compare_arrows': Icons.compare_arrows_rounded,
  'trending_up': Icons.trending_up_rounded,
  'bar_chart': Icons.bar_chart_rounded,
  'table': Icons.table_chart_outlined,
  'article': Icons.article_outlined,
  'search': Icons.search_rounded,
  'build': Icons.build_outlined,
  'menu_book': Icons.menu_book_rounded,
};

/// Links the server hands out are paths on the site; anything else (another host, a scheme) isn't followed.
String? safeAgentPath(dynamic link) {
  if (link is! String) return null;
  final path = link.trim();
  if (!path.startsWith('/') || path.startsWith('//') || path.contains(r'\')) return null;
  return path;
}

class AgentKind {
  final String id;
  final String label;
  final String description;
  final String icon;
  final String access;
  final List<String> examples;
  final bool canDraft;
  final String group;

  const AgentKind({
    required this.id,
    required this.label,
    this.description = '',
    this.icon = '',
    this.access = '',
    this.examples = const [],
    this.canDraft = false,
    this.group = '',
  });

  factory AgentKind.fromJson(Map<String, dynamic> j) => AgentKind(
        id: jsonStr(j['id']),
        label: jsonStr(j['label']),
        description: jsonStr(j['description']),
        icon: jsonStr(j['icon']),
        access: jsonStr(j['access']),
        examples: jsonList(j['examples']).map((e) => '$e').toList(),
        canDraft: jsonBool(j['canDraft']),
        group: jsonStr(j['group']),
      );
}

class AgentHistoryEntry {
  final String action;
  final String actorName;
  final String detail;
  final dynamic at;
  const AgentHistoryEntry(this.action, this.actorName, this.detail, this.at);
}

/// One change the assistant drafted (AgentProposalDto).
class AgentProposal {
  final Map<String, dynamic> json;

  const AgentProposal(this.json);

  static AgentProposal? tryParse(dynamic v) {
    final m = jsonMap(v);
    return jsonStr(m['id']).isEmpty ? null : AgentProposal(m);
  }

  String get id => jsonStr(json['id']);
  String get kind => jsonStr(json['kind']);
  String get kindLabel => jsonStr(json['kindLabel'], kind);
  String get icon => jsonStr(json['icon']);
  String get title => jsonStr(json['title']);
  String get rationale => jsonStr(json['rationale']);
  String get status => jsonStr(json['status']);
  String get eventKey => jsonStr(json['eventKey']);
  String get createdBy => jsonStr(json['createdBy']);
  String get createdByName => jsonStr(json['createdByName']);
  String get threadId => jsonStr(json['threadId']);
  dynamic get createdAt => json['createdAt'];
  String get reviewedByName => jsonStr(json['reviewedByName']);
  String get reviewNote => jsonStr(json['reviewNote']);
  String get model => jsonStr(json['model']);
  Map<String, dynamic> get payload => jsonMap(json['payload']);
  Map<String, dynamic>? get preview => json['preview'] is Map ? jsonMap(json['preview']) : null;
  String get previewError => jsonStr(json['previewError']);
  String get fingerprint => jsonStr(json['fingerprint']);
  bool get stale => jsonBool(json['stale']);
  bool get mine => jsonBool(json['mine']);
  bool get canReview => jsonBool(json['canReview']);
  bool get canEdit => jsonBool(json['canEdit']);
  Map<String, dynamic> get result => jsonMap(json['result']);
  List<AgentHistoryEntry> get history => jsonMaps(json['history'])
      .map((h) => AgentHistoryEntry(jsonStr(h['action']), jsonStr(h['actorName']), jsonStr(h['detail']), h['at']))
      .toList();

  bool get isOpen => status == 'draft' || status == 'pending';
  bool get isReviewItem => status == 'pending' && canReview;
  bool get isMineOpen => mine && isOpen;
  bool get isHistory => !isOpen;

  /// Where the applied change can be seen, when the server sent a path on its own site.
  String? get resultPath => safeAgentPath(result['link']);

  int get warningCount => jsonMaps(preview?['warnings']).where((w) => w['level'] != 'info').length;

  // What this user may do now. The server checks every one of these again.
  bool get canSubmit => status == 'draft' && mine;
  bool get canApplyOwnDraft => canSubmit && canReview;
  bool get canApprove => status == 'pending' && canReview;
  bool get canReject => isOpen && canReview && !(status == 'draft' && mine);
  bool get canWithdraw => isOpen && mine;
  bool get canRevise => const {'draft', 'pending', 'rejected', 'failed', 'expired'}.contains(status);
}

class AgentMember {
  final String id;
  final String name;
  const AgentMember(this.id, this.name);
}

class AiProvider {
  final String id;
  final String label;
  final String defaultModel;
  final String baseUrl;
  const AiProvider(this.id, this.label, this.defaultModel, this.baseUrl);

  static const List<AiProvider> all = [
    AiProvider('gemini', 'Google Gemini', 'gemini-4-hydrogen', 'https://generativelanguage.googleapis.com/v1beta'),
    AiProvider('openai', 'OpenAI', 'gpt-4o-mini', 'https://api.openai.com/v1'),
    AiProvider('anthropic', 'Anthropic (Claude)', 'claude-sonnet-4-20250514', 'https://api.anthropic.com'),
    AiProvider('openrouter', 'OpenRouter', 'openai/gpt-4o-mini', 'https://openrouter.ai/api/v1'),
    AiProvider('groq', 'Groq', 'llama-3.3-70b-versatile', 'https://api.groq.com/openai/v1'),
    AiProvider('custom', 'Custom (OpenAI-compatible)', '', ''),
  ];

  static AiProvider byId(String id) => all.firstWhere((p) => p.id == id, orElse: () => all.first);
}

/// A saved External API setup. The key itself never leaves the server; [keyHint] is its last characters.
class AiExternalConfig {
  final bool configured;
  final String provider;
  final String providerLabel;
  final String baseUrl;
  final String model;
  final String keyHint;
  final bool automationDigestEnabled;

  /// Whether the signed-in user has confirmed they are 18 or older. Older servers don't ask, so they count as confirmed.
  final bool adultConfirmed;

  const AiExternalConfig({
    this.configured = false,
    this.provider = '',
    this.providerLabel = '',
    this.baseUrl = '',
    this.model = '',
    this.keyHint = '',
    this.automationDigestEnabled = false,
    this.adultConfirmed = true,
  });

  factory AiExternalConfig.fromJson(Map<String, dynamic> j) => AiExternalConfig(
        configured: jsonBool(j['configured']),
        provider: jsonStr(j['provider']),
        providerLabel: jsonStr(j['providerLabel']),
        baseUrl: jsonStr(j['baseUrl']),
        model: jsonStr(j['model']),
        keyHint: jsonStr(j['keyHint']),
        automationDigestEnabled: jsonBool(j['automationDigestEnabled']),
        adultConfirmed: !j.containsKey('adultConfirmed') || jsonBool(j['adultConfirmed']),
      );
}

class AgentTrigger {
  final String id;
  final String group;
  final String label;
  final String description;
  final String icon;
  const AgentTrigger({required this.id, this.group = '', required this.label, this.description = '', this.icon = ''});

  factory AgentTrigger.fromJson(Map<String, dynamic> j) => AgentTrigger(
        id: jsonStr(j['id']),
        group: jsonStr(j['group']),
        label: jsonStr(j['label']),
        description: jsonStr(j['description']),
        icon: jsonStr(j['icon']),
      );
}

class AgentAutomation {
  final Map<String, dynamic> json;
  const AgentAutomation(this.json);

  String get id => jsonStr(json['id']);
  String get name => jsonStr(json['name']);
  String get description => jsonStr(json['description']);
  String get instruction => jsonStr(json['instruction']);
  String get triggerType => jsonStr(json['triggerType'], 'schedule');
  int get intervalMinutes => jsonInt(json['intervalMinutes']) ?? 60;
  int get cooldownMinutes => jsonInt(json['cooldownMinutes']) ?? 2;
  String get filterText => jsonStr(json['filterText']);
  int get leadMinutes => jsonInt(json['leadMinutes']) ?? 15;
  int get maxAutonomousPerHour => jsonInt(json['maxAutonomousPerHour']) ?? 10;
  String get scheduleMode => jsonStr(json['scheduleMode'], 'interval');
  List<String> get scheduleTimesUtc => jsonList(json['scheduleTimesUtc']).map((e) => '$e').toList();
  String get eventTimezone => jsonStr(json['eventTimezone']);
  String get executionMode => jsonStr(json['executionMode'], 'approval');
  bool get autonomous => executionMode == 'autonomous';
  bool get enabled => jsonBool(json['enabled']);
  String get eventKey => jsonStr(json['eventKey']);
  String get createdByName => jsonStr(json['createdByName']);
  bool get canEdit => jsonBool(json['canEdit']);
  String get lastStatus => jsonStr(json['lastStatus']);
  String get lastSummary => jsonStr(json['lastSummary']);
  int get runCount => jsonInt(json['runCount']) ?? 0;
}

class AssistantThread {
  final String id;
  final String eventKey;
  final String title;
  final int messageCount;
  final int updatedAt;
  const AssistantThread({required this.id, this.eventKey = '', this.title = '', this.messageCount = 0, this.updatedAt = 0});

  factory AssistantThread.fromJson(Map<String, dynamic> j) => AssistantThread(
        id: jsonStr(j['id']),
        eventKey: jsonStr(j['eventKey']),
        title: jsonStr(j['title']),
        messageCount: jsonInt(j['messageCount']) ?? 0,
        updatedAt: jsonInt(j['updatedAt']) ?? 0,
      );
}

/// Where tapping an assistant notification leads: one proposal, or the automations page.
class AgentPushTarget {
  final String? proposalId;
  final bool automations;
  const AgentPushTarget({this.proposalId, this.automations = false});
}

/// Reads an assistant push message's data, or null when it is some other kind of notification.
AgentPushTarget? agentPushTarget(Map<String, dynamic> data) {
  switch (data['type']) {
    case 'agent_proposal' || 'agent_proposal_decided':
      final id = Uri.tryParse(jsonStr(data['url']))?.queryParameters['id'];
      return AgentPushTarget(proposalId: id == null || id.isEmpty ? null : id);
    case 'agent_digest':
      return const AgentPushTarget(automations: true);
  }
  return null;
}
