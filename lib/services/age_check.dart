import 'package:shared_preferences/shared_preferences.dart';

/// Age check for signing up and accepting the terms. The server checks the birth date and doesn't keep it, and nothing
/// here stores it either. When it is refused, only the time the block ends is kept on this device, so entering another
/// date straight away doesn't get around it.
class AgeCheck {
  static const int _minimumAge = 13;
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

  /// Checks [birthDate] with [ask], which sends it to the server: true or false, or null when it couldn't be checked.
  /// True when the person may continue. When refused, the block is remembered; when not checked, nothing is.
  static Future<bool?> passes(String scope, DateTime birthDate, Future<bool?> Function(DateTime) ask, {DateTime? now}) async {
    if (await isBlocked(scope, now: now)) return false;
    final answer = await ask(birthDate);
    if (answer != false) return answer;
    final until = (now ?? DateTime.now()).add(blockFor).millisecondsSinceEpoch;
    await (await SharedPreferences.getInstance()).setInt('$_prefix$scope', until);
    return false;
  }

  /// Lifts the block, once the server has accepted a reactivation code.
  static Future<void> clear(String scope) async => (await SharedPreferences.getInstance()).remove('$_prefix$scope');

  /// The check on this device, for servers from before they did it themselves.
  static bool oldEnoughHere(DateTime birthDate, {DateTime? now}) {
    final at = now ?? DateTime.now();
    return !birthDate.isAfter(DateTime(at.year - _minimumAge, at.month, at.day));
  }

  /// Reads MM/DD/YYYY. Null when it isn't a real, believable date.
  static DateTime? parse(String text, {DateTime? now}) {
    final match = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})$').firstMatch(text.trim());
    if (match == null) return null;
    final month = int.parse(match[1]!), day = int.parse(match[2]!), year = int.parse(match[3]!);
    final date = DateTime(year, month, day);
    // DateTime turns February 30 into March 2.
    if (date.month != month || date.day != day) return null;
    final at = now ?? DateTime.now();
    return date.isAfter(at) || year < at.year - 119 ? null : date;
  }

  static String format(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
}
