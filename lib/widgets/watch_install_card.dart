import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../services/app_update_service.dart';
import '../services/watch_install_service.dart';
import '../theme/obsidian_ui_theme.dart';
import 'obsidian_glass_card.dart';

/// Settings card that sends the latest Wear OS app to a paired watch. Android only, and only shown while a watch
/// is connected. The watch app must be installed once by hand; after that this updates it.
class WatchInstallCard extends StatefulWidget {
  /// Bump to make the card look for watches again (Settings does when it's shown).
  final int refreshToken;
  const WatchInstallCard({super.key, this.refreshToken = 0});

  @override
  State<WatchInstallCard> createState() => _WatchInstallCardState();
}

class _WatchInstallCardState extends State<WatchInstallCard> {
  WatchStatus _status = WatchStatus.none;
  bool _busy = false;
  String? _stage;
  double? _progress;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void didUpdateWidget(covariant WatchInstallCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.refreshToken != oldWidget.refreshToken && !_busy) _refresh();
  }

  Future<void> _refresh() async {
    if (!WatchInstallService.instance.supported) return;
    final s = await WatchInstallService.instance.status();
    if (mounted) setState(() => _status = s);
  }

  Future<void> _install() async {
    setState(() {
      _busy = true;
      _stage = 'download';
      _progress = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    String text;
    var error = false;
    try {
      final r = await WatchInstallService.instance.installLatest(
        onStage: (s) {
          if (mounted) setState(() => _stage = s);
        },
        onProgress: (received, total) {
          if (mounted && total > 0) setState(() => _progress = received / total);
        },
      );
      if (!mounted) return;
      final watch = r.watch ?? context.tr('watch_install.your_watch', 'your watch');
      switch (r.status) {
        case WatchInstallStatus.ready:
          text = r.opened
              ? context
                  .tr('watch_install.ready', 'Sent version {version} to {watch}. Tap Install on the watch.')
                  .replaceAll('{version}', r.version ?? '')
                  .replaceAll('{watch}', watch)
              : context
                  .tr('watch_install.ready_not_opened',
                      "Sent to {watch}, but the install screen didn't open. Wake the watch and send again.")
                  .replaceAll('{watch}', watch);
        case WatchInstallStatus.upToDate:
          text = context
              .tr('watch_install.up_to_date', '{watch} already has the latest watch app ({version}).')
              .replaceAll('{watch}', watch)
              .replaceAll('{version}', r.version ?? '');
        case WatchInstallStatus.noWatch:
          error = true;
          text = context.tr('watch_install.no_watch',
              'No watch with the ObsidianScout app is in reach. Install the watch app once by hand first.');
        case WatchInstallStatus.error:
          error = true;
          text = r.message ?? context.tr('watch_install.failed', "Couldn't send the watch app.");
      }
    } catch (e) {
      if (!mounted) return;
      error = true;
      text = e is AppUpdateCheckException ? e.message : e.toString();
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _stage = null;
        });
      }
    }
    if (!mounted) return;
    messenger.showSnackBar(SnackBar(
      content: Text(text),
      backgroundColor: error ? ObsidianUITheme.errorRed : null,
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 6),
    ));
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    if (!WatchInstallService.instance.supported || _status.connected == 0) return const SizedBox.shrink();
    final primaryTextColor = ObsidianUITheme.getPrimaryTextColor(context);
    final secondaryTextColor = ObsidianUITheme.getSecondaryTextColor(context);
    final hasApp = _status.withApp > 0;
    final name = _status.names.isNotEmpty ? _status.names.first : null;

    final String subtitle;
    if (_busy) {
      subtitle = _stage == 'send'
          ? context.tr('watch_install.sending', 'Sending to the watch. Keep it nearby…')
          : context.tr('watch_install.downloading', 'Downloading the watch app…');
    } else if (hasApp) {
      subtitle = context
          .tr('watch_install.subtitle', 'Send the latest watch app to {watch}. You confirm the install on the watch.')
          .replaceAll('{watch}', name ?? context.tr('watch_install.your_watch', 'your watch'));
    } else {
      subtitle = context.tr('watch_install.needs_first_install',
          "The watch doesn't have a version of the ObsidianScout app that takes updates from the phone. Install the watch app once by hand (ADB), then update it from here.");
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: ObsidianGlassCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.watch_rounded, color: ObsidianUITheme.primaryAccent),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    context.tr('watch_install.title', 'Wear OS watch'),
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: primaryTextColor),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(subtitle, style: TextStyle(fontSize: 13, color: secondaryTextColor)),
            if (_busy) ...[
              const SizedBox(height: 12),
              LinearProgressIndicator(value: _stage == 'download' ? _progress : null),
            ],
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: ObsidianUITheme.primaryAccent,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: _busy || !hasApp ? null : _install,
                icon: const Icon(Icons.install_mobile_rounded, color: Colors.white, size: 18),
                label: Text(
                  context.tr('watch_install.button', 'Install on watch'),
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
