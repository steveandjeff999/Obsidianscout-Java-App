import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// A guest link as shared by a team: `https://<host>/guest#<token>`.
class GuestLinkAddress {
  final String serverUrl;
  final String token;

  const GuestLinkAddress(this.serverUrl, this.token);

  String get host => Uri.parse(serverUrl).authority;

  /// The same link for a browser, starting at [page].
  Uri browserUri(String page) => Uri.parse('$serverUrl/guest?page=$page#$token');

  /// Null when [text] isn't a guest link. The link decides which server is used, so plain HTTP is only accepted
  /// for a server on this device or the local network.
  static GuestLinkAddress? parse(String text) {
    final uri = Uri.tryParse(text.trim());
    if (uri == null || uri.host.isEmpty || uri.userInfo.isNotEmpty) return null;
    if (uri.scheme != 'https' && !(uri.scheme == 'http' && isLocalHost(uri.host))) return null;
    if (uri.path.replaceAll(RegExp(r'/+$'), '') != '/guest') return null;
    if (!RegExp(r'^[A-Za-z0-9_-]{20,128}$').hasMatch(uri.fragment)) return null;
    return GuestLinkAddress('${uri.scheme}://${uri.authority}', uri.fragment);
  }

  static bool isLocalHost(String host) {
    final name = host.toLowerCase();
    if (name == 'localhost' || name == '::1' || name.endsWith('.local')) return true;
    final parts = name.split('.').map(int.tryParse).toList();
    if (parts.length != 4 || parts.any((p) => p == null || p < 0 || p > 255)) return false;
    final a = parts[0]!, b = parts[1]!;
    return a == 127 || a == 10 || (a == 192 && b == 168) || (a == 172 && b >= 16 && b <= 31);
  }
}

/// What the server says about an opened link.
class GuestInfo {
  final String linkId;
  final String title;
  final int teamNumber;
  final String program;
  final List<String> forms;
  final List<String> pages;
  final bool qrOnly;
  final DateTime? expiresAt;

  const GuestInfo({
    required this.linkId,
    required this.title,
    required this.teamNumber,
    required this.program,
    required this.forms,
    required this.pages,
    required this.qrOnly,
    this.expiresAt,
  });

  factory GuestInfo.fromJson(Map<String, dynamic> json) => GuestInfo(
        linkId: json['linkId']?.toString() ?? '',
        title: json['title']?.toString() ?? '',
        teamNumber: (json['teamNumber'] as num?)?.toInt() ?? 0,
        program: json['program']?.toString() ?? 'FRC',
        forms: (json['forms'] as List? ?? const []).map((e) => e.toString()).toList(),
        pages: (json['pages'] as List? ?? const []).map((e) => e.toString()).toList(),
        qrOnly: json['qrOnly'] == true,
        expiresAt: DateTime.tryParse(json['expiresAt']?.toString() ?? ''),
      );

  Map<String, dynamic> toJson() => {
        'linkId': linkId,
        'title': title,
        'teamNumber': teamNumber,
        'program': program,
        'forms': forms,
        'pages': pages,
        'qrOnly': qrOnly,
        'expiresAt': expiresAt?.toIso8601String(),
      };

  String get teamLabel => program == 'FTC' ? 'FTC $teamNumber' : '$teamNumber';
}

/// An entry on this device that the server hasn't confirmed.
class GuestEntry {
  final String id;

  /// `match`, `pit` or `qual`.
  final String form;
  final Map<String, dynamic> data;

  /// Why the server won't take it. It is then kept for its QR code and not sent again.
  final String? problem;

  const GuestEntry({required this.id, required this.form, required this.data, this.problem});

  factory GuestEntry.fromJson(Map<String, dynamic> json) => GuestEntry(
        id: json['id'].toString(),
        form: json['form'].toString(),
        data: Map<String, dynamic>.from(json['data'] as Map),
        problem: json['problem']?.toString(),
      );

  GuestEntry withProblem(String message) => GuestEntry(id: id, form: form, data: data, problem: message);

  Map<String, dynamic> toJson() => {'id': id, 'form': form, 'data': data, if (problem != null) 'problem': problem};
}

