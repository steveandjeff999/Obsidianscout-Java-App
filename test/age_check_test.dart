import 'package:flutter_test/flutter_test.dart';
import 'package:obsidianscout_app/services/age_check.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  final now = DateTime(2026, 12, 26);
  final born = DateTime(2010, 5, 17);

  test('only a refused date blocks: for a day, and only that account', () async {
    var asked = 0;
    Future<bool?> check(String scope, bool? answer, {DateTime? at}) => AgeCheck.passes(scope, born, (_) async {
          asked++;
          return answer;
        }, now: at ?? now);

    expect(await check(AgeCheck.signup, true), isTrue);
    expect(await check(AgeCheck.signup, null), isNull);
    expect(await AgeCheck.isBlocked(AgeCheck.signup, now: now), isFalse);
    expect(await check(AgeCheck.signup, false), isFalse);
    expect(asked, 3);
    expect(await check(AgeCheck.signup, true), isFalse);
    expect(asked, 3, reason: 'a blocked device does not ask again');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys().map(prefs.get), [now.add(AgeCheck.blockFor).millisecondsSinceEpoch], reason: 'the date is not kept');
    expect(await check('user-a', true), isTrue);
    expect(await check(AgeCheck.signup, true, at: now.add(AgeCheck.blockFor)), isTrue);
    expect(await AgeCheck.isBlocked(AgeCheck.signup, now: now.subtract(const Duration(days: 5))), isFalse);
    await AgeCheck.clear(AgeCheck.signup);
    expect(await check(AgeCheck.signup, true), isTrue);
  });

  test('reads real dates only', () {
    expect(AgeCheck.format(AgeCheck.parse('05/07/2009', now: now)!), '2009-05-07');
    expect(AgeCheck.parse('5/7/2009', now: now), DateTime(2009, 5, 7));
    for (final bad in ['', '05/07', '02/30/2009', '13/01/2009', '05/07/09', '12/27/2026', '05/07/1850']) {
      expect(AgeCheck.parse(bad, now: now), isNull, reason: bad);
    }
  });

  test('the check for older servers changes on the birthday', () {
    expect(AgeCheck.oldEnoughHere(DateTime(2013, 12, 26), now: now), isTrue);
    expect(AgeCheck.oldEnoughHere(DateTime(2013, 12, 27), now: now), isFalse);
  });
}
