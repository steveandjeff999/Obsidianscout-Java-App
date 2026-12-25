import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../services/api_service.dart';
import '../services/debug_config_service.dart';
import '../services/file_download_helper.dart';
import '../services/server_compat.dart';
import '../theme/obsidian_ui_theme.dart';
import 'obsidian_feedback.dart';
import 'ported_page_kit.dart';

/// Settings card: saves a debug file with the team's and user's settings. Works offline too.
class DebugConfigCard extends StatefulWidget {
  final ApiService apiService;
  const DebugConfigCard({super.key, required this.apiService});

  @override
  State<DebugConfigCard> createState() => _DebugConfigCardState();
}

class _DebugConfigCardState extends State<DebugConfigCard> {
  bool _busy = false;

  Future<void> _download() async {
    setState(() => _busy = true);
    try {
      final file = await DebugConfigService.build(widget.apiService);
      final bytes = utf8.encode(const JsonEncoder.withIndent('  ').convert(file));
      final saved = await downloadOrSaveBytes(
          filename: DebugConfigService.fileName(file), bytes: bytes, mimeType: 'application/json');
      if (!mounted) return;
      if (!saved.success) {
        ObsidianFeedback.showError(context, message: saved.message ?? context.tr('debugfile.failed', 'Could not make the debug file'));
        return;
      }
      final partial = (file['team'] as Map)['from'] != 'server';
      final message = partial
          ? context.tr('debugfile.done_partial', "Debug file saved, but the server couldn't be reached, so parts may be old or missing.")
          : context.tr('debugfile.done', 'Debug file saved. Send it to the person helping you.');
      ObsidianFeedback.showSuccess(context, message: saved.savedPath == null ? message : '$message\n${saved.savedPath}');
    } catch (_) {
      if (mounted) ObsidianFeedback.showError(context, message: context.tr('debugfile.failed', 'Could not make the debug file'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PortedSection(
        icon: Icons.bug_report_outlined,
        title: context.tr('debugfile.title', 'Debug file'),
        subtitle: context.tr('debugfile.desc_app',
            'Having a problem? Save this file and send it to the person helping you, so they can set up the same settings. It describes this app; if the problem is on the website, download it there instead.'),
        actions: [
          FilledButton.icon(
            onPressed: _busy ? null : _download,
            icon: const Icon(Icons.download_rounded, size: 18),
            label: Text(context.tr('debugfile.button', 'Download debug file')),
          ),
        ],
        child: Text(
          context.tr('debugfile.contents',
              "Included: your username, role and preferences, your team's settings and scouting forms, and this device's settings. Not included: passwords, API keys, your email, or any scouting data."),
          style: TextStyle(fontSize: 12.5, color: ObsidianUITheme.getSecondaryTextColor(context)),
        ),
      );
}

/// Data Sharing card for superadmins: sets up a test team from a debug file, and switches this app to the sender's app
/// settings and back. Hidden on servers from before debug files.
class DebugImportCard extends StatefulWidget {
  final ApiService apiService;
  const DebugImportCard({super.key, required this.apiService});

  @override
  State<DebugImportCard> createState() => _DebugImportCardState();
}

class _DebugImportCardState extends State<DebugImportCard> {
  final _team = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  bool _supported = false;
  bool _busy = false;
  bool _hasBackup = false;
  Map<String, dynamic>? _file;
  Map<String, dynamic>? _preview;
  String? _result;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final hasBackup = await DebugConfigService.hasBackup();
    if (mounted) setState(() => _hasBackup = hasBackup);
    final compat = await widget.apiService.checkServerCompatibility();
    if (mounted) setState(() => _supported = (compat?.serverApiLevel ?? 0) >= kDebugConfigServerApiLevel);
  }

  @override
  void dispose() {
    _team.dispose();
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final picked = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['json']);
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    if (mounted) await loadBytes(bytes);
  }

  @visibleForTesting
  Future<void> loadBytes(List<int> bytes) async {
    Map<String, dynamic>? file;
    try {
      if (bytes.length <= DebugConfigService.maxFileBytes) {
        file = (jsonDecode(utf8.decode(bytes)) as Map).cast<String, dynamic>();
      }
    } catch (_) {}
    if (file == null || file['format'] != DebugConfigService.format) {
      ObsidianFeedback.showError(context, message: context.tr('debugfile.not_debug', "This isn't an Obsidianscout debug file"));
      return;
    }
    setState(() {
      _busy = true;
      _file = null;
      _preview = null;
      _result = null;
    });
    final res = await widget.apiService.requestJson('POST', '/api/admin/debug-config/preview', body: {'file': file});
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (!res.success) return;
      _file = file;
      _preview = jsonMap(res.data);
      _team.text = '${_preview!['suggestedTeamNumber'] ?? ''}';
      final name = jsonStr(_preview!['username'], '');
      _username.text = name.isEmpty ? 'debug' : name;
    });
    if (!res.success) reportResult(context, res, action: context.tr('debugfile.load_title', 'Load debug file'));
  }