enum GuestStatus {
  ok,

  /// The session ended and the link has a PIN: it has to be opened again.
  pinNeeded,

  /// Expired or turned off.
  gone,

  /// Reached its upload limit.
  full,
}

class GuestException implements Exception {
  final String message;
  final String? code;
  final int? status;

  const GuestException(this.message, {this.code, this.status});

  bool get offline => status == null;

  @override
  String toString() => message;
}

/// Where the guest link and its data are kept. The link opens a team's forms, so it goes in secure storage.
class GuestStorage {
  static const _secure = FlutterSecureStorage(
    aOptions: AndroidOptions(),
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock),
  );
  static const _linkKey = 'guest_link';
  static const _prefix = 'guest_link:';

  const GuestStorage();

  Future<String?> readLink() => _secure.read(key: _linkKey);
  Future<void> writeLink(String value) => _secure.write(key: _linkKey, value: value);
  Future<void> deleteLink() => _secure.delete(key: _linkKey);

  Future<String?> read(String key) async => (await SharedPreferences.getInstance()).getString('$_prefix$key');

  Future<void> write(String key, String value) async {
    if (!await (await SharedPreferences.getInstance()).setString('$_prefix$key', value)) {
      throw const GuestException('This device has no space left for the entry.');
    }
  }

  Future<void> delete(String key) async => (await SharedPreferences.getInstance()).remove('$_prefix$key');

  /// Everything of the link: forms, drafts and entries.
  Future<void> deleteAll() async {
    final prefs = await SharedPreferences.getInstance();
    for (final key in prefs.getKeys().where((k) => k.startsWith(_prefix)).toList()) {
      await prefs.remove(key);
    }
  }
}

/// Scouting with a guest link: no account, one link at a time.
///
/// Kept apart from `ApiService` on purpose. It has its own requests, storage and queue, sends no device id or cookie,
/// and only talks to `/api/guest/...` on the link's server, so guest entries can't go up with someone's account or the
/// other way round.
class GuestService extends ChangeNotifier {
  final http.Client _client;
  final GuestStorage _storage;

  GuestService({http.Client? client, GuestStorage storage = const GuestStorage()})
      : _client = client ?? http.Client(),
        _storage = storage;

  static const _timeout = Duration(seconds: 20);
  static const _paths = {'match': 'scouting', 'pit': 'pit-scouting', 'qual': 'qual-scouting'};

  GuestLinkAddress? _address;
  String? _session;
  GuestInfo? _info;
  GuestStatus _status = GuestStatus.ok;
  List<GuestEntry> _entries = [];
  Future<void>? _sending;

  GuestLinkAddress? get address => _address;
  GuestInfo? get info => _info;
  GuestStatus get status => _status;
  bool get isOpen => _address != null && _info != null;
  bool get isSending => _sending != null;
  List<GuestEntry> get entries => List.unmodifiable(_entries);

  /// Entries the server may still take.
  bool get hasWaiting => _entries.any((e) => e.problem == null);

  /// The link opened earlier on this device, if any.
  Future<bool> restore() async {
    try {
      final saved = await _storage.readLink();
      if (saved == null) return false;
      final json = jsonDecode(saved) as Map<String, dynamic>;
      _address = GuestLinkAddress(json['serverUrl'] as String, json['token'] as String);
      _session = json['session'] as String?;
      _info = GuestInfo.fromJson(Map<String, dynamic>.from(json['info'] as Map));
      final queue = await _storage.read('queue');
      _entries = [
        for (final item in (queue == null ? const [] : jsonDecode(queue) as List))
          GuestEntry.fromJson(Map<String, dynamic>.from(item as Map)),
      ];
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('[Guest] Could not read the saved link: ${e.runtimeType}');
      return false;
    }
  }

