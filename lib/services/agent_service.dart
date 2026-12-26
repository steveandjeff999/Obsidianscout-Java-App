import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../models/agent_models.dart';
import '../models/api_response.dart';
import '../widgets/ported_page_kit.dart' show jsonInt, jsonMap, jsonMaps, jsonStr;
import 'api_service.dart';

/// Which proposal or chat thread a push tap, a chat card or a link asked for. The screen clears it once opened.
class AgentLinks {
  AgentLinks._();
  static final ValueNotifier<String?> proposal = ValueNotifier<String?>(null);
  static final ValueNotifier<String?> thread = ValueNotifier<String?>(null);
}

class ProposalPage {
  final List<AgentProposal> proposals;
  final int pendingReviewCount;
  const ProposalPage(this.proposals, this.pendingReviewCount);
}

/// The assistant's HTTP endpoints: drafts and reviews, automations, AI settings and saved chats.
class AgentService {
  final ApiService api;
  const AgentService(this.api);

  static ApiResponse<T> _map<T>(ApiResponse<dynamic> r, T Function(dynamic data) read) => r.success
      ? ApiResponse.success(read(r.data), statusCode: r.statusCode ?? 200)
      : ApiResponse.error(message: r.message, statusCode: r.statusCode, isOffline: r.isOffline);

  static String _id(String id) => Uri.encodeComponent(id);

  // ------------------------------------------------------------------ proposals

  Future<ApiResponse<List<AgentKind>>> kinds() async =>
      _map(await api.requestJson('GET', '/api/agent/kinds'), (d) => jsonMaps(d).map(AgentKind.fromJson).toList());

  Future<ApiResponse<ProposalPage>> proposals() async => _map(
        await api.requestJson('GET', '/api/agent/proposals', query: const {'limit': '200'}),
        (d) {
          final m = jsonMap(d);
          return ProposalPage(jsonMaps(m['proposals']).map(AgentProposal.new).toList(), jsonInt(m['pendingReviewCount']) ?? 0);
        },
      );

  Future<ApiResponse<AgentProposal>> proposal(String id) async =>
      _map(await api.requestJson('GET', '/api/agent/proposals/${_id(id)}'), (d) => AgentProposal(jsonMap(d)));

  /// [action] is submit, approve, reject or withdraw.
  Future<ApiResponse<AgentProposal>> act(AgentProposal p, String action, {String? note}) async => _map(
        await api.requestJson('POST', '/api/agent/proposals/${_id(p.id)}/$action', body: {
          // The fingerprint says which preview was on screen, so the server refuses if the data moved on since.
          if (action == 'approve') 'fingerprint': p.fingerprint,
          if (action == 'reject') 'note': (note ?? '').trim().isEmpty ? null : note!.trim(),
        }),
        (d) => AgentProposal(jsonMap(d)),
      );

  Future<ApiResponse<AgentProposal>> edit(String id, Map<String, dynamic> payload) async => _map(
      await api.requestJson('PUT', '/api/agent/proposals/${_id(id)}', body: {'payload': payload}), (d) => AgentProposal(jsonMap(d)));

  Future<ApiResponse<List<AgentMember>>> members() async => _map(await api.requestJson('GET', '/api/agent/members'),
      (d) => jsonMaps(d).map((m) => AgentMember(jsonStr(m['id']), jsonStr(m['name']))).toList());

  Future<int> pendingCount() async {
    if (!api.hasFeature(kAgentFeature)) return 0;
    final r = await api.requestJson('GET', '/api/agent/pending-count');
    return r.success ? jsonInt(jsonMap(r.data)['count']) ?? 0 : 0;
  }

  // ------------------------------------------------------------------ automations

  Future<ApiResponse<List<AgentAutomation>>> automations() async =>
      _map(await api.requestJson('GET', '/api/agent/automations'), (d) => jsonMaps(d).map(AgentAutomation.new).toList());

  Future<ApiResponse<List<AgentTrigger>>> triggers() async => _map(
      await api.requestJson('GET', '/api/agent/automations/triggers'), (d) => jsonMaps(d).map(AgentTrigger.fromJson).toList());

  Future<ApiResponse<dynamic>> saveAutomation(String? id, Map<String, dynamic> body) => id == null
      ? api.requestJson('POST', '/api/agent/automations', body: body)
      : api.requestJson('PUT', '/api/agent/automations/${_id(id)}', body: body);

