import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:growth/core/ads/reward_gate.dart';
import 'package:growth/core/entitlements/entitlements.dart';
import 'package:growth/core/storage/preferences.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<ProviderContainer> _container({required bool pro, Map<String, Object> prefs = const {}}) async {
  SharedPreferences.setMockInitialValues(prefs);
  final sp = await SharedPreferences.getInstance();
  final c = ProviderContainer(overrides: [
    sharedPreferencesProvider.overrideWithValue(sp),
    entitlementsProvider.overrideWith(
      (ref) async => Entitlements(planId: pro ? 'pro' : 'free', grants: const {}),
    ),
  ]);
  await c.read(entitlementsProvider.future);
  return c;
}

void main() {
  test('free users are locked until they watch a video; it lasts 24 hours and survives restarts', () async {
    final c = await _container(pro: false);
    expect(c.read(reportsUnlockedProvider), isFalse);

    await c.read(rewardUnlockProvider.notifier).unlock();
    expect(c.read(reportsUnlockedProvider), isTrue);
    final until = c.read(rewardUnlockProvider)!;
    expect(until.difference(DateTime.now()).inHours, inInclusiveRange(23, 24));

    // a new app start reads it back from storage
    final prefs = await SharedPreferences.getInstance();
    final again = await _container(pro: false, prefs: {'ads.unlockedUntil': prefs.getString('ads.unlockedUntil')!});
    expect(again.read(reportsUnlockedProvider), isTrue);
  });

  test('an expired unlock locks again', () async {
    final c = await _container(
      pro: false,
      prefs: {'ads.unlockedUntil': DateTime.now().subtract(const Duration(minutes: 1)).toIso8601String()},
    );
    expect(c.read(reportsUnlockedProvider), isFalse);
  });

  test('Premium never sees the gate', () async {
    final c = await _container(pro: true);
    expect(c.read(reportsUnlockedProvider), isTrue);
  });
}
