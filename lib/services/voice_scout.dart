import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:record/record.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../models/config_models.dart';
import '../widgets/ported_page_kit.dart' show jsonList, jsonMap, jsonMaps, jsonStr;
import 'agent_service.dart';

/// Fields voice can't fill: headings, notices, photos and timers.
const Set<String> _skipTypes = {
  'section', 'header', 'divider', 'image', 'image_upload', 'photo', 'text', 'static_text', 'label', 'info', 'timer', 'stopwatch', //
};

/// Works out what one spoken update does to a field. Returns the new value, or why it can't be used.
({Object? value, String? error}) voiceFieldValue(ScoutingFieldModel field, Object? current, String raw, {bool add = false}) {
  final type = field.type.toLowerCase();
  final text = raw.trim();
  String? option(String s) {
    final want = s.trim().toLowerCase();
    return field.options.where((o) => o.value.toLowerCase() == want || o.label.toLowerCase() == want).firstOrNull?.value;
  }

  switch (type) {
    case 'checkbox' || 'toggle' || 'boolean':
      return (value: RegExp(r'^(true|yes|on|1)$', caseSensitive: false).hasMatch(text), error: null);
    case 'multiselect' || 'multi-select':
      final chosen = text.split(',').map(option).whereType<String>().toSet().toList();
      return chosen.isEmpty && text.isNotEmpty ? (value: null, error: 'invalid option') : (value: chosen, error: null);
    case 'radio' || 'select' || 'dropdown' || 'choice':
      final o = option(text);
      return o == null ? (value: null, error: 'invalid option') : (value: o, error: null);
    case 'number' || 'counter' || 'stepper' || 'rating' || 'stars' || 'slider' || 'range':
      final n = num.tryParse(text);
      if (n == null || !n.isFinite) return (value: null, error: 'not a number');
      var next = add ? (current is num ? current : num.tryParse('$current') ?? 0) + n : n;
      if (field.min != null && next < field.min!) next = field.min!;
      if (field.max != null && next > field.max!) next = field.max!;
      // The form's controls hold whole numbers.
      return (value: next.round(), error: null);
    default:
      final before = '${current ?? ''}';
      return (value: add && before.isNotEmpty ? '$before $raw' : raw, error: null);
  }
}

class VoiceQuestion {
  final String id;
  final String question;
  final String? fieldId;
  bool done = false;
  VoiceQuestion(this.id, this.question, this.fieldId);
}

/// The form voice scouting fills in.
class VoiceScoutForm {
  final List<ScoutingFieldModel> Function() fields;
  final Object? Function(String fieldId) read;
  final void Function(String fieldId, Object? value) write;
  final bool Function(String phase) switchPhase;
  final List<Map<String, String>> phases;
  const VoiceScoutForm({required this.fields, required this.read, required this.write, required this.switchPhase, required this.phases});
}

enum VoiceScoutState { idle, connecting, listening }

/// Streams the microphone to Gemini Live with a short-lived token from the server, and puts what it hears into the
/// match form. The user's API key never reaches the device. Same prompt, functions and log as the site's voice-scout.js.
class VoiceScout extends ChangeNotifier {
  final AgentService service;
  final VoiceScoutForm form;
  VoiceScout({required this.service, required this.form});

  static const int maxLog = 300;
  static const int maxText = 400;

  VoiceScoutState state = VoiceScoutState.idle;

  /// Why the last session failed, if it did.
  String? error;

  final List<VoiceQuestion> _questions = [];
  List<VoiceQuestion> get openQuestions => _questions.where((q) => !q.done).toList();
  int _questionSeq = 0;

  final List<Map<String, String>> _log = [];

  /// Everything heard and done, saved with the entry.
  List<Map<String, String>> get log => [for (final row in _log) Map.of(row)];
  bool _heardOpen = false;

  int _session = 0;
  AudioRecorder? _recorder;
  StreamSubscription<Uint8List>? _audio;
  WebSocketChannel? _socket;
  bool _disposed = false;

  List<ScoutingFieldModel> get _fields => form.fields().where((f) => f.id.isNotEmpty && !_skipTypes.contains(f.type.toLowerCase())).toList();
  String _label(String id) => form.fields().where((f) => f.id == id).firstOrNull?.label ?? id;