  Future<void> _import() async {
    setState(() => _busy = true);
    final res = await widget.apiService.requestJson('POST', '/api/admin/debug-config/import', body: {
      'file': _file,
      'teamNumber': int.tryParse(_team.text.trim()) ?? 0,
      'username': _username.text.trim(),
      'password': _password.text,
    });
    if (!mounted) return;
    final r = jsonMap(res.data);
    setState(() {
      _busy = false;
      if (!res.success) return;
      _password.clear();
      _result = [
        context.trArgs('debugfile.loaded', 'Loaded. Sign in as {user} on team {team} ({program}).',
            {'user': '${r['username']}', 'team': '${r['teamNumber']}', 'program': '${r['program']}'}),
        ...(r['warnings'] as List? ?? const []).map((w) => '• $w'),
      ].join('\n');
    });
    if (!res.success) reportResult(context, res, action: context.tr('debugfile.load_title', 'Load debug file'));
  }

  Future<void> _applyDevice() async {
    final device = _file?['device'];
    final settings = device is Map && device['settings'] is Map ? (device['settings'] as Map).cast<String, dynamic>() : <String, dynamic>{};
    final skipped = await DebugConfigService.applyDevice(settings);
    if (!mounted) return;
    setState(() => _hasBackup = true);
    final text = context.tr('debugfile.device_applied_app', 'Their app settings are on. Close and reopen the app to see them.');
    ObsidianFeedback.showSuccess(context,
        message: skipped.isEmpty ? text : '$text ${context.trArgs('debugfile.device_skipped', 'Skipped: {list}', {'list': skipped.join(', ')})}');
  }

  Future<void> _undoDevice() async {
    await DebugConfigService.undoDevice();
    if (!mounted) return;
    setState(() => _hasBackup = false);
    ObsidianFeedback.showSuccess(context,
        message: context.tr('debugfile.undone_app', 'Your settings are back. Close and reopen the app to see them.'));
  }

  List<String> _notes(BuildContext context, Map<String, dynamic> p) {
    List<String> strings(String key) => (p[key] as List? ?? const []).map((e) => '$e').toList();
    final there = strings('flagsOnlyThere');
    final here = strings('flagsOnlyHere');
    final theirs = jsonStr(p['fileServerVersion'], '');
    final ours = jsonStr(p['thisServerVersion'], '');
    return [
      ...strings('problems'),
      ...strings('warnings'),
      if (p['inAlliance'] == true)
        context.tr('debugfile.in_alliance', "They are in an alliance. The event and forms in use are loaded as the test team's own."),
      if (theirs.isNotEmpty && theirs != ours)
        context.trArgs('debugfile.version_differs', 'Their server runs {theirs}; this one runs {ours}.', {'theirs': theirs, 'ours': ours}),
      if (there.isNotEmpty)
        context.trArgs('debugfile.flags_there', 'Features on for them but off here: {list}', {'list': there.join(', ')}),
      if (here.isNotEmpty)
        context.trArgs('debugfile.flags_here', 'Features off for them but on here: {list}', {'list': here.join(', ')}),
    ];
  }

