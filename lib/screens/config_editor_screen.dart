import 'dart:async';
import '../theme/obsidian_tokens.dart';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../l10n/app_localizations.dart';
import '../models/api_response.dart';
import '../models/account_rules.dart';
import '../models/config_models.dart';
import '../services/api_service.dart';
import '../services/config_collab/config_collab_session.dart';
import '../services/config_collab/config_sync_engine.dart';
import '../theme/obsidian_ui_theme.dart';
import '../widgets/obsidian_action_bar.dart';
import '../widgets/obsidian_feedback.dart';
import '../widgets/event_code_picker.dart';
import '../widgets/obsidian_glass_card.dart';
import '../widgets/slack_integration_editor.dart';
import '../widgets/canvas_layout_editor.dart';
import '../services/image_utils.dart';
import 'package:image_picker/image_picker.dart';

/// Dropdown options in a config with no value, as "Field: Option". Picking one would store an
/// empty answer that reads the same as "never answered".
@visibleForTesting
List<String> blankOptionValues(String rawJson) {
  String text(Object? label) {
    if (label is Map) return (label['en'] ?? (label.values.isEmpty ? '' : label.values.first))?.toString() ?? '';
    return label?.toString() ?? '';
  }

  final problems = <String>[];
  try {
    final decoded = jsonDecode(rawJson);
    final fields = decoded is Map ? decoded['fields'] : null;
    if (fields is! List) return problems;
    for (final field in fields.whereType<Map>()) {
      final options = field['options'];
      if (options is! List) continue;
      final fieldLabel = text(field['label']).isNotEmpty ? text(field['label']) : (field['id']?.toString() ?? '?');
      for (final option in options) {
        final value = option is Map ? (option['value']?.toString() ?? '') : (option?.toString() ?? '');
        final label = option is Map ? text(option['label']) : value;
        if (value.trim().isEmpty) problems.add('$fieldLabel: ${label.isEmpty ? '(no label)' : label}');
      }
    }
  } catch (_) {}
  return problems;
}

class ConfigEditorScreen extends StatefulWidget {
  final ApiService apiService;
  final String initialKind; // "game", "pit", "qual", "api", "permissions"
  final bool isVisible;
  final bool isBarsVisible;

  const ConfigEditorScreen({
    super.key,
    required this.apiService,
    this.initialKind = 'game',
    this.isVisible = true,
    this.isBarsVisible = true,
  });

  @override
  State<ConfigEditorScreen> createState() => _ConfigEditorScreenState();
}

class _ConfigEditorScreenState extends State<ConfigEditorScreen> with SingleTickerProviderStateMixin {
  late String _activeMainTab; // "config", "api", "permissions"
  late String _activeKind; // "game", "pit", "qual"
  bool _isRawMode = false;
  // Canvas Layout tab (match form only), and the season's default canvas it offers.
  bool _isCanvasMode = false;
  int? _seasonCanvasYear;
  Map<String, dynamic>? _seasonCanvasLayout;
  bool _isLoading = true;
  bool _isSaving = false;
  String? _rawJsonError;

  ScoutingConfigModel _currentConfig = ScoutingConfigModel();
  final TextEditingController _rawJsonController = TextEditingController();
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _versionController = TextEditingController();

  // Live editing: the form syncs with everyone else editing it (website or app).
  ConfigCollabSession? _collab;
  CollabStatus _collabStatus = CollabStatus.offline;
  List<CollabEditor> _collabEditors = const [];
  List<String> _viewKeys = const []; // live-editing key of each entry in _currentConfig.fields
  KeyedDoc? _rawBase; // the view the raw JSON text was last synced from
  bool _rawStale = false; // others changed the form while the raw JSON editor had focus
  String? _focusedCardKey;
  Timer? _rawCommitTimer;
  StreamSubscription<bool>? _onlineSub;
  final FocusNode _rawFocus = FocusNode();

  // API Settings & Permissions State
  AppSettingsModel _currentSettings = AppSettingsModel();
  final TextEditingController _yearController = TextEditingController();
  final TextEditingController _eventCodeController = TextEditingController();
  final TextEditingController _alternateEventCodeController = TextEditingController();
  final TextEditingController _timezoneController = TextEditingController();
  final TextEditingController _tbaKeyController = TextEditingController();
  final TextEditingController _firstUsernameController = TextEditingController();
  final TextEditingController _firstKeyController = TextEditingController();
  final TextEditingController _statboticsUrlController = TextEditingController();
  final TextEditingController _match13UrlController = TextEditingController();
  final TextEditingController _match13KeyController = TextEditingController();

  bool _useStatboticsEpa = false;
  bool _useMatch13xP = false;
  bool _useTbaOpr = false;
  /// Null until the server reports it or the user changes it; only sent on save when set.
  RecencyBiasSettingsModel? _recencyBias;
  bool _chatEnabled = true;
  /// Null until the server reports it (older servers don't); saving null keeps the server's value.
  bool? _matchPredictionsEnabled;
  bool? _scoutsSeeOwnAccuracy;
  bool? _showScoutDeviceStatus;
  bool? _dataPublic;
  bool? _dataPublicIncludeNotes;
  bool _registrationLocked = false;
  /// Roles allowed on the create-account page; null until the server reports them (then treated as all roles).
  List<String>? _selfRegisterRoles;
  List<String> _scoutPages = [];
  List<String> _analyticsPages = [];
  List<String> _adminPages = [];

  bool _obscureTbaKey = true;
  bool _obscureFirstKey = true;
  bool _obscureMatch13Key = true;
  bool _isTestingTba = false;
  bool _isTestingFirst = false;
  bool _isTestingStatbotics = false;
  bool _isTestingMatch13 = false;
  bool _isSavingSettings = false;
  bool _isSavingPermissions = false;

  // Last-saved form values, so the pinned Save bar can say whether there are unsaved changes.
  String? _savedApiSnapshot;
  String? _savedPermissionsSnapshot;

  String _apiSnapshot() => jsonEncode([
        _yearController.text,
        _eventCodeController.text,
        _alternateEventCodeController.text,
        _timezoneController.text,
        _tbaKeyController.text,
        _firstUsernameController.text,
        _firstKeyController.text,
        _statboticsUrlController.text,
        _match13UrlController.text,
        _match13KeyController.text,
        _useStatboticsEpa,
        _useMatch13xP,
        _useTbaOpr,
        _recencyBias?.toJson(),
      ]);

  String _permissionsSnapshot() => jsonEncode([
        _chatEnabled,
        _matchPredictionsEnabled,
        _scoutsSeeOwnAccuracy,
        _showScoutDeviceStatus,
        _dataPublic,
        _dataPublicIncludeNotes,
        _registrationLocked,
        _selfRegisterRoles,
        _scoutPages,
        _analyticsPages,
        _adminPages,
      ]);

  List<DefaultConfigPresetModel> _presets = [];
  String? _selectedPresetName;

  static const List<Map<String, String>> configurablePages = [
    {'id': 'dashboard', 'label': 'Dashboard'},
    {'id': 'scout', 'label': 'Scout'},
    {'id': 'pit-scout', 'label': 'Pit Scout'},
    {'id': 'qual-scout', 'label': 'Qual Scout'},
    {'id': 'prescout', 'label': 'Pre-Scout'},
    {'id': 'qr-scanner', 'label': 'QR Scanner'},
    {'id': 'scout-history', 'label': 'Scout History'},
    {'id': 'all-data', 'label': 'All Data'},
    {'id': 'match-data', 'label': 'Match Data'},
    {'id': 'qual-data', 'label': 'Qual Data'},
    {'id': 'pit-data', 'label': 'Pit Data'},
    {'id': 'analytics', 'label': 'Analytics'},
    {'id': 'custom-analytics', 'label': 'Custom Analytics'},
    {'id': 'data-validation', 'label': 'Data Validation'},
    {'id': 'graphs', 'label': 'Graphs'},
    {'id': 'events', 'label': 'Events'},
    {'id': 'teams', 'label': 'Teams'},
    {'id': 'rankings', 'label': 'Rankings'},
    {'id': 'qual-rankings', 'label': 'Qual Rankings'},
    {'id': 'matches', 'label': 'Matches'},
    {'id': 'predictor', 'label': 'Predictor'},
    {'id': 'event-predictor', 'label': 'Event Predictor'},
    {'id': 'alliances', 'label': 'Alliances'},
    {'id': 'alliance-selection', 'label': 'Alliance Selection'},
    {'id': 'playoff-bracket', 'label': 'Playoff Bracket'},
    {'id': 'pick-list', 'label': 'Pick List'},
    {'id': 'match-briefing', 'label': 'Match Briefing'},
    {'id': 'match-planning', 'label': 'Match Planning'},
    {'id': 'chat', 'label': 'Chat'},
    {'id': 'backup', 'label': 'Data Sharing'},
    {'id': 'docs', 'label': 'Docs'},
    {'id': 'contact', 'label': 'Contact'},
    {'id': 'admin-settings', 'label': 'Admin Settings'},
    {'id': 'users', 'label': 'Users'},
    {'id': 'banners', 'label': 'Banners'},
  ];

  @override
  void initState() {
    super.initState();
    if (widget.initialKind == 'api') {
      _activeMainTab = 'api';
      _activeKind = 'game';
    } else if (widget.initialKind == 'permissions') {
      _activeMainTab = 'permissions';
      _activeKind = 'game';
    } else {
      _activeMainTab = 'config';
      _activeKind = (widget.initialKind == 'pit' || widget.initialKind == 'qual') ? widget.initialKind : 'game';
    }
    _loadCurrentTabData();
    widget.apiService.settingsNotifier.addListener(_onSettingsChanged);
    _onlineSub = widget.apiService.onOnlineStatusChanged.listen((online) {
      if (online) _collab?.reconnectNow();
    });
    _rawFocus.addListener(() {
      if (!_rawFocus.hasFocus) _onRawEditorBlur();
    });
  }

  /// Called whenever [ApiService.settingsNotifier] fires — only when the
  /// background sync detects the server's year/eventKey/eventCode changed.
  /// Applies the fresh settings directly without triggering another network fetch.
  void _onSettingsChanged() {
    if (!mounted) return;
    if (_isSaving || _isSavingSettings || _isSavingPermissions) return;
    if (_activeMainTab != 'api' && _activeMainTab != 'permissions') return;

    final fresh = widget.apiService.settingsNotifier.value;
    if (fresh == null) return;

    _currentSettings = fresh;
    _yearController.text = fresh.year.toString();
    _eventCodeController.text = fresh.eventCode;
    _alternateEventCodeController.text = fresh.alternateEventCode ?? '';
    _timezoneController.text = fresh.timezone;
    _useStatboticsEpa = fresh.useStatboticsEpa;
    _useMatch13xP = fresh.useMatch13xP;
    _useTbaOpr = fresh.useTbaOpr;
    _recencyBias = fresh.recencyBias;
    _chatEnabled = fresh.chatEnabled;
    _matchPredictionsEnabled = fresh.matchPredictionsEnabled;
    _scoutsSeeOwnAccuracy = fresh.scoutsSeeOwnAccuracy;
    _showScoutDeviceStatus = fresh.showScoutDeviceStatus;
    _dataPublic = fresh.dataPublic;
    _dataPublicIncludeNotes = fresh.dataPublicIncludeNotes;
    _registrationLocked = fresh.registrationLocked;
    _selfRegisterRoles = fresh.selfRegisterRoles == null ? null : List<String>.from(fresh.selfRegisterRoles!);
    _scoutPages = List<String>.from(fresh.scoutPages);
    _analyticsPages = List<String>.from(fresh.analyticsPages);
    _adminPages = List<String>.from(fresh.adminPages);
    _tbaKeyController.text = fresh.apiKeys.tbaKey;
    _firstUsernameController.text = fresh.apiKeys.firstUsername;
    _firstKeyController.text = fresh.apiKeys.firstKey;
    _statboticsUrlController.text = fresh.statboticsBaseUrl;
    _match13UrlController.text = fresh.match13BaseUrl;
    _match13KeyController.text = fresh.apiKeys.match13Key;
    setState(() {});
  }