  static String _cut(String s, [int n = maxText]) => s.length > n ? s.substring(0, n) : s;

  void _addLog(String kind, String text) {
    _heardOpen = false;
    if (_log.length < maxLog) _log.add({'t': DateTime.now().toUtc().toIso8601String(), 'kind': kind, 'text': _cut(text)});
  }

  void _addHeard(String chunk) {
    if (_heardOpen && _log.isNotEmpty && _log.last['kind'] == 'heard') {
      _log.last['text'] = _cut('${_log.last['text']}$chunk');
    } else if (_log.length < maxLog) {
      _addLog('heard', chunk);
      _heardOpen = true;
    }
  }

  Map<String, dynamic> _apply(Map<String, dynamic> update, [String prefix = '']) {
    final id = jsonStr(update['field_id']);
    final raw = jsonStr(update['value']);
    final add = jsonStr(update['mode']).toLowerCase() == 'add';
    final field = _fields.where((f) => f.id == id).firstOrNull;
    final result = field == null ? (value: null, error: 'unknown field $id') : voiceFieldValue(field, form.read(id), raw, add: add);
    final ok = result.error == null;
    if (ok) form.write(id, result.value);
    _addLog('action', '$prefix${ok ? '' : 'FAILED '}${_label(id)} ${add ? 'added' : 'set'} $raw${ok ? '' : ' (${result.error})'}');
    return ok ? {'ok': true} : {'ok': false, 'error': result.error};
  }

  /// Carries out one function call from the model and returns the reply for it.
  @visibleForTesting
  Map<String, dynamic> handleCall(String name, Map<String, dynamic> args) {
    List<Map<String, dynamic>> applyAll([String prefix = '']) => [for (final u in jsonMaps(args['updates'])) _apply(u, prefix)];
    switch (name) {
      case 'set_fields':
        final results = applyAll();
        return {'ok': results.every((r) => r['ok'] == true), 'results': results};
      case 'switch_phase':
        final phase = jsonStr(args['phase']).toLowerCase();
        final ok = form.switchPhase(phase);
        _addLog('action', '${ok ? 'Switched to phase' : 'FAILED to switch to phase'} $phase');
        return ok ? {'ok': true} : {'ok': false, 'error': 'unknown phase'};
      case 'ask_question':
        final fieldId = jsonStr(args['field_id']);
        final q = VoiceQuestion('q${++_questionSeq}', _cut(jsonStr(args['question']), 300), fieldId.isEmpty ? null : fieldId);
        if (q.question.isEmpty) return {'ok': false, 'error': 'no question'};
        _questions.add(q);
        _addLog('question', '${q.question}${q.fieldId == null ? '' : ' [${_label(q.fieldId!)}]'}');
        return {'ok': true, 'question_id': q.id};
      case 'resolve_question':
        final q = _questions.where((q) => q.id == args['question_id']).firstOrNull;
        final results = applyAll('Resolved "${q?.question ?? args['question_id']}": ');
        q?.done = true;
        return {'ok': q != null && results.every((r) => r['ok'] == true), 'results': results};
    }
    return {'ok': false, 'error': 'unsupported'};
  }

  /// Answers a queued question by typing. Returns why the answer doesn't fit the field, or null.
  String? answer(VoiceQuestion q, String text) {
    final id = q.fieldId;
    final field = id == null ? null : _fields.where((f) => f.id == id).firstOrNull;
    if (field != null) {
      final result = voiceFieldValue(field, form.read(id!), text);
      if (result.error != null) return result.error;
      form.write(id, result.value);
      _addLog('action', 'Answered (typed) "${q.question}": ${_label(id)} set $text');
    } else {
      _addLog('action', 'Answered (typed) "${q.question}": $text');
    }
    q.done = true;
    notifyListeners();
    return null;
  }

  void dismissQuestion(VoiceQuestion q) {
    _addLog('action', 'Dismissed question "${q.question}"');
    q.done = true;
    notifyListeners();
  }

  /// Clears the log and questions for the next entry. A running session carries on.
  void reset() {
    _log.clear();
    _questions.clear();
    _heardOpen = false;
    notifyListeners();
  }

