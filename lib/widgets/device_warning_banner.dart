import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../services/api_service.dart';
import '../services/device_status_service.dart';
import '../theme/obsidian_ui_theme.dart';

/// The low-battery / low-storage banner (#76) on the scouting screens. Worded by the situation: with unsent entries
/// it offers Sync now; without, it just says to plug in. Hide dismisses it for 30 minutes.
class DeviceWarningBanner extends StatelessWidget {
  final ApiService apiService;
  final DeviceStatusService service;
  final bool visible;
  const DeviceWarningBanner({super.key, required this.apiService, required this.service, this.visible = true});

  @override
  Widget build(BuildContext context) {
    if (!visible) return const SizedBox.shrink();
    return ValueListenableBuilder<DeviceReading?>(
      valueListenable: service.reading,
      builder: (context, reading, _) => ValueListenableBuilder<int>(
        valueListenable: apiService.outboxCount,
        builder: (context, pending, _) {
          final w = service.currentWarning;
          if (w == null || reading == null) return const SizedBox.shrink();
          final urgent = w.level == 'urgent';
          final color = urgent ? Colors.red : Colors.orange;
          final pendingText = pending > 0
              ? context.tr('device.pending', "{n} entries haven't uploaded. Sync now or show them as a QR code.").replaceAll('{n}', '$pending')
              : '';
          final String message;
          if (w.kind == 'battery') {
            message = pending > 0
                ? '${context.tr('device.battery', 'Battery {pct}%.').replaceAll('{pct}', '${reading.batteryPct}')} $pendingText'
                : context.tr('device.battery_plug_in', 'Battery {pct}%: plug in before your next shift.').replaceAll('{pct}', '${reading.batteryPct}');
          } else {
            message = '${context.tr('device.storage', 'Only {mb} MB of storage left; photos may not save.').replaceAll('{mb}', '${reading.freeStorageMb}')} $pendingText'.trim();
          }
          return Container(
            margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
            padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              border: Border.all(color: color.withValues(alpha: 0.5)),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Icon(w.kind == 'battery' ? Icons.battery_alert_rounded : Icons.sd_card_alert_rounded, color: color, size: 20),
                const SizedBox(width: 8),
                Expanded(child: Text(message, style: TextStyle(fontSize: 13, color: ObsidianUITheme.getPrimaryTextColor(context)))),
                if (pending > 0)
                  TextButton(
                    onPressed: () => apiService.syncOutbox(),
                    child: Text(context.tr('device.sync_now', 'Sync now')),
                  ),
                IconButton(
                  tooltip: context.tr('device.dismiss', 'Hide for 30 minutes'),
                  icon: const Icon(Icons.close_rounded, size: 18),
                  onPressed: service.dismiss,
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
