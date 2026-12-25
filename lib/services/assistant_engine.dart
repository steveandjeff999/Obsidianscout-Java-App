import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show Widget;
import 'package:http/http.dart' as http;

import '../widgets/ported_page_kit.dart' show jsonBool, jsonInt, jsonMap, jsonMaps, jsonStr;
import 'api_service.dart';
import 'assistant_engine_host.dart';

/// Messages between the app and the site's /assistant-engine page (js/ai/app-engine.js) carry this version.
const int kEngineBridgeVersion = 1;

const String _id = r'[A-Za-z0-9-]{1,64}';

/// Every request the engine page may ask the app to make. Anything else is refused, so a changed or broken page can't
/// reach accounts, passwords or admin settings with the user's session. Applying a draft isn't here: only the app's
/// own buttons do that.
final Map<String, List<RegExp>> _allowed = {
  'GET': [
    r'/api/(settings|config|qual-config|pit-config|teams|matches|events|scouting|qual-scouting|pit-scouting|event-readiness)',
    r'/api/matches/(projected-rankings|predict)',
    r'/api/scouting/pick-lists',
    r'/api/stats/history',
    r'/api/auth/(me|status)',
    r'/api/agent/(members|automations)',
    r'/api/assignments(/(shifts|pit-groups|device-status))?',
    r'/api/alliance-selection(/picklist)?',
    r'/api/data-validation/disagreements',
    r'/api/match-checklist/(template|event)',
    r'/api/battery-tracker/(inventory|event)',
    r'/api/match-planning/event',
    r'/api/local-ai/(external|manifest)',
  ],
  'POST': [r'/api/agent/turn(/stream)?', r'/api/agent/proposals', '/api/agent/proposals/$_id/withdraw', r'/api/agent/automations', r'/api/local-ai/model-pass'],
  'PUT': ['/api/agent/proposals/$_id'],
}.map((method, paths) => MapEntry(method, [for (final p in paths) RegExp('^$p\$')]));

/// Whether the engine page may make this request: a plain path on this server from the list above.
bool engineRequestAllowed(String method, String path) {
  if (path.length > 2000 || path.contains('#') || path.contains('\\')) return false;
  final q = path.indexOf('?');
  final bare = q < 0 ? path : path.substring(0, q);
  return _allowed[method.toUpperCase()]?.any((r) => r.hasMatch(bare)) ?? false;
}

/// [text] in pieces a script call carries comfortably, never cutting a character in half.
Iterable<String> engineChunks(String text, [int size = 256 * 1024]) sync* {
  var at = 0;
  while (at < text.length) {
    var end = at + size < text.length ? at + size : text.length;
    if (end < text.length && (text.codeUnitAt(end - 1) & 0xFC00) == 0xD800) end--;
    yield text.substring(at, end);
    at = end;
  }
}

class EngineContext {
  final String eventKey;
  final int teams;
  final int entries;
  final int matches;
  final int loadedAt;
  const EngineContext({this.eventKey = '', this.teams = 0, this.entries = 0, this.matches = 0, this.loadedAt = 0});

  factory EngineContext.fromJson(Map<String, dynamic> j) => EngineContext(
        eventKey: jsonStr(j['eventKey']),
        teams: jsonInt(j['teams']) ?? 0,
        entries: jsonInt(j['entries']) ?? 0,
        matches: jsonInt(j['matches']) ?? 0,
        loadedAt: jsonInt(j['loadedAt']) ?? 0,
      );
}

class EngineSuggestion {
  final String text;
  final Map<String, dynamic>? route;
  const EngineSuggestion(this.text, this.route);
}

class EngineLoaded {
  final EngineContext context;
  final List<EngineSuggestion> suggestions;
  const EngineLoaded(this.context, this.suggestions);
}

class EngineAnswer {
  /// The message to keep in the chat thread, in the site's own shape.
  final Map<String, dynamic> message;
  final EngineContext context;
  const EngineAnswer(this.message, this.context);
}

/// A model the engine page can answer with: one on this device, or the user's own provider.
class EngineModel {
  final String id;
  final String name;
  final String detail;
  final bool external;

  /// supported, slow or unsupported, and why.
  final String status;
  final String reason;
  final int downloadBytes;
  final bool downloaded;
  const EngineModel(
      {required this.id, required this.name, this.detail = '', this.external = false, this.status = 'supported', this.reason = '', this.downloadBytes = 0, this.downloaded = false});

