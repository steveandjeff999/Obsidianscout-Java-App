import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api_service.dart';

/// Fetches and caches official 40x40 FRC team avatars from `/api/teams/avatars?eventKey=...`
/// (mirrored from website `js/services/team-avatars.js`).
class TeamAvatarService {
  TeamAvatarService._();
  static final TeamAvatarService instance = TeamAvatarService._();

  static const String _storagePrefix = 'obsidianscout:team_avatars:';
  static const Duration _memTtl = Duration(minutes: 15);

  final Map<String, ({Map<String, String> avatars, DateTime fetchedAt})> _memCache = {};
  final Map<String, Future<Map<String, String>>> _inFlight = {};
  final Map<String, Uint8List> _decodedCache = {};

  static String _normEvent(String eventKey) => eventKey.trim().toLowerCase();
  static String _normTeam(Object? teamNumber) =>
      (teamNumber?.toString() ?? '').replaceFirst(RegExp(r'^frc', caseSensitive: false), '').trim();

  /// Returns the cached data URL for [teamNumber] at [eventKey], or null if not yet loaded.
  String? getCachedAvatarUrl(String eventKey, Object? teamNumber) {
    final ek = _normEvent(eventKey);
    final num = _normTeam(teamNumber);
    if (ek.isEmpty || num.isEmpty) return null;
    final url = _memCache[ek]?.avatars[num];
    return (url != null && url.isNotEmpty) ? url : null;
  }

  /// Returns decoded PNG bytes for a cached avatar data URL, or null.
  Uint8List? getCachedAvatarBytes(String eventKey, Object? teamNumber) {
    final url = getCachedAvatarUrl(eventKey, teamNumber);
    if (url == null) return null;
    return _decodeDataUrl(url);
  }

  Uint8List? _decodeDataUrl(String dataUrl) {
    final cached = _decodedCache[dataUrl];
    if (cached != null) return cached;
    try {
      final commaIdx = dataUrl.indexOf(',');
      final b64 = commaIdx >= 0 ? dataUrl.substring(commaIdx + 1) : dataUrl;
      final bytes = base64Decode(b64.replaceAll(RegExp(r'\s+'), ''));
      if (bytes.isEmpty) return null;
      _decodedCache[dataUrl] = bytes;
      return bytes;
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, String>> _readStored(String ek) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('$_storagePrefix$ek');
      if (raw == null || raw.isEmpty) return const {};
      final decoded = jsonDecode(raw);
      if (decoded is Map && decoded['avatars'] is Map) {
        final rawMap = decoded['avatars'] as Map;
        return {
          for (final entry in rawMap.entries)
            if (entry.value is String && (entry.value as String).isNotEmpty)
              entry.key.toString(): entry.value as String,
        };
      }
    } catch (_) {}
    return const {};
  }

  Future<void> _writeStored(String ek, Map<String, String> avatars) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        '$_storagePrefix$ek',
        jsonEncode({
          'avatars': avatars,
          'savedAt': DateTime.now().millisecondsSinceEpoch,
        }),
      );
    } catch (_) {}
  }

  /// Loads avatars for [eventKey] using memory cache, API request, and SharedPreferences fallback.
  Future<Map<String, String>> loadEventAvatars(ApiService apiService, String eventKey) {
    final ek = _normEvent(eventKey);
    if (ek.isEmpty) return Future.value(const {});

    final now = DateTime.now();
    final mem = _memCache[ek];
    if (mem != null && now.difference(mem.fetchedAt) < _memTtl) {
      return Future.value(mem.avatars);
    }

    final existing = _inFlight[ek];
    if (existing != null) return existing;

    final future = () async {
      try {
        final avatars = await apiService.fetchEventAvatars(ek);
        if (avatars != null) {
          _memCache[ek] = (avatars: avatars, fetchedAt: DateTime.now());
          await _writeStored(ek, avatars);
          return avatars;
        }
      } catch (e) {
        debugPrint('[TeamAvatarService] fetch failed for $ek: $e');
      } finally {
        _inFlight.remove(ek);
      }

      final fallback = await _readStored(ek);
      _memCache[ek] = (avatars: fallback, fetchedAt: DateTime.now());
      return fallback;
    }();

    _inFlight[ek] = future;
    return future;
  }

  void clearMemoryCache() {
    _memCache.clear();
    _decodedCache.clear();
  }
}
