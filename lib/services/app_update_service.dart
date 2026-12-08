import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'app_update_io.dart'
    if (dart.library.html) 'app_update_web.dart' as platform_updater;

/// Where this copy of the app came from. Store installs are updated by their store; only copies
/// installed from a GitHub release asset update themselves.
enum AppInstallSource { store, githubApk, githubMsix, githubPortable, unsupported }

/// A GitHub release newer than the installed app, with the asset for this install's platform.
class AppUpdateInfo {
  final String tag;
  final String version;
  final String assetName;
  final String downloadUrl;
  final int size;
  final String? sha256;
  final String notes;
  final String releaseUrl;
  final AppInstallSource source;

  const AppUpdateInfo({
    required this.tag,
    required this.version,
    required this.assetName,
    required this.downloadUrl,
    required this.size,
    this.sha256,
    required this.notes,
    required this.releaseUrl,
    required this.source,
  });
}

/// A manual update check that couldn't get an answer from GitHub.
class AppUpdateCheckException implements Exception {
  final String message;
  const AppUpdateCheckException(this.message);

  @override
  String toString() => message;
}

enum AppUpdateInstallStatus { started, needsPermission, failed }

class AppUpdateInstallResult {
  final AppUpdateInstallStatus status;
  final String? message;

  const AppUpdateInstallResult(this.status, [this.message]);
}

/// Checks GitHub releases for a newer build of a sideloaded install, downloads its package and
/// opens the platform installer. Downloaded packages are deleted once the new version runs.
class AppUpdateService {
  AppUpdateService._();
  static final AppUpdateService instance = AppUpdateService._();

  static const String repo = 'steveandjeff999/Obsidianscout-Java-App';
  static const String releasesUrl = 'https://github.com/$repo/releases';

  /// Release version this build was made from (e.g. 1.2.0.9), set by CI with
  /// --dart-define=OBSIDIAN_RELEASE_VERSION. Empty for local and debug builds, which never self-update.
  static const String installedVersion = String.fromEnvironment('OBSIDIAN_RELEASE_VERSION');

  // Every check asks GitHub. The last answer is kept only as a fallback for a launch check that
  // can't reach GitHub (offline, or rate limited: 60 unauthenticated calls an hour per IP).
  static const String _cachedReleaseKey = 'app_update.cached_release';
  static const String _pendingKey = 'app_update.pending';

  AppInstallSource? _source;
  bool _checkedThisLaunch = false;

  Future<AppInstallSource> installSource() async {
    if (_source != null) return _source!;
    try {
      _source = await platform_updater.detectInstallSource();
    } catch (e) {
      debugPrint('[AppUpdate] Install source check failed: $e');
      _source = AppInstallSource.unsupported;
    }
    return _source!;
  }

  /// Runs once per launch: removes packages from an update that has since installed, then returns
  /// the newer release if this is a GitHub install and one exists.
  Future<AppUpdateInfo?> checkOnLaunch() async {
    if (_checkedThisLaunch) return null;
    _checkedThisLaunch = true;
    await _cleanUpInstalledUpdate();
    return checkForUpdate();
  }

  /// True for release builds installed from a GitHub asset, the only installs that update themselves.
  Future<bool> canSelfUpdate() async {
    if (kDebugMode || installedVersion.isEmpty) return false;
    final source = await installSource();
    return source != AppInstallSource.store && source != AppInstallSource.unsupported;
  }

  /// Manual check from Settings: throws when the check fails so the user isn't told they're up to
  /// date based on a stale or missing answer.
  Future<AppUpdateInfo?> checkNow() => checkForUpdate(throwOnError: true);

  Future<AppUpdateInfo?> checkForUpdate({bool throwOnError = false}) async {
    if (!await canSelfUpdate()) return null;
    final source = await installSource();

    final release = await _latestRelease(throwOnError: throwOnError);
    if (release == null) return null;

    final tag = release['tag_name']?.toString() ?? '';
    final version = tag.replaceFirst(RegExp(r'^[vV]'), '');
    if (compareVersions(version, installedVersion) <= 0) return null;

    final assets = (release['assets'] as List? ?? const []).whereType<Map>().toList();
    final asset = pickAsset(assets, source, arm64: platform_updater.isArm64Build());
    if (asset == null) {
      debugPrint('[AppUpdate] Release $tag has no package for $source');
      return null;
    }

    final assetName = asset['name'].toString();
    final sha256Hex = await _resolveAssetSha256(assets, asset, assetName);

    return AppUpdateInfo(
      tag: tag,
      version: version,
      assetName: assetName,
      downloadUrl: asset['browser_download_url'].toString(),
      size: (asset['size'] as num?)?.toInt() ?? 0,
      sha256: sha256Hex,
      notes: release['body']?.toString() ?? '',
      releaseUrl: release['html_url']?.toString() ?? releasesUrl,
      source: source,
    );
  }