  bool get usable => status != 'unsupported';

  factory EngineModel.fromJson(Map<String, dynamic> j) => EngineModel(
        id: jsonStr(j['id']),
        name: jsonStr(j['name']),
        detail: jsonStr(j['detail']),
        external: jsonBool(j['external']),
        status: jsonStr(j['status']),
        reason: jsonStr(j['reason']),
        downloadBytes: jsonInt(j['downloadBytes']) ?? 0,
        downloaded: jsonBool(j['downloaded']),
      );
}

class EngineModels {
  final List<EngineModel> models;
  final String? selected;
  const EngineModels(this.models, this.selected);

  factory EngineModels.fromJson(Map<String, dynamic> j) =>
      EngineModels([for (final m in jsonMaps(j['models'])) EngineModel.fromJson(m)], j['selected'] as String?);

  /// The model the next question goes to.
  EngineModel? get active => models.where((m) => m.id == selected).firstOrNull;
  bool get anyUsable => models.any((m) => m.usable);
}

class EngineProgress {
  final String name;
  final double ratio;
  final int loaded;
  final int total;
  const EngineProgress(this.name, {this.ratio = 0, this.loaded = 0, this.total = 0});

  factory EngineProgress.fromJson(Map<String, dynamic> j) =>
      EngineProgress(jsonStr(j['name']), ratio: (j['ratio'] as num?)?.toDouble() ?? 0, loaded: jsonInt(j['loaded']) ?? 0, total: jsonInt(j['total']) ?? 0);
}

class EngineQuestion {
  final String askId;
  final String question;
  final List<String> options;
  const EngineQuestion(this.askId, this.question, this.options);
}

class EngineException implements Exception {
  final String message;

  /// The user stopped it.
  final bool aborted;

  /// The page itself is gone or wouldn't load, so asking again needs a restart.
  final bool engineDown;
  const EngineException(this.message, {this.aborted = false, this.engineDown = false});
  @override
  String toString() => message;
}

class _Call {
  final Completer<Map<String, dynamic>> done = Completer();
  final void Function(Map<String, dynamic> event)? onEvent;
  final void Function(EngineQuestion question)? onQuestion;
  _Call({this.onEvent, this.onQuestion});
}

/// Runs the site's assistant tools in a hidden web view and makes the page's requests with this user's session.
class AssistantEngine {
  final ApiService api;
  final AssistantEngineHost Function() _createHost;
  final http.Client Function() _createClient;
  final Duration startTimeout;

  AssistantEngine(this.api,
      {AssistantEngineHost Function()? host, http.Client Function()? client, this.startTimeout = const Duration(seconds: 30)})
      : _createHost = host ?? AssistantEngineHost.create,
        _createClient = client ?? http.Client.new;

  /// The web view to keep in the widget tree while the engine runs (null where it runs without one).
  final ValueNotifier<Widget?> view = ValueNotifier<Widget?>(null);

  /// Does what the page-control tools ask for on the app's screens. Without one those tools aren't offered.
  Future<Object?> Function(String op, Map<String, dynamic> args)? onScreen;

  /// The engine ended, so nothing may keep acting for it.
  VoidCallback? onStopped;

  /// Tells the page whether the user has allowed control of the app's screens.
  void setScreenActive(bool active) => _send({'type': 'ui_active', 'active': active});

  AssistantEngineHost? _host;

  Future<void>? _starting;
  Completer<void>? _ready;
  String _scope = '';
  int _seq = 0;
  final Map<String, _Call> _calls = {};
  final Map<String, http.Client> _requests = {};
  Future<void> _sending = Future.value();

  /// The server and account the loaded page works for.
  String get _currentScope => '${api.currentServerUrl}|${api.currentAccountId}';

  bool get running => _host != null && _scope == _currentScope;

  Future<void> start() async {
    if (_host != null && _scope != _currentScope) await stop('The account changed.');
    return _starting ??= _start().whenComplete(() => _starting = null);
  }

