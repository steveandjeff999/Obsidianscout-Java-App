import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'app_update_service.dart';

/// Watches paired with this phone (Android only).
class WatchStatus {
  /// Connected Wear OS watches.
  final int connected;

  /// Connected watches whose ObsidianScout app can take updates sent from the phone.
  final int withApp;
  final List<String> names;

  const WatchStatus({required this.connected, required this.withApp, required this.names});

  static const none = WatchStatus(connected: 0, withApp: 0, names: []);
}

enum WatchInstallStatus { ready, upToDate, noWatch, error }

class WatchInstallResult {
  final WatchInstallStatus status;
  final String? version;
  final String? watch;
  final String? message;

  /// For [WatchInstallStatus.ready]: whether the install screen opened on the watch.
  final bool opened;

  const WatchInstallResult(this.status, {this.version, this.watch, this.message, this.opened = false});
}

/// Sends the Wear OS app from the latest GitHub release to a paired watch (android/app/.../WatchInstaller.kt).
/// The watch app must have been installed once by hand; after that it takes updates this way, and the user
/// confirms the install on the watch.
class WatchInstallService {
  WatchInstallService._();
  static final WatchInstallService instance = WatchInstallService._();

  static const MethodChannel _channel = MethodChannel('obsidianscout/watch_install');

  @visibleForTesting
  Future<String> Function(void Function(int received, int total)? onProgress)? debugDownloadWearApk;

  bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<WatchStatus> status() async {
    if (!supported) return WatchStatus.none;
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>('status');
      if (raw == null) return WatchStatus.none;
      return WatchStatus(
        connected: (raw['connected'] as num?)?.toInt() ?? 0,
        withApp: (raw['withApp'] as num?)?.toInt() ?? 0,
        names: (raw['names'] as List? ?? const []).map((e) => e.toString()).toList(),
      );
    } catch (e) {
      debugPrint('[WatchInstall] Status failed: $e');
      return WatchStatus.none;
    }
  }

  /// Downloads the latest watch app (reusing a verified earlier download) and sends it to the watch.
  /// [onStage] reports 'download', 'send', 'verify', then 'opening'. Throws [AppUpdateCheckException] when GitHub
  /// can't be reached.
  Future<WatchInstallResult> installLatest({
    void Function(String stage)? onStage,
    void Function(int received, int total)? onProgress,
  }) async {
    if (!supported) {
      return const WatchInstallResult(WatchInstallStatus.error, message: 'Only available on Android.');
    }
    onStage?.call('download');
    final String path;
    if (debugDownloadWearApk != null) {
      path = await debugDownloadWearApk!(onProgress);
    } else {
      final wear = await AppUpdateService.instance.latestWearApk();
      path = await AppUpdateService.instance.downloadWearApk(wear, onProgress: onProgress);
    }
    return sendApk(path, onStage: onStage, onProgress: onProgress);
  }

  /// Sends a previously downloaded watch APK at [path] to the watch and reports transfer progress.
  @visibleForTesting
  Future<WatchInstallResult> sendApk(
    String path, {
    void Function(String stage)? onStage,
    void Function(int received, int total)? onProgress,
  }) async {
    onStage?.call('send');
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'progress' && call.arguments is Map) {
        final args = call.arguments as Map;
        final stage = args['stage']?.toString();
        final sent = (args['sent'] as num?)?.toInt() ?? 0;
        final total = (args['total'] as num?)?.toInt() ?? 0;
        if (stage != null) onStage?.call(stage);
        if (total > 0) onProgress?.call(sent, total);
      }
    });
    final Map<String, dynamic> raw;
    try {
      raw = await _channel.invokeMapMethod<String, dynamic>('send', {'path': path}) ?? const {};
    } finally {
      _channel.setMethodCallHandler(null);
    }
    final status = switch (raw['status']) {
      'ready' => WatchInstallStatus.ready,
      'up_to_date' => WatchInstallStatus.upToDate,
      'no_watch' => WatchInstallStatus.noWatch,
      _ => WatchInstallStatus.error,
    };
    return WatchInstallResult(
      status,
      version: raw['version']?.toString(),
      watch: raw['watch']?.toString(),
      message: raw['message']?.toString(),
      opened: raw['opened'] == true,
    );
  }
}
