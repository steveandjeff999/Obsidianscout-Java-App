import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_localizations.dart';
import '../services/guest_service.dart';
import '../theme/obsidian_ui_theme.dart';
import '../widgets/guest_entry_form.dart';
import '../widgets/guest_links_card.dart' show guestPageLabel, guestPageTitles;
import '../widgets/obsidian_barcode_modal.dart';
import '../widgets/obsidian_glass_card.dart';
import 'guest_link_screen.dart';

const _formTitles = {
  'match': ('guest.page.scout', 'Match scouting'),
  'pit': ('guest.page.pit', 'Pit scouting'),
  'qual': ('guest.page.qual', 'Qualitative scouting'),
};

String _qrType(String form) => switch (form) { 'pit' => 'pit-scout', 'qual' => 'qual-scout', _ => 'scout' };

/// Scouting with an open guest link: its forms, the entries still on this device, and links to its analysis pages.
class GuestScoutScreen extends StatefulWidget {
  final GuestService service;

  const GuestScoutScreen({super.key, required this.service});

  @override
  State<GuestScoutScreen> createState() => _GuestScoutScreenState();
}

class _GuestScoutScreenState extends State<GuestScoutScreen> with WidgetsBindingObserver {
  GuestService get _service => widget.service;
  late final Timer _retry;
  String? _form;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _service.addListener(_changed);
    _form = _service.info?.forms.firstOrNull;
    unawaited(_service.refreshInfo().then((_) => _service.sendWaiting()));
    _retry = Timer.periodic(const Duration(seconds: 60), (_) => unawaited(_service.sendWaiting()));
  }

  @override
  void dispose() {
    _retry.cancel();
    _service.removeListener(_changed);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_service.sendWaiting());
  }

  void _changed() {
    if (!mounted) return;
    setState(() {
      final forms = _service.info?.forms ?? const [];
      if (!forms.contains(_form)) _form = forms.firstOrNull;
    });
  }

  Future<bool> _ask(String question, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          content: Text(question),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.tr('common.cancel', 'Cancel'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(action)),
          ],
        ),
      ) ??
      false;

  Future<void> _exit() async {
    final count = _service.entries.length;
    final question = count > 0
        ? context.tr('guest.exit_unsent', {'count': '$count'})
        : context.tr('guest.exit_confirm', 'Exit guest scouting? Drafts on this device are deleted. You can open the link again later.');
    if (!await _ask(question, context.tr('guest.exit', 'Exit')) || !mounted) return;
    final navigator = Navigator.of(context);
    await _service.exit();
    if (navigator.mounted) navigator.pop();
  }

  void _openAgain() {
    final address = _service.address;
    if (address == null) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => GuestLinkScreen(service: _service, again: address)),
    );
  }

  Future<void> _openPage(String page) async {
    final uri = _service.address!.browserUri(page);
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) await launchUrl(uri);
  }

  void _showQr(GuestEntry entry) => ObsidianBarcodeModal.show(
        context,
        payload: _service.markForQr({...entry.data, 'type': _qrType(entry.form)}),
        typeLabel: _title(_formTitles[entry.form]!),
        targetTeamNumber: (entry.data['targetTeamNumber'] as num?)?.toInt() ?? 0,
        matchKey: entry.data['matchKey']?.toString(),
      );

  Future<void> _remove(GuestEntry entry) async {
    final sure = await _ask(
      context.tr('guest.remove_confirm', 'Remove this entry from this device? If nobody scanned its QR code, it is lost.'),
      context.tr('guest.remove', 'Remove'),
    );
    if (sure) await _service.remove(entry.id);
  }

  String _title((String, String) text) => context.tr(text.$1, text.$2);

  String? _statusText() => switch (_service.status) {
        GuestStatus.pinNeeded => context.tr('guest.status_pin',
            'Open the guest link again to keep uploading. Entries stay on this device until then.'),
        GuestStatus.gone => context.tr('guest.status_gone',
            'This guest link has ended. A team member can still scan the QR codes of the entries on this device.'),
        GuestStatus.full => context.tr('guest.status_full',
            'This guest link has reached its limit. A team member can still scan the QR codes of the entries on this device.'),
        GuestStatus.ok when _service.info!.qrOnly =>
          context.tr('guest.status_qr_only', 'This link makes QR codes. Show each one to a team member to scan.'),
        GuestStatus.ok => null,
      };

  @override
  Widget build(BuildContext context) {
    final info = _service.info;
    if (info == null) return const Scaffold();
    final secondary = TextStyle(color: ObsidianUITheme.getSecondaryTextColor(context));
    final primary = TextStyle(color: ObsidianUITheme.getPrimaryTextColor(context));
    final status = _statusText();
    final entries = _service.entries;
    final until = info.expiresAt?.toLocal();
    final dates = MaterialLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('guest.scouting_for', {'team': info.teamLabel})),
        actions: [
          TextButton(key: const Key('guest-exit'), onPressed: _exit, child: Text(context.tr('guest.exit', 'Exit'))),
        ],
      ),
      body: Container(
        decoration: ObsidianUITheme.getBackgroundDecoration(context),
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: 12),
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                [
                  info.title,
                  if (until != null)
                    context.tr('guest.until', {
                      'date': '${dates.formatMediumDate(until)}, ${TimeOfDay.fromDateTime(until).format(context)}',
                    }),
                ].join(' · '),
                style: secondary,
              ),
            ),
            if (status != null)
              ObsidianGlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(status, key: const Key('guest-status'), style: primary),
                    if (_service.status == GuestStatus.pinNeeded)
                      TextButton(onPressed: _openAgain, child: Text(context.tr('guest.open_again', 'Open it again'))),
                  ],
                ),
              ),
            if (entries.isNotEmpty) _waitingCard(entries, primary, secondary),
            if (info.forms.length > 1)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final form in info.forms.where(_formTitles.containsKey))
                      ChoiceChip(
                        key: Key('guest-form-$form'),
                        label: Text(_title(_formTitles[form]!)),
                        selected: form == _form,
                        onSelected: (_) => setState(() => _form = form),
                      ),
                  ],
                ),
              ),
            if (_form != null) GuestEntryForm(key: ValueKey('${info.linkId}-$_form'), service: _service, form: _form!),
            if (info.pages.isNotEmpty) _pagesCard(info.pages, primary, secondary),
          ],
        ),
      ),
    );
  }

  Widget _waitingCard(List<GuestEntry> entries, TextStyle primary, TextStyle secondary) => ObsidianGlassCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              entries.length == 1
                  ? context.tr('guest.unsent_one', "1 entry hasn't been sent.")
                  : context.tr('guest.unsent_many', {'count': '${entries.length}'}),
              key: const Key('guest-unsent'),
              style: primary.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              context.tr('guest.unsent_help', 'Have a team member scan each code. Remove an entry only after it was scanned.'),
              style: secondary,
            ),
            for (final entry in entries)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      [
                        _title(_formTitles[entry.form]!),
                        context.tr('guest.team', {'team': '${entry.data['targetTeamNumber']}'}),
                        if (entry.data['matchKey'] != null) '${entry.data['matchKey']}'.split('_').last.toUpperCase(),
                      ].join(' · '),
                      style: primary,
                    ),
                    if (entry.problem != null) Text(entry.problem!, style: secondary),
                    Wrap(
                      spacing: 8,
                      children: [
                        OutlinedButton(onPressed: () => _showQr(entry), child: Text(context.tr('guest.qr_code', 'QR code'))),
                        TextButton(onPressed: () => _remove(entry), child: Text(context.tr('guest.remove', 'Remove'))),
                      ],
                    ),
                  ],
                ),
              ),
            if (_service.status == GuestStatus.ok && !_service.info!.qrOnly && _service.hasWaiting)
              TextButton(
                onPressed: _service.isSending ? null : _service.sendWaiting,
                child: Text(context.tr('guest.send_now', 'Send now')),
              ),
          ],
        ),
      );

  Widget _pagesCard(List<String> pages, TextStyle primary, TextStyle secondary) => ObsidianGlassCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.tr('guest_links.pages', 'Analysis pages'), style: primary.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text(context.tr('guest.app_pages_note', 'These open in your browser.'), style: secondary),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final page in pages.where(guestPageTitles.containsKey))
                  ActionChip(label: Text(guestPageLabel(context, page)), onPressed: () => _openPage(page)),
              ],
            ),
          ],
        ),
      );
}