  Future<void> _start() async {
    if (_host != null) return;
    final h = _createHost();
    final ready = Completer<void>()..future.ignore();
    _ready = ready;
    _scope = _currentScope;
    final base = Uri.parse(api.currentServerUrl);
    final page = base.replace(path: '${base.path.replaceAll(RegExp(r'/$'), '')}/assistant-engine');
    try {
      _host = h;
      await h.start(page, (m) => _receive(h, m), (reason) => _failed(h, reason));
      if (identical(_host, h)) view.value = h.view;
      await ready.future.timeout(startTimeout);
    } catch (e) {
      final message = e is EngineException ? e.message : 'The assistant could not start ($e).';
      await stop(message);
      throw EngineException(message, engineDown: true);
    }
  }

  void _failed(AssistantEngineHost h, String reason) {
    if (identical(_host, h)) unawaited(stop('The assistant stopped: $reason'));
  }

  /// Ends the page and everything it was doing.
  Future<void> stop([String reason = 'Stopped.']) async {
    final h = _host;
    _host = null;
    view.value = null;
    onStopped?.call();
    for (final c in _requests.values.toList()) {
      c.close();
    }
    _requests.clear();
    final error = EngineException(reason, engineDown: true);
    final ready = _ready;
    _ready = null;
    if (ready != null && !ready.isCompleted) ready.completeError(error);
    final calls = _calls.values.toList();
    _calls.clear();
    for (final c in calls) {
      if (!c.done.isCompleted) c.done.completeError(error);
    }
    await h?.dispose();
  }

  /// Loads one event's data for the tools to work on.
  Future<EngineLoaded> load({String? eventKey, bool force = false, required String lang, required List<Map<String, dynamic>> kinds, String? threadId}) async {
    await start();
    final me = await api.requestJson('GET', '/api/auth/me', cacheKey: null);
    if (!me.success) throw EngineException(me.message ?? 'Could not reach the server.');
    final res = await _call({
      'type': 'load',
      'eventKey': eventKey,
      'force': force,
      'lang': lang,
      'me': me.data,
      'kinds': kinds,
      'agentMode': true,
      'threadId': threadId,
    }, _Call());
    return EngineLoaded(EngineContext.fromJson(jsonMap(res['context'])), [
      for (final s in jsonMaps(res['suggestions'])) EngineSuggestion(jsonStr(s['text']), s['route'] is Map ? jsonMap(s['route']) : null),
    ]);
  }

  /// The models this device can answer with. Starts the page if needed, but no download.
  Future<EngineModels> models({required String lang}) async {
    await start();
    return EngineModels.fromJson(await _call({'type': 'models', 'lang': lang}, _Call()));
  }

  /// Switches to a model, downloading it first if it isn't on this device: ask the user before calling this. Ending
  /// the engine with [stop] cancels it; the parts already downloaded are kept.
  Future<EngineModels> useModel(String id, {required void Function(EngineProgress progress) onProgress}) async {
    await start();
    return EngineModels.fromJson(await _call({'type': 'use', 'model': id}, _Call(onEvent: (e) {
      if (e['type'] == 'progress') onProgress(EngineProgress.fromJson(e));
    })));
  }

  Future<EngineModels> removeModel(String id) async {
    await start();
    return EngineModels.fromJson(await _call({'type': 'remove', 'model': id}, _Call()));
  }

  /// Asks one question. [onCall] gets the id for [abort].
  Future<EngineAnswer> ask({
    required String question,
    required List<Map<String, dynamic>> history,
    Map<String, dynamic>? route,
    Map<String, dynamic>? revise,
    bool noTools = false,
    String? threadId,
    void Function(String callId)? onCall,
    required void Function(Map<String, dynamic> event) onEvent,
    required void Function(EngineQuestion question) onQuestion,
  }) async {
    final res = await _call({
      'type': 'ask',
      'question': question,
      'history': history,
      'route': route,
      'revise': revise,
      'noTools': noTools,
      'threadId': threadId,
      'screens': onScreen != null,
    }, _Call(onEvent: onEvent, onQuestion: onQuestion), onCall: onCall);
    return EngineAnswer(jsonMap(res['message']), EngineContext.fromJson(jsonMap(res['context'])));
  }

  void abort(String callId) => _send({'type': 'stop', 'callId': callId});

  void reply(String askId, String? answer) =>
      _send({'type': 'reply', 'askId': askId, if (answer == null) 'cancelled': true else 'answer': answer});

