import 'dart:async';

import '../services/api_service.dart';
import '../widgets/ported_page_kit.dart';

/// Export my data (#87). The server makes the zip in the background and sends a notification when it's ready
/// (app push with `type: user_export`, plus a socket message to open apps). Events from either arrive on [events];
/// [MainShell] shows a "Download" snackbar for them, and opens the download straight away when the user tapped
/// the push notification.
class UserExportService {
  UserExportService._();

  static final StreamController<Map<String, dynamic>> _events = StreamController<Map<String, dynamic>>.broadcast();
  static Map<String, dynamic>? _pendingEvent;

  /// `{status: ready|failed, jobId, subjectId, title?, body?, opened?: true when the user tapped the notification}`.
  static Stream<Map<String, dynamic>> get events => _events.stream;

  static void emit(Map<String, dynamic> event) {
    if (!_events.isClosed) _events.add(event);
  }

  /// Stores a cold-start export tap until [MainShell] subscribes, or emits immediately if already listening.
  static void queuePending(Map<String, dynamic> event) {
    if (_events.hasListener) {
      emit(event);
    } else {
      _pendingEvent = event;
    }
  }

  static Map<String, dynamic>? takePendingEvent() {
    final e = _pendingEvent;
    _pendingEvent = null;
    return e;
  }

  static String _base(String? targetUserId) =>
      targetUserId == null ? '/api/user/export' : '/api/admin/users/$targetUserId/export';

  /// Starts an export of your own data, or of [targetUserId]'s as an admin. Returns the status, or throws its error.
  static Future<Map<String, dynamic>> start(ApiService api, {String? targetUserId}) async {
    final res = await api.requestJson('POST', _base(targetUserId));
    if (!res.success) throw Exception(res.message ?? 'Could not export the data');
    return jsonMap(res.data);
  }

  static Future<Map<String, dynamic>?> status(ApiService api, {String? targetUserId}) async {
    final res = await api.requestJson('GET', '${_base(targetUserId)}/status');
    return res.success ? jsonMap(res.data) : null;
  }

  static bool isRunning(Map<String, dynamic>? s) => s != null && (s['status'] == 'running' || s['status'] == 'queued');

  static String downloadPath(String jobId) => '/api/user/export/$jobId/download';

  static String formatSize(int? bytes) {
    final b = bytes ?? 0;
    if (b >= 1048576) return '${(b / 1048576).toStringAsFixed(1)} MB';
    if (b >= 1024) return '${(b / 1024).round()} KB';
    return '$b B';
  }
}