  /// Opens [address]. False when it needs a PIN that wasn't given; throws [GuestException] when it can't be opened.
  Future<bool> open(GuestLinkAddress address, {String? pin}) async {
    final reply = await _send('POST', address.serverUrl, 'open', body: {'token': address.token, if (pin != null) 'pin': pin});
    if (reply is! Map) throw const GuestException("This server doesn't support guest links.", status: 404);
    if (reply['requiresPin'] == true) return false;
    final info = GuestInfo.fromJson(Map<String, dynamic>.from(reply['info'] as Map));
    if (_info != null && _info!.linkId != info.linkId) await _forget();
    _address = address;
    _session = reply['session']?.toString();
    _info = info;
    _status = GuestStatus.ok;
    await _saveLink();
    notifyListeners();
    unawaited(sendWaiting());
    return true;
  }

  Future<void> _saveLink() => _storage.writeLink(jsonEncode({
        'serverUrl': _address!.serverUrl,
        'token': _address!.token,
        'session': _session,
        'info': _info!.toJson(),
      }));

  /// Leaves the link and deletes everything of it from this device, unsent entries included.
  Future<void> exit() async {
    await _sending;
    await _forget();
    notifyListeners();
  }

  Future<void> _forget() async {
    await _storage.deleteLink();
    await _storage.deleteAll();
    _address = null;
    _session = null;
    _info = null;
    _entries = [];
    _status = GuestStatus.ok;
  }

  /// Reads the link's current settings. The saved ones stay when the server can't be reached.
  Future<void> refreshInfo() async {
    try {
      final reply = await _authed('GET', 'info');
      _info = GuestInfo.fromJson(Map<String, dynamic>.from(reply as Map));
      if (_status == GuestStatus.gone || _status == GuestStatus.pinNeeded) _status = GuestStatus.ok;
      await _saveLink();
      notifyListeners();
    } on GuestException catch (_) {
      // The status shows why.
    }
  }

  /// A read the forms need (`config`, `teams`, ...). Falls back to this device's copy without a connection, and also
  /// when the link has ended, so entries that are waiting can still be shown.
  Future<dynamic> load(String path) async {
    final key = 'copy:$path';
    try {
      final reply = await _authed('GET', path);
      unawaited(_storage.write(key, jsonEncode(reply)).catchError((Object _) {}));
      return reply;
    } on GuestException catch (_) {
      final saved = await _storage.read(key);
      if (saved == null) rethrow;
      return jsonDecode(saved);
    }
  }

  Future<Map<String, dynamic>?> readDraft(String form) async {
    final saved = await _storage.read('draft:$form');
    return saved == null ? null : Map<String, dynamic>.from(jsonDecode(saved) as Map);
  }

  Future<void> writeDraft(String form, Map<String, dynamic>? draft) =>
      draft == null ? _storage.delete('draft:$form') : _storage.write('draft:$form', jsonEncode(draft));

  /// Puts entries in the queue first and then tries to send them, so closing the app halfway loses nothing.
  /// True when the server has all of them.
  Future<bool> save(String form, List<Map<String, dynamic>> data) async {
    final added = [for (final item in data) GuestEntry(id: _newId(), form: form, data: item)];
    final before = _entries;
    _entries = [..._entries, ...added];
    try {
      await _saveQueue();
    } catch (_) {
      _entries = before;
      rethrow;
    }
    notifyListeners();
    // One already running may have passed the end of the queue.
    await _sending;
    await sendWaiting();
    final ids = added.map((e) => e.id).toSet();
    return !_entries.any((e) => ids.contains(e.id));
  }

  Future<void> remove(String id) async {
    _entries = _entries.where((e) => e.id != id).toList();
    await _saveQueue();
    notifyListeners();
  }

  Future<void> _saveQueue() => _storage.write('queue', jsonEncode(_entries.map((e) => e.toJson()).toList()));

  /// Sends what is waiting. Never throws: entries stay on the device until the server has them.
  Future<void> sendWaiting() {
    if (!isOpen || _info!.qrOnly || !hasWaiting) return Future.value();
    return _sending ??= _sendAll().whenComplete(() {
      _sending = null;
      notifyListeners();
    });
  }

