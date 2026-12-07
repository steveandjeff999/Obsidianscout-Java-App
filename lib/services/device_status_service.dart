import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'api_service.dart';

/// One reading of the device's battery and free storage (#76).
class DeviceReading {
  final int? batteryPct;
  final bool? charging;
  final int? freeStorageMb;
  const DeviceReading({this.batteryPct, this.charging, this.freeStorageMb});
}

/// The most pressing problem: kind 'battery' or 'storage', level 'warn' or 'urgent'.
class DeviceWarning {
  final String kind;
  final String level;
  const DeviceWarning(this.kind, this.level);
}

/// Low-battery and low-storage warnings (#76). Android reads the battery and free space through the
/// "obsidianscout/device" channel in MainActivity.kt; other platforms report nothing and never warn.
/// Thresholds match the server (scouting/DeviceStatusService.kt) and the website (js/components/device-warning.js).
/// Every few minutes the reading and the unsent-entry count go to the server, which keeps them only while the team
/// has "Show scout device battery and storage" on.
class DeviceStatusService {
  static const int batteryWarn = 20;
  static const int batteryUrgent = 10;
  static const int storageWarnMb = 500;
  static const int storageUrgentMb = 150;
  static const Duration reportEvery = Duration(minutes: 5);
  static const Duration dismissFor = Duration(minutes: 30);
  static const MethodChannel _channel = MethodChannel('obsidianscout/device');

  final ApiService api;
  final ValueNotifier<DeviceReading?> reading = ValueNotifier<DeviceReading?>(null);
  DateTime? _dismissedUntil;
  DateTime? _lastReport;
  Timer? _timer;

  DeviceStatusService(this.api);

  static DeviceWarning? warningFor(int? batteryPct, bool? charging, int? freeStorageMb) {
    String? battery;
    if (batteryPct != null && charging != true) {
      if (batteryPct <= batteryUrgent) {
        battery = 'urgent';
      } else if (batteryPct <= batteryWarn) {
        battery = 'warn';
      }
    }
    String? storage;
    if (freeStorageMb != null) {
      if (freeStorageMb < storageUrgentMb) {
        storage = 'urgent';
      } else if (freeStorageMb < storageWarnMb) {
        storage = 'warn';
      }
    }
    if (battery == 'urgent') return const DeviceWarning('battery', 'urgent');
    if (storage == 'urgent') return const DeviceWarning('storage', 'urgent');
    if (battery == 'warn') return const DeviceWarning('battery', 'warn');
    if (storage == 'warn') return const DeviceWarning('storage', 'warn');
    return null;
  }

  DeviceWarning? get currentWarning {
    final r = reading.value;
    if (r == null) return null;
    if (_dismissedUntil != null && DateTime.now().isBefore(_dismissedUntil!)) return null;
    return warningFor(r.batteryPct, r.charging, r.freeStorageMb);
  }

  void dismiss() {
    _dismissedUntil = DateTime.now().add(dismissFor);
    reading.value = reading.value == null
        ? null
        : DeviceReading(batteryPct: reading.value!.batteryPct, charging: reading.value!.charging, freeStorageMb: reading.value!.freeStorageMb);
  }

  bool get _supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  void start() {
    if (!_supported || _timer != null) return;
    _tick();
    _timer = Timer.periodic(const Duration(minutes: 1), (_) => _tick());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  void dispose() {
    stop();
    reading.dispose();
  }

  Future<void> _tick() async {
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>('status');
      if (raw == null) return;
      reading.value = DeviceReading(
        batteryPct: (raw['batteryPct'] as num?)?.toInt(),
        charging: raw['charging'] as bool?,
        freeStorageMb: (raw['freeStorageMb'] as num?)?.toInt(),
      );
    } catch (_) {
      return;
    }
    final now = DateTime.now();
    if (_lastReport != null && now.difference(_lastReport!) < reportInterval(_serverStores)) return;
    _lastReport = now;
    final r = reading.value!;
    unawaited(api.requestJson('POST', '/api/user/device-status', body: {
      'batteryPct': r.batteryPct,
      'charging': r.charging,
      'freeStorageMb': r.freeStorageMb,
      'pendingEntries': api.outboxCount.value,
      'platform': 'android',
    }).then((res) {
      final data = res.data;
      if (res.success && data is Map && data['stored'] is bool) _serverStores = data['stored'] as bool;
    }).catchError((_) {}));
  }

  /// Whether the server kept the last report (the team has "Show scout device battery and storage" on).
  bool _serverStores = true;

  /// While the team setting is off the server throws reports away, so the device only checks back now and then
  /// (to notice the setting being turned on) instead of every [reportEvery]. The on-device warning is unaffected.
  static const Duration reportEveryWhenNotStored = Duration(minutes: 30);

  static Duration reportInterval(bool serverStores) => serverStores ? reportEvery : reportEveryWhenNotStored;
}
