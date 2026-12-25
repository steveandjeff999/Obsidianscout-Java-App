import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Voice scouting is chosen per device, like on the website, and is off until someone turns it on.
class VoiceScoutPrefs {
  VoiceScoutPrefs._();

  static const String _key = 'obsidianscout.voiceScout';
  static final ValueNotifier<bool> enabled = ValueNotifier<bool>(false);
  static bool _loaded = false;

  static Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    enabled.value = (await SharedPreferences.getInstance()).getBool(_key) ?? false;
  }

  static Future<void> set(bool value) async {
    _loaded = true;
    enabled.value = value;
    await (await SharedPreferences.getInstance()).setBool(_key, value);
  }
}