  static String? _extractSha256FromAsset(Map asset) {
    final raw = asset['digest']?.toString().trim() ?? '';
    if (raw.isEmpty) return null;
    final cleaned = raw.toLowerCase().replaceFirst(RegExp(r'^sha256:'), '');
    return RegExp(r'^[0-9a-f]{64}$').hasMatch(cleaned) ? cleaned : null;
  }

  Future<String?> _resolveAssetSha256(List<Map> assets, Map asset, String assetName) async {
    final inline = _extractSha256FromAsset(asset);
    if (inline != null) return inline;

    final checksumAsset = assets.cast<Map?>().firstWhere(
          (a) => a?['name']?.toString().toLowerCase() == 'checksums.txt',
          orElse: () => null,
        );
    final url = checksumAsset?['browser_download_url']?.toString() ?? '';
    final uri = Uri.tryParse(url);
    const allowedHosts = {
      'github.com',
      'objects.githubusercontent.com',
      'api.github.com',
      'release-assets.githubusercontent.com',
    };
    if (uri == null || uri.scheme.toLowerCase() != 'https' || !allowedHosts.contains(uri.host.toLowerCase())) {
      return null;
    }

    try {
      final res = await http.get(uri, headers: const {'User-Agent': 'ObsidianScout-App'}).timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return null;
      for (final line in const LineSplitter().convert(res.body)) {
        final match = RegExp(r'^\s*([0-9a-fA-F]{64})\s+\*?(.+?)\s*$').firstMatch(line);
        if (match != null && match.group(2) == assetName) {
          return match.group(1)!.toLowerCase();
        }
      }
    } catch (e) {
      debugPrint('[AppUpdate] Could not fetch checksums.txt: $e');
    }
    return null;
  }

  /// The Wear OS app from the latest release, whatever version the phone app is, for sending to a paired watch
  /// (watch_install_service.dart). The watch refuses one that isn't newer than what it has. Throws when GitHub
  /// can't be reached or the release has no watch app.
  Future<AppUpdateInfo> latestWearApk() async {
    final release = await _latestRelease(throwOnError: true);
    if (release == null) throw const AppUpdateCheckException('Could not reach GitHub. Check your connection.');
    final tag = release['tag_name']?.toString() ?? '';
    final assets = (release['assets'] as List? ?? const []).whereType<Map>().toList();
    final asset = pickWearAsset(assets);
    if (asset == null) {
      throw AppUpdateCheckException('Release $tag has no Wear OS app.');
    }
    final assetName = asset['name'].toString();
    return AppUpdateInfo(
      tag: tag,
      version: tag.replaceFirst(RegExp(r'^[vV]'), ''),
      assetName: assetName,
      downloadUrl: asset['browser_download_url'].toString(),
      size: (asset['size'] as num?)?.toInt() ?? 0,
      sha256: await _resolveAssetSha256(assets, asset, assetName),
      notes: release['body']?.toString() ?? '',
      releaseUrl: release['html_url']?.toString() ?? releasesUrl,
      source: AppInstallSource.githubApk,
    );
  }

  /// Downloads the watch app into its own folder, so it never replaces a pending phone update.
  Future<String> downloadWearApk(AppUpdateInfo wear, {void Function(int received, int total)? onProgress}) =>
      platform_updater.downloadPackage(wear, onProgress: onProgress, subfolder: 'wear');

  @visibleForTesting
  static Map? pickWearAsset(List<Map> assets) {
    for (final a in assets) {
      final name = a['name']?.toString().toLowerCase() ?? '';
      if (name.endsWith('.apk') && name.contains('wear')) return a;
    }
    return null;
  }

