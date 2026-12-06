import 'dart:async';

import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../services/api_service.dart';
import '../services/user_export_service.dart';
import '../theme/obsidian_ui_theme.dart';
import 'obsidian_glass_card.dart';
import 'ported_page_kit.dart';

/// Settings card for Export my data (#87): starts a background export, shows its progress, and offers the download
/// once it's ready (valid 24 hours). The server also sends a notification when it's done.
class UserExportCard extends StatefulWidget {
  final ApiService apiService;
  const UserExportCard({super.key, required this.apiService});

  @override
  State<UserExportCard> createState() => _UserExportCardState();
}

class _UserExportCardState extends State<UserExportCard> {
  Map<String, dynamic>? _status;
  bool _busy = false;
  Timer? _poll;
  StreamSubscription<Map<String, dynamic>>? _sub;

  @override
  void initState() {
    super.initState();
    _refresh();
    _sub = UserExportService.events.listen((e) {
      if (e['subjectId'] == null || e['subjectId'] == widget.apiService.currentUser?.id) _refresh();
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    final s = await UserExportService.status(widget.apiService);
    if (!mounted) return;
    setState(() => _status = s);
    _poll?.cancel();
    if (UserExportService.isRunning(s)) _poll = Timer(const Duration(seconds: 5), _refresh);
  }

  Future<void> _start() async {
    setState(() => _busy = true);
    try {
      final s = await UserExportService.start(widget.apiService);
      if (!mounted) return;
      setState(() => _status = s);
      if (UserExportService.isRunning(s)) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(context.tr('export.started', "Making the export. You'll get a notification when it's ready."))));
        _poll?.cancel();
        _poll = Timer(const Duration(seconds: 5), _refresh);
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _download() async {
    final id = jsonStr(_status?['jobId']);
    if (id.isEmpty) return;
    final res = await widget.apiService.requestBytes(UserExportService.downloadPath(id));
    if (!mounted) return;
    await saveDownloadedBytes(context, res, 'obsidianscout-data.zip', 'application/zip');
  }

  String _time(String? iso) {
    final d = iso == null ? null : DateTime.tryParse(iso)?.toLocal();
    if (d == null) return '';
    return '${MaterialLocalizations.of(context).formatShortDate(d)} ${TimeOfDay.fromDateTime(d).format(context)}';
  }

  Widget _statusLine(BuildContext context) {
    final s = _status;
    final muted = TextStyle(fontSize: 12, color: ObsidianUITheme.getSecondaryTextColor(context));
    if (s == null) return const SizedBox.shrink();
    final next = jsonStr(s['nextAllowedAt']);
    final nextText = next.isNotEmpty && (DateTime.tryParse(next)?.isAfter(DateTime.now()) ?? false)
        ? ' ${context.trArgs('export.next_at', 'You can start another at {time}.', {'time': _time(next)})}'
        : '';
    switch (s['status']) {
      case 'queued':
      case 'running':
        return Row(children: [
          const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
          const SizedBox(width: 8),
          Expanded(child: Text(context.tr('export.running', "Making your export. You'll get a notification when it's ready; you can leave this page."), style: muted)),
        ]);
      case 'ready':
        return Text(
          context.trArgs('export.ready', 'Ready ({size}). Download it before {time}.',
                  {'size': UserExportService.formatSize(jsonInt(s['sizeBytes'])), 'time': _time(jsonStr(s['expiresAt']))}) +
              nextText,
          style: muted,
        );
      case 'failed':
        return Text(context.trArgs('export.failed_job', 'The last export failed: {error}', {'error': jsonStr(s['error'])}) + nextText,
            style: muted.copyWith(color: ObsidianUITheme.errorRed));
      case 'expired':
        return Text(context.tr('export.expired', 'Your last export has expired.') + nextText, style: muted);
      default:
        return nextText.isEmpty ? const SizedBox.shrink() : Text(nextText.trim(), style: muted);
    }
  }

  @override
  Widget build(BuildContext context) {
    final running = UserExportService.isRunning(_status);
    final ready = _status?['status'] == 'ready';
    return ObsidianGlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.download_rounded, color: ObsidianUITheme.primaryAccent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(context.tr('export.title', 'Export my data'),
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            context.tr('export.desc_lazy',
                "Download everything the server holds about you: your account, devices, preferences, every entry you submitted with its photos, assignments, predictions, chat messages and comments. It's made in the background and you get a notification when it's ready. Once every 15 minutes."),
            style: TextStyle(fontSize: 12, color: ObsidianUITheme.getSecondaryTextColor(context)),
          ),
          const SizedBox(height: 8),
          _statusLine(context),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: _busy || running ? null : _start,
                icon: const Icon(Icons.archive_outlined, size: 18),
                label: Text(context.tr('export.button_start', 'Export my data')),
              ),
              if (ready)
                OutlinedButton.icon(
                  onPressed: _download,
                  icon: const Icon(Icons.download_rounded, size: 18),
                  label: Text(context.tr('export.download', 'Download')),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
