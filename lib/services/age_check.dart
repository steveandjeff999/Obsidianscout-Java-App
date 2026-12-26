import 'package:shared_preferences/shared_preferences.dart';

/// Age check for signing up and accepting the terms. The age itself is never stored or sent. When it is too low, only the
/// time the block ends is kept on this device, so picking another age straight away doesn't get around it.
class AgeCheck {
  static const int minimumAge = 13;
  static const Duration blockFor = Duration(hours: 24);
  static const String _prefix = 'age_blocked_until:';

  /// The scope for signing up; an account accepting the terms uses its own id.
  static const String signup = 'signup';

  static Future<bool> isBlocked(String scope, {DateTime? now}) async {
    final until = (await SharedPreferences.getInstance()).getInt('$_prefix$scope') ?? 0;
    final at = (now ?? DateTime.now()).millisecondsSinceEpoch;
    // A time further away than a block lasts means the clock was changed; don't lock anyone out for longer.
    return until > at && until <= at + blockFor.inMilliseconds;
  }

  /// True when the person may continue; otherwise the block is remembered.
  static Future<bool> passes(String scope, int age, {DateTime? now}) async {
    if (await isBlocked(scope, now: now)) return false;
    if (age >= minimumAge) return true;
    final until = (now ?? DateTime.now()).add(blockFor).millisecondsSinceEpoch;
    await (await SharedPreferences.getInstance()).setInt('$_prefix$scope', until);
    return false;
  }

  /// Lifts the block, once the server has accepted a reactivation code.
  static Future<void> clear(String scope) async => (await SharedPreferences.getInstance()).remove('$_prefix$scope');
}
