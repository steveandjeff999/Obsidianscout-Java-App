import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_localizations.dart';
import '../models/agent_models.dart';
import '../services/agent_service.dart';
import '../services/api_service.dart';
import '../services/assistant_engine.dart';
import '../services/assistant_engine_host.dart';
import '../services/live_refresh.dart';
import '../services/screen_control.dart';
import '../shell/shell_screen_registry.dart';
import '../theme/obsidian_tokens.dart';
import '../theme/obsidian_ui_theme.dart';
import '../widgets/agent/assistant_visuals.dart';
import '../widgets/agent/model_picker.dart';
import '../widgets/agent/proposal_card.dart';
import '../widgets/agent/screen_control_panel.dart';
import '../widgets/obsidian_feedback.dart';
import '../widgets/obsidian_glass_card.dart';
import '../widgets/ported_page_kit.dart';
import '../widgets/simple_markdown.dart';
import 'agent_review_screen.dart' show openServerPath, proposalToast;
import 'team_details_screen.dart';

/// Splits the model's reasoning from the answer it is stored in front of.
({String thought, String answer}) splitThought(String content) {
  final m = RegExp(r'^\s*<thought>([\s\S]*?)</thought>\s*').firstMatch(content);
  if (m != null) return (thought: m.group(1)!.trim(), answer: content.substring(m.end).trim());
  final open = RegExp(r'^\s*<thought>').firstMatch(content);
  return open != null ? (thought: content.substring(open.end).trim(), answer: '') : (thought: '', answer: content.trim());
}

/// Whether a question asks for the newest data rather than what is already loaded.
bool asksForRefresh(String question) =>
    RegExp(r'^(?:now\??|check(?:\s+(?:again|now|for it|it))?\??|refresh|reload|recheck|try again|update|did it show up\??|is it there\??)$', caseSensitive: false)
        .hasMatch(question.trim()) ||
    RegExp(r'\b(?:newly submitted|check again|refresh)\b', caseSensitive: false).hasMatch(question);

/// The assistant chat. The model is the user's own API key (called by the server) or one that runs on this device; the
/// tools that read scouting data and draft changes are the website's, run in a hidden web view (see [AssistantEngine]).
class AssistantScreen extends StatefulWidget {
  final ApiService apiService;
  final bool isVisible;
  final bool isBarsVisible;
  final VoidCallback? onOpenReviews;
  final VoidCallback? onOpenFeatures;
  final VoidCallback? onOpenAutomations;
  final VoidCallback? onOpenSettings;

  /// Builds one of the app's pages for the assistant's pane. Without it the assistant can't use the app's screens.
  final Widget Function(int index, AssistantPane pane)? buildPage;

  /// Tests supply their own engine.
  final AssistantEngine? engine;

  const AssistantScreen({
    super.key,
    required this.apiService,
    this.isVisible = true,
    this.isBarsVisible = true,
    this.onOpenReviews,
    this.onOpenFeatures,
    this.onOpenAutomations,
    this.onOpenSettings,
    this.buildPage,
    this.engine,
  });

  @override
  State<AssistantScreen> createState() => _AssistantScreenState();
}

/// The assistant's own place in the page list.
const int kAssistantScreen = 58;

/// Opens the app's pages in the assistant's pane by their website address, with the same access rules as the menus.
class _Navigator implements AppScreenNavigator {
  final _AssistantScreenState state;
  const _Navigator(this.state);

  @override
  String get currentPath => ShellScreenRegistry.pathForIndex(state._pane.index);
  @override
  String get currentTitle => state.mounted ? ShellScreenRegistry.getScreenDisplayName(state.context, state._pane.index) : '';

  @override
  Future<void> open(String path) async {
    final api = state.widget.apiService;
    final index = ShellScreenRegistry.indexForPath(path);
    if (index == null) throw ScreenControlException('The app has no page for $path. It may only exist on the website.');
    if (index == kAssistantScreen) throw const ScreenControlException('This chat cannot be opened in the pane.');
    if (!api.hasPageAccess(ShellScreenRegistry.getPageIdForIndex(index))) throw ScreenControlException('This user does not have access to $path.');
    // A dialog the last page opened would otherwise stay in front.
    ObsidianFeedback.navigatorKey.currentState?.popUntil((route) => route.isFirst);
    final number = int.tryParse(Uri.parse(path).queryParameters['team'] ?? '');
    if (index != 8 || number == null) return state._pane.page(index);
    final team = (await api.fetchTeams(null)).where((t) => t.teamNumber == number).firstOrNull;
    if (team == null) throw ScreenControlException('Team $number is not in the team list for this event.');
    state._pane.scout(index, detail: (_) => TeamDetailsScreen(team: team, apiService: api));
  }
}

enum _Setup { checking, ready, browserOnly, oldServer, off, noKey, failed }

class _AssistantScreenState extends State<AssistantScreen> with LiveRefresh<AssistantScreen> {
  static const Set<String> _dataTopics = {'scouting', 'pit-scouting', 'qual-scouting', 'schedule', 'rankings', 'assignments'};

  late final AgentService _service = AgentService(widget.apiService);
  late final AssistantEngine _engine = widget.engine ?? AssistantEngine(widget.apiService);

  /// Works the app's own pages, in a pane next to the chat, once the user allows it.
  late final ScreenControl? _control = widget.buildPage == null ? null : ScreenControl(_Navigator(this), onActive: _engine.setScreenActive);
  OverlayEntry? _panel;
  final AssistantPane _pane = AssistantPane();
  final GlobalKey _paneKey = GlobalKey();
  final GlobalKey _chatKey = GlobalKey();