  /// Remembers the log and questions, and returns what puts them back after [reset], before anything heard since.
  VoidCallback snapshot() {
    final savedLog = log;
    final savedQuestions = List.of(_questions);
    return () {
      _log.insertAll(0, savedLog);
      if (_log.length > maxLog) _log.removeRange(maxLog, _log.length);
      _questions.insertAll(0, savedQuestions);
      notifyListeners();
    };
  }

  @visibleForTesting
  void handleMessage(Map<String, dynamic> msg) {
    final calls = jsonMaps(jsonMap(msg['toolCall'])['functionCalls']);
    if (calls.isNotEmpty) {
      _send({
        'toolResponse': {
          'functionResponses': [
            for (final c in calls) {'id': c['id'], 'name': c['name'], 'response': handleCall(jsonStr(c['name']), jsonMap(c['args']))},
          ],
        },
      });
    }
    final content = jsonMap(msg['serverContent']);
    final heard = jsonStr(jsonMap(content['inputTranscription'])['text']);
    if (heard.isNotEmpty) _addHeard(heard);
    if (content['turnComplete'] == true || content['generationComplete'] == true) _heardOpen = false;
    if (msg['error'] is Map) error = jsonStr(jsonMap(msg['error'])['message'], 'Voice error');
    notifyListeners();
  }

  void _send(Map<String, dynamic> m) => _socket?.sink.add(jsonEncode(m));

  Future<void> start() async {
    if (state != VoiceScoutState.idle) return;
    final mine = ++_session;
    bool current() => mine == _session && !_disposed;
    state = VoiceScoutState.connecting;
    error = null;
    notifyListeners();
    try {
      final recorder = _recorder = AudioRecorder();
      if (!await recorder.hasPermission()) throw const _VoiceError('permission');
      if (!current()) return;
      final res = await service.voiceToken();
      if (!current()) return;
      final token = jsonMap(res.data);
      if (!res.success || jsonStr(token['token']).isEmpty) throw _VoiceError(res.message ?? 'failed');

      final socket = _socket = WebSocketChannel.connect(Uri(
        scheme: 'wss',
        host: 'generativelanguage.googleapis.com',
        path: '/ws/google.ai.generativelanguage.v1alpha.GenerativeService.BidiGenerateContentConstrained',
        queryParameters: {'access_token': jsonStr(token['token'])},
      ));
      await socket.ready.timeout(const Duration(seconds: 20));
      if (!current()) {
        unawaited(socket.sink.close());
        return;
      }
      final ready = Completer<void>()..future.ignore();
      socket.stream.listen(
        (data) {
          if (!current()) return;
          final Object? msg;
          try {
            msg = jsonDecode(data is String ? data : utf8.decode(data as List<int>));
          } catch (_) {
            return;
          }
          if (msg is! Map<String, dynamic>) return;
          if (msg.containsKey('setupComplete')) {
            if (!ready.isCompleted) ready.complete();
          } else {
            handleMessage(msg);
          }
        },
        onError: (_) {
          if (current()) _fail('failed');
        },
        onDone: () {
          if (current()) state == VoiceScoutState.listening ? stop() : _fail('failed');
        },
        cancelOnError: true,
      );
      _send(voiceSetup(jsonStr(token['model']), _fields, form.phases));
      await ready.future.timeout(const Duration(seconds: 20));
      if (!current()) return;

      final audio = await recorder.startStream(const RecordConfig(
          encoder: AudioEncoder.pcm16bits, sampleRate: 16000, numChannels: 1, echoCancel: true, noiseSuppress: true));
      if (!current()) return;
      _audio = audio.listen((bytes) => _send({
            'realtimeInput': {
              'audio': {'data': base64Encode(bytes), 'mimeType': 'audio/pcm;rate=16000'},
            },
          }));
      state = VoiceScoutState.listening;
      _addLog('session', 'Voice session started');
      notifyListeners();
    } catch (e) {
      if (current()) _fail(e is _VoiceError ? e.message : 'failed');
    }
  }

  void _fail(String reason) {
    error = reason;
    stop();
  }

