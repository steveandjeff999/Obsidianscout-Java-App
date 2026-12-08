import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/team_match_models.dart';
import 'api_service.dart';
import 'scout_history_service.dart';

/// Match scouting from a paired Wear OS watch (Android only).
///
/// Out: the app writes the match scouting form and the event's upcoming matches for the watch, but only for a
/// signed-in user who may open the Scout page (their role's page permissions); anyone else gets no form, and the
/// watch hides scouting. The native relay (WearRelay.kt) sends it with the rest of the watch summary.
///
/// In: entries filled in on the watch arrive on the phone (WatchScoutInbox.kt) and wait there until the app gives
/// each one to [ApiService.submitMatchScouting], the same path as the phone's own form, which uploads it or keeps
/// it in the outbox until it can. Entries wait (rather than upload) while the user may not scout.
class WatchScoutBridge {
  WatchScoutBridge._();
  static final WatchScoutBridge instance = WatchScoutBridge._();

  static const MethodChannel _channel = MethodChannel('obsidianscout/watch_scout');
  static const String scoutPage = 'scout';

  /// How many upcoming matches the watch can pick from.
  static const int _maxMatches = 40;

  ApiService? _api;
  Timer? _formDebounce;
  Timer? _poll;
  bool _importing = false;
  String? _lastForm;

  static bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> init(ApiService api) async {
    if (!supported || _api != null) return;
    _api = api;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'entriesArrived') unawaited(importEntries());
    });
    api.permissionsNotifier.addListener(publishFormSoon);
    api.dataSyncedNotifier.addListener(publishFormSoon);
    api.settingsNotifier.addListener(publishFormSoon);
    // Entries that arrived while the app was closed, then a slow check in case a notification was missed.
    _poll = Timer.periodic(const Duration(minutes: 1), (_) => unawaited(importEntries()));
    publishFormSoon();
    unawaited(importEntries());
  }

  void dispose() {
    _poll?.cancel();
    _formDebounce?.cancel();
  }

  void publishFormSoon() {
    _formDebounce?.cancel();
    _formDebounce = Timer(const Duration(seconds: 3), () => unawaited(publishForm()));
  }

  static String _teamNumber(String key) => key.replaceFirst(RegExp(r'^(frc|ftc)'), '');

  /// The form JSON for the watch, or null when this user may not scout or there's no form yet.
  @visibleForTesting
  static Map<String, dynamic>? buildForm({
    required bool canScout,
    required String? eventKey,
    required Map<String, dynamic>? config,
    required List<MatchModel> matches,
    required int nowSeconds,
  }) {
    if (!canScout || config == null || eventKey == null || eventKey.isEmpty) return null;
    final fields = (config['fields'] as List? ?? const []).whereType<Map>().toList();
    if (fields.isEmpty) return null;
    final upcoming = matches.where((m) {
      if (m.redScore != null || m.blueScore != null || m.actualTime != null || m.assumedPlayed) return false;
      final t = m.predictedTime ?? m.scheduledTime;
      // Keep a match for 10 minutes after its start: scouts often submit right after it ends.
      return t == null || t + 600 > nowSeconds;
    }).toList()
      ..sort((a, b) => (a.predictedTime ?? a.scheduledTime ?? 1 << 40).compareTo(b.predictedTime ?? b.scheduledTime ?? 1 << 40));
    final list = upcoming.isNotEmpty
        ? upcoming
        : (matches.toList()
          ..sort((a, b) => (a.predictedTime ?? a.scheduledTime ?? a.matchNumber ?? 1 << 40)
              .compareTo(b.predictedTime ?? b.scheduledTime ?? b.matchNumber ?? 1 << 40)));
    return {
      'v': 1,
      'eventKey': eventKey,
      'title': config['title']?.toString() ?? 'Match scouting',
      'fields': fields,
      'matches': [
        for (final m in list.take(_maxMatches))
          {
            'key': m.matchKey,
            'number': m.matchNumber ?? 0,
            'label': m.label,
            'time': m.predictedTime ?? m.scheduledTime ?? 0,
            'red': m.redTeams.map(_teamNumber).toList(),
            'blue': m.blueTeams.map(_teamNumber).toList(),
          },
      ],
    };
  }

  /// Writes (or clears) the watch's form. Cheap when nothing changed.
  Future<void> publishForm() async {
    final api = _api;
    if (api == null) return;
    try {
      final canScout = api.isLoggedIn && api.hasPageAccess(scoutPage);
      Map<String, dynamic>? form;
      if (canScout) {
        final eventKey = await api.getCachedEventKey();
        final config = await api.getCachedMatchConfig();
        final matches = eventKey == null ? const <MatchModel>[] : await api.getCachedMatches(eventKey);
        form = buildForm(
          canScout: canScout,
          eventKey: eventKey,
          config: config?.toJson(),
          matches: matches,
          nowSeconds: DateTime.now().millisecondsSinceEpoch ~/ 1000,
        );
      }
      final json = form == null ? null : jsonEncode(form);
      if (json == _lastForm) return;
      await _channel.invokeMethod('setForm', {'json': json});
      _lastForm = json;
    } catch (e) {
      debugPrint('[WatchScout] Publishing the form failed: $e');
    }
  }

  /// Hands entries from the watch to the normal upload path, then drops them from the phone's inbox.
  Future<void> importEntries() async {
    final api = _api;
    if (api == null || _importing || !api.isLoggedIn || !api.hasPageAccess(scoutPage)) return;
    _importing = true;
    try {
      final raw = await _channel.invokeListMethod<String>('takeEntries') ?? const [];
      final done = <String>[];
      for (final s in raw) {
        final Map<String, dynamic> entry;
        try {
          entry = Map<String, dynamic>.from(jsonDecode(s) as Map);
        } catch (_) {
          continue;
        }
        final id = entry['id']?.toString() ?? '';
        final data = <String, dynamic>{
          'eventKey': entry['eventKey']?.toString() ?? '',
          'matchKey': entry['matchKey']?.toString() ?? '',
          'matchNumber': entry['matchNumber'],
          'targetTeamNumber': entry['targetTeamNumber'],
          ...Map<String, dynamic>.from(entry['data'] as Map? ?? const {}),
        };
        // Uploads now, or keeps it in the outbox until it can (offline, slow link, server busy).
        final response = await api.submitMatchScouting(data);
        unawaited(ScoutHistoryService.addEntry(ScoutHistoryService.buildEntry(
          type: 'match',
          action: response.success ? 'direct_upload' : 'offline_cached',
          status: response.success ? 'synced' : (response.isOffline ? 'pending' : 'failed'),
          payload: data,
          scoutedBy: api.currentAccountUsername,
          scoutedById: api.currentAccountId,
        )));
        if (id.isNotEmpty) done.add(id);
      }
      if (done.isNotEmpty) await _channel.invokeMethod('ackEntries', {'ids': done});
    } catch (e) {
      debugPrint('[WatchScout] Importing watch entries failed: $e');
    } finally {
      _importing = false;
    }
  }
}