  @override
  ApiService get liveApi => widget.apiService;
  @override
  bool get liveVisible => widget.isVisible;
  @override
  Set<String> get liveTopics => const {'assistant-threads', 'agent-proposals', ..._dataTopics};
  @override
  Future<void> liveReload() async {
    _stale = true; // read again before the next question, not on every change
    if (_setup == _Setup.ready && !_busy) await _syncThreads();
  }

  _Setup _setup = _Setup.checking;
  String? _error;
  List<Map<String, dynamic>> _kinds = [];
  EngineLoaded? _loaded;
  bool _loadingData = false;
  EngineModels? _models;
  EngineProgress? _progress;
  bool _cancelled = false;
  String _serverVersion = '';

  /// Frees the graphics memory of an on-device model after the page has been out of sight for a while.
  Timer? _idle;
  static const Duration _idleAfter = Duration(minutes: 10);

  bool _stale = false;
  String _account = '';

  List<AssistantThread> _threads = [];
  String? _threadId;
  int _threadUpdatedAt = 0;
  List<Map<String, dynamic>> _messages = [];

  // The answer being written.
  bool _busy = false;
  String? _callId;
  String _status = '';
  String _thought = '';
  String _partial = '';
  List<Map<String, dynamic>> _steps = [];
  List<Map<String, dynamic>> _display = [];
  EngineQuestion? _question;

  final _input = TextEditingController();
  final _reply = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();

  String get _scope => '${widget.apiService.currentServerUrl}|${widget.apiService.currentAccountId}';

  @override
  void initState() {
    super.initState();
    AgentLinks.thread.addListener(_openLinkedThread);
    if (_control case final control?) {
      _engine.onScreen = control.handle;
      _engine.onStopped = control.dismiss;
      control.addListener(_controlChanged);
      _pane.addListener(_paneChanged);
    }
    if (widget.isVisible) _open();
  }

  @override
  void didUpdateWidget(AssistantScreen old) {
    super.didUpdateWidget(old);
    if (old.isVisible && !widget.isVisible) {
      _idle?.cancel();
      _idle = Timer(_idleAfter, () {
        if (!_busy && _progress == null && _models?.active?.external == false) unawaited(_engine.stop());
      });
    }
    if (widget.isVisible) _idle?.cancel();
    // Nothing runs until the page is first shown, and another account starts from nothing.
    if (!widget.isVisible) return;
    final setupMayHaveChanged = !old.isVisible && _setup != _Setup.ready && _setup != _Setup.checking;
    if (_account != _scope || setupMayHaveChanged) _open();
  }

  @override
  void dispose() {
    AgentLinks.thread.removeListener(_openLinkedThread);
    _idle?.cancel();
    _engine.onScreen = null;
    _engine.onStopped = null;
    _control?.removeListener(_controlChanged);
    _control?.dispose();
    _panel?.remove();
    _panel = null;
    _pane.dispose();
    if (widget.engine == null) _engine.dispose();
    _input.dispose();
    _reply.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    _panel?.markNeedsBuild(); // it can show the same question
  }

  /// A link inside the pane can lead here, where the chat already is.
  void _paneChanged() {
    if (_pane.index == kAssistantScreen) return _pane.page(0);
    if (mounted) setState(() {});
  }

  void _controlChanged() {
    if (!mounted) return;
    final control = _control!;
    if (control.active && _panel == null) {
      final overlay = ObsidianFeedback.navigatorKey.currentState?.overlay ?? Overlay.of(context, rootOverlay: true);
      overlay.insert(_panel = OverlayEntry(
        builder: (context) => ScreenControlOverlay(
          control: control,
          covered: ObsidianFeedback.navigatorKey.currentState?.canPop() ?? false,
          question: _question == null ? null : _questionCard(context, _question!),
          onStop: _stopControl,
        ),
      ));
    } else if (!control.active && _panel != null) {
      _panel!.remove();
      _panel = null;
    }
    if (control.permission != null) _toEnd();
    setState(() {});
  }

  /// Takes the permission back and ends the answer that was using it.
  void _stopControl() {
    _control!.stop();
    _stop();
  }

  String get _loadFailed => context.tr('agent.app.load_failed', 'Could not load this. Check your connection.');

  Future<void> _open() async {
    final scope = _account = _scope;
    _control?.dismiss();
    bool current() => mounted && scope == _scope;
    setState(() {
      _setup = _Setup.checking;
      _error = null;
      _threads = [];
      _threadId = null;
      _threadUpdatedAt = 0;
      _messages = [];
      _loaded = null;
      _models = null;
      _progress = null;
      _question = null;
      _busy = false;
    });
    void finish(_Setup s, [String? error]) {
      if (current()) {
        setState(() {
          _setup = s;
          _error = error;
        });
      }
    }

    if (widget.engine == null && !AssistantEngineHost.supported) return finish(_Setup.browserOnly);
    if (!widget.apiService.localAiEnabled) return finish(_Setup.off);
    // Asked again each time, so an updated server is noticed as soon as the page is reopened.
    final compat = await widget.apiService.checkServerCompatibility(force: true);
    if (!current()) return;
    if (compat != null && compat.serverApiLevel < kAssistantEngineServerApiLevel) {
      _serverVersion = compat.serverVersion;
      return finish(_Setup.oldServer);
    }

    final config = await _service.externalConfig();
    if (!current()) return;
    if (!config.success) return finish(_Setup.failed, config.message ?? _loadFailed);
    if (!config.data!.configured) {
      // Without a key, this device may still run a model of its own.
      final error = await _loadModels();
      if (!current()) return;
      if (!(_models?.anyUsable ?? false)) return finish(_Setup.noKey, error);
    }

    // Without the drafting feature the assistant still answers questions.
    final kinds = await widget.apiService.requestJson('GET', '/api/agent/kinds');
    if (!current()) return;
    _kinds = kinds.success ? jsonMaps(kinds.data) : [];
    finish(_Setup.ready);
    await _syncThreads(openLatest: true);
    if (!current()) return;
    _openLinkedThread();
    await _loadData();
    if (current() && _models == null) await _loadModels();
  }

