import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../l10n/app_localizations.dart';
import '../services/api_service.dart';
import '../theme/obsidian_ui_theme.dart';
import '../widgets/ported_page_kit.dart';

/// Season rollover wizard (#98), the app side of Admin Settings "Start new season". Same steps and the same server
/// calls (GET/POST /api/admin/season-rollover, POST /undo). Admins only.
class SeasonRolloverScreen extends StatefulWidget {
  final ApiService apiService;
  const SeasonRolloverScreen({super.key, required this.apiService});

  @override
  State<SeasonRolloverScreen> createState() => _SeasonRolloverScreenState();
}

class _SeasonRolloverScreenState extends State<SeasonRolloverScreen> {
  Map<String, dynamic>? _summary;
  String? _error;
  int _step = 0;
  bool _busy = false;
  bool _backup = false;
  bool _keepBanners = false;
  String _match = 'default', _pit = 'default', _qual = 'default';
  final _year = TextEditingController();
  final _code = TextEditingController();
  List<String>? _done;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _year.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final res = await widget.apiService.requestJson('GET', '/api/admin/season-rollover');
    if (!mounted) return;
    setState(() {
      _summary = res.success ? jsonMap(res.data) : null;
      _error = res.success ? null : res.message;
      if (_summary != null) _year.text = '${_summary!['suggestedYear']}';
    });
  }

  Future<void> _run() async {
    setState(() => _busy = true);
    final res = await widget.apiService.requestJson('POST', '/api/admin/season-rollover', body: {
      'toYear': int.tryParse(_year.text) ?? 0,
      'eventCode': _code.text.trim().toLowerCase().replaceFirst(RegExp(r'^\d{4}'), ''),
      'matchConfig': _match,
      'pitConfig': _pit,
      'qualConfig': _qual,
      'keepBanners': _keepBanners,
      'backupConfirmed': _backup,
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (res.success) {
      setState(() => _done = jsonList(jsonMap(res.data)['steps']).map((e) => '$e').toList());
    } else {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(res.message ?? 'Rollover failed')));
    }
  }

  Future<void> _undo() async {
    final ok = await confirmPortedAction(context,
        title: context.tr('rollover.undo', 'Undo rollover'),
        message: context.tr('rollover.undo_confirm', 'Undo the last rollover? The previous season year, event, forms and banners come back.'));
    if (!ok || !mounted) return;
    final res = await widget.apiService.requestJson('POST', '/api/admin/season-rollover/undo', body: {});
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(res.success ? context.tr('rollover.undo_done', 'Rollover undone') : (res.message ?? 'Undo failed'))));
    _load();
  }

  Widget _formPicker(String label, String value, ValueChanged<String> onChanged) => DropdownButtonFormField<String>(
        initialValue: value,
        decoration: InputDecoration(labelText: label),
        items: [
          DropdownMenuItem(value: 'default', child: Text(context.tr('rollover.form_default', "The server's preset for the new season"))),
          DropdownMenuItem(value: 'copy', child: Text(context.tr('rollover.form_copy', "Keep last season's form, to edit"))),
          DropdownMenuItem(value: 'blank', child: Text(context.tr('rollover.form_blank', 'Blank'))),
        ],
        onChanged: (v) => onChanged(v ?? 'default'),
      );

  @override
  Widget build(BuildContext context) {
    final s = _summary;
    final muted = ObsidianUITheme.getSecondaryTextColor(context);
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('rollover.title', 'Start new season'))),
      body: s == null
          ? (_error != null ? PortedError(message: _error!, onRetry: _load) : const PortedLoading())
          : _done != null
              ? ListView(padding: const EdgeInsets.all(16), children: [
                  Text(context.tr('rollover.done', 'New season started'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                  for (final d in _done!) ListTile(leading: const Icon(Icons.check_rounded), title: Text(d)),
                ])
              : Stepper(
                  currentStep: _step,
                  onStepTapped: (i) => setState(() => _step = i <= _step ? i : _step),
                  onStepCancel: _step == 0 ? null : () => setState(() => _step--),
                  onStepContinue: _busy
                      ? null
                      : () {
                          if (_step == 1 && !_backup) return;
                          if (_step == 5) {
                            _run();
                          } else {
                            setState(() => _step++);
                          }
                        },
                  steps: [
                    Step(
                      title: Text(context.tr('rollover.s1', 'Last season ({year})').replaceAll('{year}', '${s['currentYear']}')),
                      content: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        if (s['last'] != null)
                          Row(children: [
                            Expanded(
                              child: Text('${jsonMap(s['last'])['fromYear']} → ${jsonMap(s['last'])['toYear']} · ${jsonStr(jsonMap(s['last'])['performedBy'])}',
                                  style: TextStyle(color: muted)),
                            ),
                            if (jsonBool(jsonMap(s['last'])['canUndo'])) TextButton(onPressed: _undo, child: Text(context.tr('rollover.undo', 'Undo rollover'))),
                          ]),
                        for (final e in jsonMaps(s['events']))
                          Text('${jsonStr(e['eventKey'])}: ${e['matchEntries']} / ${e['pitEntries']} / ${e['qualEntries']}', style: TextStyle(color: muted)),
                        Text(context
                            .tr('rollover.totals', '{n} entries, about {mb} MB.')
                            .replaceAll('{n}', '${s['totalEntries']}')
                            .replaceAll('{mb}', ((jsonDouble(s['approxBytes']) ?? 0) / 1048576).toStringAsFixed(1))),
                      ]),
                    ),
                    Step(
                      title: Text(context.tr('rollover.s2', 'Back up first')),
                      content: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(context.tr('rollover.s2_text', 'Download a backup before changing seasons. Open the Backup page, download a .obsidiandb file, then come back.')),
                        TextButton(
                          onPressed: () => launchUrl(Uri.parse('${widget.apiService.serverUrl}/backup'), mode: LaunchMode.externalApplication),
                          child: Text(context.tr('rollover.open_backup', 'Open Backup page')),
                        ),
                        CheckboxListTile(
                          value: _backup,
                          onChanged: (v) => setState(() => _backup = v ?? false),
                          title: Text(context.tr('rollover.backup_done', 'I downloaded a backup')),
                        ),
                        TextButton(
                          onPressed: () async {
                            final ok = await confirmPortedAction(context,
                                title: context.tr('rollover.skip_backup', 'Skip the backup'),
                                message: context.tr('rollover.skip_confirm',
                                    'Skip the backup? If something goes wrong you can still Undo for 7 days, but a backup is the only full copy.'));
                            if (ok && mounted) setState(() => _backup = true);
                          },
                          child: Text(context.tr('rollover.skip_backup', 'Skip the backup')),
                        ),
                      ]),
                    ),
                    Step(
                      title: Text(context.tr('rollover.s3', 'What carries over')),
                      content: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(context.tr('rollover.keep_list',
                            'Kept: users and roles, custom roles and page permissions, theme, integration keys, Slack, gamepad profiles, checklist templates, chat groups, battery inventory.')),
                        const SizedBox(height: 6),
                        Text(context.tr('rollover.not_carried',
                            "Stay with last season's events: pick lists, assignments, match plans and alliance selections."), style: TextStyle(color: muted)),
                        SwitchListTile(
                          value: _keepBanners,
                          onChanged: (v) => setState(() => _keepBanners = v),
                          title: Text(context.tr('rollover.keep_banners', 'Keep the {n} active banners').replaceAll('{n}', '${s['activeBanners']}')),
                        ),
                      ]),
                    ),
                    Step(
                      title: Text(context.tr('rollover.s4', 'New forms')),
                      content: Column(children: [
                        _formPicker(context.tr('rollover.match_form', 'Match form'), _match, (v) => setState(() => _match = v)),
                        _formPicker(context.tr('rollover.pit_form', 'Pit form'), _pit, (v) => setState(() => _pit = v)),
                        _formPicker(context.tr('rollover.qual_form', 'Qualitative form'), _qual, (v) => setState(() => _qual = v)),
                      ]),
                    ),
                    Step(
                      title: Text(context.tr('rollover.s5', 'New season')),
                      content: Column(children: [
                        TextField(controller: _year, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: context.tr('rollover.year', 'Season year'))),
                        TextField(controller: _code, decoration: InputDecoration(labelText: context.tr('rollover.event_code', 'First event code (optional, without the year)'))),
                      ]),
                    ),
                    Step(
                      title: Text(context.tr('rollover.s6', 'Review')),
                      content: Text(
                        '${s['currentYear']} → ${_year.text}${_code.text.isNotEmpty ? ' (${_code.text})' : ''}\n'
                        '${context.tr('rollover.match_form', 'Match form')}: $_match · ${context.tr('rollover.pit_form', 'Pit form')}: $_pit · ${context.tr('rollover.qual_form', 'Qualitative form')}: $_qual\n'
                        '${context.tr('rollover.r_undo', 'You can undo this for 7 days. Entries are never deleted.')}',
                      ),
                    ),
                  ],
                ),
    );
  }
}