  Future<void> _sendAll() async {
    for (final entry in _entries.where((e) => e.problem == null).toList()) {
      try {
        await _authed('POST', _paths[entry.form]!, body: {'data': entry.data, 'clientId': entry.id});
        _entries = _entries.where((e) => e.id != entry.id).toList();
        // The link took an entry, so it isn't full or ended any more.
        _status = GuestStatus.ok;
        await _saveQueue();
        notifyListeners();
      } on GuestException catch (e) {
        final status = e.status ?? 0;
        // About this entry only. Anything else (offline, busy, link ended) goes for the rest too.
        if (e.code != 'GUEST_EVENT_CHANGED' && status != 400 && status != 413) return;
        _entries = [for (final item in _entries) item.id == entry.id ? item.withProblem(e.message) : item];
        await _saveQueue();
        notifyListeners();
      }
    }
  }

  /// What a member's scanner needs to recognise a guest's entry and save it in the link's name.
  Map<String, dynamic> markForQr(Map<String, dynamic> payload) {
    final mark = {'guest': true, 'guestLinkId': _info?.linkId};
    return {
      ...payload,
      if (payload['entries'] is List)
        'entries': [for (final e in payload['entries'] as List) {...Map<String, dynamic>.from(e as Map), ...mark}],
      ...mark,
    };
  }

  /// A request with the session. Opens the link again by itself when the session ran out and it has no PIN.
  Future<dynamic> _authed(String method, String path, {Object? body, bool retried = false}) async {
    final address = _address;
    if (address == null) throw const GuestException('No guest link is open.', status: 401);
    try {
      return await _send(method, address.serverUrl, path, body: body, session: _session);
    } on GuestException catch (e) {
      switch (e.code) {
        case 'GUEST_SESSION_ENDED' when !retried:
          final dynamic reply;
          try {
            reply = await _send('POST', address.serverUrl, 'open', body: {'token': address.token});
          } on GuestException catch (e) {
            // A session never outlasts its link, so this is how an expired link shows.
            if (e.code == 'GUEST_LINK_GONE') _setStatus(GuestStatus.gone);
            rethrow;
          }
          if (reply is! Map || reply['requiresPin'] == true) {
            _setStatus(GuestStatus.pinNeeded);
            rethrow;
          }
          _session = reply['session']?.toString();
          _info = GuestInfo.fromJson(Map<String, dynamic>.from(reply['info'] as Map));
          await _saveLink();
          return _authed(method, path, body: body, retried: true);
        case 'GUEST_SESSION_ENDED':
          _setStatus(GuestStatus.pinNeeded);
        case 'GUEST_LINK_GONE':
          _setStatus(GuestStatus.gone);
        case 'GUEST_LINK_FULL':
          _setStatus(GuestStatus.full);
      }
      rethrow;
    }
  }

  void _setStatus(GuestStatus status) {
    if (_status == status) return;
    _status = status;
    notifyListeners();
  }

  Future<dynamic> _send(String method, String serverUrl, String path, {Object? body, String? session}) async {
    final request = http.Request(method, Uri.parse('$serverUrl/api/guest/$path'))
      // A redirect could take the session to another server.
      ..followRedirects = false
      ..headers.addAll({
        'Accept': 'application/json',
        'X-Requested-With': 'XMLHttpRequest',
        'X-Mobile-App': 'true',
        if (session != null) 'Authorization': 'Guest $session',
      });
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    final http.Response response;
    try {
      response = await http.Response.fromStream(await _client.send(request).timeout(_timeout)).timeout(_timeout);
    } catch (_) {
      throw const GuestException("Can't reach the server.");
    }
    dynamic reply;
    try {
      reply = jsonDecode(utf8.decode(response.bodyBytes));
    } catch (_) {
      reply = null;
    }
    if (response.statusCode >= 200 && response.statusCode < 300 && reply != null) return reply;
    final error = reply is Map ? reply : const {};
    throw GuestException(
      error['error']?.toString() ?? "That didn't work. Try again.",
      code: error['errorCode']?.toString(),
      // A page instead of an answer (a venue's sign-in page, a proxy) says nothing about the entry.
      status: response.statusCode < 400 || (reply is! Map && response.statusCode != 404) ? 502 : response.statusCode,
    );
  }

  static final _random = Random.secure();
  static String _newId() => List.generate(32, (_) => _random.nextInt(16).toRadixString(16)).join();
}