  // ------------------------------------------------------------------ models

  /// Asks the page which models this device can use. Returns why that failed, or null.
  Future<String?> _loadModels() async {
    final scope = _scope;
    try {
      final models = await _engine.models(lang: Localizations.localeOf(context).languageCode);
      if (mounted && scope == _scope) setState(() => _models = models);
      return null;
    } on EngineException catch (e) {
      return e.message;
    }
  }

  Future<void> _pickModel() async {
    if (_busy || _progress != null) return;
    if (_models == null) {
      final error = await _loadModels();
      if (!mounted) return;
      if (_models == null) return ObsidianFeedback.showError(context, message: error ?? _loadFailed);
    }
    final picked = await showModelPicker(context, _models!);
    if (picked == null || !mounted) return;
    final (action, model) = picked;
    final scope = _scope;
    setState(() {
      _error = null;
      _cancelled = false;
      _progress = EngineProgress(model.name);
    });
    try {
      final models = action == ModelAction.remove
          ? await _engine.removeModel(model.id)
          : await _engine.useModel(model.id, onProgress: (p) {
              if (mounted && scope == _scope) setState(() => _progress = p);
            });
      if (mounted && scope == _scope) setState(() => _models = models);
    } on EngineException catch (e) {
      if (mounted && scope == _scope && !_cancelled) setState(() => _error = e.message);
    } finally {
      if (mounted && scope == _scope) setState(() => _progress = null);
    }
  }

  void _cancelModel() {
    _cancelled = true;
    unawaited(_engine.stop());
  }

  /// Loads the event's data into the engine. Returns whether it is ready.
  Future<bool> _loadData({bool force = false}) async {
    if (_loadingData) return false;
    setState(() {
      _loadingData = true;
      _error = null;
    });
    try {
      final loaded = await _engine.load(
        eventKey: _loaded?.context.eventKey,
        force: force,
        lang: Localizations.localeOf(context).languageCode,
        kinds: _kinds,
        threadId: _threadId,
      );
      if (!mounted) return false;
      setState(() {
        _loaded = loaded;
        _stale = false;
      });
      return true;
    } on EngineException catch (e) {
      if (mounted) setState(() => _error = e.message);
      return false;
    } finally {
      if (mounted) setState(() => _loadingData = false);
    }
  }

  // ------------------------------------------------------------------ threads

  Future<void> _syncThreads({bool openLatest = false}) async {
    final res = await _service.threads();
    if (!mounted || !res.success) return;
    setState(() => _threads = res.data!);
    if (openLatest && _threadId == null && _threads.isNotEmpty) {
      await _openThread(_threads.first.id);
      return;
    }
    final mine = _threads.where((t) => t.id == _threadId).firstOrNull;
    if (mine != null && mine.updatedAt > _threadUpdatedAt && !_busy) {
      await _openThread(mine.id);
    } else {
      await _refreshProposals();
    }
  }

  Future<void> _openThread(String? id) async {
    if (_busy) return;
    if (id == null) {
      setState(() {
        _threadId = null;
        _threadUpdatedAt = 0;
        _messages = [];
      });
      return;
    }
    final res = await _service.thread(id);
    if (!mounted || _busy) return;
    if (!res.success) {
      ObsidianFeedback.showError(context, message: res.message ?? _loadFailed);
      return;
    }
    final (thread, messages) = res.data!;
    setState(() {
      _threadId = thread.id;
      _threadUpdatedAt = thread.updatedAt;
      _messages = messages;
    });
    _toEnd();
    await _refreshProposals();
  }

  void _openLinkedThread() {
    final id = AgentLinks.thread.value;
    if (id == null || _setup != _Setup.ready) return;
    AgentLinks.thread.value = null;
    _openThread(id);
  }

  Future<void> _save() async {
    final id = _threadId;
    if (id == null) return;
    final res = await _service.updateThread(id, messages: _messages.length > 80 ? _messages.sublist(_messages.length - 80) : _messages);
    if (!mounted || _threadId != id) return;
    if (res.success) {
      _threadUpdatedAt = res.data!.updatedAt;
    } else {
      ObsidianFeedback.showWarning(context, message: context.tr('agent.app.chat.not_saved', 'This chat could not be saved.'));
    }
  }

  Future<void> _renameThread() async {
    final current = _threads.where((t) => t.id == _threadId).firstOrNull;
    final title = await promptPortedText(context,
        title: context.tr('ai.threads.rename', 'Rename'), label: context.tr('ai.threads.rename_prompt', 'Thread title:'), initial: current?.title ?? '');
    if (title == null || title.trim().isEmpty || !mounted) return;
    final res = await _service.updateThread(_threadId!, title: title.trim());
    if (mounted && reportResult(context, res, action: context.tr('ai.threads.rename', 'Rename'))) await _syncThreads();
  }

