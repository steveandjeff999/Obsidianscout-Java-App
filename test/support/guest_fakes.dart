import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:obsidianscout_app/services/guest_service.dart';

const guestToken = 'abcdefghijklmnopqrstuvwxyz0123456789ABCDEFG';

class MemoryGuestStorage extends GuestStorage {
  String? link;
  final Map<String, String> values = {};

  @override
  Future<String?> readLink() async => link;
  @override
  Future<void> writeLink(String value) async => link = value;
  @override
  Future<void> deleteLink() async => link = null;
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async => values[key] = value;
  @override
  Future<void> delete(String key) async => values.remove(key);
  @override
  Future<void> deleteAll() async => values.clear();
}

/// `/api/guest/...` as the server answers it.
class FakeGuestServer {
  String? pin;
  bool qrOnly = false;
  bool offline = false;
  List<String> forms = ['match', 'pit', 'qual'];
  List<String> pages = [];

  /// Status and error code for every upload.
  (int, String)? refuse;
  int? refuseTeam;

  /// Given for every upload in place of the server's answer.
  http.Response? answer;

  final List<http.Request> requests = [];
  final List<(String, String, Map<String, dynamic>)> saved = [];
  int _session = 0;
  bool _ended = true;

  void endSessions() => _ended = true;

  /// The link expired, so it can't be opened again either.
  bool gone = false;

  Map<String, dynamic> get info => {
        'linkId': 'link-1',
        'title': 'Saturday volunteers',
        'teamNumber': 5454,
        'program': 'FRC',
        'role': 'SCOUT',
        'forms': forms,
        'pages': pages,
        'qrOnly': qrOnly,
        'expiresAt': '2030-01-01T00:00:00Z',
      };

  static const _fields = [
    {'id': 'auto_pieces', 'label': 'Auto pieces', 'type': 'counter', 'phase': 'auto', 'guestAllowed': true},
    {'id': 'climbed', 'label': 'Climbed', 'type': 'boolean', 'phase': 'endgame', 'guestAllowed': true},
    {'id': 'notes', 'label': 'Notes', 'type': 'textarea', 'phase': 'postmatch', 'guestAllowed': false},
    {'id': 'photo', 'label': 'Photo', 'type': 'image', 'phase': 'postmatch'},
  ];

  dynamic _read(String path) => switch (path) {
        'info' => info,
        'config' || 'pit-config' || 'qual-config' => {'title': 'Form', 'fields': _fields},
        'settings' => {'settings': {'eventKey': '2026test'}},
        'teams' => [
            for (final n in [1, 2, 3, 4, 5, 6, 7])
              {'eventKey': '2026test', 'teamKey': 'frc$n', 'teamNumber': n, 'nickname': 'Robots $n'},
          ],
        'matches' => [
            {
              'matchKey': '2026test_qm1',
              'eventKey': '2026test',
              'compLevel': 'qm',
              'matchNumber': 1,
              'redTeams': ['frc1', 'frc2', 'frc3'],
              'blueTeams': ['frc4', 'frc5', 'frc6'],
            },
          ],
        _ => null,
      };

  static http.Response _json(Object body, [int status = 200]) =>
      http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json; charset=utf-8'});

  static http.Response _error(int status, String code) => _json({'error': 'Refused: $code', 'errorCode': code}, status);

  Future<http.Response> handle(http.Request request) async {
    if (offline) throw http.ClientException('offline');
    requests.add(request);
    final path = request.url.path.replaceFirst('/api/guest/', '');
    if (path == 'open') {
      if (gone) return _error(403, 'GUEST_LINK_GONE');
      final body = jsonDecode(request.body) as Map;
      if (pin != null && body['pin'] == null) return _json({'requiresPin': true});
      if (pin != null && body['pin'] != pin) return _error(403, 'GUEST_PIN_WRONG');
      _ended = false;
      return _json({'requiresPin': false, 'session': 'session-${++_session}', 'info': info});
    }
    if (_ended || request.headers['Authorization'] != 'Guest session-$_session') return _error(401, 'GUEST_SESSION_ENDED');
    if (request.method == 'GET') {
      final reply = _read(path);
      return reply == null ? _error(404, 'NOT_FOUND') : _json(reply);
    }
    if (answer != null) return answer!;
    if (refuse != null) return _error(refuse!.$1, refuse!.$2);
    final body = jsonDecode(request.body) as Map<String, dynamic>;
    final data = Map<String, dynamic>.from(body['data'] as Map);
    if (refuseTeam == data['targetTeamNumber']) return _error(400, 'BAD_ENTRY');
    if (!saved.any((s) => s.$2 == body['clientId'])) saved.add((path, body['clientId'] as String, data));
    return _json({'id': 'entry-${saved.length}'});
  }
}