  Future<Map<String, dynamic>> _call(Map<String, dynamic> message, _Call call, {void Function(String callId)? onCall}) {
    if (!running) return Future.error(const EngineException('The assistant is not running.', engineDown: true));
    final id = 'c${++_seq}';
    _calls[id] = call;
    onCall?.call(id);
    _send({...message, 'callId': id});
    return call.done.future;
  }

  void _send(Map<String, dynamic> message) {
    final h = _host;
    if (h == null) return;
    // Encoded twice: the page parses the string, so nothing in the data can be read as script.
    final script = 'window.ObsidianEngine&&window.ObsidianEngine.receive(${jsonEncode(jsonEncode({'v': kEngineBridgeVersion, ...message}))});';
    _sending = _sending.then((_) async {
      if (identical(_host, h)) await h.runScript(script);
    }).catchError((Object e) => debugPrint('Assistant engine script failed: $e'));
  }

  void _receive(AssistantEngineHost h, Map<String, dynamic> m) {
    if (!identical(_host, h) || m['v'] != kEngineBridgeVersion) return;
    if (_scope != _currentScope) {
      unawaited(stop('The account changed.'));
      return;
    }
    final call = _calls[jsonStr(m['callId'])];
    switch (m['type']) {
      case 'ready':
        if (!(_ready?.isCompleted ?? true)) _ready!.complete();
      case 'http':
        unawaited(_http(jsonStr(m['id']), jsonStr(m['method']), jsonStr(m['path']), m['body'] as String?));
      case 'abort':
        _requests.remove(jsonStr(m['id']))?.close();
      case 'event':
        call?.onEvent?.call(jsonMap(m['event']));
      case 'ask':
        call?.onQuestion?.call(EngineQuestion(jsonStr(m['askId']), jsonStr(m['question']), [
          for (final o in (m['options'] is List ? m['options'] as List : const [])) '$o',
        ]));
      case 'ui':
        unawaited(_screen(h, jsonStr(m['uiId']), jsonStr(m['op']), jsonMap(m['args'])));
      case 'loaded' || 'answer' || 'models':
        _calls.remove(m['callId']);
        if (call != null && !call.done.isCompleted) call.done.complete(m);
      case 'failed':
        _calls.remove(m['callId']);
        if (call != null && !call.done.isCompleted) {
          call.done.completeError(EngineException(jsonStr(m['message']), aborted: jsonBool(m['aborted'])));
        }
    }
  }

  Future<void> _screen(AssistantEngineHost h, String id, String op, Map<String, dynamic> args) async {
    Map<String, dynamic> reply;
    try {
      final run = onScreen;
      if (run == null) throw 'This app cannot be controlled.';
      reply = {'result': await run(op, args)};
    } catch (e) {
      reply = {'error': '$e'};
    }
    if (identical(_host, h)) _send({'type': 'ui_result', 'uiId': id, ...reply});
  }

  Future<void> _http(String id, String method, String path, String? body) async {
    if (!engineRequestAllowed(method, path)) {
      debugPrint('Assistant engine request refused: $method ${path.split('?').first}');
      _send({'type': 'fail', 'id': id, 'message': 'The app does not allow this request.'});
      return;
    }
    final client = _createClient();
    _requests[id] = client;
    try {
      final request = http.Request(method.toUpperCase(), Uri.parse('${api.currentServerUrl}$path'))
        ..headers.addAll({...api.webSocketHeaders, 'Content-Type': 'application/json'})
        ..followRedirects = false;
      if (body != null) request.body = body;
      final response = await client.send(request);
      if (!_requests.containsKey(id)) return;
      final contentType = response.headers['content-type'] ?? 'application/json';
      _send({'type': 'head', 'id': id, 'status': response.statusCode, 'contentType': contentType});
      await for (final text in response.stream.transform(utf8.decoder)) {
        if (!_requests.containsKey(id)) return;
        for (final part in engineChunks(text)) {
          _send({'type': 'chunk', 'id': id, 'text': part});
        }
      }
      _send({'type': 'end', 'id': id});
    } catch (e) {
      if (_requests.containsKey(id)) _send({'type': 'fail', 'id': id, 'message': 'Could not reach the server.'});
    } finally {
      _requests.remove(id);
      client.close();
    }
  }

  void dispose() {
    unawaited(stop());
  }
}