  /// Turns the microphone off and ends the session.
  void stop() {
    _session++;
    if (state == VoiceScoutState.listening) _addLog('session', 'Voice session ended');
    state = VoiceScoutState.idle;
    unawaited(_audio?.cancel());
    _audio = null;
    unawaited(_recorder?.dispose().catchError((_) {}));
    _recorder = null;
    unawaited(_socket?.sink.close());
    _socket = null;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    stop();
    _disposed = true;
    super.dispose();
  }
}

class _VoiceError implements Exception {
  final String message;
  const _VoiceError(this.message);
}

/// The session's first message: what the helper may do and the fields it can fill.
Map<String, dynamic> voiceSetup(String model, List<ScoutingFieldModel> fields, List<Map<String, String>> phases) {
  const string = {'type': 'STRING'};
  Map<String, dynamic> updates() => {
        'type': 'ARRAY',
        'items': {
          'type': 'OBJECT',
          'properties': {
            'field_id': {...string, 'description': 'The id of the field.'},
            'value': {...string, 'description': 'The value as text.'},
            'mode': {...string, 'description': "'set' (default) or 'add' for numeric counters."},
          },
          'required': ['field_id', 'value'],
        },
      };
  Map<String, dynamic> fn(String name, String description, Map<String, dynamic> properties, List<String> required) => {
        'name': name,
        'description': description,
        'parameters': {'type': 'OBJECT', 'properties': properties, 'required': required},
      };
  final described = [
    for (final f in fields)
      {
        'id': f.id,
        'label': f.label,
        'type': f.type,
        if (f.min != null) 'min': f.min,
        if (f.max != null) 'max': f.max,
        if (f.options.isNotEmpty) 'options': [for (final o in f.options) {'value': o.value, 'label': o.label}],
      },
  ];
  return {
    'setup': {
      'model': 'models/$model',
      'generationConfig': {
        'responseModalities': ['AUDIO'],
        'thinkingConfig': {'thinkingLevel': 'low'},
      },
      'systemInstruction': {
        'parts': [
          {
            'text': 'You are a silent data-entry helper for a robotics match scouting form. '
                'The user narrates what they see. Whenever they state a value, call set_fields with the matching field ids. '
                "Use mode 'add' when they say to add or increment a counter (e.g. 'two more cycles'), otherwise 'set'. "
                "For checkboxes use 'true' or 'false'. For choice fields use one of the listed option values. "
                'For multiselect fields pass a comma separated list of option values. '
                "When the user says the match phase changed (e.g. 'now we are in teleop', 'endgame'), call switch_phase with the matching phase id; keep entering values afterwards. "
                'If something they say is genuinely ambiguous or unclear (e.g. an unfamiliar term), do NOT guess: call ask_question with a short question and, if known, the related field_id. The user will answer after the match. Never ask about things you can enter. '
                'If the user later explains a pending question, call resolve_question with its id and the field updates. '
                'Never invent values that were not spoken. Do not speak; after calling a tool reply with at most one word.\n\n'
                'Phases (ids): ${jsonEncode(phases)}\n'
                'Form fields (JSON):\n${jsonEncode(described)}',
          },
        ],
      },
      'tools': [
        {
          'functionDeclarations': [
            fn('switch_phase', 'Switch the scouting form to another match phase.', {'phase': {...string, 'description': 'A phase id.'}}, ['phase']),
            fn('ask_question', 'Queue a clarifying question for the user to answer after the match.', {
              'question': {...string, 'description': 'Short question.'},
              'field_id': {...string, 'description': 'Related field id, if any.'},
            }, ['question']),
            fn('resolve_question', 'Mark a pending question answered and apply the resulting field updates.',
                {'question_id': string, 'updates': updates()}, ['question_id']),
            fn('set_fields', 'Set or increment one or more scouting form fields.', {'updates': updates()}, ['updates']),
          ],
        },
      ],
      'inputAudioTranscription': <String, dynamic>{},
    },
  };
}

/// The rows of a saved entry's voice log, or none.
List<Map<String, dynamic>> voiceLogRows(Map<String, dynamic> data) => jsonList(data['voiceLog']).whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList();
