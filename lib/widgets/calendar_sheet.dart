import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../l10n/app_localizations.dart';
import '../services/api_service.dart';
import '../theme/obsidian_ui_theme.dart';
import 'obsidian_feedback.dart';
import 'ported_page_kit.dart';

/// Google reads a calendar link from its own servers, so an address only this network can reach won't work there.
/// Same rule as the website's js/components/calendar-subscribe.js.
bool isPrivateHost(String host) =>
    RegExp(r'^(localhost|127\.|10\.|192\.168\.|169\.254\.|172\.(1[6-9]|2\d|3[01])\.|100\.(6[4-9]|[7-9]\d|1[01]\d|12[0-7])\.|\[)').hasMatch(host) ||
    !host.contains('.') ||
    RegExp(r'\.(local|lan|internal|home|test|localhost)$').hasMatch(host);

/// "Add to calendar" on My Assignments: a private link a calendar app keeps reading, or a one-time file.
Future<void> showCalendarSheet(BuildContext context, ApiService apiService) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: ObsidianUITheme.getSurfaceColor(context),
      builder: (_) => _CalendarSheet(apiService: apiService),
    );

class _CalendarSheet extends StatefulWidget {
  final ApiService apiService;
  const _CalendarSheet({required this.apiService});

  @override
  State<_CalendarSheet> createState() => _CalendarSheetState();
}

class _CalendarSheetState extends State<_CalendarSheet> {
  Map<String, dynamic>? _info;
  bool _offline = false;
  bool _busy = false;
  String? _link;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final res = await widget.apiService.requestJson('GET', '/api/calendar/links');
    if (!mounted) return;
    setState(() {
      _info = res.success ? jsonMap(res.data) : null;
      _offline = !res.success;
    });
  }

  /// A link is only made when one of the buttons needs it.
  Future<String> _getLink() async {
    if (_link case final link?) return link;
    final res = await widget.apiService.requestJson('POST', '/api/calendar/links');
    final path = jsonStr(jsonMap(res.data)['path']);
    if (!res.success || path.isEmpty) throw Exception(res.message ?? 'Request failed');
    final link = Uri.parse(widget.apiService.serverUrl).replace(path: path).toString();
    if (mounted) setState(() => _link = link);
    return link;
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      if (mounted) {
        ObsidianFeedback.showError(context,
            message: context.trArgs('calendar.failed', "Couldn't set up the calendar: {error}", {'error': '$e'.replaceFirst('Exception: ', '')}));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open(Uri Function(String webcal) address) async {
    final uri = address((await _getLink()).replaceFirst(RegExp('^https?:'), 'webcal:'));
    var opened = false;
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!opened && mounted) {
      ObsidianFeedback.showWarning(context,
          message: context.tr('calendar.no_app', 'No calendar app on this device opens subscription links. Copy the link and add it in your calendar app instead.'));
    }
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: await _getLink()));
    if (mounted) ObsidianFeedback.showSuccess(context, message: context.tr('calendar.copied', 'Link copied'));
  }

  Future<void> _download() async {
    final res = await widget.apiService.requestBytes('/api/calendar/download');
    if (mounted) await saveDownloadedBytes(context, res, 'scouting-shifts.ics', 'text/calendar');
  }

  Future<void> _turnOff() async {
    final sure = await confirmPortedAction(context,
        title: context.tr('calendar.turn_off', 'Turn off all my links'),
        message: context.tr('calendar.turn_off_confirm', 'Calendars using your links will stop updating. You can add them again with a new link.'),
        confirmLabel: context.tr('calendar.turn_off_short', 'Turn off'),
        destructive: true);
    if (!sure) return;
    final res = await widget.apiService.requestJson('DELETE', '/api/calendar/links');
    if (!res.success) throw Exception(res.message ?? 'Request failed');
    _link = null;
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final muted = TextStyle(color: ObsidianUITheme.getSecondaryTextColor(context), fontSize: 13.5, height: 1.45);
    final local = isPrivateHost(Uri.parse(widget.apiService.serverUrl).host);
    final info = _info;
    final shifts = jsonInt(info?['shifts']) ?? 0, untimed = jsonInt(info?['untimed']) ?? 0;
    final status = _offline
        ? context.tr('calendar.offline', 'Connect to the internet to set up a calendar link.')
        : info == null
            ? ''
            : [
                shifts > 0
                    ? context.trArgs('calendar.shifts', 'Shifts on your calendar: {count}.', {'count': '$shifts'})
                    : context.tr('calendar.no_shifts',
                        "You have no timed shifts yet. You can subscribe now and they'll appear when you're assigned."),
                if (untimed > 0) context.trArgs('calendar.untimed', 'Left out because they have no set time: {count}.', {'count': '$untimed'}),
              ].join(' ');
    VoidCallback? on(Future<void> Function() action) => _busy || _offline ? null : () => _run(action);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Text(context.tr('calendar.title', 'Add your shifts to a calendar'), style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 10),
        Text(
          context.tr('calendar.intro',
              'Your matches appear as shifts and follow schedule changes. Calendar apps check for updates on their own timing, which can take several hours, so keep an eye on this page during the event.'),
          style: muted,
        ),
        if (status.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Text(status)),
        const SizedBox(height: 14),
        FilledButton(
          onPressed: local
              ? null
              : on(() => _open((webcal) => Uri.parse('https://calendar.google.com/calendar/r?cid=${Uri.encodeQueryComponent(webcal)}'))),
          child: Text(context.tr('calendar.google', 'Google Calendar')),
        ),
        FilledButton(onPressed: on(() => _open(Uri.parse)), child: Text(context.tr('calendar.apple', 'Apple Calendar or Outlook'))),
        OutlinedButton(onPressed: on(_copy), child: Text(context.tr('calendar.copy', 'Copy link'))),
        OutlinedButton(onPressed: on(_download), child: Text(context.tr('calendar.download', 'Download once (.ics)'))),
        const SizedBox(height: 10),
        Text(
          local
              ? context.tr('calendar.google_local', "Google Calendar can't reach this server because its address only works on your network.")
              : context.tr('calendar.google_phone',
                  "If the Google Calendar app opens without asking to add it, open calendar.google.com on a computer and add the copied link under Other calendars."),
          style: muted,
        ),
        const SizedBox(height: 8),
        Text(context.tr('calendar.private', "Anyone with the link can see your shifts, so don't share it."), style: muted),
        if (_link != null || (jsonInt(info?['links']) ?? 0) > 0)
          TextButton(
            onPressed: on(_turnOff),
            child: Text(context.tr('calendar.turn_off', 'Turn off all my links'), style: const TextStyle(color: ObsidianUITheme.errorRed)),
          ),
      ]),
    );
  }
}