  Future<void> _deleteThread() async {
    final ok = await confirmPortedAction(context,
        title: context.tr('ai.threads.delete', 'Delete'),
        message: context.tr('ai.threads.delete_confirm', 'Delete this chat thread?'),
        confirmLabel: context.tr('ai.threads.delete', 'Delete'),
        destructive: true);
    if (!ok || !mounted) return;
    final res = await _service.deleteThread(_threadId!);
    if (!mounted || !reportResult(context, res, action: context.tr('ai.threads.delete', 'Delete'))) return;
    await _openThread(null);
    await _syncThreads(openLatest: true);
  }

  // ------------------------------------------------------------------ asking

  Future<void> _ask(String question,
      {Map<String, dynamic>? route, Map<String, dynamic>? revise, bool silent = false, bool noTools = false}) async {
    final text = question.trim();
    if (text.isEmpty || _busy || _progress != null) return;
    // Nothing downloads without being asked for, so the question waits in the box.
    if (_models?.active case final m when _models != null && (m == null || (!m.external && !m.downloaded))) {
      if (!silent) unawaited(_pickModel());
      return;
    }
    final scope = _scope;
    if (!silent) _input.clear();
    setState(() {
      _busy = true;
      _error = null;
      _status = '';
      _thought = '';
      _partial = '';
      _steps = [];
      _display = [];
      if (!silent) _messages = [..._messages, {'role': 'user', 'content': text}];
    });
    _toEnd();
    // The question is sent on its own, so the history stops before it.
    final history = silent ? _messages : _messages.sublist(0, _messages.length - 1);
    try {
      if (_loaded == null || _stale || !_engine.running || asksForRefresh(text)) {
        while (_loadingData) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
          if (!mounted) return;
        }
        if (_loaded == null || _stale || !_engine.running || asksForRefresh(text)) {
          if (!await _loadData(force: true)) throw EngineException(_error ?? '');
        }
      }
      if (_threadId == null) {
        final created = await _service.createThread(
            eventKey: _loaded!.context.eventKey, title: text.length > 60 ? '${text.substring(0, 57)}...' : text);
        if (created.success) {
          _threadId = created.data!.id;
          _threadUpdatedAt = created.data!.updatedAt;
        }
      }
      final answer = await _engine.ask(
        question: text,
        history: [for (final m in history) {'role': m['role'], 'content': m['content'], if (m['display'] != null) 'display': m['display']}],
        route: route,
        revise: revise,
        noTools: noTools,
        threadId: _threadId,
        onCall: (id) => _callId = id,
        onEvent: _onEvent,
        onQuestion: (q) {
          if (!mounted) return;
          setState(() => _question = q);
          _toEnd();
        },
      );
      if (!mounted || scope != _scope) return;
      setState(() {
        _messages = [..._messages, answer.message];
        _loaded = EngineLoaded(answer.context, _loaded?.suggestions ?? const []);
      });
      await _save();
      unawaited(_syncThreads());
    } on EngineException catch (e) {
      if (!mounted || scope != _scope) return;
      setState(() {
        if (e.aborted) {
          _messages = [
            ..._messages,
            {'role': 'assistant', 'content': _partial.isEmpty ? context.tr('ai.stopped', 'Stopped.') : _partial, 'display': _display},
          ];
        } else {
          _error = e.message;
          // Keep the question so it can be sent again.
          if (!silent) {
            _messages = _messages.sublist(0, _messages.length - 1);
            if (_input.text.isEmpty) _input.text = text;
          }
        }
      });
    } finally {
      if (mounted && scope == _scope) {
        setState(() {
          _busy = false;
          _callId = null;
          _question = null;
        });
        _control?.cancelWaiting();
        _toEnd();
      }
    }
  }

  void _onEvent(Map<String, dynamic> e) {
    if (!mounted) return;
    setState(() {
      switch (e['type']) {
        case 'status':
          _status = jsonStr(e['text']);
        case 'progress':
          _status = context.trArgs('agent.app.model.preparing', 'Getting {name} ready', {'name': jsonStr(e['name'])});
        case 'thought':
          _thought = jsonStr(e['full']);
        case 'token':
          _partial = splitThought(jsonStr(e['full'])).answer;
        case 'steps':
          _steps = jsonMaps(e['steps']);
        case 'display':
          _display = jsonMaps(e['display']);
        case 'proposal':
          final p = AgentProposal.tryParse(e['proposal']);
          if (p != null) _storeProposal(p);
          final replaced = jsonStr(e['replaces']);
          if (replaced.isNotEmpty) unawaited(_refreshProposals());
      }
    });
    if (e['type'] == 'display') _toEnd();
  }

  void _stop() {
    if (_callId != null) {
      _engine.abort(_callId!);
      _control?.cancelWaiting();
    }
  }

  void _answerQuestion(String? answer) {
    final q = _question;
    if (q == null) return;
    _engine.reply(q.askId, answer);
    _reply.clear();
    setState(() => _question = null);
  }

  // ------------------------------------------------------------------ proposals in the chat

  Iterable<Map<String, dynamic>> get _cards =>
      _messages.expand((m) => jsonList(m['display'])).whereType<Map<String, dynamic>>().where((d) => d['proposal'] != null);

  bool _storeProposal(AgentProposal p) {
    var found = false;
    for (final d in [..._cards, ..._display]) {
      if (d['proposal'] is Map && (d['proposal'] as Map)['id'] == p.id) {
        d['proposal'] = p.json;
        found = true;
      }
    }
    return found;
  }

  /// Open drafts in this chat may have been decided on another device.
  Future<void> _refreshProposals() async {
    final open = {
      for (final d in _cards)
        if (AgentProposal.tryParse(d['proposal']) case final p? when p.isOpen) p.id: p.status,
    };
    AgentProposal? decided;
    for (final entry in open.entries) {
      final res = await _service.proposal(entry.key);
      if (!mounted) return;
      if (!res.success) continue;
      setState(() => _storeProposal(res.data!));
      if (res.data!.status == 'applied' || res.data!.status == 'rejected') decided = res.data;
    }
    if (decided != null) {
      await _save();
      _afterDecision(decided);
    }
  }

  String? _toolOf(String proposalId) => _cards
      .where((d) => d['proposal'] is Map && (d['proposal'] as Map)['id'] == proposalId && jsonStr(d['tool']).isNotEmpty)
      .map((d) => jsonStr(d['tool']))
      .lastOrNull;

  Future<void> _proposalChanged(AgentProposal p) async {
    setState(() => _storeProposal(p));
    proposalToast(context, p.status);
    await _save();
    _afterDecision(p);
  }

  /// Tells the assistant about a decision once, so it can confirm it or draft again.
  void _afterDecision(AgentProposal p) {
    if (_busy || !mounted) return;
    if (p.status == 'applied') {
      final link = p.resultPath;
      _ask(
          '[Proposal applied] The user approved and applied "${p.title}" (${p.kind}).${link == null ? '' : ' Direct link: ${widget.apiService.currentServerUrl}$link.'} '
          'Briefly confirm it is applied, include the clickable link if present, and offer any helpful next step.',
          silent: true,
          noTools: true);
    } else if (p.status == 'rejected' && p.reviewNote.isNotEmpty) {
      _ask('[Proposal rejected] "${p.title}" was rejected with reviewer note: "${p.reviewNote}". Revise and re-draft it.',
          revise: {'proposal': p.json, 'tool': _toolOf(p.id), 'instructions': p.reviewNote}, silent: true);
    } else if (p.status == 'rejected') {
      _ask('[Proposal rejected] The user rejected "${p.title}". Briefly acknowledge it was rejected and ask what they would like to change.',
          silent: true, noTools: true);
    }
  }

  // ------------------------------------------------------------------ view

  void _toEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
    });
  }

  Future<void> _openLink(String href) async {
    final base = widget.apiService.currentServerUrl.replaceAll(RegExp(r'/+$'), '');
    final path = safeAgentPath(href.startsWith('$base/') ? href.substring(base.length) : href);
    if (path != null) {
      final page = Uri.parse(path).path;
      if (page == '/agent-review' && widget.onOpenReviews != null) {
        AgentLinks.proposal.value = Uri.parse(path).queryParameters['id'];
        return widget.onOpenReviews!();
      }
      if (page == '/automations' && widget.onOpenAutomations != null) return widget.onOpenAutomations!();
      if (page == '/assistant-features' && widget.onOpenFeatures != null) return widget.onOpenFeatures!();
      return openServerPath(widget.apiService, path);
    }
    // The answer is written by a model, so an outside address is shown before it opens.
    final uri = Uri.tryParse(href);
    if (uri == null || !(uri.scheme == 'https' || uri.scheme == 'http')) return;
    final ok = await confirmPortedAction(context, title: context.tr('agent.app.chat.open_link', 'Open this link?'), message: href);
    if (ok) await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  String _image(String src) => src.startsWith('/') && !src.startsWith('//') ? '${widget.apiService.currentServerUrl}$src' : '';

  @override
  Widget build(BuildContext context) {
    final muted = ObsidianUITheme.getSecondaryTextColor(context);
    return Stack(fit: StackFit.expand, children: [
      // Kept in the tree, and out of sight and reach, while the engine runs.
      ValueListenableBuilder<Widget?>(
        valueListenable: _engine.view,
        builder: (_, view, __) => view == null
            ? const SizedBox.shrink()
            : Positioned(left: 0, top: 0, width: 1, height: 1, child: ExcludeSemantics(child: ExcludeFocus(child: IgnorePointer(child: Opacity(opacity: 0.01, child: view))))),
      ),
      if (_setup != _Setup.ready)
        _setupPage(context)
      else
        _withPane(context, Column(key: _chatKey, children: [
        if (!_paneUp || _wide(context)) _header(context),
        Expanded(
          child: SelectionArea(
            child: ListView(controller: _scroll, padding: const EdgeInsets.symmetric(vertical: 8), children: [
              if (_messages.isEmpty && !_busy) _empty(context),
              for (final m in _messages)
                if (m['role'] == 'user') _userBubble(context, jsonStr(m['content'])) else _answer(context, m),
              if (_busy) _live(context),
              if (_question != null) _questionCard(context, _question!),
              if (_control?.permission != null) ObsidianGlassCard(child: ScreenPermissionCard(control: _control!)),
              if (_error != null && _error!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(_error!, style: const TextStyle(color: ObsidianUITheme.errorRed)),
                    // The page never came up, so offer the website as well.
                    if (_loaded == null && !_loadingData) ...[const SizedBox(height: 8), _browserButton(context)],
                  ]),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                child: Text(
                    context.tr('agent.app.chat.disclaimer', 'Tables and charts come from your data. The written answer is made by AI and can be wrong. Check it before you rely on it.'),
                    style: TextStyle(fontSize: 12, color: muted)),
              ),
            ]),
          ),
        ),
        if (_progress != null) ModelProgressBar(progress: _progress!, onCancel: _cancelModel),
        _composer(context),
      ])),
    ]);
  }

  bool get _paneUp => _control?.open ?? false;
  bool _wide(BuildContext context) => MediaQuery.sizeOf(context).width >= 1100;

  /// The chat, with the assistant's pane beside it, or above it on a narrow screen.
  Widget _withPane(BuildContext context, Widget chat) {
    if (!_paneUp) return chat;
    final pane = ScreenControlPane(
      key: _paneKey,
      control: _control!,
      pane: _pane,
      title: ShellScreenRegistry.getScreenDisplayName(context, _pane.index),
      buildPage: widget.buildPage!,
      onStop: _stopControl,
    );
    return _wide(context)
        ? Row(children: [Expanded(flex: 2, child: chat), Expanded(flex: 3, child: pane)])
        : Column(children: [Expanded(flex: 3, child: pane), Expanded(flex: 2, child: chat)]);
  }

  Widget _setupPage(BuildContext context) {
    final (String title, String body, List<Widget> actions) = switch (_setup) {
      _Setup.off => (
          context.tr('ai.assistant.off_title', 'The assistant is turned off'),
          context.tr('agent.app.chat.off', 'Turn on the assistant in Settings to use it. It is off until you choose to.'),
          [_settingsButton(context)],
        ),
      _Setup.noKey => (
          context.tr('agent.app.chat.no_key_title', 'Add an AI provider'),
          context.tr('agent.app.chat.no_key',
              "This device can't run a model of its own here, so the assistant needs your API key. Add one in Settings. Your question and the scouting data needed to answer it are sent to that provider."),
          [_settingsButton(context), _browserButton(context)],
        ),
      _Setup.browserOnly => (
          context.tr('agent.app.chat.browser_title', 'Open the assistant in your browser'),
          context.tr('agent.app.chat.browser', 'The assistant runs inside the app on phones, Macs and Windows computers. Here, use it on the website.'),
          [_browserButton(context)],
        ),
      _Setup.oldServer => (
          context.tr('agent.app.chat.old_server_title', 'Your server needs an update'),
          context.trArgs('agent.app.chat.old_server',
              "The assistant can't run inside the app until {server} is updated. It has version {version}. Your key and models are fine, and the assistant still works on the website.",
              {'server': Uri.tryParse(widget.apiService.currentServerUrl)?.host ?? widget.apiService.currentServerUrl, 'version': _serverVersion}),
          [_browserButton(context)],
        ),
      _ => ('', '', const <Widget>[]),
    };
    return PortedPageList(
      onRefresh: _open,
      isBarsVisible: widget.isBarsVisible,
      children: [
        PortedSection(
            title: context.tr('nav.assistant', 'Assistant'),
            subtitle: context.tr('agent.app.chat.subtitle', 'Ask about your scouting data in plain words, and have changes drafted for approval.')),
        if (_setup == _Setup.checking)
          const PortedLoading()
        else if (_setup == _Setup.failed)
          PortedError(message: _error ?? _loadFailed, onRetry: _open)
        else
          PortedSection(title: title, subtitle: body, child: Wrap(spacing: 8, runSpacing: 8, children: actions)),
        if (_setup == _Setup.noKey) ...[
          if (_error != null) PortedNotice(_error!, icon: Icons.info_outline_rounded),
          for (final m in _models?.models ?? const <EngineModel>[])
            if (m.reason.isNotEmpty) PortedNotice('${m.name}: ${m.reason}', icon: Icons.memory_rounded),
        ],
      ],
    );
  }

  Widget _settingsButton(BuildContext context) =>
      FilledButton(onPressed: widget.onOpenSettings, child: Text(context.tr('ai.assistant.open_settings', 'Open settings')));

  Widget _browserButton(BuildContext context) => OutlinedButton.icon(
      onPressed: () => openServerPath(widget.apiService, '/assistant'),
      icon: const Icon(Icons.open_in_browser_rounded, size: 18),
      label: Text(context.tr('agent.app.chat.open_browser', 'Open in browser')));

  Widget _header(BuildContext context) {
    final muted = ObsidianUITheme.getSecondaryTextColor(context);
    final c = _loaded?.context;
    final newChat = context.tr('ai.threads.new_title', 'New chat');
    String label(AssistantThread t) => '${t.eventKey.isEmpty ? '' : '[${t.eventKey}] '}${t.title.isEmpty ? newChat : t.title}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 4),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                isExpanded: true,
                value: _threads.any((t) => t.id == _threadId) ? _threadId : '',
                items: [
                  if (!_threads.any((t) => t.id == _threadId)) DropdownMenuItem(value: '', child: Text(newChat)),
                  for (final t in _threads) DropdownMenuItem(value: t.id, child: Text(label(t), overflow: TextOverflow.ellipsis)),
                ],
                onChanged: _busy ? null : (id) => id == null || id.isEmpty ? null : _openThread(id),
              ),
            ),
            Text(
                _loadingData
                    ? context.tr('ai.assistant.loading_data', 'Loading scouting data...')
                    : c == null
                        ? ''
                        : context.trArgs('agent.app.chat.context', '{event}: {teams} teams with data, {entries} match entries',
                            {'event': c.eventKey.isEmpty ? context.tr('ai.assistant.no_event', 'No event selected') : c.eventKey, 'teams': '${c.teams}', 'entries': '${c.entries}'}),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: muted)),
            if (_models?.active case final m?)
              TextButton.icon(
                onPressed: _busy || _progress != null ? null : _pickModel,
                style: TextButton.styleFrom(padding: EdgeInsets.zero, visualDensity: VisualDensity.compact, textStyle: const TextStyle(fontSize: 12)),
                icon: Icon(m.external ? Icons.cloud_outlined : Icons.memory_rounded, size: 15),
                label: Text(m.external || m.downloaded ? m.name : context.tr('agent.app.model.choose', 'Choose a model'), overflow: TextOverflow.ellipsis),
              ),
          ]),
        ),
        IconButton(tooltip: context.tr('ai.threads.new', 'New chat'), onPressed: _busy ? null : () => _openThread(null), icon: const Icon(Icons.add_comment_outlined)),
        PopupMenuButton<VoidCallback>(
          onSelected: (run) => run(),
          itemBuilder: (_) => [
            PopupMenuItem(enabled: !_busy && _progress == null, value: _pickModel, child: Text(context.tr('agent.app.model.change', 'Change model'))),
            PopupMenuItem(enabled: !_busy && !_loadingData, value: () => _loadData(force: true), child: Text(context.tr('ai.assistant.refresh', 'Refresh data'))),
            if (_threadId != null && !_busy) ...[
              PopupMenuItem(value: _renameThread, child: Text(context.tr('ai.threads.rename', 'Rename'))),
              PopupMenuItem(value: _deleteThread, child: Text(context.tr('ai.threads.delete', 'Delete'))),
            ],
            if (widget.onOpenReviews != null) PopupMenuItem(value: widget.onOpenReviews!, child: Text(context.tr('nav.agent_review', 'Assistant Reviews'))),
            if (widget.onOpenFeatures != null) PopupMenuItem(value: widget.onOpenFeatures!, child: Text(context.tr('af.title', 'What the Assistant Can Do'))),
          ],
        ),
      ]),
    );
  }

  Widget _empty(BuildContext context) => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(context.tr('ai.assistant.empty', 'Ask a question, or pick a suggestion below. Example: "Who has the best endgame?"'),
              style: const TextStyle(fontSize: 14.5, height: 1.4)),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 6, children: [
            for (final s in _loaded?.suggestions ?? const <EngineSuggestion>[])
              ActionChip(label: Text(s.text), onPressed: () => _ask(s.text, route: s.route)),
          ]),
        ]),
      );

  Widget _userBubble(BuildContext context, String text) => Align(
        alignment: AlignmentDirectional.centerEnd,
        child: Container(
          margin: const EdgeInsets.fromLTRB(48, 6, 16, 6),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
              color: ObsidianUITheme.getPrimaryAccent(context).withValues(alpha: 0.18), borderRadius: BorderRadius.circular(ObsidianTokens.radius)),
          child: Text(text, style: const TextStyle(fontSize: 14.5, height: 1.4)),
        ),
      );

  Widget _answer(BuildContext context, Map<String, dynamic> m) {
    final parts = splitThought(jsonStr(m['content']));
    final unverified = jsonList(m['unverified']);
    return ObsidianGlassCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (jsonList(m['steps']).isNotEmpty) _stepList(context, jsonMaps(m['steps']), open: false),
        if (parts.thought.isNotEmpty) _thoughtTile(context, parts.thought, open: false),
        for (final d in jsonList(m['display']).whereType<Map<String, dynamic>>()) _shown(context, d),
        if (parts.answer.isNotEmpty) SimpleMarkdown(data: parts.answer, resolveImage: _image, onLink: _openLink),
        if (unverified.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: PortedNotice(
                context.trArgs('agent.app.chat.unverified', 'Not found in your scouting data, so check these numbers: {numbers}',
                    {'numbers': unverified.map((u) => '$u').join(', ')}),
                icon: Icons.help_outline_rounded),
          ),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: IconButton(
            tooltip: MaterialLocalizations.of(context).copyButtonLabel,
            iconSize: 16,
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.copy_rounded),
            onPressed: () => Clipboard.setData(ClipboardData(text: parts.answer)),
          ),
        ),
      ]),
    );
  }

  Widget _live(BuildContext context) => ObsidianGlassCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Semantics(
            liveRegion: true,
            child: Row(children: [
              const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
              const SizedBox(width: 10),
              Expanded(child: Text(_status.isEmpty ? context.tr('ai.thought.thinking', 'Thinking...') : _status, style: const TextStyle(fontSize: 13))),
            ]),
          ),
          if (_steps.isNotEmpty) _stepList(context, _steps, open: true),
          if (_thought.isNotEmpty) _thoughtTile(context, _thought, open: true),
          for (final d in _display) _shown(context, d),
          if (_partial.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: SimpleMarkdown(data: _partial, resolveImage: _image, onLink: _openLink)),
        ]),
      );

  Widget _thoughtTile(BuildContext context, String text, {required bool open}) => _Fold(
        key: ValueKey('thought-$open'),
        title: context.tr('ai.thought.process', 'Thought Process'),
        open: open,
        child: Text(text, style: TextStyle(fontSize: 12.5, height: 1.4, color: ObsidianUITheme.getSecondaryTextColor(context))),
      );

  Widget _stepList(BuildContext context, List<Map<String, dynamic>> steps, {required bool open}) => _Fold(
        key: ValueKey('steps-$open'),
        title: context.trArgs('agent.auto.history.steps', 'Tool steps ({n})', {'n': '${steps.length}'}),
        open: open,
        child: Column(children: [
          for (final s in steps)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(
                    switch (s['status']) {
                      'done' => Icons.check_rounded,
                      'error' || 'rejected' => Icons.error_outline_rounded,
                      _ => Icons.more_horiz_rounded,
                    },
                    size: 15,
                    color: s['status'] == 'error' || s['status'] == 'rejected' ? ObsidianUITheme.warningOrange : ObsidianUITheme.getSecondaryTextColor(context)),
                const SizedBox(width: 6),
                Expanded(
                    child: Text([jsonStr(s['title'], jsonStr(s['name']).replaceAll('_', ' ')), jsonStr(s['detail'])].where((x) => x.isNotEmpty).join(': '),
                        style: const TextStyle(fontSize: 12.5))),
              ]),
            ),
        ]),
      );

  /// What one tool put on screen: a table, chart, document, drafted change and links.
  Widget _shown(BuildContext context, Map<String, dynamic> d) {
    final chart = ChartSpec.parse(d['chart']);
    final proposal = AgentProposal.tryParse(d['proposal']);
    final links = jsonMaps(d['links']).where((l) => jsonStr(l['href']).isNotEmpty);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (d['table'] is Map) AssistantTable(table: jsonMap(d['table']), title: jsonStr(d['title'])),
        if (chart != null) Padding(padding: const EdgeInsets.only(top: 10), child: AssistantChart(spec: chart)),
        if (d['artifact'] is Map) AssistantArtifactCard(artifact: jsonMap(d['artifact']), onLink: _openLink, resolveImage: _image),
        if (proposal != null)
          ProposalCard(
            key: ValueKey('chat-${proposal.id}'),
            proposal: proposal,
            service: _service,
            compact: true,
            onChanged: _proposalChanged,
            onLink: _openLink,
            onOpen: widget.onOpenReviews == null
                ? null
                : (p) {
                    AgentLinks.proposal.value = p.id;
                    widget.onOpenReviews!();
                  },
            onRevise: _busy
                ? null
                : (p, text) => _ask('Revise "${p.title}": $text', revise: {'proposal': p.json, 'tool': _toolOf(p.id), 'instructions': text}),
          ),
        if (links.isNotEmpty)
          Wrap(spacing: 8, children: [
            for (final l in links) TextButton(onPressed: () => _openLink(jsonStr(l['href'])), child: Text(jsonStr(l['label'], jsonStr(l['href'])))),
          ]),
      ]),
    );
  }

  Widget _questionCard(BuildContext context, EngineQuestion q) => ObsidianGlassCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(q.question, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 6, children: [for (final o in q.options) ActionChip(label: Text(o), onPressed: () => _answerQuestion(o))]),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _reply,
                decoration: InputDecoration(hintText: context.tr('agent.app.chat.your_answer', 'Your answer')),
                onSubmitted: (v) => v.trim().isEmpty ? null : _answerQuestion(v.trim()),
              ),
            ),
            IconButton(
                tooltip: context.tr('ai.assistant.send', 'Ask'),
                onPressed: () => _reply.text.trim().isEmpty ? null : _answerQuestion(_reply.text.trim()),
                icon: const Icon(Icons.send_rounded)),
          ]),
          TextButton(onPressed: () => _answerQuestion(null), child: Text(context.tr('agent.app.chat.skip', 'Skip'))),
        ]),
      );

  Widget _composer(BuildContext context) => AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeInOutCubic,
        // Leaves room for the floating navigation bar, as Team Chat does.
        padding: EdgeInsets.fromLTRB(16, 8, 16, widget.isBarsVisible ? (_paneUp && !_wide(context) ? 84 : 134) : 16),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: CallbackShortcuts(
              bindings: {const SingleActivator(LogicalKeyboardKey.enter): () => _ask(_input.text)},
              child: TextField(
                controller: _input,
                focusNode: _focus,
                minLines: 1,
                maxLines: 5,
                textInputAction: TextInputAction.send,
                onSubmitted: _ask,
                decoration: InputDecoration(
                  hintText: context.tr('ai.assistant.placeholder', 'Ask about teams, matches, picks...'),
                  filled: true,
                  fillColor: ObsidianUITheme.getSurfaceColor(context),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(ObsidianTokens.radius), borderSide: BorderSide.none),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          if (_busy)
            IconButton.filledTonal(tooltip: context.tr('ai.stop', 'Stop'), onPressed: _stop, icon: const Icon(Icons.stop_rounded))
          else
            IconButton.filled(tooltip: context.tr('ai.assistant.send', 'Ask'), onPressed: () => _ask(_input.text), icon: const Icon(Icons.arrow_upward_rounded)),
        ]),
      );
}

class _Fold extends StatelessWidget {
  final String title;
  final bool open;
  final Widget child;
  const _Fold({super.key, required this.title, required this.open, required this.child});

  @override
  Widget build(BuildContext context) => Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          initiallyExpanded: open,
          dense: true,
          tilePadding: EdgeInsets.zero,
          childrenPadding: const EdgeInsets.only(bottom: 8),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          title: Text(title, style: TextStyle(fontSize: 12.5, color: ObsidianUITheme.getSecondaryTextColor(context))),
          children: [child],
        ),
      );
}