  @override
  void didUpdateWidget(covariant ConfigEditorScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isVisible && !oldWidget.isVisible) {
      // A form still open for live editing is already current (it may also hold unsaved offline edits).
      if (_activeMainTab != 'config' || _collab == null) _loadCurrentTabData();
    } else if (!widget.isVisible && oldWidget.isVisible && _collab?.hasUnsavedChanges != true) {
      _stopLiveEditing();
    }
  }

  @override
  void dispose() {
    _collab?.close();
    _onlineSub?.cancel();
    _rawCommitTimer?.cancel();
    _rawFocus.dispose();
    widget.apiService.settingsNotifier.removeListener(_onSettingsChanged);
    _rawJsonController.dispose();
    _titleController.dispose();
    _versionController.dispose();
    _yearController.dispose();
    _eventCodeController.dispose();
    _alternateEventCodeController.dispose();
    _timezoneController.dispose();
    _tbaKeyController.dispose();
    _firstUsernameController.dispose();
    _firstKeyController.dispose();
    _statboticsUrlController.dispose();
    _match13UrlController.dispose();
    _match13KeyController.dispose();
    super.dispose();
  }

  Future<void> _loadCurrentTabData() async {
    // The Slack editor loads its own data.
    if (_activeMainTab == 'integrations') {
      if (_isLoading) setState(() => _isLoading = false);
      return;
    }
    if (_activeMainTab == 'api' || _activeMainTab == 'permissions') {
      await _loadSettingsData();
    } else {
      await _loadConfigForKind(_activeKind);
    }
  }

  Future<void> _loadSettingsData() async {
    setState(() {
      _isLoading = true;
      _rawJsonError = null;
    });

    final settings = await widget.apiService.fetchSettings();
    if (mounted) {
      if (settings != null) {
        _currentSettings = settings;
      }
      _yearController.text = _currentSettings.year.toString();
      _eventCodeController.text = _currentSettings.eventCode;
      _alternateEventCodeController.text = _currentSettings.alternateEventCode ?? '';
      _timezoneController.text = _currentSettings.timezone;
      _useStatboticsEpa = _currentSettings.useStatboticsEpa;
      _useMatch13xP = _currentSettings.useMatch13xP;
      _useTbaOpr = _currentSettings.useTbaOpr;
      _recencyBias = _currentSettings.recencyBias;
      _chatEnabled = _currentSettings.chatEnabled;
      _matchPredictionsEnabled = _currentSettings.matchPredictionsEnabled;
      _scoutsSeeOwnAccuracy = _currentSettings.scoutsSeeOwnAccuracy;
      _showScoutDeviceStatus = _currentSettings.showScoutDeviceStatus;
      _dataPublic = _currentSettings.dataPublic;
      _dataPublicIncludeNotes = _currentSettings.dataPublicIncludeNotes;
      _registrationLocked = _currentSettings.registrationLocked;
      _selfRegisterRoles = _currentSettings.selfRegisterRoles == null ? null : List<String>.from(_currentSettings.selfRegisterRoles!);
      _scoutPages = List<String>.from(_currentSettings.scoutPages);
      _analyticsPages = List<String>.from(_currentSettings.analyticsPages);
      _adminPages = List<String>.from(_currentSettings.adminPages);
      _tbaKeyController.text = _currentSettings.apiKeys.tbaKey;
      _firstUsernameController.text = _currentSettings.apiKeys.firstUsername;
      _firstKeyController.text = _currentSettings.apiKeys.firstKey;
      _statboticsUrlController.text = _currentSettings.statboticsBaseUrl;
      _match13UrlController.text = _currentSettings.match13BaseUrl;
      _match13KeyController.text = _currentSettings.apiKeys.match13Key;
      _savedApiSnapshot = _apiSnapshot();
      _savedPermissionsSnapshot = _permissionsSnapshot();

      setState(() {
        _isLoading = false;
      });
    }
  }

  Future<void> _loadSeasonCanvas() async {
    try {
      final season = await widget.apiService.fetchSeasonCanvas();
      if (!mounted) return;
      setState(() {
        _seasonCanvasYear = season.year;
        _seasonCanvasLayout = season.layout;
      });
    } catch (_) {}
  }

  /// Lets the admin pick a picture for the canvas: uploaded to the server's file storage, or kept inside the
  /// config (compressed) when the server has none running.
  Future<String?> _pickCanvasImage() async {
    final processed = await ImageProcessingUtils.pickAndProcessImage(source: ImageSource.gallery, maxDimension: 1920, quality: 85);
    if (processed == null) return null;
    final dataUrl = processed.dataUrl;
    final comma = dataUrl.indexOf(',');
    final mime = RegExp(r'^data:([^;]+)').firstMatch(dataUrl)?.group(1) ?? 'image/webp';
    final bytes = base64Decode(dataUrl.substring(comma + 1));
    final url = await widget.apiService.uploadCanvasImage(bytes, mime: mime);
    if (url != null) return url;
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text("File storage isn't running, so the image is stored inside the form config. Keep it small."),
      ));
    }
    return dataUrl;
  }

  void _onCanvasLayoutChanged(Map<String, dynamic>? layout) {
    setState(() {
      _currentConfig = layout == null ? _currentConfig.copyWith(clearLayout: true) : _currentConfig.copyWith(layout: layout);
    });
    _syncVisualToRaw();
  }

  Widget _buildCanvasEditor() {
    return CanvasLayoutEditor(
      layout: _currentConfig.layout,
      fields: _currentConfig.fields,
      seasonLayout: _seasonCanvasLayout,
      seasonYear: _seasonCanvasYear,
      readOnly: _collabStatus == CollabStatus.readonly,
      onChanged: _onCanvasLayoutChanged,
      pickImage: _pickCanvasImage,
    );
  }

  Future<void> _loadConfigForKind(String kind) async {
    _stopLiveEditing();
    setState(() {
      _isLoading = true;
      _rawJsonError = null;
      // Canvas layouts are for the match form only.
      if (kind != 'game') _isCanvasMode = false;
    });
    if (kind == 'game') _loadSeasonCanvas();

    ScoutingConfigModel? config;
    if (kind == 'pit') {
      config = await widget.apiService.fetchPitConfig();
    } else if (kind == 'qual') {
      config = await widget.apiService.fetchQualConfig();
    } else {
      config = await widget.apiService.fetchMatchConfig();
    }

    if (config == null) {
      final defaultTitle = kind == 'pit'
          ? 'ObsidianScout Pit Scouting'
          : (kind == 'qual' ? 'ObsidianScout Qualitative Scouting' : 'ObsidianScout');
      config = ScoutingConfigModel(title: defaultTitle, version: 1, fields: []);
    }

    if (mounted) {
      // Normalize general/empty phases to teleop, preserve all sections
      final normalizedFields = config.fields.map((f) {
        if (f.phase != null && f.phase!.toLowerCase() == 'general') {
          return f.copyWith(phase: 'teleop');
        }
        return f;
      }).toList();
      final normalizedConfig = config.copyWith(fields: normalizedFields);

      setState(() {
        _currentConfig = normalizedConfig;
        _titleController.text = normalizedConfig.title;
        _versionController.text = normalizedConfig.version.toString();
        _rawJsonController.text = const JsonEncoder.withIndent('  ').convert(normalizedConfig.toJson());
        _isLoading = false;
      });
      if (kind == _activeKind && _activeMainTab == 'config') _startLiveEditing(kind, normalizedConfig.toJson());
      _loadPresets();
    }
  }

  // ── Live editing ───────────────────────────────────────────────────────────

  static Map<String, dynamic>? _projectField(Map<String, dynamic> field) {
    try {
      return ScoutingFieldModel.fromJson(field).toJson();
    } catch (_) {
      return field;
    }
  }

  /// Turning public data on publishes the team's scouting data to anyone, so the admin confirms it first.
  Future<bool> _confirmMakeDataPublic() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: ObsidianUITheme.getSurfaceColor(c),
        title: Text(c.tr('config.make_data_public_confirm_title', "Make your team's scouting data public?"), style: TextStyle(color: ObsidianUITheme.getPrimaryTextColor(c))),
        content: Text(
          c.tr('config.make_data_public_confirm_body', 'Anyone, without signing in, will be able to browse and analyze your match, pit and qualitative entries on the Public Data page. Scout names stay hidden. You can uncheck this at any time to hide it again.'),
          style: TextStyle(color: ObsidianUITheme.getSecondaryTextColor(c)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.of(c).pop(true),
            child: Text(c.tr('config.make_data_public_confirm_ok', 'Make public')),
          ),
        ],
      ),
    );
    return confirm == true;
  }

  Future<void> _openPublicPage() async {
    final server = Uri.parse(widget.apiService.serverUrl);
    final team = widget.apiService.currentUser?.teamNumber;
    final uri = server.replace(path: '/public-data', queryParameters: team != null && team > 0 ? {'team': '$team'} : null);
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      await launchUrl(uri, mode: LaunchMode.platformDefault);
    }
  }

  static Map<String, dynamic> _projectRest(Map<String, dynamic> doc) {
    final top = ScoutingConfigModel.fromJson({...doc, 'fields': const []}).toJson();
    top.remove('fields');
    return top;
  }

  void _startLiveEditing(String kind, Map<String, dynamic> loaded) {
    _collab?.close();
    final server = Uri.parse(widget.apiService.serverUrl);
    final url = Uri(
      scheme: server.scheme == 'https' ? 'wss' : 'ws',
      host: server.host,
      port: server.hasPort ? server.port : null,
      path: '/api/config-collab/team/$kind',
    );
    late final ConfigCollabSession session;
    session = ConfigCollabSession(
      url: widget.apiService.isLoggedIn ? url : null,
      headers: () => widget.apiService.webSocketHeaders,
      projectField: _projectField,
      projectRest: _projectRest,
      onView: (view, source, user) {
        if (identical(_collab, session) && mounted) _applyView(view);
      },
      onStatus: (status) {
        if (identical(_collab, session) && mounted) setState(() => _collabStatus = status);
      },
      onPresence: (editors) {
        if (identical(_collab, session) && mounted) setState(() => _collabEditors = editors);
      },
      onNotice: (level, message) {
        if (!identical(_collab, session) || !mounted || message.isEmpty) return;
        if (level == 'error') {
          ObsidianFeedback.showError(context, title: 'Live Editing', message: message);
        } else if (level == 'warning') {
          ObsidianFeedback.showWarning(context, title: 'Live Editing', message: message);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message), duration: const Duration(seconds: 2)));
        }
      },
    );
    _collab = session;
    _collabEditors = const [];
    _applyView(session.load(loaded));
    session.connect();
  }

  void _stopLiveEditing() {
    _collab?.close();
    _collab = null;
    _collabStatus = CollabStatus.offline;
    _collabEditors = const [];
    _focusedCardKey = null;
  }

  /// Shows the live form without disturbing what the user is typing.
  void _applyView(KeyedDoc view) {
    final model = ScoutingConfigModel.fromJson(view.doc);
    final normalized = model.copyWith(
      fields: model.fields.map((f) => f.phase?.toLowerCase() == 'general' ? f.copyWith(phase: 'teleop') : f).toList(),
    );
    setState(() {
      _currentConfig = normalized;
      _viewKeys = view.keys;
      if (_titleController.text.trim() != normalized.title) _setControllerText(_titleController, normalized.title);
      if (int.tryParse(_versionController.text.trim()) != normalized.version) {
        _setControllerText(_versionController, normalized.version.toString());
      }
      if (_isRawMode && _rawFocus.hasFocus) {
        _rawStale = true;
      } else {
        _rawJsonController.text = const JsonEncoder.withIndent('  ').convert(view.doc);
        _rawBase = view;
        _rawStale = false;
      }
    });
  }

  static void _setControllerText(TextEditingController controller, String text) {
    final sel = controller.selection;
    controller.value = TextEditingValue(
      text: text,
      selection: sel.isValid
          ? TextSelection(baseOffset: min(sel.baseOffset, text.length), extentOffset: min(sel.extentOffset, text.length))
          : TextSelection.collapsed(offset: text.length),
    );
  }

  /// Shares the latest visual edit with everyone else editing this form.
  void _commitLive(Map<String, dynamic> doc) {
    final collab = _collab;
    if (collab == null) return;
    _viewKeys = collab.commit(doc).keys;
    _rawBase = collab.lastView;
  }

  /// Shares edits typed into the raw JSON editor, merged with anything others changed meanwhile.
  bool _commitRawLive() {
    final collab = _collab;
    if (collab == null) return false;
    try {
      final decoded = jsonDecode(_rawJsonController.text);
      if (decoded is! Map<String, dynamic>) return false;
      _rawBase = collab.commit(decoded, _rawBase ?? collab.lastView);
      return true;
    } catch (_) {
      return false;
    }
  }

  void _onRawEditorBlur() {
    _rawCommitTimer?.cancel();
    final collab = _collab;
    if (collab == null || !mounted) return;
    _commitRawLive();
    if (_rawStale) {
      setState(() {
        _rawJsonController.text = const JsonEncoder.withIndent('  ').convert(collab.lastView.doc);
        _rawBase = collab.lastView;
        _rawStale = false;
      });
    }
  }

  void _onCardFocusChange(String key, bool hasFocus) {
    if (hasFocus) {
      _focusedCardKey = key;
      _collab?.setFocus(key);
    } else if (_focusedCardKey == key) {
      _focusedCardKey = null;
      // If focus moved to another card, that card reports in before this runs.
      scheduleMicrotask(() {
        if (_focusedCardKey == null) _collab?.setFocus(null);
      });
    }
  }

  Future<void> _loadPresets() async {
    final list = await widget.apiService.fetchDefaultPresets(_activeKind);
    if (mounted) {
      setState(() {
        _presets = list;
      });
    }
  }

  void _syncVisualToRaw() {
    final updated = _currentConfig.copyWith(
      title: _titleController.text.trim(),
      version: int.tryParse(_versionController.text.trim()) ?? _currentConfig.version,
    );
    _currentConfig = updated;
    _rawJsonController.text = const JsonEncoder.withIndent('  ').convert(updated.toJson());
    setState(() => _rawJsonError = null);
    _commitLive(updated.toJson());
  }

  bool _syncRawToVisual() {
    try {
      final text = _rawJsonController.text.trim();
      final Map<String, dynamic> parsed = jsonDecode(text);
      // While live, merge the raw text with what others changed meanwhile and show the result.
      final decoded = _commitRawLive() ? _collab!.lastView.doc : parsed;
      final model = ScoutingConfigModel.fromJson(decoded);
      // Normalize general/empty phases to teleop, preserve all sections
      final normalizedFields = model.fields.map((f) {
        if (f.phase != null && f.phase!.toLowerCase() == 'general') {
          return f.copyWith(phase: 'teleop');
        }
        return f;
      }).toList();
      final normalizedConfig = model.copyWith(fields: normalizedFields);

      setState(() {
        _currentConfig = normalizedConfig;
        _titleController.text = normalizedConfig.title;
        _versionController.text = normalizedConfig.version.toString();
        _rawJsonError = null;
      });
      return true;
    } catch (e) {
      setState(() {
        _rawJsonError = 'Invalid JSON syntax: ${e.toString()}';
      });
      return false;
    }
  }

  Future<ApiResponse<void>> _saveConfigJson(String kind, String rawJson) {
    if (kind == 'pit') return widget.apiService.savePitConfig(rawJson);
    if (kind == 'qual') return widget.apiService.saveQualConfig(rawJson);
    return widget.apiService.saveMatchConfig(rawJson);
  }

  /// Save while live editing: edits already save automatically, so this records a version (Schema
  /// History) and runs the existing-data check.
  Future<void> _saveLiveVersion(ConfigCollabSession collab) async {
    setState(() => _isSaving = true);
    try {
      final result = await collab.saveVersion();
      if (!mounted) return;
      ObsidianFeedback.showSuccess(
        context,
        title: 'Version Saved',
        message: '${_getKindLabel(_activeKind)} saved. Everyone editing it sees changes as they happen.',
      );
      if (result.hasFieldChanges && result.entryCount > 0) {
        ObsidianFeedback.showWarning(
          context,
          title: 'Existing Data',
          message: '${result.entryCount} saved entries use the old fields (${result.changedFields.join(', ')}). Use Data Migration to update them.',
        );
      }
    } catch (e) {
      if (mounted) ObsidianFeedback.showError(context, title: 'Save Failed', message: e.toString().replaceFirst('Bad state: ', ''));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _handleSave() async {
    if (_isRawMode) {
      if (!_syncRawToVisual()) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Cannot save: $_rawJsonError'),
            backgroundColor: ObsidianUITheme.errorRed,
          ),
        );
        return;
      }
    } else {
      _syncVisualToRaw();
    }

    // Validate field IDs (non-blank and unique) and duplicate option values
    final seenFieldIds = <String>{};
    for (final f in _currentConfig.fields) {
      final fid = f.id.trim();
      if (fid.isEmpty) {
        ObsidianFeedback.showError(
          context,
          title: 'Field ID Missing',
          message: 'Every field must have a non-empty Field ID / Slug.',
        );
        return;
      }
      if (!seenFieldIds.add(fid)) {
        ObsidianFeedback.showError(
          context,
          title: 'Duplicate Field ID',
          message: 'Field ID "$fid" is used more than once. Each field must have a unique ID.',
        );
        return;
      }
      if (f.options.isNotEmpty) {
        final seenOptVals = <String>{};
        for (final opt in f.options) {
          if (!seenOptVals.add(opt.value)) {
            ObsidianFeedback.showError(
              context,
              title: 'Duplicate Option Value',
              message: 'Field "${f.label.isNotEmpty ? f.label : fid}" has duplicate option value "${opt.value}".',
            );
            return;
          }
        }
      }
    }

    // A dropdown option with no value saves answers as nothing, so that data would be lost.
    final blankOptions = blankOptionValues(_rawJsonController.text);
    if (blankOptions.isNotEmpty) {
      ObsidianFeedback.showError(
        context,
        title: 'Option Value Missing',
        message: 'Every dropdown option needs a value, otherwise picking it saves nothing. '
            'Add a value for ${blankOptions.join('; ')}.',
      );
      return;
    }

    final collab = _collab;
    if (collab != null && collab.isLive) {
      await _saveLiveVersion(collab);
      return;
    }

    setState(() => _isSaving = true);
    final kind = _activeKind;
    final rawJson = _rawJsonController.text.trim();

    ApiResponse<void> response;
    if (collab != null && widget.apiService.isOnline) {
      // Live editing is unavailable: merge with whatever was saved meanwhile, then save as before.
      response = await collab.saveViaRest<ApiResponse<void>>(
        () async {
          final raw = await widget.apiService.fetchRawConfigJson(kind);
          final decoded = raw == null ? null : jsonDecode(raw);
          return decoded is Map<String, dynamic> ? decoded : null;
        },
        (doc) => _saveConfigJson(kind, jsonEncode(doc)),
        saved: (r) => r.success,
      );
    } else {
      // Offline: the edits stay pending in the live session too and sync once the connection is back.
      response = await _saveConfigJson(kind, rawJson);
    }

    if (mounted) {
      setState(() => _isSaving = false);
      if (response.success) {
        ObsidianFeedback.showSuccess(
          context,
          title: '${_getKindLabel(_activeKind)} Saved',
          message: '${_getKindLabel(_activeKind)} saved successfully (HTTP ${response.statusCode ?? 200})',
          statusCode: response.statusCode ?? 200,
        );
      } else if (response.isOffline) {
        ObsidianFeedback.showWarning(
          context,
          title: 'Saved to Offline Cache',
          message: 'Saved to offline cache. Will synchronize when online.',
        );
      } else {
        ObsidianFeedback.showError(
          context,
          title: 'Save Failed',
          message: response.message != null && response.message!.isNotEmpty
              ? response.message!
              : 'Failed to save ${_getKindLabel(_activeKind)} configuration.',
          statusCode: response.statusCode,
          isOffline: response.isOffline,
        );
      }
    }
  }

  Future<void> _handleTestTba() async {
    final isFtc = widget.apiService.currentProgram == 'FTC';
    final apiTarget = isFtc ? 'ftcscout' : 'tba';
    final label = isFtc ? 'FTC Scout API' : 'The Blue Alliance';

    setState(() => _isTestingTba = true);
    final response = await widget.apiService.testApiKey(
      api: apiTarget,
      tbaKey: _tbaKeyController.text.trim(),
    );

    if (mounted) {
      setState(() => _isTestingTba = false);
      if (response.success) {
        ObsidianFeedback.showSuccess(
          context,
          title: '$label Connection Successful',
          message: response.message ?? '$label credentials tested successfully!',
        );
      } else {
        ObsidianFeedback.showError(
          context,
          title: '$label Connection Failed',
          message: response.message ?? 'Failed to connect to $label.',
        );
      }
    }
  }

  Future<void> _handleTestFirst() async {
    final isFtc = widget.apiService.currentProgram == 'FTC';
    final label = isFtc ? 'FIRST FTC API' : 'FIRST API';

    setState(() => _isTestingFirst = true);
    final response = await widget.apiService.testApiKey(
      api: 'first',
      firstUsername: _firstUsernameController.text.trim(),
      firstKey: _firstKeyController.text.trim(),
    );

    if (mounted) {
      setState(() => _isTestingFirst = false);
      if (response.success) {
        ObsidianFeedback.showSuccess(
          context,
          title: '$label Connection Successful',
          message: response.message ?? '$label credentials verified successfully!',
        );
      } else {
        ObsidianFeedback.showError(
          context,
          title: '$label Connection Failed',
          message: response.message ?? 'Failed to authenticate with $label.',
        );
      }
    }
  }

  Future<void> _handleTestStatbotics() async {
    setState(() => _isTestingStatbotics = true);
    final response = await widget.apiService.testApiKey(
      api: 'statbotics',
      statboticsBaseUrl: _statboticsUrlController.text.trim().isNotEmpty
          ? _statboticsUrlController.text.trim()
          : 'https://api.statbotics.io',
    );

    if (mounted) {
      setState(() => _isTestingStatbotics = false);
      if (response.success) {
        ObsidianFeedback.showSuccess(
          context,
          title: 'Statbotics API Successful',
          message: response.message ?? 'Statbotics API reachable and verified!',
        );
      } else {
        ObsidianFeedback.showError(
          context,
          title: 'Statbotics API Failed',
          message: response.message ?? 'Failed to reach Statbotics API.',
        );
      }
    }
  }

  Future<void> _handleTestMatch13() async {
    setState(() => _isTestingMatch13 = true);
    final response = await widget.apiService.testApiKey(
      api: 'match13',
      match13BaseUrl: _match13UrlController.text.trim().isNotEmpty
          ? _match13UrlController.text.trim()
          : 'https://actions.match13.com',
      match13Key: _match13KeyController.text.trim(),
    );

    if (mounted) {
      setState(() => _isTestingMatch13 = false);
      if (response.success) {
        ObsidianFeedback.showSuccess(
          context,
          title: 'Match 13 API Successful',
          message: response.message ?? 'Match 13 API reachable and verified!',
        );
      } else {
        ObsidianFeedback.showError(
          context,
          title: 'Match 13 API Failed',
          message: response.message ?? 'Failed to reach Match 13 API.',
        );
      }
    }
  }

  Widget _buildRecencyBiasCard(Color primaryTextColor, Color secondaryTextColor, Color borderColor) {
    final r = _recencyBias ?? const RecencyBiasSettingsModel();
    void update(RecencyBiasSettingsModel next) => setState(() => _recencyBias = next.normalized());
    final isLastN = r.mode == RecencyBiasSettingsModel.modeLastN;
    final preview = List.generate(8, (age) => r.weightForAge(age).toStringAsFixed(2)).join(', ');

    // Tap (not just hover) so the explanation is reachable on phones.
    Widget infoTip(String key, String fallback) => Tooltip(
          message: context.tr(key, fallback),
          triggerMode: TooltipTriggerMode.tap,
          showDuration: const Duration(seconds: 6),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Icon(Icons.info_outline_rounded, size: 16, color: secondaryTextColor),
          ),
        );

    Widget sliderRow(String label, String tipKey, String tipFallback, String valueText, double value, double min,
        double max, int divisions, ValueChanged<double> onChanged) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Flexible(child: Text(label, style: TextStyle(color: primaryTextColor, fontSize: 13))),
              infoTip(tipKey, tipFallback),
              const Spacer(),
              Text(valueText, style: TextStyle(color: secondaryTextColor, fontSize: 12, fontWeight: FontWeight.w600)),
            ],
          ),
          Slider(
            value: value.clamp(min, max).toDouble(),
            min: min,
            max: max,
            divisions: divisions,
            label: valueText,
            activeColor: ObsidianUITheme.primaryAccent,
            onChanged: r.enabled ? onChanged : null,
          ),
        ],
      );
    }

    return ObsidianGlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.trending_up_rounded, size: 18, color: ObsidianUITheme.warningOrange),
              const SizedBox(width: 8),
              Text(context.tr('config.recency_title', 'Recency Bias'),
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: primaryTextColor)),
            ],
          ),
          Divider(color: borderColor, height: 20),
          CheckboxListTile(
            title: Row(
              children: [
                Flexible(
                  child: Text(context.tr('config.recency_enable', 'Weight recent matches more'),
                      style: TextStyle(color: primaryTextColor, fontSize: 13)),
                ),
                infoTip('config.recency_enable_tip',
                    "When on, a team's scouted average counts its most recent matches more than its early ones. Useful when robots improve or break during an event."),
              ],
            ),
            subtitle: Text(
              context.tr('config.recency_desc',
                  'Weights recent scouted matches more heavily in predictions, team averages, rankings and compare. Data validation always uses plain averages.'),
              style: TextStyle(color: secondaryTextColor, fontSize: 11),
            ),
            value: r.enabled,
            activeColor: ObsidianUITheme.primaryAccent,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            onChanged: (val) => update(r.copyWith(enabled: val ?? false)),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            key: ValueKey('recency-mode-${r.mode}'),
            initialValue: r.mode,
            dropdownColor: ObsidianUITheme.getSurfaceColor(context),
            style: TextStyle(color: primaryTextColor, fontSize: 14),
            decoration: InputDecoration(
              labelText: context.tr('config.recency_mode', 'Mode'),
              labelStyle: TextStyle(color: secondaryTextColor, fontSize: 12),
              suffixIcon: infoTip('config.recency_mode_tip',
                  'Exponential decay fades older matches gradually. Last N ignores everything except the most recent N matches.'),
              isDense: true,
              enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
              focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: ObsidianUITheme.primaryAccent)),
            ),
            items: [
              DropdownMenuItem(
                value: RecencyBiasSettingsModel.modeExponential,
                child: Text(context.tr('config.recency_mode_exponential', 'Exponential decay')),
              ),
              DropdownMenuItem(
                value: RecencyBiasSettingsModel.modeLastN,
                child: Text(context.tr('config.recency_mode_last_n', 'Last N matches only')),
              ),
            ],
            onChanged: r.enabled
                ? (val) {
                    if (val != null) update(r.copyWith(mode: val));
                  }
                : null,
          ),
          const SizedBox(height: 10),
          if (isLastN)
            sliderRow(
              context.tr('config.recency_window', 'Matches to count (N)'),
              'config.recency_window_tip',
              "Only this many of a team's most recent matches are counted; older matches are ignored.",
              '${r.windowSize}', r.windowSize.toDouble(), 1, 30, 29,
              (v) => update(r.copyWith(windowSize: v.round())),
            )
          else
            sliderRow(
              context.tr('config.recency_half_life', 'Half-life (matches)'),
              'config.recency_half_life_tip',
              "How many matches back a match's weight drops to half. Smaller numbers react faster to recent changes but are noisier.",
              r.halfLifeMatches.toStringAsFixed(1), r.halfLifeMatches, 1, 20, 38,
              (v) => update(r.copyWith(halfLifeMatches: (v * 2).round() / 2)),
            ),
          sliderRow(
            context.tr('config.recency_min_matches', 'Minimum matches before weighting'),
            'config.recency_min_matches_tip',
            "Teams with fewer scouted matches than this keep a plain average, so one or two matches don't dominate early in an event.",
            '${r.minMatches}', r.minMatches.toDouble(), 1, 15, 14,
            (v) => update(r.copyWith(minMatches: v.round())),
          ),
          sliderRow(
            context.tr('config.recency_prescout_weight', 'Prescout weight (0–1)'),
            'config.recency_prescout_weight_tip',
            'How much prescout data counts when it is mixed in (0 = ignore, 1 = same as an event match). Prescout always counts as older than event matches.',
            r.prescoutWeight.toStringAsFixed(2), r.prescoutWeight, 0, 1, 20,
            (v) => update(r.copyWith(prescoutWeight: (v * 20).round() / 20)),
          ),
          Text(
            r.enabled
                // Fallback form (not the args form) so English shows if translations didn't load.
                ? context
                    .tr('config.recency_preview', 'Weights from newest to oldest match: {weights}…')
                    .replaceAll('{weights}', preview)
                : context.tr('config.recency_preview_off', 'Off: every scouted match counts equally.'),
            style: TextStyle(color: secondaryTextColor, fontSize: 11),
          ),
        ],
      ),
    );
  }

  Future<void> _handleSaveSettings() async {
    setState(() => _isSavingSettings = true);

    final updated = _currentSettings.copyWith(
      year: int.tryParse(_yearController.text.trim()) ?? _currentSettings.year,
      eventCode: _eventCodeController.text.trim(),
      // Only sent when this server knows the field or one was entered, so an older server isn't sent it.
      alternateEventCode: (_currentSettings.alternateEventCode != null || _alternateEventCodeController.text.trim().isNotEmpty)
          ? _alternateEventCodeController.text.trim()
          : null,
      timezone: _timezoneController.text.trim().isNotEmpty ? _timezoneController.text.trim() : 'America/New_York',
      useStatboticsEpa: _useStatboticsEpa,
      useMatch13xP: _useMatch13xP,
      useTbaOpr: _useTbaOpr,
      recencyBias: _recencyBias,
      chatEnabled: _chatEnabled,
      matchPredictionsEnabled: _matchPredictionsEnabled,
      scoutsSeeOwnAccuracy: _scoutsSeeOwnAccuracy,
      showScoutDeviceStatus: _showScoutDeviceStatus,
      dataPublic: _dataPublic,
      dataPublicIncludeNotes: _dataPublicIncludeNotes,
      registrationLocked: _registrationLocked,
      selfRegisterRoles: _selfRegisterRoles,
      apiKeys: _currentSettings.apiKeys.copyWith(
        tbaKey: _tbaKeyController.text.trim(),
        firstUsername: _firstUsernameController.text.trim(),
        firstKey: _firstKeyController.text.trim(),
        match13Key: _match13KeyController.text.trim(),
      ),
      statboticsBaseUrl: _statboticsUrlController.text.trim().isNotEmpty
          ? _statboticsUrlController.text.trim()
          : 'https://api.statbotics.io',
      match13BaseUrl: _match13UrlController.text.trim().isNotEmpty
          ? _match13UrlController.text.trim()
          : 'https://actions.match13.com',
    );

    final response = await widget.apiService.updateSettings(updated);

    if (mounted) {
      if (response.success || response.isOffline) _savedApiSnapshot = _apiSnapshot();
      setState(() => _isSavingSettings = false);
      if (response.success) {
        _currentSettings = response.data ?? updated;
        ObsidianFeedback.showSuccess(
          context,
          title: 'API Settings Saved',
          message: 'Season, event code, and API keys updated successfully.',
          statusCode: response.statusCode ?? 200,
        );
      } else if (response.isOffline) {
        ObsidianFeedback.showWarning(
          context,
          title: 'Saved to Offline Cache',
          message: 'Saved to offline cache. Will synchronize when online.',
        );
      } else {
        ObsidianFeedback.showError(
          context,
          title: 'Save Failed',
          message: response.message ?? 'Failed to save API settings.',
          statusCode: response.statusCode,
          isOffline: response.isOffline,
        );
      }
    }
  }

  Future<void> _handleSavePermissions() async {
    setState(() => _isSavingPermissions = true);

    final updated = _currentSettings.copyWith(
      chatEnabled: _chatEnabled,
      matchPredictionsEnabled: _matchPredictionsEnabled,
      scoutsSeeOwnAccuracy: _scoutsSeeOwnAccuracy,
      showScoutDeviceStatus: _showScoutDeviceStatus,
      dataPublic: _dataPublic,
      dataPublicIncludeNotes: _dataPublicIncludeNotes,
      registrationLocked: _registrationLocked,
      selfRegisterRoles: _selfRegisterRoles,
      scoutPages: _scoutPages,
      analyticsPages: _analyticsPages,
      adminPages: _adminPages,
    );

    final response = await widget.apiService.updateSettings(updated);

    if (mounted) {
      if (response.success || response.isOffline) _savedPermissionsSnapshot = _permissionsSnapshot();
      setState(() => _isSavingPermissions = false);
      if (response.success) {
        _currentSettings = response.data ?? updated;
        ObsidianFeedback.showSuccess(
          context,
          title: 'Permissions Saved',
          message: 'Role page access and permissions updated successfully.',
          statusCode: response.statusCode ?? 200,
        );
      } else if (response.isOffline) {
        _currentSettings = updated;
        ObsidianFeedback.showWarning(
          context,
          title: 'Saved to Offline Cache',
          message: 'Saved to offline cache. Will synchronize when online.',
        );
      } else {
        ObsidianFeedback.showError(
          context,
          title: 'Save Failed',
          message: response.message ?? 'Failed to save permissions.',
          statusCode: response.statusCode,
          isOffline: response.isOffline,
        );
      }
    }
  }

  String _getKindLabel(String kind) {
    switch (kind) {
      case 'pit':
        return 'Pit Form';
      case 'qual':
        return 'Qualitative Form';
      default:
        return 'Match Form';
    }
  }

  bool get _supportsPoints => _activeKind == 'game';
  bool get _supportsPhases => _activeKind == 'game';

  static const _editorFieldTypes = {'counter', 'number', 'rating', 'timer', 'checkbox', 'select', 'section', 'text', 'textarea', 'image'};

  String _canonicalizeFieldType(String? rawType) {
    if (rawType == null || rawType.isEmpty) return 'text';
    final t = rawType.toLowerCase().trim();
    if (t == 'counter') return 'counter';
    if (t == 'timer' || t == 'stopwatch' || t == 'cycle_timer') return 'timer';
    if (t == 'number' || t == 'int' || t == 'integer' || t == 'float') return 'number';
    if (t == 'rating' || t == 'stars' || t == 'star') return 'rating';
    if (t == 'checkbox' || t == 'toggle' || t == 'bool' || t == 'boolean') return 'checkbox';
    if (t == 'select' || t == 'dropdown' || t == 'choice') return 'select';
    if (t == 'section' || t == 'section_header' || t == 'header') return 'section';
    if (t == 'textarea' || t == 'notes' || t == 'note' || t == 'paragraph') return 'textarea';
    if (t == 'text' || t == 'static' || t == 'label') return 'text';
    if (t == 'image' || t == 'photo' || t == 'image_upload') return 'image';
    return t;
  }

  String _slugify(String text) {
    if (text.isEmpty) return '';
    final cleaned = text.replaceAll(RegExp(r'[^a-zA-Z0-9\s_-]'), '');
    final words = cleaned.trim().split(RegExp(r'[\s_-]+'));
    if (words.isEmpty) return '';
    final first = words.first.toLowerCase();
    final rest = words.skip(1).map((w) {
      if (w.isEmpty) return '';
      return w[0].toUpperCase() + w.substring(1).toLowerCase();
    }).join();
    return first + rest;
  }

  String _ensureUniqueSlug(String base) {
    if (base.isEmpty) return '';
    final existing = _currentConfig.fields.map((f) => f.id).toSet();
    var candidate = base;
    var counter = 2;
    while (existing.contains(candidate)) {
      candidate = '$base$counter';
      counter++;
    }
    return candidate;
  }

  void _moveField(int index, int delta) {
    final fields = List<ScoutingFieldModel>.from(_currentConfig.fields);
    final targetIndex = index + delta;
    if (targetIndex < 0 || targetIndex >= fields.length) return;

    final item = fields.removeAt(index);
    fields.insert(targetIndex, item);

    setState(() {
      _currentConfig = _currentConfig.copyWith(fields: fields);
    });
    _syncVisualToRaw();
  }

  void _deleteField(int index) {
    final fields = List<ScoutingFieldModel>.from(_currentConfig.fields);
    final fieldName = fields[index].label.isNotEmpty ? fields[index].label : 'Field #${index + 1}';

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: ObsidianUITheme.getSurfaceColor(ctx),
        title: Text('Delete Field', style: TextStyle(color: ObsidianUITheme.getPrimaryTextColor(ctx))),
        content: Text('Are you sure you want to delete "$fieldName"?', style: TextStyle(color: ObsidianUITheme.getSecondaryTextColor(ctx))),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(ctx.tr('events.cancel'), style: TextStyle(color: ObsidianUITheme.getTertiaryTextColor(ctx))),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: ObsidianUITheme.errorRed),
            onPressed: () {
              Navigator.of(ctx).pop();
              fields.removeAt(index);
              setState(() {
                _currentConfig = _currentConfig.copyWith(fields: fields);
              });
              _syncVisualToRaw();
            },
            child: const Text('Delete', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  void _addField() {
    final baseId = _ensureUniqueSlug(_supportsPoints ? 'newField' : 'newNote');
    final newField = _supportsPoints
        ? ScoutingFieldModel(
            id: baseId,
            label: 'New Field',
            type: 'counter',
            phase: _supportsPhases ? 'teleop' : null,
            required: false,
            min: 0,
            max: null,
            step: 1,
            pointsPer: 0.0,
          )
        : ScoutingFieldModel(
            id: baseId,
            label: 'New Note',
            type: 'textarea',
            phase: _supportsPhases ? 'teleop' : null,
            required: false,
          );
    final fields = List<ScoutingFieldModel>.from(_currentConfig.fields)..add(newField);
    setState(() {
      _currentConfig = _currentConfig.copyWith(fields: fields);
    });
    _syncVisualToRaw();
  }

  void _addSectionHeader() {
    final baseId = _ensureUniqueSlug(_supportsPhases ? 'sec_teleop' : 'sec_header');
    final newSection = ScoutingFieldModel(
      id: baseId,
      label: 'New Section',
      type: 'section',
      phase: _supportsPhases ? 'teleop' : null,
      required: false,
    );
    final fields = List<ScoutingFieldModel>.from(_currentConfig.fields)..add(newSection);
    setState(() {
      _currentConfig = _currentConfig.copyWith(fields: fields);
    });
    _syncVisualToRaw();
  }

  void _showInspectSchemaDialog(BuildContext context, int version, String? rawJson) {
    final verticalScrollCtrl = ScrollController();
    final horizontalScrollCtrl = ScrollController();

    String formatted = rawJson ?? '{}';
    try {
      formatted = const JsonEncoder.withIndent('  ').convert(jsonDecode(formatted));
    } catch (_) {}

    showDialog(
      context: context,
      builder: (dCtx) {
        final isDark = ObsidianUITheme.isDark(dCtx);
        final primaryTextColor = ObsidianUITheme.getPrimaryTextColor(dCtx);

        return AlertDialog(
          backgroundColor: ObsidianUITheme.getSurfaceColor(dCtx),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(ObsidianTokens.radius)),
          title: Row(
            children: [
              Icon(Icons.code_rounded, color: ObsidianUITheme.primaryAccent, size: 22),
              const SizedBox(width: 8),
              Text('Revision v$version Schema', style: TextStyle(color: primaryTextColor, fontSize: 17, fontWeight: FontWeight.bold)),
            ],
          ),
          content: SizedBox(
            width: double.maxFinite,
            height: MediaQuery.of(dCtx).size.height * 0.65,
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF0E0E11) : const Color(0xFFF7F6F2),
                borderRadius: BorderRadius.circular(ObsidianTokens.radius),
                border: Border.all(color: ObsidianUITheme.getBorderColor(dCtx)),
              ),
              child: Scrollbar(
                controller: verticalScrollCtrl,
                thumbVisibility: true,
                interactive: true,
                child: SingleChildScrollView(
                  controller: verticalScrollCtrl,
                  child: Scrollbar(
                    controller: horizontalScrollCtrl,
                    thumbVisibility: true,
                    interactive: true,
                    notificationPredicate: (notif) => notif.depth == 1,
                    child: SingleChildScrollView(
                      controller: horizontalScrollCtrl,
                      scrollDirection: Axis.horizontal,
                      child: SelectableText(
                        formatted,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12,
                          height: 1.4,
                          color: primaryTextColor,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          actions: [
            TextButton.icon(
              icon: const Icon(Icons.copy_rounded, size: 16),
              label: const Text('Copy JSON'),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: formatted));
                ScaffoldMessenger.of(dCtx).showSnackBar(
                  const SnackBar(content: Text('Schema JSON copied to clipboard!'), duration: Duration(seconds: 2)),
                );
              },
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: ObsidianUITheme.primaryAccent),
              onPressed: () => Navigator.of(dCtx).pop(),
              child: const Text('Close', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
    );
  }

  void _showHistoryModal() {
    final historyScrollCtrl = ScrollController();
    final historyFuture = widget.apiService.fetchConfigHistory(_activeKind);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final isDark = ObsidianUITheme.isDark(ctx);
        final bg = isDark ? const Color(0xFF0E0E11) : Colors.white;
        final primaryTextColor = ObsidianUITheme.getPrimaryTextColor(ctx);
        final secondaryTextColor = ObsidianUITheme.getSecondaryTextColor(ctx);

        return StatefulBuilder(
          builder: (modalCtx, setModalState) {
            return Container(
              height: MediaQuery.of(ctx).size.height * 0.82,
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(ObsidianTokens.radius)),
                border: Border.all(color: ObsidianUITheme.getBorderColor(modalCtx)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.history_rounded, color: ObsidianUITheme.primaryAccent, size: 24),
                          const SizedBox(width: 10),
                          Text('Schema Revisions History', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: primaryTextColor)),
                        ],
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded),
                        color: ObsidianUITheme.getTertiaryTextColor(modalCtx),
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Inspect historical form schemas and restore past versions for ${_getKindLabel(_activeKind)}.',
                    style: TextStyle(fontSize: 13, color: secondaryTextColor),
                  ),
                  const SizedBox(height: 14),
                  Expanded(
                    child: FutureBuilder<List<ConfigRevisionModel>>(
                      future: historyFuture,
                      builder: (fbCtx, snapshot) {
                        if (snapshot.connectionState == ConnectionState.waiting) {
                          return Center(child: CircularProgressIndicator(color: ObsidianUITheme.primaryAccent));
                        }
                        final revisions = snapshot.data ?? [];
                        if (revisions.isEmpty) {
                          return Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.auto_stories_outlined, size: 48, color: ObsidianUITheme.primaryAccent),
                                const SizedBox(height: 12),
                                Text('No Historical Snapshots Recorded Yet', style: TextStyle(fontWeight: FontWeight.bold, color: primaryTextColor, fontSize: 16)),
                                const SizedBox(height: 4),
                                Text('Revisions are saved automatically whenever you update the form.', textAlign: TextAlign.center, style: TextStyle(color: secondaryTextColor, fontSize: 13)),
                              ],
                            ),
                          );
                        }

                        return Scrollbar(
                          controller: historyScrollCtrl,
                          thumbVisibility: true,
                          interactive: true,
                          child: ListView.separated(
                            controller: historyScrollCtrl,
                            physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
                            itemCount: revisions.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 10),
                            itemBuilder: (itemCtx, idx) {
                              final rev = revisions[idx];
                              final isLatest = idx == 0;
                              return Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: ObsidianUITheme.getSurfaceColor(itemCtx),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: isLatest ? ObsidianUITheme.primaryAccent : ObsidianUITheme.getBorderColor(itemCtx),
                                    width: isLatest ? 1.5 : 1,
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Row(
                                          children: [
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                              decoration: BoxDecoration(
                                                color: ObsidianUITheme.primaryAccent.withValues(alpha: 0.15),
                                                borderRadius: BorderRadius.circular(6),
                                              ),
                                              child: Text('v${rev.version}', style: TextStyle(color: ObsidianUITheme.primaryAccent, fontWeight: FontWeight.bold, fontSize: 12)),
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                rev.title,
                                                style: TextStyle(fontWeight: FontWeight.bold, color: primaryTextColor, fontSize: 14),
                                                overflow: TextOverflow.ellipsis,
                                                maxLines: 1,
                                              ),
                                            ),
                                          ],
                                        ),
                                        if (isLatest)
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(color: ObsidianUITheme.successGreen.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(6)),
                                            child: const Text('Active', style: TextStyle(color: ObsidianUITheme.successGreen, fontSize: 10, fontWeight: FontWeight.bold)),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      'Saved by ${rev.savedByUsername ?? "admin"} • ${rev.fieldCount} fields • ${rev.createdAt ?? "Unknown date"}',
                                      style: TextStyle(fontSize: 11, color: secondaryTextColor),
                                    ),
                                    if (rev.changeSummary != null && rev.changeSummary!.isNotEmpty) ...[
                                      const SizedBox(height: 4),
                                      Text('Summary: ${rev.changeSummary}', style: TextStyle(fontSize: 12, fontStyle: FontStyle.italic, color: primaryTextColor)),
                                    ],
                                    const SizedBox(height: 10),
                                    Row(
                                      children: [
                                        OutlinedButton.icon(
                                          style: OutlinedButton.styleFrom(
                                            visualDensity: VisualDensity.compact,
                                            side: BorderSide(color: ObsidianUITheme.getBorderColor(itemCtx)),
                                          ),
                                          icon: const Icon(Icons.code_rounded, size: 14),
                                          label: const Text('Inspect Schema', style: TextStyle(fontSize: 11)),
                                          onPressed: () async {
                                            final detail = await widget.apiService.fetchConfigRevisionDetail(rev.id);
                                            if (detail != null && itemCtx.mounted) {
                                              _showInspectSchemaDialog(itemCtx, detail.version, detail.configJson);
                                            }
                                          },
                                        ),
                                        if (!isLatest) ...[
                                          const SizedBox(width: 8),
                                          ElevatedButton.icon(
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: ObsidianUITheme.primaryAccent,
                                              visualDensity: VisualDensity.compact,
                                            ),
                                            icon: const Icon(Icons.restore_rounded, size: 14, color: Colors.white),
                                            label: const Text('Restore', style: TextStyle(fontSize: 11, color: Colors.white)),
                                            onPressed: () async {
                                              Navigator.of(ctx).pop();
                                              setState(() => _isLoading = true);
                                              final response = await widget.apiService.restoreConfigRevision(rev.id, _activeKind);
                                              if (!mounted) return;
                                              if (response.success && response.data != null) {
                                                await _loadConfigForKind(_activeKind);
                                                if (!mounted) return;
                                                ObsidianFeedback.showSuccess(
                                                  context,
                                                  title: 'Revision Restored',
                                                  message: 'Restored revision v${rev.version} successfully (HTTP ${response.statusCode ?? 200})',
                                                  statusCode: response.statusCode,
                                                );
                                              } else {
                                                _loadConfigForKind(_activeKind);
                                                ObsidianFeedback.showApiResponse(
                                                  context,
                                                  response,
                                                  actionName: 'Restore Revision v${rev.version}',
                                                );
                                              }
                                            },
                                          ),
                                        ],
                                      ],
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showMigrationModal() {
    final migrationScrollCtrl = ScrollController();
    final statusFuture = widget.apiService.fetchConfigMigrationStatus(_activeKind);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final isDark = ObsidianUITheme.isDark(ctx);
        final bg = isDark ? const Color(0xFF0E0E11) : Colors.white;
        final primaryTextColor = ObsidianUITheme.getPrimaryTextColor(ctx);
        final secondaryTextColor = ObsidianUITheme.getSecondaryTextColor(ctx);
        final borderColor = ObsidianUITheme.getBorderColor(ctx);

        final Map<String, String> keyActions = {};
        final Map<String, String> keyTargets = {};
        final Map<String, dynamic> defaultVals = {};
        ConfigMigrationPreviewModel? previewData;
        int previewIndex = 0;
        bool isMigrating = false;
        bool isLoadingPreview = false;
        bool initialPreviewRequested = false;
        bool defaultsInitialized = false;

        return StatefulBuilder(
          builder: (modalCtx, setModalState) {
            void fetchPreview(ConfigSchemaStatusModel status) async {
              setModalState(() => isLoadingPreview = true);
              final mappings = status.dataKeys.map((k) {
                return {
                  'oldKey': k,
                  'newKey': keyActions[k] == 'map' ? (keyTargets[k] ?? k) : null,
                  'action': keyActions[k] ?? 'map',
                };
              }).toList();

              final prev = await widget.apiService.previewConfigMigration(_activeKind, mappings, defaultVals);
              setModalState(() {
                previewData = prev;
                previewIndex = 0;
                isLoadingPreview = false;
              });
            }

            return Container(
              height: MediaQuery.of(ctx).size.height * 0.90,
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(ObsidianTokens.radius)),
                border: Border.all(color: borderColor),
              ),
              child: FutureBuilder<ConfigSchemaStatusModel?>(
                future: statusFuture,
                builder: (fbCtx, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return Center(child: CircularProgressIndicator(color: ObsidianUITheme.primaryAccent));
                  }
                  final status = snapshot.data;
                  if (status == null) {
                    return Center(
                      child: Text('Failed to load migration status from server.', style: TextStyle(color: ObsidianUITheme.errorRed)),
                    );
                  }

                  // Deduplicate configFields so DropdownButtonFormField never receives duplicate values.
                  final seenCfgIds = <String>{};
                  final uniqueConfigFields = status.configFields
                      .where((f) => seenCfgIds.add(f.id))
                      .toList();

                  // Initialize defaults once
                  if (!defaultsInitialized) {
                    defaultsInitialized = true;
                    for (final k in status.dataKeys) {
                      keyActions.putIfAbsent(k, () => status.unmatchedDataKeys.contains(k) ? 'keep' : 'map');
                      final defaultTarget = uniqueConfigFields.any((f) => f.id == k)
                          ? k
                          : (uniqueConfigFields.isNotEmpty ? uniqueConfigFields.first.id : k);
                      keyTargets.putIfAbsent(k, () => defaultTarget);
                    }
                  }

                  // Auto-load initial preview once status is loaded
                  if (!initialPreviewRequested) {
                    initialPreviewRequested = true;
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      fetchPreview(status);
                    });
                  }

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.transform_rounded, color: ObsidianUITheme.primaryAccent, size: 24),
                              const SizedBox(width: 10),
                              Text('Config Data Migration', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: primaryTextColor)),
                            ],
                          ),
                          IconButton(
                            icon: const Icon(Icons.close_rounded),
                            color: ObsidianUITheme.getTertiaryTextColor(modalCtx),
                            onPressed: () => Navigator.of(ctx).pop(),
                          ),
                        ],
                      ),
                      Text(
                        'Migrate stored scouting records into your new form configuration format.',
                        style: TextStyle(fontSize: 12, color: secondaryTextColor),
                      ),
                      const SizedBox(height: 12),

                      // Metrics Overview Grid
                      Row(
                        children: [
                          _buildMetricCard('Records', '${status.entryCount}', ObsidianUITheme.defaultPrimaryAccent, modalCtx),
                          const SizedBox(width: 8),
                          _buildMetricCard('Legacy Keys', '${status.unmatchedDataKeys.length}', ObsidianUITheme.warningOrange, modalCtx),
                          const SizedBox(width: 8),
                          _buildMetricCard('New Fields', '${status.newConfigKeys.length}', ObsidianUITheme.primaryAccent, modalCtx),
                        ],
                      ),
                      const SizedBox(height: 14),

                      Expanded(
                        child: Scrollbar(
                          controller: migrationScrollCtrl,
                          thumbVisibility: true,
                          interactive: true,
                          child: SingleChildScrollView(
                            controller: migrationScrollCtrl,
                            physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
                            padding: const EdgeInsets.only(right: 6),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Key Mapping Section
                                Text('Field Key Mappings', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: primaryTextColor)),
                                const SizedBox(height: 6),
                                if (status.dataKeys.isEmpty)
                                  Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: ObsidianUITheme.getSurfaceColor(modalCtx),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: borderColor),
                                    ),
                                    child: Text('No existing stored records found for ${_getKindLabel(_activeKind)}.', style: TextStyle(color: secondaryTextColor, fontSize: 12)),
                                  )
                                else
                                  ListView.separated(
                                    shrinkWrap: true,
                                    physics: const NeverScrollableScrollPhysics(),
                                    itemCount: status.dataKeys.length,
                                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                                    itemBuilder: (c, idx) {
                                      final k = status.dataKeys[idx];
                                      final isUnmatched = status.unmatchedDataKeys.contains(k);
                                      final action = keyActions[k] ?? 'map';
                                      final target = keyTargets[k] ?? k;

                                      return Container(
                                        padding: const EdgeInsets.all(10),
                                        decoration: BoxDecoration(
                                          color: ObsidianUITheme.getSurfaceColor(modalCtx),
                                          borderRadius: BorderRadius.circular(ObsidianTokens.radiusPill),
                                          border: Border.all(color: isUnmatched ? ObsidianUITheme.warningOrange.withValues(alpha: 0.5) : borderColor),
                                        ),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    k,
                                                    style: TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.bold, fontSize: 13, color: isUnmatched ? ObsidianUITheme.warningOrange : primaryTextColor),
                                                    overflow: TextOverflow.ellipsis,
                                                  ),
                                                ),
                                                DropdownButton<String>(
                                                  value: action,
                                                  isDense: true,
                                                  dropdownColor: ObsidianUITheme.getSurfaceColor(modalCtx),
                                                  style: TextStyle(fontSize: 12, color: primaryTextColor),
                                                  items: [
                                                    if (uniqueConfigFields.isNotEmpty)
                                                      const DropdownMenuItem(value: 'map', child: Text('Map to Field')),
                                                    const DropdownMenuItem(value: 'keep', child: Text('Keep as-is')),
                                                    const DropdownMenuItem(value: 'delete', child: Text('Delete')),
                                                  ],
                                                  onChanged: (val) {
                                                    if (val != null) {
                                                      setModalState(() {
                                                        keyActions[k] = val;
                                                        if (val == 'map' && uniqueConfigFields.isNotEmpty &&
                                                            !uniqueConfigFields.any((f) => f.id == keyTargets[k])) {
                                                          keyTargets[k] = uniqueConfigFields.first.id;
                                                        }
                                                      });
                                                      fetchPreview(status);
                                                    }
                                                  },
                                                ),
                                              ],
                                            ),
                                            if (action == 'map' && uniqueConfigFields.isNotEmpty) ...[
                                              const SizedBox(height: 6),
                                              DropdownButtonFormField<String>(
                                                initialValue: uniqueConfigFields.any((f) => f.id == target) ? target : uniqueConfigFields.first.id,
                                                isDense: true,
                                                dropdownColor: ObsidianUITheme.getSurfaceColor(modalCtx),
                                                style: TextStyle(fontSize: 12, color: primaryTextColor),
                                                decoration: InputDecoration(
                                                  labelText: 'Target Config Field',
                                                  isDense: true,
                                                  enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                                                ),
                                                items: uniqueConfigFields.map((f) {
                                                  return DropdownMenuItem(value: f.id, child: Text('${f.label} (${f.id})'));
                                                }).toList(),
                                                onChanged: (val) {
                                                  if (val != null) {
                                                    setModalState(() => keyTargets[k] = val);
                                                    fetchPreview(status);
                                                  }
                                                },
                                              ),
                                            ],
                                          ],
                                        ),
                                      );
                                    },
                                  ),

                                // New Fields Backfill Section
                                if (status.newConfigKeys.isNotEmpty) ...[
                                  const SizedBox(height: 16),
                                  Text('New Fields Default Backfill', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: primaryTextColor)),
                                  const SizedBox(height: 6),
                                  ...status.newConfigKeys.map((nk) {
                                    final field = status.configFields.firstWhere((f) => f.id == nk, orElse: () => ScoutingFieldModel(id: nk, label: nk, type: 'text'));
                                    return Padding(
                                      padding: const EdgeInsets.only(bottom: 8),
                                      child: TextFormField(
                                        style: TextStyle(fontSize: 12, color: primaryTextColor),
                                        decoration: InputDecoration(
                                          labelText: '${field.label} ($nk) default value',
                                          isDense: true,
                                          enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                                        ),
                                        onChanged: (val) {
                                          defaultVals[nk] = val;
                                        },
                                      ),
                                    );
                                  }),
                                ],

                                // Transformation Preview Section
                                const SizedBox(height: 18),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(Icons.visibility_rounded, size: 18, color: ObsidianUITheme.primaryAccent),
                                        const SizedBox(width: 6),
                                        Text('Transformation Preview', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: primaryTextColor)),
                                      ],
                                    ),
                                    TextButton.icon(
                                      icon: isLoadingPreview
                                          ? const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2))
                                          : const Icon(Icons.refresh_rounded, size: 15),
                                      label: Text(isLoadingPreview ? 'Updating...' : 'Update Preview', style: const TextStyle(fontSize: 12)),
                                      onPressed: isLoadingPreview ? null : () => fetchPreview(status),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),

                                if (isLoadingPreview)
                                  Container(
                                    padding: const EdgeInsets.all(20),
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: ObsidianUITheme.getSurfaceColor(modalCtx),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: borderColor),
                                    ),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: ObsidianUITheme.primaryAccent)),
                                        const SizedBox(width: 12),
                                        Text('Generating live preview...', style: TextStyle(color: secondaryTextColor, fontSize: 13)),
                                      ],
                                    ),
                                  )
                                else if (previewData != null && previewData!.samples.isNotEmpty) ...[
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        'Sample ${previewIndex + 1} of ${previewData!.samples.length}',
                                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: ObsidianUITheme.primaryAccent),
                                      ),
                                      Row(
                                        children: [
                                          IconButton(
                                            icon: const Icon(Icons.arrow_back_ios_rounded, size: 14),
                                            onPressed: previewIndex > 0 ? () => setModalState(() => previewIndex--) : null,
                                          ),
                                          IconButton(
                                            icon: const Icon(Icons.arrow_forward_ios_rounded, size: 14),
                                            onPressed: previewIndex < previewData!.samples.length - 1 ? () => setModalState(() => previewIndex++) : null,
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: isDark ? const Color(0xFF0A0F1D) : const Color(0xFF0E0E11),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: ObsidianUITheme.primaryAccent.withValues(alpha: 0.3)),
                                    ),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Container(
                                              width: 8,
                                              height: 8,
                                              decoration: const BoxDecoration(color: ObsidianUITheme.successGreen, shape: BoxShape.circle),
                                            ),
                                            const SizedBox(width: 6),
                                            const Text('Migrated Schema Output', style: TextStyle(color: ObsidianUITheme.successGreen, fontSize: 11, fontWeight: FontWeight.bold)),
                                          ],
                                        ),
                                        const SizedBox(height: 8),
                                        SelectableText(
                                          const JsonEncoder.withIndent('  ').convert(previewData!.samples[previewIndex].after),
                                          style: const TextStyle(fontFamily: 'monospace', fontSize: 11.5, color: ObsidianUITheme.successGreen, height: 1.35),
                                        ),
                                      ],
                                    ),
                                  ),
                                ] else if (status.entryCount == 0)
                                  Container(
                                    padding: const EdgeInsets.all(16),
                                    decoration: BoxDecoration(
                                      color: ObsidianUITheme.getSurfaceColor(modalCtx),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: borderColor),
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(Icons.info_outline_rounded, color: ObsidianUITheme.primaryAccent, size: 20),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            'No scouting records exist for ${_getKindLabel(_activeKind)}. Future records will be saved automatically with the current schema.',
                                            style: TextStyle(color: secondaryTextColor, fontSize: 12),
                                          ),
                                        ),
                                      ],
                                    ),
                                  )
                                else
                                  Container(
                                    padding: const EdgeInsets.all(16),
                                    decoration: BoxDecoration(
                                      color: ObsidianUITheme.getSurfaceColor(modalCtx),
                                      borderRadius: BorderRadius.circular(ObsidianTokens.radius),
                                      border: Border.all(color: borderColor),
                                    ),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text('No preview sample available.', style: TextStyle(color: secondaryTextColor, fontSize: 12)),
                                        TextButton(
                                          onPressed: () => fetchPreview(status),
                                          child: const Text('Generate Sample'),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),

                      // Execute Migration Button
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: ObsidianUITheme.primaryAccent,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          icon: isMigrating
                              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                              : const Icon(Icons.bolt_rounded, color: Colors.white),
                          label: Text(isMigrating ? 'Migrating Records...' : 'Execute Data Migration', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                          onPressed: isMigrating
                              ? null
                              : () async {
                                  setModalState(() => isMigrating = true);

                                  final mappings = status.dataKeys.map((k) {
                                    return {
                                      'oldKey': k,
                                      'newKey': keyActions[k] == 'map' ? keyTargets[k] : null,
                                      'action': keyActions[k] ?? 'map',
                                    };
                                  }).toList();

                                  final response = await widget.apiService.applyConfigMigration(_activeKind, mappings, defaultVals);
                                  setModalState(() => isMigrating = false);

                                  if (response.success && response.data != null && response.data!.success) {
                                    if (ctx.mounted) {
                                      Navigator.of(ctx).pop();
                                    }
                                    if (!mounted) return;
                                    ObsidianFeedback.showSuccess(
                                      context,
                                      title: 'Migration Succeeded',
                                      message: 'Successfully migrated ${response.data!.migratedCount} records for ${_getKindLabel(_activeKind)} (HTTP ${response.statusCode ?? 200})',
                                      statusCode: response.statusCode,
                                    );
                                  } else {
                                    if (!mounted) return;
                                    ObsidianFeedback.showError(
                                      context,
                                      title: 'Migration Failed',
                                      message: response.message != null && response.message!.isNotEmpty
                                          ? response.message!
                                          : 'Migration encountered an error on the server.',
                                      statusCode: response.statusCode,
                                      isOffline: response.isOffline,
                                    );
                                  }
                                },
                        ),
                      ),
                    ],
                  );
                },
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildMetricCard(String label, String value, Color color, BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: ObsidianUITheme.getSurfaceColor(context),
          borderRadius: BorderRadius.circular(ObsidianTokens.radiusPill),
          border: Border.all(color: ObsidianUITheme.getBorderColor(context)),
        ),
        child: Column(
          children: [
            Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: color)),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(fontSize: 11, color: ObsidianUITheme.getSecondaryTextColor(context)),
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
            ),
          ],
        ),
      ),
    );
  }

  void _handleExport() {
    _syncVisualToRaw();
    Clipboard.setData(ClipboardData(text: _rawJsonController.text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.copy_rounded, color: Colors.white, size: 18),
            const SizedBox(width: 8),
            Text('${_getKindLabel(_activeKind)} JSON copied to clipboard!'),
          ],
        ),
        backgroundColor: ObsidianUITheme.secondaryAccent,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _handleImport() {
    final importCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: ObsidianUITheme.getSurfaceColor(ctx),
        title: Text('Import Config JSON', style: TextStyle(color: ObsidianUITheme.getPrimaryTextColor(ctx))),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Paste your scouting configuration JSON below:', style: TextStyle(color: ObsidianUITheme.getSecondaryTextColor(ctx), fontSize: 13)),
            const SizedBox(height: 12),
            TextField(
              controller: importCtrl,
              maxLines: 8,
              style: TextStyle(fontFamily: 'monospace', fontSize: 12, color: ObsidianUITheme.getPrimaryTextColor(ctx)),
              decoration: InputDecoration(
                hintText: '{\n  "version": 1,\n  "title": "ObsidianScout",\n  "fields": [...]\n}',
                hintStyle: TextStyle(color: ObsidianUITheme.getTertiaryTextColor(ctx)),
                enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: ObsidianUITheme.getBorderColor(ctx))),
                focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: ObsidianUITheme.primaryAccent)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(ctx.tr('events.cancel'), style: TextStyle(color: ObsidianUITheme.getTertiaryTextColor(ctx))),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: ObsidianUITheme.primaryAccent),
            onPressed: () {
              try {
                final text = importCtrl.text.trim();
                final Map<String, dynamic> decoded = jsonDecode(text);
                final model = ScoutingConfigModel.fromJson(decoded);
                setState(() {
                  _currentConfig = model;
                  _titleController.text = model.title;
                  _versionController.text = model.version.toString();
                  _rawJsonController.text = const JsonEncoder.withIndent('  ').convert(model.toJson());
                });
                _commitLive(model.toJson());
                Navigator.of(ctx).pop();
                ScaffoldMessenger.of(ctx).showSnackBar(
                  SnackBar(content: Text('Config JSON imported successfully!'), backgroundColor: ObsidianUITheme.primaryAccent),
                );
              } catch (e) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  SnackBar(content: Text('Invalid JSON: $e'), backgroundColor: ObsidianUITheme.errorRed),
                );
              }
            },
            child: const Text('Import', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }


  @override
  Widget build(BuildContext context) {
    final primaryTextColor = ObsidianUITheme.getPrimaryTextColor(context);
    final secondaryTextColor = ObsidianUITheme.getSecondaryTextColor(context);

    return ObsidianActionBarLayout(
      bar: _isLoading ? null : _buildPinnedSaveBar(),
      body: SingleChildScrollView(
      physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
      padding: const EdgeInsets.fromLTRB(16.0, 4.0, 16.0, 12.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top Header Card
          ObsidianGlassCard(
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: ObsidianUITheme.primaryAccent.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(ObsidianTokens.radius),
                  ),
                  child: Icon(Icons.tune_rounded, color: ObsidianUITheme.primaryAccent, size: 28),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Admin Settings & Form Editor',
                        style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold, color: primaryTextColor),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Customize forms, API keys, and user role page permissions',
                        style: TextStyle(fontSize: 12, color: secondaryTextColor),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Top-Level Navigation Tabs (Scouting configs, API keys, Permissions)
          Row(
            children: [
              _buildTopLevelTab('config', 'Scouting configs', Icons.format_list_bulleted_rounded),
              const SizedBox(width: 6),
              _buildTopLevelTab('api', 'API keys', Icons.api_rounded),
              const SizedBox(width: 6),
              _buildTopLevelTab('permissions', 'Permissions', Icons.security_rounded),
              const SizedBox(width: 6),
              _buildTopLevelTab('integrations', context.tr('slack.tab', 'Integrations'), Icons.hub_rounded),
            ],
          ),
          const SizedBox(height: 14),

          if (_activeMainTab == 'config') ...[
            // Sub-tabs for Form Kinds (Game, Pit, Qualitative)
            Row(
              children: [
                _buildKindTab('game', 'Game form', _activeKind == 'game'),
                const SizedBox(width: 6),
                _buildKindTab('pit', 'Pit form', _activeKind == 'pit'),
                const SizedBox(width: 6),
                _buildKindTab('qual', 'Qualitative form', _activeKind == 'qual'),
              ],
            ),
            const SizedBox(height: 10),

            // Mode Toggle (Visual Editor vs Raw JSON)
            _buildEditorModeSwitcher(),
            if (_collab != null) ...[
              const SizedBox(height: 10),
              _buildLiveStatusBar(),
            ],
            const SizedBox(height: 14),
          ],

          if (_isLoading)
            Center(
              child: Padding(
                padding: EdgeInsets.all(40),
                child: CircularProgressIndicator(color: ObsidianUITheme.primaryAccent),
              ),
            )
          else if (_activeMainTab == 'api')
            _buildApiSettingsEditor()
          else if (_activeMainTab == 'permissions')
            _buildPermissionsEditor()
          else if (_activeMainTab == 'integrations')
            SlackIntegrationEditor(apiService: widget.apiService)
          else if (_isRawMode)
            _buildRawEditor()
          else if (_isCanvasMode && _activeKind == 'game')
            _buildCanvasEditor()
          else
            _buildVisualEditor(),

          if (_activeMainTab == 'config') ...[
            const SizedBox(height: 14),
            _buildBottomActionBar(),
          ],
        ],
      ),
      ),
    );
  }

  /// The Save button for the open tab, pinned under the page so it is always in reach.
  Widget? _buildPinnedSaveBar() {
    Widget saveButton({required bool saving, required String label, required VoidCallback? onPressed}) {
      return ElevatedButton.icon(
        style: ElevatedButton.styleFrom(
          backgroundColor: ObsidianUITheme.primaryAccent,
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 18),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(ObsidianTokens.radius)),
        ),
        icon: saving
            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
            : const Icon(Icons.save_rounded, color: Colors.white, size: 20),
        label: Text(
          saving ? 'Saving...' : label,
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
          overflow: TextOverflow.ellipsis,
          maxLines: 1,
        ),
        onPressed: saving ? null : onPressed,
      );
    }

    switch (_activeMainTab) {
      case 'config':
        final collab = _collab;
        final live = _collabStatus == CollabStatus.live;
        final readOnly = _collabStatus == CollabStatus.readonly;
        return ObsidianActionBar(
          reserveBottomNav: true,
          isBarsVisible: widget.isBarsVisible,
          uiMode: widget.apiService.uiMode,
          isSaving: _isSaving,
          isLive: live,
          liveText: 'Changes sync automatically - Save version records a snapshot',
          isDirty: collab == null ? null : () => !collab.isLive && collab.hasUnsavedChanges,
          primary: saveButton(
            saving: _isSaving,
            label: live ? 'Save version' : 'Save config',
            onPressed: readOnly ? null : _handleSave,
          ),
        );
      case 'api':
        return ObsidianActionBar(
          reserveBottomNav: true,
          isBarsVisible: widget.isBarsVisible,
          uiMode: widget.apiService.uiMode,
          isSaving: _isSavingSettings,
          isDirty: () => _savedApiSnapshot != null && _apiSnapshot() != _savedApiSnapshot,
          primary: saveButton(saving: _isSavingSettings, label: 'Save API settings', onPressed: _handleSaveSettings),
        );
      case 'permissions':
        return ObsidianActionBar(
          reserveBottomNav: true,
          isBarsVisible: widget.isBarsVisible,
          uiMode: widget.apiService.uiMode,
          isSaving: _isSavingPermissions,
          isDirty: () => _savedPermissionsSnapshot != null && _permissionsSnapshot() != _savedPermissionsSnapshot,
          primary: saveButton(saving: _isSavingPermissions, label: 'Save permissions', onPressed: _handleSavePermissions),
        );
      default:
        return null;
    }
  }

  Widget _buildTopLevelTab(String tabId, String label, IconData icon) {
    final isActive = _activeMainTab == tabId;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          if (_activeMainTab != tabId) {
            if (_activeMainTab == 'config') _stopLiveEditing();
            setState(() => _activeMainTab = tabId);
            _loadCurrentTabData();
          }
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          decoration: BoxDecoration(
            color: isActive ? ObsidianUITheme.primaryAccent.withValues(alpha: 0.25) : ObsidianUITheme.getSurfaceColor(context),
            borderRadius: BorderRadius.circular(ObsidianTokens.radius),
            border: Border.all(
              color: isActive ? ObsidianUITheme.primaryAccent : ObsidianUITheme.getBorderColor(context),
              width: isActive ? 1.5 : 1,
            ),
          ),
          alignment: Alignment.center,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: isActive ? ObsidianUITheme.primaryAccent : ObsidianUITheme.getSecondaryTextColor(context)),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(
                    color: isActive ? ObsidianUITheme.primaryAccent : ObsidianUITheme.getPrimaryTextColor(context),
                    fontWeight: isActive ? FontWeight.bold : FontWeight.w500,
                    fontSize: 12.0,
                  ),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildKindTab(String kind, String label, bool isActive) {
    return Expanded(
      child: GestureDetector(
        onTap: () {
          if (_activeKind != kind) {
            setState(() => _activeKind = kind);
            _loadConfigForKind(kind);
          }
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          decoration: BoxDecoration(
            color: isActive ? ObsidianUITheme.primaryAccent.withValues(alpha: 0.2) : ObsidianUITheme.getSurfaceColor(context),
            borderRadius: BorderRadius.circular(ObsidianTokens.radiusPill),
            border: Border.all(
              color: isActive ? ObsidianUITheme.primaryAccent : ObsidianUITheme.getBorderColor(context),
              width: isActive ? 1.5 : 1,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              color: isActive ? ObsidianUITheme.primaryAccent : ObsidianUITheme.getPrimaryTextColor(context),
              fontWeight: isActive ? FontWeight.bold : FontWeight.w500,
              fontSize: 12,
            ),
            overflow: TextOverflow.ellipsis,
            maxLines: 1,
          ),
        ),
      ),
    );
  }

  /// Leaves the raw JSON editor, if open; false (with a message) when its JSON doesn't parse.
  bool _leaveRawMode() {
    if (!_isRawMode) return true;
    if (_syncRawToVisual()) {
      _isRawMode = false;
      return true;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Fix syntax error before switching: $_rawJsonError'), backgroundColor: ObsidianUITheme.errorRed),
    );
    return false;
  }

  Widget _buildEditorModeSwitcher() {
    final isDark = ObsidianUITheme.isDark(context);
    final secondaryTextColor = ObsidianUITheme.getSecondaryTextColor(context);
    final borderColor = ObsidianUITheme.getBorderColor(context);
    final canvasAllowed = _activeKind == 'game';
    final mode = _isRawMode ? 'raw' : (_isCanvasMode && canvasAllowed ? 'canvas' : 'visual');

    Widget segment(String id, IconData icon, String label, VoidCallback onTap) {
      final active = mode == id;
      return Expanded(
        child: GestureDetector(
          onTap: active ? null : onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: active ? ObsidianUITheme.primaryAccent : Colors.transparent,
              borderRadius: BorderRadius.circular(ObsidianTokens.radiusPill),
            ),
            alignment: Alignment.center,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 16, color: active ? Colors.white : secondaryTextColor),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(label,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: active ? Colors.white : secondaryTextColor, fontWeight: FontWeight.bold, fontSize: 13)),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF16161A) : const Color(0xFFE2DFD8),
        borderRadius: BorderRadius.circular(ObsidianTokens.radius),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        children: [
          segment('visual', Icons.widgets_rounded, 'Visual Editor', () {
            if (_leaveRawMode()) setState(() => _isCanvasMode = false);
          }),
          segment('raw', Icons.code_rounded, 'Raw JSON', () {
            _syncVisualToRaw();
            setState(() {
              _isRawMode = true;
              _isCanvasMode = false;
            });
          }),
          if (canvasAllowed)
            segment('canvas', Icons.dashboard_customize_rounded, 'Canvas', () {
              if (_leaveRawMode()) setState(() => _isCanvasMode = true);
            }),
        ],
      ),
    );
  }

  Widget _buildVisualEditor() {
    final primaryTextColor = ObsidianUITheme.getPrimaryTextColor(context);
    final secondaryTextColor = ObsidianUITheme.getSecondaryTextColor(context);
    final borderColor = ObsidianUITheme.getBorderColor(context);

    final fields = _currentConfig.fields;
    final hasManualSections = fields.any((f) => _canonicalizeFieldType(f.type) == 'section');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Notice banner
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: ObsidianUITheme.primaryAccent.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(ObsidianTokens.radiusPill),
            border: Border.all(color: ObsidianUITheme.primaryAccent.withValues(alpha: 0.2)),
          ),
          child: Row(
            children: [
              Icon(Icons.info_outline_rounded, size: 18, color: ObsidianUITheme.primaryAccent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Build your scouting form visually. Create fields, labels, ratings, and reorder elements using simple forms.',
                  style: TextStyle(color: primaryTextColor, fontSize: 12),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Metadata Card (Title & Version)
        ObsidianGlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextFormField(
                      controller: _titleController,
                      style: TextStyle(color: primaryTextColor, fontSize: 14),
                      decoration: InputDecoration(
                        labelText: 'Config Title',
                        hintText: 'e.g. Season 2026',
                        labelStyle: TextStyle(color: secondaryTextColor, fontSize: 12),
                        isDense: true,
                        enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                        focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: ObsidianUITheme.primaryAccent)),
                      ),
                      onChanged: (_) => _syncVisualToRaw(),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 1,
                    child: TextFormField(
                      controller: _versionController,
                      keyboardType: TextInputType.number,
                      style: TextStyle(color: primaryTextColor, fontSize: 14),
                      decoration: InputDecoration(
                        labelText: 'Config Version',
                        labelStyle: TextStyle(color: secondaryTextColor, fontSize: 12),
                        isDense: true,
                        enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                        focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: ObsidianUITheme.primaryAccent)),
                      ),
                      onChanged: (_) => _syncVisualToRaw(),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        // Qualitative Only Settings Card
        if (_activeKind == 'qual') ...[
          const SizedBox(height: 12),
          ObsidianGlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SwitchListTile(
                  title: Text('Enable Robot Role Collection', style: TextStyle(color: primaryTextColor, fontSize: 13, fontWeight: FontWeight.w600)),
                  value: _currentConfig.enableRobotRoleCollection,
                  activeThumbColor: ObsidianUITheme.primaryAccent,
                  contentPadding: EdgeInsets.zero,
                  onChanged: (val) {
                    setState(() {
                      _currentConfig = _currentConfig.copyWith(enableRobotRoleCollection: val);
                    });
                    _syncVisualToRaw();
                  },
                ),
                Text(
                  'When enabled, scouters can select one or more roles (Cycling, Stealing, Scoring, Feeding, Defending, N/C) for the robot on the qualitative scouting form.',
                  style: TextStyle(color: secondaryTextColor, fontSize: 11),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),

        // Form Fields Header and Add Buttons
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            Text(
              'Form Fields (${fields.length})',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: primaryTextColor),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    side: BorderSide(color: ObsidianUITheme.getBorderColor(context)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(ObsidianTokens.radiusPill)),
                  ),
                  icon: Icon(Icons.title_rounded, size: 16, color: ObsidianUITheme.primaryAccent),
                  label: Text('+ Add Section Header', style: TextStyle(color: ObsidianUITheme.primaryAccent, fontSize: 11.5, fontWeight: FontWeight.bold)),
                  onPressed: _addSectionHeader,
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: ObsidianUITheme.primaryAccent,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  icon: const Icon(Icons.add_rounded, size: 16, color: Colors.white),
                  label: const Text('+ Add Field', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11.5)),
                  onPressed: _addField,
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 10),

        if (fields.isEmpty)
          Container(
            padding: const EdgeInsets.all(28),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: ObsidianUITheme.getSurfaceColor(context),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: borderColor),
            ),
            child: Column(
              children: [
                Icon(Icons.format_list_bulleted_rounded, size: 36, color: ObsidianUITheme.getTertiaryTextColor(context)),
                const SizedBox(height: 8),
                Text('No fields configured yet.', style: TextStyle(color: secondaryTextColor, fontSize: 13)),
                const SizedBox(height: 4),
                Text("Tap '+ Add Field' or '+ Add Section Header' above to start building your form.", style: TextStyle(color: ObsidianUITheme.getTertiaryTextColor(context), fontSize: 11.5)),
              ],
            ),
          )
        else if (hasManualSections || !_supportsPhases)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (int index = 0; index < fields.length; index++) ...[
                _liveCard(index, _buildFieldCard(fields[index], index)),
                if (index < fields.length - 1) const SizedBox(height: 12),
              ],
            ],
          )
        else
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ..._buildPhaseGroupedCards('auto', 'Auto'),
              ..._buildPhaseGroupedCards('teleop', 'Teleop'),
              ..._buildPhaseGroupedCards('endgame', 'Endgame'),
              ..._buildPhaseGroupedCards('postmatch', 'Post Match'),
            ],
          ),
      ],
    );
  }

  List<Widget> _buildPhaseGroupedCards(String phaseKey, String phaseTitle) {
    final fields = _currentConfig.fields;
    final groupFields = fields.where((f) {
      final p = (f.phase ?? '').toLowerCase().trim();
      if (phaseKey == 'teleop') {
        return p == 'teleop' || p.isEmpty || p == 'general';
      }
      return p == phaseKey;
    }).toList();

    if (groupFields.isEmpty) return [];

    return [
      Container(
        margin: const EdgeInsets.only(top: 14, bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: ObsidianUITheme.primaryAccent.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(ObsidianTokens.radiusPill),
          border: Border(left: BorderSide(color: ObsidianUITheme.primaryAccent, width: 3)),
        ),
        child: Row(
          children: [
            Icon(Icons.layers_rounded, size: 16, color: ObsidianUITheme.primaryAccent),
            const SizedBox(width: 8),
            Text(phaseTitle, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: ObsidianUITheme.primaryAccent)),
          ],
        ),
      ),
      for (final f in groupFields) ...[
        _liveCard(fields.indexOf(f), _buildFieldCard(f, fields.indexOf(f))),
        const SizedBox(height: 12),
      ],
    ];
  }

  Widget _buildLiveStatusBar() {
    final (Color dot, String text) = switch (_collabStatus) {
      CollabStatus.live => (Colors.greenAccent.shade400, 'Live — changes save automatically'),
      CollabStatus.readonly => (Colors.greenAccent.shade400, 'Live — view only'),
      CollabStatus.connecting => (ObsidianUITheme.warningOrange, 'Connecting to live editing…'),
      CollabStatus.reconnecting => (ObsidianUITheme.warningOrange, 'Reconnecting… your changes are kept'),
      CollabStatus.offline => (ObsidianUITheme.errorRed, 'Offline — your changes are kept; tap Save to save them'),
    };
    final mySid = _collab?.sid;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: ObsidianUITheme.getSurfaceColor(context),
        borderRadius: BorderRadius.circular(ObsidianTokens.radiusPill),
        border: Border.all(color: ObsidianUITheme.getBorderColor(context)),
      ),
      child: Row(
        children: [
          Container(width: 8, height: 8, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, style: TextStyle(color: ObsidianUITheme.getSecondaryTextColor(context), fontSize: 12)),
          ),
          for (final editor in _collabEditors.take(6))
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: Tooltip(
                message: '${editor.username} (Team ${editor.teamNumber})${editor.sid == mySid ? ' — you' : ''}',
                child: CircleAvatar(
                  radius: 12,
                  backgroundColor: ObsidianUITheme.primaryAccent.withValues(alpha: editor.sid == mySid ? 0.45 : 1),
                  child: Text(
                    editor.username.length >= 2 ? editor.username.substring(0, 2).toUpperCase() : editor.username.toUpperCase(),
                    style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Gives a field card a stable identity across live edits (so its inputs follow it when fields move),
  /// reports which card the user is in, and shows who else is editing it.
  Widget _liveCard(int index, Widget card) {
    if (_collab == null || index < 0 || index >= _viewKeys.length) return card;
    final key = _viewKeys[index];
    final others = _collabEditors.where((e) => e.focus == key && e.sid != _collab?.sid).toList();
    return Focus(
      key: ValueKey('live-card-$key'),
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (hasFocus) => _onCardFocusChange(key, hasFocus),
      // Same widget structure whether or not someone else is here, so the card's inputs keep their state.
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: others.isEmpty ? Colors.transparent : ObsidianUITheme.warningOrange.withValues(alpha: 0.8), width: 2),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: others.isEmpty ? EdgeInsets.zero : const EdgeInsets.fromLTRB(10, 6, 10, 0),
              child: Wrap(
                spacing: 6,
                children: [
                  for (final e in others)
                    Text('${e.username} is editing', style: const TextStyle(color: ObsidianUITheme.warningOrange, fontSize: 11, fontWeight: FontWeight.w600)),
                ],
              ),
            ),
            card,
          ],
        ),
      ),
    );
  }

  Widget _buildFieldCard(ScoutingFieldModel field, int index) {
    final isDark = ObsidianUITheme.isDark(context);
    final primaryTextColor = ObsidianUITheme.getPrimaryTextColor(context);
    final secondaryTextColor = ObsidianUITheme.getSecondaryTextColor(context);
    final borderColor = ObsidianUITheme.getBorderColor(context);
    final canonicalType = _canonicalizeFieldType(field.type);
    final isSection = canonicalType == 'section';

    Color badgeColor;
    switch (canonicalType) {
      case 'counter':
      case 'number':
        badgeColor = ObsidianUITheme.defaultPrimaryAccent;
        break;
      case 'rating':
        badgeColor = ObsidianUITheme.warningOrange;
        break;
      case 'checkbox':
        badgeColor = ObsidianUITheme.successGreen;
        break;
      case 'select':
        badgeColor = Colors.purpleAccent;
        break;
      case 'section':
        badgeColor = ObsidianUITheme.primaryAccent;
        break;
      default:
        badgeColor = Colors.blueGrey;
    }

    final displayTitle = field.label.isNotEmpty
        ? field.label
        : (isSection ? 'Section ${index + 1}' : 'Field ${index + 1}');

    return Container(
      decoration: BoxDecoration(
        color: isSection
            ? (isDark ? const Color(0xFF1E2640) : const Color(0xFFEEF2FF))
            : ObsidianUITheme.getSurfaceColor(context),
        borderRadius: BorderRadius.circular(ObsidianTokens.radius),
        border: Border.all(
          color: isSection ? ObsidianUITheme.primaryAccent.withValues(alpha: 0.5) : borderColor,
          width: isSection ? 1.5 : 1,
        ),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Card Header
          Row(
            children: [
              Expanded(
                child: Text(
                  displayTitle,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    color: isSection ? ObsidianUITheme.primaryAccent : primaryTextColor,
                  ),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  isSection ? 'section header' : canonicalType,
                  style: TextStyle(color: isDark ? badgeColor : ObsidianUITheme.primaryAccent, fontSize: 10, fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                icon: const Icon(Icons.arrow_upward_rounded, size: 16),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                color: index > 0 ? primaryTextColor : ObsidianUITheme.getTertiaryTextColor(context),
                onPressed: index > 0 ? () => _moveField(index, -1) : null,
              ),
              IconButton(
                icon: const Icon(Icons.arrow_downward_rounded, size: 16),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                color: index < _currentConfig.fields.length - 1 ? primaryTextColor : ObsidianUITheme.getTertiaryTextColor(context),
                onPressed: index < _currentConfig.fields.length - 1 ? () => _moveField(index, 1) : null,
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline_rounded, size: 18, color: ObsidianUITheme.errorRed),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                onPressed: () => _deleteField(index),
              ),
            ],
          ),
          Divider(color: borderColor, height: 16),

          // Label and ID Inputs
          Row(
            children: [
              Expanded(
                child: _SyncedTextField(
                  value: field.label,
                  style: TextStyle(color: primaryTextColor, fontSize: 13),
                  decoration: InputDecoration(
                    labelText: isSection ? 'Section Title' : 'Field Label',
                    hintText: isSection ? 'e.g. Autonomous, Teleop, Endgame' : 'e.g. Teleop Cycles',
                    labelStyle: TextStyle(color: secondaryTextColor, fontSize: 11),
                    isDense: true,
                    enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                    focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: ObsidianUITheme.primaryAccent)),
                  ),
                  onChanged: (val) {
                    final fields = List<ScoutingFieldModel>.from(_currentConfig.fields);
                    final oldId = field.id;
                    String newId = oldId;
                    if (oldId.isEmpty || oldId.startsWith('newField') || oldId.startsWith('newNote') || oldId.startsWith('sec_') || oldId.startsWith('field_')) {
                      final baseSlug = _slugify(val);
                      final usedByOthers = {
                        for (var i = 0; i < fields.length; i++)
                          if (i != index) fields[i].id,
                      };
                      var candidate = baseSlug;
                      var n = 2;
                      while (usedByOthers.contains(candidate)) {
                        candidate = '${baseSlug}_$n';
                        n++;
                      }
                      newId = candidate;
                    }
                    fields[index] = field.copyWith(label: val, id: newId);
                    setState(() {
                      _currentConfig = _currentConfig.copyWith(fields: fields);
                    });
                    _syncVisualToRaw();
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _SyncedTextField(
                  value: field.id,
                  style: TextStyle(color: primaryTextColor, fontSize: 13),
                  decoration: InputDecoration(
                    labelText: 'Field ID / Slug',
                    hintText: isSection ? 'e.g. sec_teleop' : 'e.g. teleopCycles',
                    labelStyle: TextStyle(color: secondaryTextColor, fontSize: 11),
                    isDense: true,
                    enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                    focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: ObsidianUITheme.primaryAccent)),
                  ),
                  onChanged: (val) {
                    final fields = List<ScoutingFieldModel>.from(_currentConfig.fields);
                    fields[index] = field.copyWith(id: val);
                    _currentConfig = _currentConfig.copyWith(fields: fields);
                    _syncVisualToRaw();
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Type & Phase Row
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  // Keyed by value so a change made by someone else is shown.
                  key: ValueKey('type-$canonicalType'),
                  isExpanded: true,
                  initialValue: canonicalType,
                  dropdownColor: ObsidianUITheme.getSurfaceColor(context),
                  style: TextStyle(color: primaryTextColor, fontSize: 12),
                  decoration: InputDecoration(
                    labelText: 'Type',
                    labelStyle: TextStyle(color: secondaryTextColor, fontSize: 11),
                    isDense: true,
                    enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                  ),
                  items: [
                    const DropdownMenuItem(value: 'counter', child: Text('COUNTER (+ / -)')),
                    const DropdownMenuItem(value: 'number', child: Text('Number')),
                    const DropdownMenuItem(value: 'rating', child: Text('RATING (1-5)')),
                    // Timers are for match scouting only. A timer already in a pit or qualitative form stays
                    // listed so the dropdown keeps a valid value and the admin can change it.
                    if (_activeKind == 'game' || canonicalType == 'timer')
                      const DropdownMenuItem(value: 'timer', child: Text('TIMER (STOPWATCH / CYCLES)')),
                    const DropdownMenuItem(value: 'checkbox', child: Text('Checkbox / toggle')),
                    const DropdownMenuItem(value: 'select', child: Text('DROPDOWN (SELECT)')),
                    const DropdownMenuItem(value: 'section', child: Text('Section header')),
                    const DropdownMenuItem(value: 'text', child: Text('TEXT (STATIC DISPLAY)')),
                    const DropdownMenuItem(value: 'textarea', child: Text('TEXTAREA (INPUT)')),
                    const DropdownMenuItem(value: 'image', child: Text('IMAGE (PHOTO UPLOAD)')),
                    // A type this editor doesn't know (made on the website or by a newer version) stays listed,
                    // so the dropdown has a valid value instead of failing to build.
                    if (!_editorFieldTypes.contains(canonicalType))
                      DropdownMenuItem(value: canonicalType, child: Text(canonicalType.toUpperCase())),
                  ],
                  onChanged: (val) {
                    if (val != null) {
                      final fields = List<ScoutingFieldModel>.from(_currentConfig.fields);
                      var updated = field.copyWith(type: val);
                      if (val == 'text' || val == 'section') {
                        updated = updated.copyWith(required: false);
                      }
                      if (val == 'rating') {
                        updated = updated.copyWith(min: 1, max: 5, step: 1);
                      } else if (val == 'counter') {
                        updated = updated.copyWith(min: 0, step: 1, clearMax: true);
                      } else if (val == 'number') {
                        updated = updated.copyWith(min: 0, max: 10, step: 1);
                      }
                      if (val != 'counter') {
                        updated = updated.copyWith(clearDoubleStep: true);
                      }
                      if (val == 'timer') {
                        updated = ScoutingFieldModel.fromJson({
                          ...updated.copyWith(clearMin: true, clearMax: true, clearStep: true, clearDoubleStep: true, clearPointsPer: true).toJson(),
                          'mode': updated.mode ?? 'stopwatch',
                        });
                      }
                      if (val == 'section' || val == 'text' || val == 'image' ||
                          val == 'textarea' || val == 'select' || val == 'radio' ||
                          val == 'multiselect' || val == 'checkbox' || val == 'toggle' ||
                          val == 'boolean') {
                        updated = updated.copyWith(
                          clearMin: true,
                          clearMax: true,
                          clearStep: true,
                          clearDoubleStep: true,
                        );
                        if (val == 'section' || val == 'text' || val == 'image' ||
                            val == 'textarea' || val == 'select' || val == 'radio' ||
                            val == 'multiselect') {
                          updated = updated.copyWith(clearPointsPer: true);
                        }
                      }
                      const optionTypes = {'select', 'dropdown', 'radio', 'multiselect', 'multi-select', 'choice'};
                      if (!optionTypes.contains(val.toLowerCase())) {
                        updated = updated.copyWith(options: []);
                      } else if (updated.options.isEmpty) {
                        updated = updated.copyWith(options: [
                          ScoutingOptionModel(label: 'Option 1', value: 'opt1', points: 0.0),
                          ScoutingOptionModel(label: 'Option 2', value: 'opt2', points: 0.0),
                        ]);
                      }
                      fields[index] = updated;
                      setState(() {
                        _currentConfig = _currentConfig.copyWith(fields: fields);
                      });
                      _syncVisualToRaw();
                    }
                  },
                ),
              ),
              if (_supportsPhases) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    key: ValueKey('phase-${field.phase}'),
                    isExpanded: true,
                    initialValue: const ['auto', 'teleop', 'endgame', 'postmatch'].contains(field.phase?.toLowerCase() ?? '')
                        ? (field.phase?.toLowerCase() ?? 'teleop')
                        : 'teleop',
                    dropdownColor: ObsidianUITheme.getSurfaceColor(context),
                    style: TextStyle(color: primaryTextColor, fontSize: 12),
                    decoration: InputDecoration(
                      labelText: 'Phase',
                      labelStyle: TextStyle(color: secondaryTextColor, fontSize: 11),
                      isDense: true,
                      enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'auto', child: Text('Auto')),
                      DropdownMenuItem(value: 'teleop', child: Text('Teleop')),
                      DropdownMenuItem(value: 'endgame', child: Text('Endgame')),
                      DropdownMenuItem(value: 'postmatch', child: Text('Post Match')),
                    ],
                    onChanged: (val) {
                      final fields = List<ScoutingFieldModel>.from(_currentConfig.fields);
                      final newPhase = (val == null || val.isEmpty || val.toLowerCase() == 'general') ? 'teleop' : val;
                      fields[index] = field.copyWith(phase: newPhase);
                      setState(() {
                        _currentConfig = _currentConfig.copyWith(fields: fields);
                      });
                      _syncVisualToRaw();
                    },
                  ),
                ),
              ],
            ],
          ),

          // Required Checkbox (Hidden for text and section)
          if (canonicalType != 'text' && canonicalType != 'section') ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Checkbox(
                  value: field.required,
                  activeColor: ObsidianUITheme.primaryAccent,
                  onChanged: (val) {
                    final fields = List<ScoutingFieldModel>.from(_currentConfig.fields);
                    fields[index] = field.copyWith(required: val ?? false);
                    setState(() {
                      _currentConfig = _currentConfig.copyWith(fields: fields);
                    });
                    _syncVisualToRaw();
                  },
                ),
                Text('Is Required', style: TextStyle(color: primaryTextColor, fontSize: 12.5)),
              ],
            ),
          ],

          // Timer mode
          if (canonicalType == 'timer') ...[
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              key: ValueKey('timer-mode-${field.id}-${field.mode}'),
              isExpanded: true,
              initialValue: (field.mode ?? 'stopwatch').toLowerCase() == 'cycle' ? 'cycle' : 'stopwatch',
              dropdownColor: ObsidianUITheme.getSurfaceColor(context),
              style: TextStyle(color: primaryTextColor, fontSize: 12),
              decoration: InputDecoration(
                labelText: 'Timer mode',
                labelStyle: TextStyle(color: secondaryTextColor, fontSize: 11),
                isDense: true,
                enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
              ),
              items: const [
                DropdownMenuItem(value: 'stopwatch', child: Text('Stopwatch: total seconds (start / stop)')),
                DropdownMenuItem(value: 'cycle', child: Text('Cycle timer: average seconds per lap')),
              ],
              onChanged: (val) {
                if (val == null) return;
                final fields = List<ScoutingFieldModel>.from(_currentConfig.fields);
                fields[index] = field.copyWith(mode: val);
                setState(() {
                  _currentConfig = _currentConfig.copyWith(fields: fields);
                });
                _syncVisualToRaw();
              },
            ),
          ],

          // Numeric Bounds Row (Min, Max, Step, Double Step, Points per action)
          if (canonicalType == 'number' || canonicalType == 'counter' || canonicalType == 'rating') ...[
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Min
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Min', style: TextStyle(color: secondaryTextColor, fontSize: 11)),
                      const SizedBox(height: 4),
                      _SyncedTextField(
                        value: field.min?.toString() ?? '',
                        sameValue: _sameInt,
                        keyboardType: TextInputType.number,
                        style: TextStyle(color: primaryTextColor, fontSize: 12),
                        decoration: InputDecoration(
                          isDense: true,
                          enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                        ),
                        onChanged: (val) {
                          final fields = List<ScoutingFieldModel>.from(_currentConfig.fields);
                          final numVal = int.tryParse(val);
                          fields[index] = field.copyWith(min: numVal, clearMin: numVal == null);
                          _currentConfig = _currentConfig.copyWith(fields: fields);
                          _syncVisualToRaw();
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),

                // Max with "No limit"
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('Max', style: TextStyle(color: secondaryTextColor, fontSize: 11)),
                            if (canonicalType == 'counter' || canonicalType == 'number') ...[
                              const SizedBox(width: 4),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Checkbox(
                                    value: field.max == null,
                                    activeColor: ObsidianUITheme.primaryAccent,
                                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                    visualDensity: VisualDensity.compact,
                                    onChanged: (checked) {
                                      final fields = List<ScoutingFieldModel>.from(_currentConfig.fields);
                                      if (checked == true) {
                                        fields[index] = field.copyWith(clearMax: true);
                                      } else {
                                        fields[index] = field.copyWith(max: 10);
                                      }
                                      setState(() {
                                        _currentConfig = _currentConfig.copyWith(fields: fields);
                                      });
                                      _syncVisualToRaw();
                                    },
                                  ),
                                  Text('No limit', style: TextStyle(color: secondaryTextColor, fontSize: 10)),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 4),
                      _SyncedTextField(
                        enabled: field.max != null || canonicalType == 'rating',
                        value: field.max?.toString() ?? '',
                        sameValue: _sameInt,
                        keyboardType: TextInputType.number,
                        style: TextStyle(color: primaryTextColor, fontSize: 12),
                        decoration: InputDecoration(
                          hintText: field.max == null ? 'No limit' : '',
                          isDense: true,
                          enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                          disabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderColor.withValues(alpha: 0.3))),
                        ),
                        onChanged: (val) {
                          final fields = List<ScoutingFieldModel>.from(_currentConfig.fields);
                          final numVal = int.tryParse(val);
                          fields[index] = field.copyWith(max: numVal, clearMax: numVal == null);
                          _currentConfig = _currentConfig.copyWith(fields: fields);
                          _syncVisualToRaw();
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),

                // Step
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Step', style: TextStyle(color: secondaryTextColor, fontSize: 11)),
                      const SizedBox(height: 4),
                      _SyncedTextField(
                        value: field.step?.toString() ?? '1',
                        sameValue: _sameInt,
                        keyboardType: TextInputType.number,
                        style: TextStyle(color: primaryTextColor, fontSize: 12),
                        decoration: InputDecoration(
                          isDense: true,
                          enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                        ),
                        onChanged: (val) {
                          final fields = List<ScoutingFieldModel>.from(_currentConfig.fields);
                          final numVal = int.tryParse(val);
                          fields[index] = field.copyWith(step: numVal, clearStep: numVal == null);
                          _currentConfig = _currentConfig.copyWith(fields: fields);
                          _syncVisualToRaw();
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),

            // Double Step (Counter only, with Enable checkbox)
            if (canonicalType == 'counter') ...[
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text('Double Step', style: TextStyle(color: secondaryTextColor, fontSize: 11)),
                              const SizedBox(width: 4),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Checkbox(
                                    value: field.doubleStep != null,
                                    activeColor: ObsidianUITheme.primaryAccent,
                                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                    visualDensity: VisualDensity.compact,
                                    onChanged: (checked) {
                                      final fields = List<ScoutingFieldModel>.from(_currentConfig.fields);
                                      if (checked == true) {
                                        fields[index] = field.copyWith(doubleStep: 5);
                                      } else {
                                        fields[index] = field.copyWith(clearDoubleStep: true);
                                      }
                                      setState(() {
                                        _currentConfig = _currentConfig.copyWith(fields: fields);
                                      });
                                      _syncVisualToRaw();
                                    },
                                  ),
                                  Text('Enable', style: TextStyle(color: secondaryTextColor, fontSize: 10)),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 4),
                        _SyncedTextField(
                          enabled: field.doubleStep != null,
                          value: field.doubleStep?.toString() ?? '',
                          sameValue: _sameInt,
                          keyboardType: TextInputType.number,
                          style: TextStyle(color: primaryTextColor, fontSize: 12),
                          decoration: InputDecoration(
                            hintText: field.doubleStep == null ? 'Disabled' : 'e.g. 5',
                            isDense: true,
                            enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                            disabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderColor.withValues(alpha: 0.3))),
                          ),
                          onChanged: (val) {
                            final fields = List<ScoutingFieldModel>.from(_currentConfig.fields);
                            final numVal = int.tryParse(val);
                            fields[index] = field.copyWith(doubleStep: numVal, clearDoubleStep: numVal == null);
                            _currentConfig = _currentConfig.copyWith(fields: fields);
                            _syncVisualToRaw();
                          },
                        ),
                      ],
                    ),
                  ),
                  if (_supportsPoints) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Points per action', style: TextStyle(color: secondaryTextColor, fontSize: 11)),
                          const SizedBox(height: 4),
                          _SyncedTextField(
                            value: field.pointsPer?.toString() ?? '',
                            sameValue: _sameDouble,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            style: TextStyle(color: primaryTextColor, fontSize: 12),
                            decoration: InputDecoration(
                              hintText: 'e.g. 3.0',
                              isDense: true,
                              enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                            ),
                            onChanged: (val) {
                              final fields = List<ScoutingFieldModel>.from(_currentConfig.fields);
                              final dblVal = double.tryParse(val);
                              fields[index] = field.copyWith(pointsPer: dblVal, clearPointsPer: dblVal == null);
                              _currentConfig = _currentConfig.copyWith(fields: fields);
                              _syncVisualToRaw();
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ] else if (_supportsPoints) ...[
              const SizedBox(height: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Points per action', style: TextStyle(color: secondaryTextColor, fontSize: 11)),
                  const SizedBox(height: 4),
                  _SyncedTextField(
                    value: field.pointsPer?.toString() ?? '',
                    sameValue: _sameDouble,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    style: TextStyle(color: primaryTextColor, fontSize: 12),
                    decoration: InputDecoration(
                      hintText: 'e.g. 3.0',
                      isDense: true,
                      enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                    ),
                    onChanged: (val) {
                      final fields = List<ScoutingFieldModel>.from(_currentConfig.fields);
                      final dblVal = double.tryParse(val);
                      fields[index] = field.copyWith(pointsPer: dblVal, clearPointsPer: dblVal == null);
                      _currentConfig = _currentConfig.copyWith(fields: fields);
                      _syncVisualToRaw();
                    },
                  ),
                ],
              ),
            ],
          ] else if (_supportsPoints && canonicalType == 'checkbox') ...[
            const SizedBox(height: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Points per action', style: TextStyle(color: secondaryTextColor, fontSize: 11)),
                const SizedBox(height: 4),
                _SyncedTextField(
                  value: field.pointsPer?.toString() ?? '',
                  sameValue: _sameDouble,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: TextStyle(color: primaryTextColor, fontSize: 12),
                  decoration: InputDecoration(
                    hintText: 'e.g. 3.0',
                    isDense: true,
                    enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                  ),
                  onChanged: (val) {
                    final fields = List<ScoutingFieldModel>.from(_currentConfig.fields);
                    final dblVal = double.tryParse(val);
                    fields[index] = field.copyWith(pointsPer: dblVal, clearPointsPer: dblVal == null);
                    _currentConfig = _currentConfig.copyWith(fields: fields);
                    _syncVisualToRaw();
                  },
                ),
              ],
            ),
          ],

          // Options Builder for Select type
          if (canonicalType == 'select') ...[
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  _supportsPoints ? 'Options (Label | Value | Points)' : 'Options (Label | Value)',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: secondaryTextColor),
                ),
                TextButton.icon(
                  style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                  icon: const Icon(Icons.add, size: 14),
                  label: const Text('Add Option', style: TextStyle(fontSize: 11)),
                  onPressed: () {
                    final existingVals = field.options.map((o) => o.value).toSet();
                    var nextNum = field.options.length + 1;
                    while (existingVals.contains('opt_$nextNum')) {
                      nextNum++;
                    }
                    final opts = List<ScoutingOptionModel>.from(field.options)
                      ..add(ScoutingOptionModel(
                        label: 'Option $nextNum',
                        value: 'opt_$nextNum',
                        points: 0.0,
                      ));
                    final fields = List<ScoutingFieldModel>.from(_currentConfig.fields);
                    fields[index] = field.copyWith(options: opts);
                    setState(() {
                      _currentConfig = _currentConfig.copyWith(fields: fields);
                    });
                    _syncVisualToRaw();
                  },
                ),
              ],
            ),
            const SizedBox(height: 4),
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: field.options.length,
              separatorBuilder: (_, __) => const SizedBox(height: 6),
              itemBuilder: (ctx, optIdx) {
                final opt = field.options[optIdx];
                return Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: _SyncedTextField(
                        value: opt.label,
                        style: TextStyle(color: primaryTextColor, fontSize: 12),
                        decoration: InputDecoration(
                          labelText: 'Label',
                          isDense: true,
                          enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                        ),
                        onChanged: (val) {
                          final opts = List<ScoutingOptionModel>.from(field.options);
                          final autoVal = (opt.value.isEmpty || opt.value.startsWith('opt_')) ? _slugify(val) : opt.value;
                          opts[optIdx] = opt.copyWith(label: val, value: autoVal);
                          final fields = List<ScoutingFieldModel>.from(_currentConfig.fields);
                          fields[index] = field.copyWith(options: opts);
                          _currentConfig = _currentConfig.copyWith(fields: fields);
                          _syncVisualToRaw();
                        },
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      flex: 2,
                      child: _SyncedTextField(
                        value: opt.value,
                        style: TextStyle(color: primaryTextColor, fontSize: 12),
                        decoration: InputDecoration(
                          labelText: 'Value',
                          isDense: true,
                          enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                        ),
                        onChanged: (val) {
                          final opts = List<ScoutingOptionModel>.from(field.options);
                          opts[optIdx] = opt.copyWith(value: val);
                          final fields = List<ScoutingFieldModel>.from(_currentConfig.fields);
                          fields[index] = field.copyWith(options: opts);
                          _currentConfig = _currentConfig.copyWith(fields: fields);
                          _syncVisualToRaw();
                        },
                      ),
                    ),
                    if (_supportsPoints) ...[
                      const SizedBox(width: 6),
                      Expanded(
                        flex: 1,
                        child: _SyncedTextField(
                          value: opt.points.toString(),
                          sameValue: _sameDouble,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          style: TextStyle(color: primaryTextColor, fontSize: 12),
                          decoration: InputDecoration(
                            labelText: 'Pts',
                            isDense: true,
                            enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                          ),
                          onChanged: (val) {
                            final opts = List<ScoutingOptionModel>.from(field.options);
                            opts[optIdx] = opt.copyWith(points: double.tryParse(val) ?? 0.0);
                            final fields = List<ScoutingFieldModel>.from(_currentConfig.fields);
                            fields[index] = field.copyWith(options: opts);
                            _currentConfig = _currentConfig.copyWith(fields: fields);
                            _syncVisualToRaw();
                          },
                        ),
                      ),
                    ],
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 16, color: ObsidianUITheme.errorRed),
                      onPressed: () {
                        final opts = List<ScoutingOptionModel>.from(field.options)..removeAt(optIdx);
                        final fields = List<ScoutingFieldModel>.from(_currentConfig.fields);
                        fields[index] = field.copyWith(options: opts);
                        setState(() {
                          _currentConfig = _currentConfig.copyWith(fields: fields);
                        });
                        _syncVisualToRaw();
                      },
                    ),
                  ],
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRawEditor() {
    final isDark = ObsidianUITheme.isDark(context);
    final primaryTextColor = ObsidianUITheme.getPrimaryTextColor(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_rawJsonError != null)
          Container(
            padding: const EdgeInsets.all(10),
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: ObsidianUITheme.errorRed.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(ObsidianTokens.radiusPill),
              border: Border.all(color: ObsidianUITheme.errorRed),
            ),
            child: Row(
              children: [
                const Icon(Icons.error_outline_rounded, color: ObsidianUITheme.errorRed, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(_rawJsonError!, style: const TextStyle(color: ObsidianUITheme.errorRed, fontSize: 12)),
                ),
              ],
            ),
          ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('JSON Schema Editor', style: TextStyle(fontWeight: FontWeight.bold, color: ObsidianUITheme.getSecondaryTextColor(context), fontSize: 13)),
            TextButton.icon(
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
              icon: const Icon(Icons.format_align_left_rounded, size: 16),
              label: const Text('Format / Prettify', style: TextStyle(fontSize: 12)),
              onPressed: () {
                try {
                  final decoded = jsonDecode(_rawJsonController.text);
                  _rawJsonController.text = const JsonEncoder.withIndent('  ').convert(decoded);
                  setState(() => _rawJsonError = null);
                } catch (e) {
                  setState(() => _rawJsonError = 'Cannot format invalid JSON: $e');
                }
              },
            ),
          ],
        ),
        const SizedBox(height: 6),
        Container(
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF0E0E11) : const Color(0xFFF5F4F0),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: ObsidianUITheme.getBorderColor(context)),
          ),
          child: TextField(
            controller: _rawJsonController,
            focusNode: _rawFocus,
            maxLines: 22,
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 12.5,
              height: 1.4,
              color: primaryTextColor,
            ),
            decoration: const InputDecoration(
              contentPadding: EdgeInsets.all(16),
              border: InputBorder.none,
            ),
            onChanged: (_) {
              if (_rawJsonError != null) {
                try {
                  jsonDecode(_rawJsonController.text);
                  setState(() => _rawJsonError = null);
                } catch (_) {}
              }
              if (_collab != null) {
                _rawCommitTimer?.cancel();
                _rawCommitTimer = Timer(const Duration(milliseconds: 400), _commitRawLive);
              }
            },
          ),
        ),
      ],
    );
  }

  Widget _buildBottomActionBar() {
    return ObsidianGlassCard(
      child: Column(
        children: [
          LayoutBuilder(
            builder: (ctx, constraints) {
              final isNarrow = constraints.maxWidth < 520;
              if (isNarrow) {
                return Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                              side: BorderSide(color: ObsidianUITheme.getBorderColor(context)),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(ObsidianTokens.radius)),
                            ),
                            icon: const Icon(Icons.transform_rounded, size: 16, color: ObsidianUITheme.defaultPrimaryAccent),
                            label: const Text(
                              'Data Migration',
                              style: TextStyle(color: ObsidianUITheme.defaultPrimaryAccent, fontSize: 11.5, fontWeight: FontWeight.bold),
                              overflow: TextOverflow.ellipsis,
                              maxLines: 1,
                            ),
                            onPressed: _showMigrationModal,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                              side: BorderSide(color: ObsidianUITheme.getBorderColor(context)),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            icon: Icon(Icons.history_rounded, size: 16, color: ObsidianUITheme.primaryAccent),
                            label: Text(
                              'Schema History',
                              style: TextStyle(color: ObsidianUITheme.primaryAccent, fontSize: 11.5, fontWeight: FontWeight.bold),
                              overflow: TextOverflow.ellipsis,
                              maxLines: 1,
                            ),
                            onPressed: _showHistoryModal,
                          ),
                        ),
                      ],
                    ),
                  ],
                );
              }
              return Row(
                children: [
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
                      side: BorderSide(color: ObsidianUITheme.getBorderColor(context)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(ObsidianTokens.radius)),
                    ),
                    icon: const Icon(Icons.transform_rounded, size: 16, color: ObsidianUITheme.defaultPrimaryAccent),
                    label: const Text('Data Migration', style: TextStyle(color: ObsidianUITheme.defaultPrimaryAccent, fontSize: 12, fontWeight: FontWeight.bold), overflow: TextOverflow.ellipsis, maxLines: 1),
                    onPressed: _showMigrationModal,
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
                      side: BorderSide(color: ObsidianUITheme.getBorderColor(context)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    icon: Icon(Icons.history_rounded, size: 16, color: ObsidianUITheme.primaryAccent),
                    label: Text('Schema History', style: TextStyle(color: ObsidianUITheme.primaryAccent, fontSize: 12, fontWeight: FontWeight.bold), overflow: TextOverflow.ellipsis, maxLines: 1),
                    onPressed: _showHistoryModal,
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 10),

          // Export & Import Row
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    side: BorderSide(color: ObsidianUITheme.getBorderColor(context)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  icon: Icon(Icons.copy_rounded, size: 15, color: ObsidianUITheme.secondaryAccent),
                  label: Text('Export JSON', style: TextStyle(color: ObsidianUITheme.secondaryAccent, fontSize: 11, fontWeight: FontWeight.w600)),
                  onPressed: _handleExport,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    side: BorderSide(color: ObsidianUITheme.getBorderColor(context)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  icon: Icon(Icons.file_upload_outlined, size: 15, color: ObsidianUITheme.getSecondaryTextColor(context)),
                  label: Text('Import JSON', style: TextStyle(color: ObsidianUITheme.getSecondaryTextColor(context), fontSize: 11, fontWeight: FontWeight.w600)),
                  onPressed: _handleImport,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Default Presets Dropdown & Reset to Default Button
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: (_selectedPresetName != null && _presets.any((p) => p.name == _selectedPresetName)) ? _selectedPresetName : '',
                  isExpanded: true,
                  dropdownColor: ObsidianUITheme.getSurfaceColor(context),
                  style: TextStyle(color: ObsidianUITheme.getPrimaryTextColor(context), fontSize: 12),
                  decoration: InputDecoration(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    isDense: true,
                    enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: ObsidianUITheme.getBorderColor(context))),
                  ),
                  hint: const Text('-- Reset to Active Default --', style: TextStyle(fontSize: 12)),
                  items: [
                    const DropdownMenuItem<String>(
                      value: '',
                      child: Text('-- Reset to Active Default --', style: TextStyle(fontSize: 12)),
                    ),
                    for (final p in _presets)
                      DropdownMenuItem<String>(
                        value: p.name,
                        child: Text('${p.name}${p.isDefault ? " (Default)" : ""}', style: const TextStyle(fontSize: 12)),
                      ),
                  ],
                  onChanged: (val) {
                    setState(() {
                      _selectedPresetName = (val != null && val.isNotEmpty) ? val : null;
                    });
                  },
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: ObsidianUITheme.warningOrange,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: () async {
                  final presetName = _selectedPresetName;
                  final label = (presetName != null && presetName.isNotEmpty) ? "preset '$presetName'" : 'active program default';
                  final confirm = await showDialog<bool>(
                    context: context,
                    builder: (c) => AlertDialog(
                      backgroundColor: ObsidianUITheme.getSurfaceColor(c),
                      title: Text('Reset to Default?', style: TextStyle(color: ObsidianUITheme.getPrimaryTextColor(c))),
                      content: Text('Are you sure you want to reset ${_getKindLabel(_activeKind)} to $label? Any unsaved changes will be overwritten.', style: TextStyle(color: ObsidianUITheme.getSecondaryTextColor(c))),
                      actions: [
                        TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('Cancel')),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(backgroundColor: ObsidianUITheme.warningOrange),
                          onPressed: () => Navigator.of(c).pop(true),
                          child: const Text('Reset', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                  );

                  if (confirm == true) {
                    setState(() => _isLoading = true);
                    ApiResponse<ScoutingConfigModel> response;
                    if (presetName != null && presetName.isNotEmpty) {
                      response = await widget.apiService.applyDefaultPreset(_activeKind, presetName);
                    } else {
                      response = await widget.apiService.resetConfigToDefault(_activeKind);
                    }
                    if (!mounted) return;
                    if (response.success && response.data != null) {
                      final updated = response.data!;
                      setState(() {
                        _currentConfig = updated;
                        _titleController.text = updated.title;
                        _versionController.text = updated.version.toString();
                        _rawJsonController.text = const JsonEncoder.withIndent('  ').convert(updated.toJson());
                        _isLoading = false;
                      });
                      _commitLive(updated.toJson());
                      ObsidianFeedback.showSuccess(
                        context,
                        title: 'Config Reset',
                        message: 'Reset ${_getKindLabel(_activeKind)} to $label successfully.',
                      );
                    } else {
                      _loadConfigForKind(_activeKind);
                      ObsidianFeedback.showApiResponse(context, response, actionName: 'Reset Configuration');
                    }
                  }
                },
                child: const Text(
                  'Reset to Default',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Opens the event list and fills in the season, event code and FIRST's alternate code from the pick.
  Future<void> _pickEventCode() async {
    final year = int.tryParse(_yearController.text.trim()) ?? _currentSettings.year;
    final pick = await showEventCodePicker(context, apiService: widget.apiService, initialYear: year);
    if (pick == null || !mounted) return;
    setState(() {
      _yearController.text = pick.year.toString();
      _eventCodeController.text = pick.event.code;
      _alternateEventCodeController.text = pick.event.altCode;
    });
    final key = '${pick.year}${pick.event.code.toLowerCase()}';
    final text = pick.event.altCode.isNotEmpty
        ? "Filled in $key, with FIRST's code ${pick.event.altCode} as the alternate code. Save to apply."
        : 'Filled in $key. Save to apply.';
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Widget _buildApiSettingsEditor() {
    final primaryTextColor = ObsidianUITheme.getPrimaryTextColor(context);
    final secondaryTextColor = ObsidianUITheme.getSecondaryTextColor(context);
    final borderColor = ObsidianUITheme.getBorderColor(context);
    final isFtc = widget.apiService.currentProgram == 'FTC';

    final enteredYear = _yearController.text.trim().isNotEmpty ? _yearController.text.trim() : (widget.apiService.currentSettings?.year ?? DateTime.now().year).toString();
    final enteredCode = _eventCodeController.text.trim();
    final computedEventKey = enteredCode.isNotEmpty ? '$enteredYear$enteredCode' : '$enteredYear(event_code)';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: ObsidianUITheme.primaryAccent.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(ObsidianTokens.radius),
            border: Border.all(color: ObsidianUITheme.primaryAccent.withValues(alpha: 0.3)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.api_rounded, color: ObsidianUITheme.primaryAccent, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Set season, event code, and API keys. When both TBA and FIRST keys are set, sync merges teams and matches (e.g. QM 4 and Qualification 4 dedupe to one row).',
                  style: TextStyle(color: primaryTextColor, fontSize: 12.5, height: 1.4),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Season & Event Details Card
        ObsidianGlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.event_note_rounded, size: 18, color: ObsidianUITheme.primaryAccent),
                  const SizedBox(width: 8),
                  Text('Event & Season Configuration', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: primaryTextColor)),
                ],
              ),
              Divider(color: borderColor, height: 20),

              // Season Year
              TextField(
                controller: _yearController,
                keyboardType: TextInputType.number,
                style: TextStyle(color: primaryTextColor, fontSize: 14),
                decoration: InputDecoration(
                  labelText: 'Season Year',
                  labelStyle: TextStyle(color: secondaryTextColor, fontSize: 12),
                  hintText: 'e.g. 2026',
                  isDense: true,
                  enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                  focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: ObsidianUITheme.primaryAccent)),
                ),
                onChanged: (_) => setState(() {}),
              ),
              if (isFtc) ...[
                const SizedBox(height: 4),
                Text(
                  'The season year is typically the year the season started in (e.g. the 2025-2026 season DECODE presented by RTX is season 2025 in the API).',
                  style: TextStyle(color: secondaryTextColor, fontSize: 11),
                ),
              ],
              const SizedBox(height: 14),

              // Event Code
              TextField(
                controller: _eventCodeController,
                style: TextStyle(color: primaryTextColor, fontSize: 14),
                decoration: InputDecoration(
                  labelText: 'Event Code',
                  labelStyle: TextStyle(color: secondaryTextColor, fontSize: 12),
                  hintText: 'e.g. okok or 2026nytr',
                  isDense: true,
                  enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                  focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: ObsidianUITheme.primaryAccent)),
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 4),
              Text(
                'Event key is year + code (e.g. $enteredYear + ${enteredCode.isNotEmpty ? enteredCode : 'okok'} -> $computedEventKey).',
                style: TextStyle(color: secondaryTextColor, fontSize: 11),
              ),
              const SizedBox(height: 6),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: OutlinedButton.icon(
                  icon: Icon(Icons.travel_explore_rounded, size: 18, color: ObsidianUITheme.primaryAccent),
                  label: Text("Don't know your event code?", style: TextStyle(color: ObsidianUITheme.primaryAccent, fontSize: 13)),
                  style: OutlinedButton.styleFrom(side: BorderSide(color: ObsidianUITheme.primaryAccent.withValues(alpha: 0.4))),
                  onPressed: _pickEventCode,
                ),
              ),
              const SizedBox(height: 14),

              // Alternate Event Code (FIRST API)
              TextField(
                controller: _alternateEventCodeController,
                style: TextStyle(color: primaryTextColor, fontSize: 14),
                decoration: InputDecoration(
                  labelText: 'Alternate Event Code (FIRST API)',
                  labelStyle: TextStyle(color: secondaryTextColor, fontSize: 12),
                  hintText: 'e.g. molee',
                  isDense: true,
                  enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                  focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: ObsidianUITheme.primaryAccent)),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Only for events FIRST lists under a different code than TBA and Match 13 (e.g. TBA cttd, FIRST molee). Leave blank otherwise.',
                style: TextStyle(color: secondaryTextColor, fontSize: 11),
              ),
              const SizedBox(height: 14),

              // Timezone
              TextField(
                controller: _timezoneController,
                style: TextStyle(color: primaryTextColor, fontSize: 14),
                decoration: InputDecoration(
                  labelText: 'Timezone',
                  labelStyle: TextStyle(color: secondaryTextColor, fontSize: 12),
                  hintText: 'e.g. America/New_York',
                  isDense: true,
                  enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                  focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: ObsidianUITheme.primaryAccent)),
                ),
              ),
              const SizedBox(height: 14),


              // Optional Stats
              Text('Optional Stats', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: primaryTextColor)),
              const SizedBox(height: 6),
              if (!isFtc && widget.apiService.hasFeature('statbotics'))
                CheckboxListTile(
                  title: Text('Use Statbotics EPA', style: TextStyle(color: primaryTextColor, fontSize: 13)),
                  subtitle: Text('Pull expected points added (EPA) metrics for FRC teams', style: TextStyle(color: secondaryTextColor, fontSize: 11)),
                  value: _useStatboticsEpa,
                  activeColor: ObsidianUITheme.primaryAccent,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  onChanged: (val) => setState(() => _useStatboticsEpa = val ?? false),
                ),
              if (!isFtc) ...[
                CheckboxListTile(
                  title: Text('Use Match 13 xP', style: TextStyle(color: primaryTextColor, fontSize: 13)),
                  subtitle: Text('Pull expected points (xP) metrics for FRC teams from Match 13', style: TextStyle(color: secondaryTextColor, fontSize: 11)),
                  value: _useMatch13xP,
                  activeColor: ObsidianUITheme.primaryAccent,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  onChanged: (val) => setState(() => _useMatch13xP = val ?? false),
                ),
              ],
              CheckboxListTile(
                title: Text(isFtc ? 'Use FTC Scout OPR' : 'Use TBA OPR', style: TextStyle(color: primaryTextColor, fontSize: 13)),
                subtitle: Text('Pull offensive power rating (OPR) from match results', style: TextStyle(color: secondaryTextColor, fontSize: 11)),
                value: _useTbaOpr,
                activeColor: ObsidianUITheme.primaryAccent,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                onChanged: (val) => setState(() => _useTbaOpr = val ?? false),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        _buildRecencyBiasCard(primaryTextColor, secondaryTextColor, borderColor),
        const SizedBox(height: 14),

        // TBA / FTC Scout Card
        ObsidianGlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.hub_rounded, size: 18, color: ObsidianUITheme.defaultPrimaryAccent),
                  const SizedBox(width: 8),
                  Text(isFtc ? 'FTC Scout' : 'The Blue Alliance (TBA)', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: primaryTextColor)),
                ],
              ),
              Divider(color: borderColor, height: 20),

              if (!isFtc) ...[
                TextField(
                  controller: _tbaKeyController,
                  obscureText: _obscureTbaKey,
                  style: TextStyle(color: primaryTextColor, fontSize: 14),
                  decoration: InputDecoration(
                    labelText: 'TBA Key',
                    labelStyle: TextStyle(color: secondaryTextColor, fontSize: 12),
                    hintText: 'Enter TBA Read Key',
                    isDense: true,
                    enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                    focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: ObsidianUITheme.primaryAccent)),
                    suffixIcon: IconButton(
                      icon: Icon(_obscureTbaKey ? Icons.visibility_off_rounded : Icons.visibility_rounded, size: 18, color: secondaryTextColor),
                      onPressed: () => setState(() => _obscureTbaKey = !_obscureTbaKey),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ] else ...[
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: ObsidianUITheme.getSurfaceColor(context),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: borderColor),
                  ),
                  child: Text(
                    'FTC Scout is a public API that provides event, team, match, and OPR data. No API key required.',
                    style: TextStyle(color: secondaryTextColor, fontSize: 12),
                  ),
                ),
                const SizedBox(height: 12),
              ],

              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    side: BorderSide(color: borderColor),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  icon: _isTestingTba
                      ? SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: ObsidianUITheme.primaryAccent))
                      : Icon(Icons.wifi_protected_setup_rounded, size: 16, color: ObsidianUITheme.primaryAccent),
                  label: Text(
                    isFtc ? 'Test FTC Scout API' : 'Test Connection',
                    style: TextStyle(color: ObsidianUITheme.primaryAccent, fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  onPressed: _isTestingTba ? null : _handleTestTba,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // FIRST API Card
        ObsidianGlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.verified_user_rounded, size: 18, color: ObsidianUITheme.warningOrange),
                  const SizedBox(width: 8),
                  Text(isFtc ? 'FIRST FTC API' : 'FIRST API', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: primaryTextColor)),
                ],
              ),
              Divider(color: borderColor, height: 20),

              TextField(
                controller: _firstUsernameController,
                style: TextStyle(color: primaryTextColor, fontSize: 14),
                decoration: InputDecoration(
                  labelText: 'FIRST Username',
                  labelStyle: TextStyle(color: secondaryTextColor, fontSize: 12),
                  isDense: true,
                  enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                  focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: ObsidianUITheme.primaryAccent)),
                ),
              ),
              const SizedBox(height: 12),

              TextField(
                controller: _firstKeyController,
                obscureText: _obscureFirstKey,
                style: TextStyle(color: primaryTextColor, fontSize: 14),
                decoration: InputDecoration(
                  labelText: 'FIRST Key',
                  labelStyle: TextStyle(color: secondaryTextColor, fontSize: 12),
                  isDense: true,
                  enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                  focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: ObsidianUITheme.primaryAccent)),
                  suffixIcon: IconButton(
                    icon: Icon(_obscureFirstKey ? Icons.visibility_off_rounded : Icons.visibility_rounded, size: 18, color: secondaryTextColor),
                    onPressed: () => setState(() => _obscureFirstKey = !_obscureFirstKey),
                  ),
                ),
              ),
              const SizedBox(height: 12),

              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    side: BorderSide(color: borderColor),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  icon: _isTestingFirst
                      ? SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: ObsidianUITheme.primaryAccent))
                      : Icon(Icons.security_rounded, size: 16, color: ObsidianUITheme.primaryAccent),
                  label: Text(
                    isFtc ? 'Test FIRST FTC API' : 'Test FIRST API',
                    style: TextStyle(color: ObsidianUITheme.primaryAccent, fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  onPressed: _isTestingFirst ? null : _handleTestFirst,
                ),
              ),
            ],
          ),
        ),

        // Statbotics Card (FRC only, and only while the server's "statbotics" flag is on)
        if (!isFtc && widget.apiService.hasFeature('statbotics')) ...[
          const SizedBox(height: 14),
          ObsidianGlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.analytics_rounded, size: 18, color: ObsidianUITheme.successGreen),
                    const SizedBox(width: 8),
                    Text('Statbotics', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: primaryTextColor)),
                  ],
                ),
                Divider(color: borderColor, height: 20),

                TextField(
                  controller: _statboticsUrlController,
                  style: TextStyle(color: primaryTextColor, fontSize: 14),
                  decoration: InputDecoration(
                    labelText: 'Statbotics Base URL',
                    labelStyle: TextStyle(color: secondaryTextColor, fontSize: 12),
                    hintText: 'https://api.statbotics.io',
                    isDense: true,
                    enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                    focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: ObsidianUITheme.primaryAccent)),
                  ),
                ),
                const SizedBox(height: 12),

                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      side: BorderSide(color: borderColor),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: _isTestingStatbotics
                        ? SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: ObsidianUITheme.primaryAccent))
                        : Icon(Icons.speed_rounded, size: 16, color: ObsidianUITheme.primaryAccent),
                    label: Text(
                      'Test Statbotics API',
                      style: TextStyle(color: ObsidianUITheme.primaryAccent, fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                    onPressed: _isTestingStatbotics ? null : _handleTestStatbotics,
                  ),
                ),
              ],
            ),
          ),

          // Match 13 Card (FRC Only)
          const SizedBox(height: 14),
          ObsidianGlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.bolt_rounded, size: 18, color: Colors.purpleAccent),
                    const SizedBox(width: 8),
                    Text('Match 13', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: primaryTextColor)),
                  ],
                ),
                Divider(color: borderColor, height: 20),

                TextField(
                  controller: _match13UrlController,
                  style: TextStyle(color: primaryTextColor, fontSize: 14),
                  decoration: InputDecoration(
                    labelText: 'Match 13 Base URL',
                    labelStyle: TextStyle(color: secondaryTextColor, fontSize: 12),
                    hintText: 'https://actions.match13.com',
                    isDense: true,
                    enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                    focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: ObsidianUITheme.primaryAccent)),
                  ),
                ),
                const SizedBox(height: 12),

                TextField(
                  controller: _match13KeyController,
                  obscureText: _obscureMatch13Key,
                  style: TextStyle(color: primaryTextColor, fontSize: 14),
                  decoration: InputDecoration(
                    labelText: 'Match 13 API Key (optional)',
                    labelStyle: TextStyle(color: secondaryTextColor, fontSize: 12),
                    isDense: true,
                    enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                    focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: ObsidianUITheme.primaryAccent)),
                    suffixIcon: IconButton(
                      icon: Icon(_obscureMatch13Key ? Icons.visibility_off_rounded : Icons.visibility_rounded, size: 18, color: secondaryTextColor),
                      onPressed: () => setState(() => _obscureMatch13Key = !_obscureMatch13Key),
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      side: BorderSide(color: borderColor),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: _isTestingMatch13
                        ? SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: ObsidianUITheme.primaryAccent))
                        : Icon(Icons.bolt_rounded, size: 16, color: ObsidianUITheme.primaryAccent),
                    label: Text(
                      'Test Match 13 API',
                      style: TextStyle(color: ObsidianUITheme.primaryAccent, fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                    onPressed: _isTestingMatch13 ? null : _handleTestMatch13,
                  ),
                ),
              ],
            ),
          ),
        ],

      ],
    );
  }

  Widget _buildPermissionsEditor() {
    final primaryTextColor = ObsidianUITheme.getPrimaryTextColor(context);
    final secondaryTextColor = ObsidianUITheme.getSecondaryTextColor(context);
    final borderColor = ObsidianUITheme.getBorderColor(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Intro Notice
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: ObsidianUITheme.primaryAccent.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(ObsidianTokens.radius),
            border: Border.all(color: ObsidianUITheme.primaryAccent.withValues(alpha: 0.3)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.security_rounded, color: ObsidianUITheme.primaryAccent, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Configure which pages each user role (Scout, Analytics, Admin) can access across the mobile app, desktop app, and website. Permissions are saved and cached locally to apply seamlessly when offline.',
                  style: TextStyle(color: primaryTextColor, fontSize: 12.5, height: 1.4),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // General Permissions Card
        ObsidianGlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.tune_rounded, size: 18, color: ObsidianUITheme.primaryAccent),
                  const SizedBox(width: 8),
                  Text('General Permissions', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: primaryTextColor)),
                ],
              ),
              Divider(color: borderColor, height: 20),

              CheckboxListTile(
                title: Text('Enable Team Chat', style: TextStyle(color: primaryTextColor, fontSize: 13, fontWeight: FontWeight.w600)),
                subtitle: Text('Allow team members to use chat messaging', style: TextStyle(color: secondaryTextColor, fontSize: 11)),
                value: _chatEnabled,
                activeColor: ObsidianUITheme.primaryAccent,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                onChanged: (val) => setState(() => _chatEnabled = val ?? true),
              ),
              CheckboxListTile(
                title: Text(context.tr('config.enable_match_predictions', 'Enable Match Predictions'), style: TextStyle(color: primaryTextColor, fontSize: 13, fontWeight: FontWeight.w600)),
                subtitle: Text(
                  context.tr('config.enable_match_predictions_hint', 'Scouts pick red or blue to win each match on the scouting forms and the Match Predictions page, then compete on an accuracy leaderboard.'),
                  style: TextStyle(color: secondaryTextColor, fontSize: 11),
                ),
                value: _matchPredictionsEnabled ?? false,
                activeColor: ObsidianUITheme.primaryAccent,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                onChanged: (val) => setState(() => _matchPredictionsEnabled = val ?? false),
              ),
              CheckboxListTile(
                title: Text(context.tr('config.scouts_see_own_accuracy', 'Scouts can see their own accuracy'), style: TextStyle(color: primaryTextColor, fontSize: 13, fontWeight: FontWeight.w600)),
                subtitle: Text(
                  context.tr('config.scouts_see_own_accuracy_hint', "Shows each scout how close their counts are to official scores on My Stats."),
                  style: TextStyle(color: secondaryTextColor, fontSize: 11),
                ),
                value: _scoutsSeeOwnAccuracy ?? true,
                activeColor: ObsidianUITheme.primaryAccent,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                onChanged: (val) => setState(() => _scoutsSeeOwnAccuracy = val ?? true),
              ),
              CheckboxListTile(
                title: Text(context.tr('config.show_device_status', 'Show scout device battery and storage'), style: TextStyle(color: primaryTextColor, fontSize: 13, fontWeight: FontWeight.w600)),
                subtitle: Text(
                  context.tr('config.show_device_status_hint', "Scouts' devices report battery, storage and unsent entries. Admins see it on Assignments."),
                  style: TextStyle(color: secondaryTextColor, fontSize: 11),
                ),
                value: _showScoutDeviceStatus ?? false,
                activeColor: ObsidianUITheme.primaryAccent,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                onChanged: (val) => setState(() => _showScoutDeviceStatus = val ?? false),
              ),
              CheckboxListTile(
                title: Text(context.tr('config.make_data_public', 'Make data publicly available'), style: TextStyle(color: primaryTextColor, fontSize: 13, fontWeight: FontWeight.w600)),
                subtitle: Text(
                  context.tr('config.make_data_public_hint', "Anyone can browse and analyze your team's match, pit and qualitative scouting data on the Public Data page. Scout names are never shown. Uncheck to hide it again."),
                  style: TextStyle(color: secondaryTextColor, fontSize: 11),
                ),
                value: _dataPublic ?? false,
                activeColor: ObsidianUITheme.primaryAccent,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                onChanged: (val) async {
                  if (val == true && !await _confirmMakeDataPublic()) return;
                  if (!mounted) return;
                  setState(() => _dataPublic = val ?? false);
                },
              ),
              Padding(
                padding: const EdgeInsets.only(left: 24),
                child: CheckboxListTile(
                  title: Text(context.tr('config.make_data_public_notes', 'Include notes and comments'), style: TextStyle(color: primaryTextColor, fontSize: 13, fontWeight: FontWeight.w600)),
                  subtitle: Text(
                    context.tr('config.make_data_public_notes_hint', 'Also adds Qual Rankings to your public pages.'),
                    style: TextStyle(color: secondaryTextColor, fontSize: 11),
                  ),
                  value: _dataPublicIncludeNotes ?? false,
                  activeColor: ObsidianUITheme.primaryAccent,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  onChanged: _dataPublic == true ? (val) => setState(() => _dataPublicIncludeNotes = val ?? false) : null,
                ),
              ),
              if (_dataPublic == true && _currentSettings.dataPublic == true)
                Padding(
                  padding: const EdgeInsets.only(left: 24),
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    leading: Icon(Icons.open_in_new, size: 18, color: ObsidianUITheme.primaryAccent),
                    title: Text(context.tr('config.view_public_page', 'View your public page'), style: TextStyle(color: primaryTextColor, fontSize: 13)),
                    onTap: _openPublicPage,
                  ),
                ),
              CheckboxListTile(
                title: Text('Lock new user registration via create account page', style: TextStyle(color: primaryTextColor, fontSize: 13, fontWeight: FontWeight.w600)),
                subtitle: Text('Prevent uninvited users from self-registering', style: TextStyle(color: secondaryTextColor, fontSize: 11)),
                value: _registrationLocked,
                activeColor: ObsidianUITheme.primaryAccent,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                onChanged: (val) => setState(() => _registrationLocked = val ?? false),
              ),
              _buildSelfRegisterRolesSection(primaryTextColor, secondaryTextColor),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 3 Role Cards (Scout, Analytics, Admin)
        _buildRolePermissionsCard('Scout Role Access', _scoutPages, 'scout'),
        const SizedBox(height: 14),
        _buildRolePermissionsCard('Analytics Role Access', _analyticsPages, 'analytics'),
        const SizedBox(height: 14),
        _buildRolePermissionsCard('Admin Role Access', _adminPages, 'admin'),
      ],
    );
  }

  /// Roles new users may pick on the create-account page. All roles by default; only changes
  /// when an admin unchecks one. Greyed out while registration is locked.
  Widget _buildSelfRegisterRolesSection(Color primaryTextColor, Color secondaryTextColor) {
    final allowed = _selfRegisterRoles ?? AccountRules.selfRegisterRoles;
    const labels = {'ADMIN': 'Admin', 'ANALYTICS': 'Analytics', 'SCOUT': 'Scout'};
    return Opacity(
      opacity: _registrationLocked ? 0.5 : 1.0,
      child: Padding(
        padding: const EdgeInsets.only(left: 40, bottom: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Roles new users can choose when creating an account',
                style: TextStyle(color: primaryTextColor, fontSize: 13, fontWeight: FontWeight.w600)),
            Wrap(
              spacing: 16,
              children: AccountRules.selfRegisterRoles.map((role) {
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Checkbox(
                      value: allowed.contains(role),
                      activeColor: ObsidianUITheme.primaryAccent,
                      onChanged: _registrationLocked
                          ? null
                          : (val) => setState(() {
                                final next = List<String>.from(allowed);
                                if (val == true) {
                                  if (!next.contains(role)) next.add(role);
                                } else {
                                  next.remove(role);
                                }
                                // Keep the server's canonical order.
                                _selfRegisterRoles = AccountRules.selfRegisterRoles.where(next.contains).toList();
                              }),
                    ),
                    Text(labels[role] ?? role, style: TextStyle(color: primaryTextColor, fontSize: 13)),
                  ],
                );
              }).toList(),
            ),
            Text(
              'Admins can always create accounts with any role from the Users page. Unchecking every role works like locking registration.',
              style: TextStyle(color: secondaryTextColor, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRolePermissionsCard(String title, List<String> rolePages, String roleKey) {
    final primaryTextColor = ObsidianUITheme.getPrimaryTextColor(context);
    final secondaryTextColor = ObsidianUITheme.getSecondaryTextColor(context);
    final borderColor = ObsidianUITheme.getBorderColor(context);

    return ObsidianGlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                roleKey == 'scout' ? Icons.person_rounded : (roleKey == 'analytics' ? Icons.query_stats_rounded : Icons.admin_panel_settings_rounded),
                size: 18,
                color: ObsidianUITheme.primaryAccent,
              ),
              const SizedBox(width: 8),
              Text(title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: primaryTextColor)),
            ],
          ),
          Divider(color: borderColor, height: 20),

          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: configurablePages.map((page) {
              final pageId = page['id']!;
              final pageLabel = page['label']!;

              bool isDisabled = false;
              bool isChecked = false;

              if (roleKey == 'scout' || roleKey == 'analytics') {
                isDisabled = pageId == 'dashboard' || ['admin-settings', 'users', 'banners'].contains(pageId);
                isChecked = pageId == 'dashboard' ? true : (rolePages.contains(pageId) && !isDisabled);
              } else {
                // Admin
                isDisabled = pageId == 'dashboard' || pageId == 'admin-settings';
                isChecked = isDisabled ? true : rolePages.contains(pageId);
              }

              return SizedBox(
                width: 210,
                child: CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  activeColor: ObsidianUITheme.primaryAccent,
                  title: Text(
                    pageLabel,
                    style: TextStyle(
                      fontSize: 12,
                      color: isDisabled ? secondaryTextColor.withValues(alpha: 0.6) : primaryTextColor,
                    ),
                  ),
                  value: isChecked,
                  onChanged: isDisabled
                      ? null
                      : (val) {
                          setState(() {
                            if (val == true) {
                              if (!rolePages.contains(pageId)) rolePages.add(pageId);
                            } else {
                              rolePages.remove(pageId);
                            }
                          });
                        },
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}

bool _sameText(String text, String value) => text == value;
bool _sameInt(String text, String value) => int.tryParse(text.trim()) == int.tryParse(value.trim());
bool _sameDouble(String text, String value) => double.tryParse(text.trim()) == double.tryParse(value.trim());

/// A text field whose text follows [value] (such as a change someone else made) without fighting the
/// user's typing: the text is only replaced when it means something different ([sameValue]).
class _SyncedTextField extends StatefulWidget {
  final String value;
  final ValueChanged<String> onChanged;
  final bool Function(String text, String value) sameValue;
  final InputDecoration? decoration;
  final TextStyle? style;
  final TextInputType? keyboardType;
  final bool enabled;

  const _SyncedTextField({
    required this.value,
    required this.onChanged,
    this.sameValue = _sameText,
    this.decoration,
    this.style,
    this.keyboardType,
    this.enabled = true,
  });

  @override
  State<_SyncedTextField> createState() => _SyncedTextFieldState();
}

class _SyncedTextFieldState extends State<_SyncedTextField> {
  late final TextEditingController _controller = TextEditingController(text: widget.value);

  @override
  void didUpdateWidget(covariant _SyncedTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.sameValue(_controller.text, widget.value)) {
      final text = widget.value;
      final sel = _controller.selection;
      _controller.value = TextEditingValue(
        text: text,
        selection: sel.isValid
            ? TextSelection(baseOffset: min(sel.baseOffset, text.length), extentOffset: min(sel.extentOffset, text.length))
            : TextSelection.collapsed(offset: text.length),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: _controller,
      enabled: widget.enabled,
      keyboardType: widget.keyboardType,
      style: widget.style,
      decoration: widget.decoration,
      onChanged: widget.onChanged,
    );
  }
}
