import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../l10n/app_localizations.dart';
import '../models/api_response.dart';
import '../services/api_service.dart';
import '../theme/obsidian_ui_theme.dart';
import 'obsidian_feedback.dart';
import 'obsidian_glass_card.dart';
import 'ported_page_kit.dart' show jsonMap, jsonMaps;

const _forms = [
  ('match', 'guest_links.form_match', 'Match form'),
  ('pit', 'guest_links.form_pit', 'Pit form'),
  ('qual', 'guest_links.form_qual', 'Qualitative form'),
];

const _roles = [
  ('SCOUT', 'guest_links.role_scout', 'Scouting forms only'),
  ('ANALYTICS', 'guest_links.role_analytics', 'Scouting forms and all analysis pages'),
  ('CUSTOM', 'guest_links.role_custom', 'Scouting forms and the pages you pick'),
];

/// The analysis pages a guest link can open.
const guestPageTitles = {
  'match-data': 'Match Data',
  'pit-data': 'Pit Data',
  'qual-data': 'Qual Data',
  'all-data': 'All Data',
  'team': 'Team',
  'graphs': 'Graphs',
  'analytics': 'Analytics',
  'compare': 'Compare Teams',
  'custom-analytics': 'Custom Analytics',
  'rankings': 'Rankings',
  'projected-rankings': 'Projected Rankings',
  'predictor': 'Match Predictor',
  'event-predictor': 'Event Predictor',
};

String _formLabel(BuildContext context, String id) {
  final form = _forms.where((f) => f.$1 == id).firstOrNull;
  return form == null ? id : context.tr(form.$2, form.$3);
}

String guestPageLabel(BuildContext context, String page) => context.tr('public.page.$page', guestPageTitles[page] ?? page);

List<String> _strings(dynamic value) => [for (final item in (value is List ? value : const [])) item.toString()];

/// Guest links of the team: create, share, edit and turn off. Same as the box on the website's Users page. Shows
/// nothing while the server doesn't offer guest links or the user can't manage them.
class GuestLinksCard extends StatefulWidget {
  final ApiService apiService;

  const GuestLinksCard({super.key, required this.apiService});

  @override
  State<GuestLinksCard> createState() => _GuestLinksCardState();
}

class _GuestLinksCardState extends State<GuestLinksCard> {
  Map<String, dynamic>? _data;
  String? _error;
  bool _busy = false;

  ApiService get _api => widget.apiService;

  @override
  void initState() {
    super.initState();
    if (_api.hasFeature('guest_links')) unawaited(_load());
  }

  Future<void> _load() async {
    final reply = await _api.requestJson('GET', '/api/guest-links');
    if (!mounted) return;
    setState(() {
      if (reply.success) {
        _data = jsonMap(reply.data);
        _error = null;
      } else if (reply.statusCode == 403 || reply.statusCode == 404) {
        _data = null;
        _error = null;
      } else {
        _error = reply.message ?? context.tr('guest.network_error', "Couldn't reach the server.");
      }
    });
  }

  String _url(Map<String, dynamic> link) =>
      '${_api.currentServerUrl.replaceAll(RegExp(r'/+$'), '')}/guest#${link['token']}';

  void _failed(ApiResponse<dynamic> reply) => ObsidianFeedback.showError(
        context,
        title: context.tr('guest.request_failed', "That didn't work. Try again."),
        message: reply.message ?? '',
      );

  Future<void> _copy(String url) async {
    await Clipboard.setData(ClipboardData(text: url));
    if (mounted) ObsidianFeedback.showSuccess(context, title: context.tr('guest_links.copied', 'Link copied'), message: '');
  }

  Future<void> _edit(Map<String, dynamic>? link) async {
    if (_busy) return;
    setState(() => _busy = true);
    final fields = await _api.requestJson('GET', '/api/guest-links/fields');
    if (!mounted) return;
    setState(() => _busy = false);
    if (!fields.success) return _failed(fields);
    final saved = await Navigator.of(context).push(MaterialPageRoute<(Map<String, dynamic>, String)>(
      fullscreenDialog: true,
      builder: (_) => GuestLinkEditor(apiService: _api, link: link, settings: _data!, fields: jsonMap(fields.data)),
    ));
    if (saved == null || !mounted) return;
    await _load();
    if (!mounted) return;
    if (link == null) {
      await _share(saved.$1, pin: saved.$2);
    } else {
      ObsidianFeedback.showSuccess(context, title: context.tr('guest_links.saved', 'Guest link saved'), message: '');
    }
  }