  /// Downloads the update package, reusing a finished download of the same release.
  Future<String> download(
    AppUpdateInfo update, {
    void Function(int received, int total)? onProgress,
  }) async {
    final path = await platform_updater.downloadPackage(update, onProgress: onProgress);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _pendingKey,
      jsonEncode({'version': update.version, 'dir': platform_updater.packageDirOf(path)}),
    );
    return path;
  }

  /// Opens the platform installer for a downloaded package. On Windows the app then closes so its
  /// files can be replaced.
  Future<AppUpdateInstallResult> install(AppUpdateInfo update, String packagePath) {
    return platform_updater.launchInstaller(update, packagePath);
  }

  Future<void> _cleanUpInstalledUpdate() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_pendingKey);
      if (raw == null) return;
      final pending = jsonDecode(raw) as Map<String, dynamic>;
      final version = pending['version']?.toString() ?? '';
      // Keep the package while the update hasn't installed yet, so a retry needn't download it again.
      if (installedVersion.isNotEmpty && compareVersions(installedVersion, version) < 0) return;
      final dir = pending['dir']?.toString();
      if (dir != null && dir.isNotEmpty) await platform_updater.deletePackageDir(dir);
      await prefs.remove(_pendingKey);
    } catch (e) {
      debugPrint('[AppUpdate] Cleanup failed: $e');
    }
  }

  Future<Map<String, dynamic>?> _latestRelease({bool throwOnError = false}) async {
    final prefs = await SharedPreferences.getInstance();
    final cached = prefs.getString(_cachedReleaseKey);
    Map<String, dynamic>? fallback() {
      if (cached == null) return null;
      try {
        return jsonDecode(cached) as Map<String, dynamic>;
      } catch (_) {
        return null;
      }
    }

    try {
      final response = await http.get(
        Uri.parse('https://api.github.com/repos/$repo/releases/latest'),
        headers: const {'Accept': 'application/vnd.github+json', 'User-Agent': 'ObsidianScout-App'},
      ).timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) {
        debugPrint('[AppUpdate] GitHub returned ${response.statusCode}');
        if (throwOnError) {
          throw AppUpdateCheckException(response.statusCode == 403 || response.statusCode == 429
              ? 'GitHub is rate limiting update checks. Try again later.'
              : 'GitHub returned an error (${response.statusCode}).');
        }
        return fallback();
      }
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      // Keep only what the check needs; full release payloads are large.
      final slim = <String, dynamic>{
        'tag_name': json['tag_name'],
        'html_url': json['html_url'],
        'body': json['body'],
        'assets': [
          for (final a in (json['assets'] as List? ?? const []).whereType<Map>())
            {
              'name': a['name'],
              'size': a['size'],
              'browser_download_url': a['browser_download_url'],
              'digest': a['digest'],
            },
        ],
      };
      await prefs.setString(_cachedReleaseKey, jsonEncode(slim));
      await prefs.remove('app_update.last_check'); // left by older builds that reused the cache for 4 hours
      return slim;
    } on AppUpdateCheckException {
      rethrow;
    } catch (e) {
      debugPrint('[AppUpdate] Release check failed: $e');
      if (throwOnError) throw const AppUpdateCheckException('Could not reach GitHub. Check your connection.');
      return fallback();
    }
  }

  /// The release asset for this install. Windows ARM64 builds take the "WinArm64" assets and x64 builds the
  /// "Windows" ones, so an update never switches CPU architecture. Microsoft Store packages are never picked:
  /// they're unsigned and carry the Store's identity.
  @visibleForTesting
  static Map? pickAsset(List<Map> assets, AppInstallSource source, {bool arm64 = false}) {
    Map? find(bool Function(String name) test) {
      for (final a in assets) {
        final name = a['name']?.toString().toLowerCase() ?? '';
        if (name.contains('store')) continue;
        if (name.contains('arm64') == arm64 && test(name)) return a;
      }
      return null;
    }

    switch (source) {
      case AppInstallSource.githubApk:
        // Never the watch app (wear-release.apk): it shares the phone app's package name and key.
        return find((n) => n == 'app-release.apk') ?? find((n) => n.endsWith('.apk') && !n.contains('wear'));
      case AppInstallSource.githubMsix:
        return find((n) => n.endsWith('.msix')) ??
            find((n) => n.endsWith('.zip') && n.contains('win') && n.contains('msix'));
      case AppInstallSource.githubPortable:
        return find((n) => n.endsWith('.zip') && n.contains('win') && n.contains('portable'));
      case AppInstallSource.store:
      case AppInstallSource.unsupported:
        return null;
    }
  }

  /// Compares dotted versions part by part (1.2.0.10 > 1.2.0.9; missing parts count as 0; a +build
  /// suffix is ignored).
  static int compareVersions(String a, String b) {
    List<int> parts(String v) => v
        .split('+')
        .first
        .split('.')
        .map((p) => int.tryParse(p.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)
        .toList();
    final pa = parts(a);
    final pb = parts(b);
    for (var i = 0; i < pa.length || i < pb.length; i++) {
      final x = i < pa.length ? pa[i] : 0;
      final y = i < pb.length ? pb[i] : 0;
      if (x != y) return x.compareTo(y);
    }
    return 0;
  }
}