  Future<ApiResponse<dynamic>> deleteAutomation(String id) => api.requestJson('DELETE', '/api/agent/automations/${_id(id)}');

  Future<ApiResponse<dynamic>> toggleAutomation(String id, bool enabled) =>
      api.requestJson('POST', '/api/agent/automations/${_id(id)}/toggle', body: {'enabled': enabled});

  Future<ApiResponse<dynamic>> runAutomation(String id, {bool dryRun = false}) =>
      api.requestJson('POST', '/api/agent/automations/${_id(id)}/${dryRun ? 'dry-run' : 'run'}', body: const {});

  Future<ApiResponse<List<Map<String, dynamic>>>> automationRuns(String id) async =>
      _map(await api.requestJson('GET', '/api/agent/automations/${_id(id)}/runs', query: const {'limit': '25'}), jsonMaps);

  // ------------------------------------------------------------------ AI settings

  Future<ApiResponse<AiExternalConfig>> externalConfig() async =>
      _map(await api.requestJson('GET', '/api/local-ai/external'), (d) => AiExternalConfig.fromJson(jsonMap(d)));

  Future<ApiResponse<AiExternalConfig>> saveExternalConfig(Map<String, dynamic> body) async =>
      _map(await api.requestJson('PUT', '/api/local-ai/external', body: body), (d) => AiExternalConfig.fromJson(jsonMap(d)));

  /// Records whether the user says they are 18 or older, which any external AI key needs.
  Future<ApiResponse<dynamic>> confirmAdult(bool confirmed) =>
      api.requestJson('PUT', '/api/local-ai/external/adult', body: {'confirmed': confirmed});

  Future<ApiResponse<dynamic>> deleteExternalConfig() => api.requestJson('DELETE', '/api/local-ai/external');

  Future<ApiResponse<dynamic>> testExternalConfig(Map<String, dynamic> body) =>
      api.requestJson('POST', '/api/local-ai/external/test', body: body);

  /// A short-lived token for the live voice model; the user's own API key stays on the server.
  Future<ApiResponse<dynamic>> voiceToken() => api.requestJson('POST', '/api/local-ai/external/voice-token', body: const {});

  Future<ApiResponse<AiExternalConfig>> teamSettings() async =>
      _map(await api.requestJson('GET', '/api/agent/team-settings'), (d) => AiExternalConfig.fromJson(jsonMap(d)));

  Future<ApiResponse<AiExternalConfig>> saveTeamSettings(Map<String, dynamic> body) async =>
      _map(await api.requestJson('PUT', '/api/agent/team-settings', body: body), (d) => AiExternalConfig.fromJson(jsonMap(d)));

  // ------------------------------------------------------------------ chats

  Future<ApiResponse<List<AssistantThread>>> threads() async => _map(
      await api.requestJson('GET', '/api/assistant/threads'), (d) => jsonMaps(d).map(AssistantThread.fromJson).toList());

  /// The thread's details and messages.
  Future<ApiResponse<(AssistantThread, List<Map<String, dynamic>>)>> thread(String id) async =>
      _map(await api.requestJson('GET', '/api/assistant/threads/${_id(id)}'), (d) {
        final m = jsonMap(d);
        List<Map<String, dynamic>> messages;
        try {
          messages = jsonMaps(jsonDecode(jsonStr(m['messagesJson'], '[]')));
        } catch (_) {
          messages = [];
        }
        return (AssistantThread.fromJson(m), messages);
      });

  Future<ApiResponse<AssistantThread>> createThread({required String eventKey, required String title}) async => _map(
      await api.requestJson('POST', '/api/assistant/threads',
          body: {'eventKey': eventKey, 'title': title.length > 80 ? title.substring(0, 80) : title, 'messagesJson': '[]'}),
      (d) => AssistantThread.fromJson(jsonMap(d)));

  Future<ApiResponse<AssistantThread>> updateThread(String id, {String? title, List<Map<String, dynamic>>? messages}) async => _map(
      await api.requestJson('PUT', '/api/assistant/threads/${_id(id)}', body: {
        if (title != null) 'title': title,
        if (messages != null) 'messagesJson': jsonEncode(messages),
      }),
      (d) => AssistantThread.fromJson(jsonMap(d)));

  Future<ApiResponse<dynamic>> deleteThread(String id) => api.requestJson('DELETE', '/api/assistant/threads/${_id(id)}');
}