  Widget _buildPreview(BuildContext context, Map<String, dynamic> p) {
    final muted = ObsidianUITheme.getSecondaryTextColor(context);
    final forms = (p['forms'] as List? ?? const []).map(jsonMap).map((f) => '${f['kind']}: ${f['title']} (${f['fields']}, ${f['source']})');
    final keys = jsonMap(p['keySources']).entries.map((e) => '${e.key}: ${e.value}');
    final rows = [
      (context.tr('debugfile.row_from', 'Made in'), '${p['source']}, ${p['createdAt']}'),
      (context.tr('debugfile.row_team', 'Team'), '${p['teamNumber'] ?? '?'} (${p['program']})'),
      (context.tr('debugfile.row_user', 'User'), '${p['username']} (${p['role']})'),
      (context.tr('debugfile.row_event', 'Event'), jsonStr(p['eventKey']).isEmpty ? '-' : jsonStr(p['eventKey'])),
      (context.tr('debugfile.row_forms', 'Forms'), forms.isEmpty ? '-' : forms.join('\n')),
      (context.tr('debugfile.row_keys', 'API keys (not in the file)'), keys.isEmpty ? '-' : keys.join(', ')),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final (label, value) in rows)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text.rich(TextSpan(children: [
            TextSpan(text: '$label: ', style: TextStyle(color: muted)),
            TextSpan(text: value, style: const TextStyle(fontWeight: FontWeight.w600)),
          ]), style: const TextStyle(fontSize: 13)),
        ),
      for (final note in _notes(context, p)) Text('• $note', style: TextStyle(fontSize: 12.5, color: muted)),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    if (!_supported && !_hasBackup) return const SizedBox.shrink();
    final preview = _preview;
    const gap = SizedBox(height: 10);
    return PortedSection(
      icon: Icons.bug_report_outlined,
      title: context.tr('debugfile.load_title', 'Load debug file'),
      subtitle: context.tr('debugfile.load_desc',
          'Sets up a test team with the settings, forms and user from a debug file someone sent you. API keys are never in the file. The test team is private, closed to sign-ups and sends no reminders.'),
      actions: [
        if (_supported)
          OutlinedButton.icon(
            onPressed: _busy ? null : _pick,
            icon: const Icon(Icons.folder_open_rounded, size: 18),
            label: Text(context.tr('debugfile.choose', 'Debug file (.json)')),
          ),
        if (preview != null && _file?['source'] == 'app')
          OutlinedButton(
            onPressed: _busy ? null : _applyDevice,
            child: Text(context.tr('debugfile.apply_app', 'Use their app settings here')),
          ),
        if (_hasBackup)
          OutlinedButton(
            onPressed: _busy ? null : _undoDevice,
            child: Text(context.tr('debugfile.undo', 'Put my settings back')),
          ),
      ],
      child: preview == null
          ? null
          : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _buildPreview(context, preview),
              if (_file?['source'] == 'web')
                Text(context.tr('debugfile.web_file', 'This file is from the website. Open it there to use its browser settings too.'),
                    style: const TextStyle(fontSize: 12.5)),
              gap,
              TextField(
                controller: _team,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: context.tr('debugfile.test_team', 'Test team number'), isDense: true),
              ),
              gap,
              TextField(
                controller: _username,
                decoration: InputDecoration(labelText: context.tr('debugfile.test_user', 'Test username'), isDense: true),
              ),
              gap,
              TextField(
                controller: _password,
                obscureText: true,
                decoration: InputDecoration(
                    labelText: context.tr('debugfile.test_password', 'Choose a password for the test user'), isDense: true),
              ),
              gap,
              FilledButton(
                onPressed: _busy ? null : _import,
                child: Text(context.tr('debugfile.load_button', 'Set up test team')),
              ),
              if (_result != null) ...[gap, SelectableText(_result!)],
            ]),
    );
  }
}
