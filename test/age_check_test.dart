import 'package:flutter_test/flutter_test.dart';
import 'package:obsidianscout_app/models/agent_models.dart';
import 'package:obsidianscout_app/services/age_check.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  final now = DateTime(2026, 12, 26);

  test('13 and over passes and leaves nothing behind', () async {
    expect(await AgeCheck.passes(AgeCheck.signup, 13, now: now), isTrue);
    expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
  });

  test('too young blocks that scope for a day, or until it is cleared', () async {
    expect(await AgeCheck.passes(AgeCheck.signup, 12, now: now), isFalse);
    expect(await AgeCheck.passes(AgeCheck.signup, 18, now: now), isFalse);
    expect(await AgeCheck.passes('user-a', 18, now: now), isTrue);
    expect(await AgeCheck.passes(AgeCheck.signup, 18, now: now.add(AgeCheck.blockFor)), isTrue);
    expect(await AgeCheck.isBlocked(AgeCheck.signup, now: now.subtract(const Duration(days: 5))), isFalse);
    await AgeCheck.clear(AgeCheck.signup);
    expect(await AgeCheck.passes(AgeCheck.signup, 18, now: now), isTrue);
  });

  test('a server that does not ask about being 18 counts as confirmed', () {
    expect(AiExternalConfig.fromJson({}).adultConfirmed, isTrue);
    expect(AiExternalConfig.fromJson({'adultConfirmed': false}).adultConfirmed, isFalse);
  });
}
