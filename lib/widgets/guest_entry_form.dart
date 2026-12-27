import 'dart:async';

import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../models/config_models.dart';
import '../models/team_match_models.dart';
import '../services/guest_service.dart';
import '../theme/obsidian_ui_theme.dart';
import 'dynamic_field_widget.dart';
import 'obsidian_barcode_modal.dart';
import 'obsidian_feedback.dart';
import 'obsidian_glass_card.dart';

const _headings = {'section', 'header', 'divider'};
const _notes = {'text', 'static_text', 'label', 'info'};
const _robotRoles = ['Cycling', 'Stealing', 'Scoring', 'Feeding', 'Defending', 'N/C'];

/// The server says which fields a guest may answer. A field it says nothing about stays closed.
bool guestMayAnswer(ScoutingFieldModel field) => field.extra['guestAllowed'] == true;

/// One of the team's scouting forms, with the fields a guest can't answer greyed out.
class GuestEntryForm extends StatefulWidget {
  final GuestService service;

  /// `match`, `pit` or `qual`.
  final String form;

  const GuestEntryForm({super.key, required this.service, required this.form});

  @override
  State<GuestEntryForm> createState() => _GuestEntryFormState();
}

class _GuestEntryFormState extends State<GuestEntryForm> {
  ScoutingConfigModel? _config;
  String _eventKey = '';
  List<TeamModel> _teams = const [];
  List<MatchModel> _matches = const [];
  String? _error;
  bool _busy = false;

  String? _matchKey;
  int? _team;

  /// Qualitative scouting of a whole alliance: `team`, `red`, `blue` or `both`.
  String _scope = 'team';

  /// Answers per team; the key is 0 while one team is scouted.
  Map<int, Map<String, dynamic>> _answers = {};

  /// Goes up when the form is cleared, so text boxes and timers start over.
  int _round = 0;