  /// The link and its QR code, drawn on this device so the link isn't sent to anyone.
  Future<void> _share(Map<String, dynamic> link, {String pin = ''}) {
    final url = _url(link);
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(link['title'].toString()),
        content: SizedBox(
          width: 320,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SelectableText(url, key: const Key('guest-link-url'), textDirection: TextDirection.ltr),
              if (pin.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(ctx.tr('guest_links.pin_once', {'pin': pin})),
              ],
              const SizedBox(height: 16),
              Container(
                color: Colors.white,
                padding: const EdgeInsets.all(12),
                // Its size has to be fixed: the dialog asks for it before layout, which QrImageView cannot answer.
                child: SizedBox.square(dimension: 220, child: QrImageView(data: url, backgroundColor: Colors.white)),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => _copy(url), child: Text(ctx.tr('guest_links.copy', 'Copy link'))),
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(MaterialLocalizations.of(ctx).closeButtonLabel)),
        ],
      ),
    );
  }

  Future<void> _change(String question, String action, Future<ApiResponse<dynamic>> Function() send,
      String Function(dynamic data) done) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(question),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.tr('common.cancel', 'Cancel'))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: ObsidianUITheme.errorRed),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(action),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    setState(() => _busy = true);
    final reply = await send();
    if (!mounted) return;
    setState(() => _busy = false);
    if (reply.success) {
      ObsidianFeedback.showSuccess(context, title: done(reply.data), message: '');
    } else {
      _failed(reply);
    }
    await _load();
  }

  Future<void> _turnOff(Map<String, dynamic> link) => _change(
        context.tr('guest_links.revoke_confirm', {'title': '${link['title']}'}),
        context.tr('guest_links.revoke', 'Turn off'),
        () => _api.requestJson('POST', '/api/guest-links/${link['id']}/revoke', body: const {}),
        (_) => context.tr('guest_links.revoked', 'Guest link turned off'),
      );

  Future<void> _deleteEntries(Map<String, dynamic> link) => _change(
        context.tr('guest_links.delete_confirm', {'count': '${link['entryCount']}', 'title': '${link['title']}'}),
        context.tr('guest_links.delete_entries', 'Delete its entries'),
        () => _api.requestJson('DELETE', '/api/guest-links/${link['id']}/entries'),
        (data) => context.tr('guest_links.deleted', {'count': '${jsonMap(data)['deleted']}'}),
      );

  String _status(Map<String, dynamic> link) {
    final dates = MaterialLocalizations.of(context);
    final ends = DateTime.tryParse('${link['expiresAt']}')?.toLocal() ?? DateTime.now();
    if (link['revoked'] == true) return context.tr('guest_links.status_off', 'Turned off');
    if (!ends.isAfter(DateTime.now())) return context.tr('guest_links.status_ended', {'date': dates.formatMediumDate(ends)});
    if (link['active'] != true) return context.tr('guest_links.status_paused', 'Not working');
    return context.tr('guest_links.status_until',
        {'date': '${dates.formatMediumDate(ends)}, ${TimeOfDay.fromDateTime(ends).format(context)}'});
  }

  String _details(Map<String, dynamic> link) {
    final role = _roles.firstWhere((r) => r.$1 == link['role'], orElse: () => _roles.first);
    final entries = (link['entryCount'] as num?)?.toInt() ?? 0;
    return [
      _strings(link['forms']).map((f) => _formLabel(context, f)).join(', '),
      if (role.$1 == 'CUSTOM') _strings(link['pages']).map((p) => guestPageLabel(context, p)).join(', '),
      if (role.$1 == 'ANALYTICS') context.tr(role.$2, role.$3),
      link['hasPin'] == true ? context.tr('guest_links.has_pin', 'PIN on') : context.tr('guest_links.no_pin', 'No PIN'),
      if (link['qrOnly'] == true) context.tr('guest_links.qr_only_short', 'QR codes only'),
      entries == 1 ? context.tr('guest_links.entries_one', '1 entry') : context.tr('guest_links.entries', {'count': '$entries'}),
      context.tr('guest_links.made_by', {'name': '${link['createdBy']}'}),
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    if (data == null && _error == null) return const SizedBox.shrink();
    final primary = TextStyle(color: ObsidianUITheme.getPrimaryTextColor(context));
    final note = TextStyle(fontSize: 12, color: ObsidianUITheme.getSecondaryTextColor(context));
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: ObsidianGlassCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.tr('guest_links.title', 'Let someone scout without an account'),
                style: primary.copyWith(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text(
              context.tr('guest_links.intro',
                  "Create a guest link. Anyone who has it can scout for your team, so only give it to people you know. Guests can't type text, take photos or see who is on your team, and their entries are marked as guest entries."),
              style: note,
            ),
            const SizedBox(height: 8),
            if (_error != null) ...[
              Text(_error!, style: note),
              TextButton(onPressed: _load, child: Text(context.tr('guest.app_retry', 'Try again'))),
            ],
            if (data != null) ...[
              OutlinedButton.icon(
                key: const Key('guest-link-create'),
                onPressed: _busy ? null : () => _edit(null),
                icon: const Icon(Icons.add_link_rounded, size: 18),
                label: Text(context.tr('guest_links.create', 'Create a guest link')),
              ),
              for (final link in jsonMaps(data['links'])) ...[
                const Divider(height: 24),
                Text('${link['title']}', style: primary.copyWith(fontWeight: FontWeight.bold)),
                Text(_status(link), style: note),
                Text(_details(link), style: note),
                Wrap(
                  spacing: 4,
                  children: [
                    if (link['active'] == true) ...[
                      TextButton(onPressed: () => _copy(_url(link)), child: Text(context.tr('guest_links.copy', 'Copy link'))),
                      TextButton(onPressed: () => _share(link), child: Text(context.tr('guest_links.show_qr', 'QR code'))),
                    ],
                    if (link['revoked'] != true) ...[
                      TextButton(onPressed: _busy ? null : () => _edit(link), child: Text(context.tr('guest_links.edit', 'Edit'))),
                      TextButton(onPressed: _busy ? null : () => _turnOff(link), child: Text(context.tr('guest_links.revoke', 'Turn off'))),
                    ],
                    if (((link['entryCount'] as num?) ?? 0) > 0)
                      TextButton(
                        onPressed: _busy ? null : () => _deleteEntries(link),
                        child: Text(context.tr('guest_links.delete_entries', 'Delete its entries')),
                      ),
                  ],
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

/// Creates a guest link, or edits [link]. Gives back the saved link and its new PIN.
class GuestLinkEditor extends StatefulWidget {
  final ApiService apiService;
  final Map<String, dynamic>? link;

  /// The reply of `GET /api/guest-links`: `pages`, `maxDays` and `defaultDays`.
  final Map<String, dynamic> settings;

  /// The reply of `GET /api/guest-links/fields`: each form's fields as a guest gets them.
  final Map<String, dynamic> fields;

  const GuestLinkEditor({super.key, required this.apiService, this.link, required this.settings, required this.fields});

  @override
  State<GuestLinkEditor> createState() => _GuestLinkEditorState();
}

class _GuestLinkEditorState extends State<GuestLinkEditor> {
  late final Map<String, dynamic>? _link = widget.link;
  late final _title = TextEditingController(text: _link?['title']?.toString() ?? '');
  late final _pin = TextEditingController(text: _link == null ? _randomPin() : '');
  late final _days = TextEditingController(text: _link == null ? '${widget.settings['defaultDays']}' : '');
  late String _role = _link?['role']?.toString() ?? 'SCOUT';
  late final Set<String> _picked = _link == null ? {for (final f in _forms) f.$1} : _strings(_link['forms']).toSet();
  late final Set<String> _pages = _strings(_link?['pages']).toSet();
  late final Map<String, Set<String>> _excluded = {
    for (final f in _forms) f.$1: _strings(jsonMap(_link?['excludedFields'])[f.$1]).toSet(),
  };
  late bool _qrOnly = _link?['qrOnly'] == true;
  bool _removePin = false;
  bool _confirmed = false;
  bool _busy = false;
  String? _error;

  static String _randomPin() => Random.secure().nextInt(1000000).toString().padLeft(6, '0');

  @override
  void dispose() {
    _title.dispose();
    _pin.dispose();
    _days.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final pin = _pin.text.trim();
    final days = _days.text.trim();
    String? problem;
    if (!_confirmed) {
      problem = context.tr('guest_links.confirm_first', 'Check the fields and tick the box above first.');
    } else if (pin.isNotEmpty && !RegExp(r'^[0-9]{6,12}$').hasMatch(pin)) {
      problem = context.tr('guest_links.pin_wrong', 'The PIN must be 6 to 12 digits.');
    }
    setState(() => _error = problem);
    if (problem != null) return;

    final link = _link;
    final title = _title.text.trim();
    final body = <String, dynamic>{
      'title': title.isEmpty ? context.tr('guest_links.default_name', 'Guest link') : title,
      'forms': [for (final f in _forms) if (_picked.contains(f.$1)) f.$1],
      if (_role == 'CUSTOM') 'pages': _pages.toList(),
      'excludedFields': {for (final e in _excluded.entries) e.key: e.value.toList()},
      'qrOnly': _qrOnly,
      'confirmedNoPersonalDetails': true,
      if (int.tryParse(days) != null) 'expiresInDays': int.parse(days),
      if (link == null) 'role': _role,
      if (pin.isNotEmpty) 'pin': pin else if (link != null && _removePin) 'pin': '',
    };
    setState(() => _busy = true);
    final reply = await widget.apiService
        .requestJson(link == null ? 'POST' : 'PUT', '/api/guest-links${link == null ? '' : '/${link['id']}'}', body: body);
    if (!mounted) return;
    if (reply.success) return Navigator.of(context).pop((jsonMap(reply.data), pin));
    setState(() {
      _busy = false;
      _error = reply.message ?? context.tr('guest.request_failed', "That didn't work. Try again.");
    });
  }

  Widget _check(String label, bool value, ValueChanged<bool> onChanged, {Key? key}) => Material(
        type: MaterialType.transparency,
        child: CheckboxListTile(
          key: key,
          contentPadding: EdgeInsets.zero,
          dense: true,
          controlAffinity: ListTileControlAffinity.leading,
          title: Text(label, style: TextStyle(color: ObsidianUITheme.getPrimaryTextColor(context), fontSize: 14)),
          value: value,
          onChanged: _busy ? null : (on) => setState(() => onChanged(on ?? false)),
        ),
      );

  void _toggle(Set<String> set, String id, bool on) => on ? set.add(id) : set.remove(id);

  /// The form's fields as a guest gets them. Options are listed because they can be a list of people.
  List<Widget> _fieldList(String form, TextStyle heading, TextStyle note) {
    final fields = jsonMaps(widget.fields[form]);
    final open = fields.where((f) => f['available'] == true).toList();
    final closed = fields.where((f) => f['available'] != true).map((f) => '${f['label']}').join(', ');
    return [
      const SizedBox(height: 12),
      Text(_formLabel(context, form), style: heading),
      if (open.isEmpty) Text(context.tr('guest_links.no_fields', "Guests can't answer any field on this form."), style: note),
      for (final field in open)
        _check(
          '${field['label']}${_strings(field['options']).isEmpty ? '' : ' (${_strings(field['options']).join(', ')})'}',
          !_excluded[form]!.contains(field['id']),
          (on) => _toggle(_excluded[form]!, '${field['id']}', !on),
          key: Key('guest-field-$form-${field['id']}'),
        ),
      if (closed.isNotEmpty) Text(context.tr('guest_links.never_shown', {'fields': closed}), style: note),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final link = _link;
    final hasPin = link?['hasPin'] == true;
    final heading = TextStyle(color: ObsidianUITheme.getPrimaryTextColor(context), fontWeight: FontWeight.bold, fontSize: 15);
    final note = TextStyle(fontSize: 12, color: ObsidianUITheme.getSecondaryTextColor(context));
    return Scaffold(
      appBar: AppBar(
        title: Text(link == null
            ? context.tr('guest_links.create', 'Create a guest link')
            : context.tr('guest_links.edit_title', 'Edit guest link')),
      ),
      body: Container(
        decoration: ObsidianUITheme.getBackgroundDecoration(context),
        alignment: Alignment.topCenter,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _title,
                  maxLength: 120,
                  decoration: InputDecoration(
                    labelText: context.tr('guest_links.name', 'Name'),
                    hintText: context.tr('guest_links.name_hint', 'For example: Saturday volunteers'),
                    counterText: '',
                  ),
                ),
                if (link == null) ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    key: const Key('guest-link-role'),
                    initialValue: _role,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: context.tr('guest_links.role', 'What guests can open')),
                    items: [
                      for (final (id, key, label) in _roles) DropdownMenuItem(value: id, child: Text(context.tr(key, label))),
                    ],
                    onChanged: (value) => setState(() => _role = value ?? _role),
                  ),
                ],
                if (_role == 'CUSTOM') ...[
                  const SizedBox(height: 16),
                  Text(context.tr('guest_links.pages', 'Analysis pages'), style: heading),
                  for (final page in _strings(widget.settings['pages']))
                    _check(guestPageLabel(context, page), _pages.contains(page), (on) => _toggle(_pages, page, on),
                        key: Key('guest-page-$page')),
                ],
                const SizedBox(height: 16),
                Text(context.tr('guest_links.forms', 'Forms'), style: heading),
                for (final (id, key, label) in _forms)
                  _check(context.tr(key, label), _picked.contains(id), (on) => _toggle(_picked, id, on), key: Key('guest-form-$id')),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('guest-link-pin'),
                  controller: _pin,
                  keyboardType: TextInputType.number,
                  maxLength: 12,
                  decoration: InputDecoration(
                    labelText: context.tr('guest_links.pin', 'PIN (6 to 12 digits)'),
                    counterText: '',
                    helperMaxLines: 4,
                    helperText: link == null
                        ? context.tr('guest_links.pin_note', 'Give it to guests separately from the link. Leave empty for no PIN.')
                        : hasPin
                            ? context.tr('guest_links.pin_keep',
                                'Leave empty to keep the current PIN. A new PIN makes everyone open the link again.')
                            : context.tr('guest_links.pin_add',
                                'This link has no PIN. Adding one makes everyone open the link again.'),
                  ),
                ),
                if (hasPin) _check(context.tr('guest_links.pin_remove', 'Remove the PIN'), _removePin, (on) => _removePin = on),
                const SizedBox(height: 12),
                TextField(
                  controller: _days,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(3)],
                  decoration: InputDecoration(
                    labelText: link == null
                        ? context.tr('guest_links.days', 'Days it works')
                        : context.tr('guest_links.days_more', 'Days from now until it ends'),
                    hintText: link == null ? null : context.tr('guest_links.days_keep', 'No change'),
                  ),
                ),
                _check(
                  context.tr('guest_links.qr_only', "QR codes only: guests can't upload, a team member scans each entry"),
                  _qrOnly,
                  (on) => _qrOnly = on,
                ),
                const SizedBox(height: 16),
                Text(context.tr('guest_links.fields_title', 'What guests will be asked'), style: heading.copyWith(fontSize: 17)),
                Text(
                  context.tr('guest_links.fields_note', "Untick anything guests shouldn't see, above all lists with people's names."),
                  style: note,
                ),
                for (final f in _forms)
                  if (_picked.contains(f.$1)) ..._fieldList(f.$1, heading, note),
                const Divider(height: 32),
                _check(
                  context.tr('guest_links.confirm',
                      "I checked these fields. None of them asks for a person's name or other personal details."),
                  _confirmed,
                  (on) => _confirmed = on,
                  key: const Key('guest-link-confirm'),
                ),
                if (_error != null)
                  Text(_error!, key: const Key('guest-link-error'), style: const TextStyle(color: ObsidianUITheme.errorRed)),
                const SizedBox(height: 12),
                FilledButton(
                  key: const Key('guest-link-save'),
                  onPressed: _busy ? null : _save,
                  child: Text(link == null ? context.tr('guest_links.create_short', 'Create') : context.tr('guest_links.save', 'Save')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