  bool get _isPit => widget.form == 'pit';
  MatchModel? get _match => _matches.where((m) => m.matchKey == _matchKey).firstOrNull;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() => _error = null);
    final service = widget.service;
    try {
      final [config, settings] = await Future.wait([
        service.load(switch (widget.form) { 'pit' => 'pit-config', 'qual' => 'qual-config', _ => 'config' }),
        service.load('settings'),
      ]);
      final event = ((settings as Map)['settings'] as Map)['eventKey']?.toString() ?? '';
      final query = 'eventKey=${Uri.encodeQueryComponent(event)}';
      final [teams, matches] = await Future.wait([
        service.load('teams?$query'),
        if (_isPit) Future<dynamic>.value(const []) else service.load('matches?$query'),
      ]);
      final draft = await service.readDraft(widget.form);
      if (!mounted) return;
      setState(() {
        _config = ScoutingConfigModel.fromJson(Map<String, dynamic>.from(config as Map));
        _eventKey = event;
        _teams = [for (final t in _list(teams)) TeamModel.fromJson(t)]..sort((a, b) => a.teamNumber.compareTo(b.teamNumber));
        _matches = [for (final m in _list(matches)) MatchModel.fromJson(m)]..sort(MatchModel.compareMatches);
        if (draft != null && draft['eventKey'] == event) _useDraft(draft);
      });
    } on GuestException catch (e) {
      if (mounted) {
        setState(() => _error = e.offline ? context.tr('guest.network_error', "Couldn't reach the server.") : e.message);
      }
    }
  }

  static List<Map<String, dynamic>> _list(dynamic value) =>
      [for (final item in (value is List ? value : const [])) if (item is Map) Map<String, dynamic>.from(item)];

  void _useDraft(Map<String, dynamic> draft) {
    if (_matches.any((m) => m.matchKey == draft['matchKey'])) _matchKey = draft['matchKey'] as String;
    if (_teams.any((t) => t.teamNumber == draft['team'])) _team = draft['team'] as int;
    if (widget.form == 'qual') _scope = draft['scope']?.toString() ?? 'team';
    final open = _openFields.map((f) => f.id).toSet()..add('robotRoles');
    _answers = {
      for (final entry in (draft['answers'] as Map? ?? const {}).entries)
        int.parse(entry.key.toString()): Map<String, dynamic>.from(entry.value as Map)..removeWhere((k, _) => !open.contains(k)),
    };
  }

  void _saveDraft() => unawaited(widget.service.writeDraft(widget.form, {
        'eventKey': _eventKey,
        'matchKey': _matchKey,
        'team': _team,
        'scope': _scope,
        'answers': {for (final e in _answers.entries) '${e.key}': e.value},
      }).catchError((Object _) {}));

  void _change(VoidCallback change) {
    setState(change);
    _saveDraft();
  }

  Iterable<ScoutingFieldModel> get _openFields => (_config?.fields ?? const <ScoutingFieldModel>[]).where((f) {
        final type = f.type.toLowerCase();
        return !_headings.contains(type) && !_notes.contains(type) && guestMayAnswer(f);
      });

  dynamic _default(ScoutingFieldModel field) => switch (field.type.toLowerCase()) {
        'counter' || 'number' || 'stepper' || 'slider' || 'range' => field.defaultValue ?? field.min ?? 0,
        'rating' || 'stars' => field.defaultValue ?? field.min ?? 1,
        'boolean' || 'toggle' || 'checkbox' => field.defaultValue == true || field.defaultValue == 'true',
        'select' || 'dropdown' || 'radio' || 'choice' => field.defaultValue?.toString() ?? field.options.firstOrNull?.value,
        'multiselect' || 'multi-select' || 'checkboxes' => field.defaultValue is List ? field.defaultValue : const <dynamic>[],
        _ => field.defaultValue,
      };

  /// The teams this entry is about.
  List<int> get _targets {
    if (_isPit || _scope == 'team') return [if (_team != null) _team!];
    final match = _match;
    if (match == null) return const [];
    return {
      if (_scope != 'blue') ...match.redTeams,
      if (_scope != 'red') ...match.blueTeams,
    }.map((key) => int.tryParse(key.replaceAll(RegExp('^(frc|ftc)', caseSensitive: false), ''))).whereType<int>().toSet().toList();
  }

  int _slot(int team) => _scope == 'team' ? 0 : team;

  Map<String, dynamic> _entry(int team) {
    final answers = _answers[_slot(team)] ?? const {};
    final match = _match;
    return {
      'eventKey': _eventKey,
      'targetTeamNumber': team,
      if (!_isPit && match != null) ...{'matchKey': match.matchKey, if (match.matchNumber != null) 'matchNumber': match.matchNumber},
      for (final field in _openFields) field.id: answers[field.id] ?? _default(field),
      if (widget.form == 'qual' && _config!.enableRobotRoleCollection) 'robotRoles': answers['robotRoles'] ?? const [],
    }..removeWhere((_, value) => value == null);
  }

  /// Null when the form can be saved, otherwise what is missing.
  String? _missing() {
    if (_targets.isEmpty || (!_isPit && _match == null)) {
      return _isPit
          ? context.tr('guest.app_pick_team', 'Pick a team first.')
          : context.tr('guest.app_pick_both', 'Pick a match and a team first.');
    }
    for (final team in _targets) {
      final entry = _entry(team);
      for (final field in _openFields.where((f) => f.required)) {
        final value = entry[field.id];
        if (value == null || value == '' || (value is List && value.isEmpty)) {
          return context.tr('guest.app_required', {'field': field.label});
        }
      }
    }
    return null;
  }

  void _clear() {
    _answers = {};
    _round++;
    unawaited(widget.service.writeDraft(widget.form, null));
  }

  Future<void> _save() async {
    final missing = _missing();
    if (missing != null) {
      ObsidianFeedback.showWarning(context, title: missing, message: '');
      return;
    }
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final sent = await widget.service.save(widget.form, [for (final team in _targets) _entry(team)]);
      if (!mounted) return;
      setState(_clear);
      if (sent) {
        ObsidianFeedback.showSuccess(context, title: context.tr('guest.app_saved', 'Saved'), message: context.tr('guest.app_saved_note', 'The team has your entry.'));
      } else {
        ObsidianFeedback.showWarning(
          context,
          title: context.tr('guest.app_kept', 'Saved on this device only'),
          message: context.tr('guest.app_kept_note', 'See the top of the page to send it later or show its QR code.'),
        );
      }
    } catch (e) {
      if (mounted) ObsidianFeedback.showError(context, title: context.tr('guest.request_failed', "That didn't work. Try again."), message: '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showQr() {
    final missing = _missing();
    if (missing != null) {
      ObsidianFeedback.showWarning(context, title: missing, message: '');
      return;
    }
    final targets = _targets;
    final type = switch (widget.form) { 'pit' => 'pit-scout', 'qual' => 'qual-scout', _ => 'scout' };
    final match = _match;
    final payload = targets.length == 1
        ? {..._entry(targets.single), 'type': type}
        : {
            'type': 'qual-alliance',
            'scope': _scope,
            'eventKey': _eventKey,
            'matchKey': match!.matchKey,
            'matchNumber': match.matchNumber,
            'entries': [for (final team in targets) {..._entry(team), 'type': type}],
          };
    ObsidianBarcodeModal.show(
      context,
      payload: widget.service.markForQr(payload),
      typeLabel: context.tr('guest.qr_code', 'QR code'),
      targetTeamNumber: targets.first,
      teamLabel: targets.join(', '),
      matchKey: _isPit ? null : match?.displayLabel,
    );
  }

  @override
  Widget build(BuildContext context) {
    final config = _config;
    final secondary = TextStyle(color: ObsidianUITheme.getSecondaryTextColor(context));
    if (_error != null) {
      return ObsidianGlassCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_error!, style: secondary),
            TextButton(onPressed: _load, child: Text(context.tr('guest.app_retry', 'Try again'))),
          ],
        ),
      );
    }
    if (config == null) return const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()));
    final targets = _targets;
    final wholeAlliance = !_isPit && _scope != 'team';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ObsidianGlassCard(child: _selection()),
        if (wholeAlliance)
          for (final team in targets) _fields(config, team, title: context.tr('guest.team', {'team': '$team'}))
        else
          _fields(config, 0),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (!widget.service.info!.qrOnly)
                FilledButton(
                  key: const Key('guest-save'),
                  onPressed: _busy ? null : _save,
                  child: Text(context.tr('guest.app_save', 'Save entry')),
                ),
              OutlinedButton(
                key: const Key('guest-qr'),
                onPressed: _busy ? null : _showQr,
                child: Text(context.tr('guest.qr_code', 'QR code')),
              ),
              TextButton(
                onPressed: _busy ? null : () => setState(_clear),
                child: Text(context.tr('guest.app_clear', 'Clear')),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _selection() {
    final match = _match;
    // With a match picked, its own teams come first.
    final playing = match?.getTeamNumbers() ?? const <int>{};
    final teams = [
      ..._teams.where((t) => playing.contains(t.teamNumber)),
      ..._teams.where((t) => !playing.contains(t.teamNumber)),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.form == 'qual')
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Wrap(
              spacing: 8,
              children: [
                for (final (scope, key, label) in const [
                  ('team', 'guest.app_scope_team', 'One team'),
                  ('red', 'guest.app_scope_red', 'Red alliance'),
                  ('blue', 'guest.app_scope_blue', 'Blue alliance'),
                  ('both', 'guest.app_scope_both', 'Both alliances'),
                ])
                  ChoiceChip(
                    key: Key('guest-scope-$scope'),
                    label: Text(context.tr(key, label)),
                    selected: _scope == scope,
                    onSelected: (_) => _change(() => _scope = scope),
                  ),
              ],
            ),
          ),
        if (!_isPit)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: DropdownButtonFormField<String>(
              key: ValueKey('match-$_matchKey'),
              initialValue: _matchKey,
              isExpanded: true,
              decoration: InputDecoration(labelText: context.tr('guest.app_match', 'Match')),
              items: [
                for (final m in _matches)
                  DropdownMenuItem(value: m.matchKey, child: Text(m.displayLabel, overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (value) => _change(() => _matchKey = value),
            ),
          ),
        if (_isPit || _scope == 'team')
          DropdownButtonFormField<int>(
            key: ValueKey('team-$_matchKey-$_team'),
            initialValue: _team,
            isExpanded: true,
            decoration: InputDecoration(labelText: context.tr('guest.app_team', 'Team')),
            items: [
              for (final t in teams)
                DropdownMenuItem(value: t.teamNumber, child: Text(t.displayName, overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (value) => _change(() => _team = value),
          ),
      ],
    );
  }

  Widget _fields(ScoutingConfigModel config, int slot, {String? title}) {
    final primary = TextStyle(color: ObsidianUITheme.getPrimaryTextColor(context), fontWeight: FontWeight.bold);
    final answers = _answers[slot] ?? const <String, dynamic>{};
    void set(String id, dynamic value) => _change(() => (_answers[slot] ??= {})[id] = value);

    final children = <Widget>[if (title != null) Text(title, style: primary.copyWith(fontSize: 18))];
    String? phase;
    for (final field in config.fields) {
      final type = field.type.toLowerCase();
      if (field.phase != null && field.phase != phase && widget.form == 'match') {
        phase = field.phase;
        children.add(Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 4),
          child: Text(
            context.tr('review.phase.$phase', '${phase![0].toUpperCase()}${phase.substring(1)}'),
            style: primary.copyWith(fontSize: 16),
          ),
        ));
      }
      final fixed = _headings.contains(type) || _notes.contains(type);
      children.add(fixed || guestMayAnswer(field)
          ? DynamicFieldWidget(
              key: ValueKey('$_round-$slot-${field.id}'),
              field: field,
              currentValue: fixed ? null : answers[field.id] ?? _default(field),
              currentPhase: field.phase,
              onChanged: (value) => set(field.id, value),
            )
          : _closedField(field));
    }
    if (widget.form == 'qual' && config.enableRobotRoleCollection) {
      final roles = (answers['robotRoles'] as List? ?? const []).cast<String>();
      children.add(Wrap(
        spacing: 8,
        children: [
          for (final role in _robotRoles)
            FilterChip(
              label: Text(role),
              selected: roles.contains(role),
              onSelected: (on) => set('robotRoles', [...roles.where((r) => r != role), if (on) role]),
            ),
        ],
      ));
    }
    return ObsidianGlassCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children));
  }

  Widget _closedField(ScoutingFieldModel field) {
    final color = ObsidianUITheme.getTertiaryTextColor(context);
    return Container(
      key: Key('guest-closed-${field.id}'),
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: ObsidianUITheme.getBorderColor(context)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(field.label, style: TextStyle(color: color)),
          Text(context.tr('guest.not_available', 'Not available to guests'), style: TextStyle(color: color, fontSize: 12)),
        ],
      ),
    );
  }
}
