// Runs the real app with Google's real test ads on the emulator and follows the
// whole chain: counted touch -> interstitial fires -> it is closed -> the reward
// chip should appear. A helper loop in the workflow presses Back whenever the ad
// screen is on top. Prints "EMU: F-<name> | PASS|FAIL | detail" rows.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:katharscan/core/services/ad_consent_service.dart';
import 'package:katharscan/core/services/ad_pacing_service.dart';
import 'package:katharscan/core/services/reward_service.dart';
import 'package:katharscan/core/services/rewarded_ad_service.dart';
import 'package:katharscan/main.dart' as app;
import 'package:shared_preferences/shared_preferences.dart';

void row(String id, bool ok, String detail) {
  // ignore: avoid_print
  print('EMU: F-$id | ${ok ? 'PASS' : 'FAIL'} | ${detail.replaceAll('\n', ' / ')}');
}

void main() {
  final IntegrationTestWidgetsFlutterBinding binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('AD1 interstitial then reward chip, twice', (WidgetTester tester) async {
    final DateTime longAgo = DateTime.now().subtract(const Duration(days: 2));
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool('hasSeenOnboarding', true);
    await prefs.setString('ad_pacing.first_launch', longAgo.toIso8601String());

    Future<void> pumpFor(int ms) async {
      for (int i = 0; i < ms ~/ 100; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    String state() =>
        'consent=${AdConsentService.instance.outcome.value.name} ready=${AdConsentService.instance.adsReady.value} '
        'rewardedLoaded=${RewardedAdService.instance.loaded.value} interstitials=${RewardService.instance.interstitialCount} '
        'rewardActive=${RewardService.instance.isActive()} offerBusy=${RewardService.instance.offerInProgress} '
        'pending=${AdPacingService.instance.adPending} count=${AdPacingService.instance.actionCount}';

    await app.main();
    await pumpFor(3000);
    for (int i = 0; i < 120 && !(AdConsentService.instance.adsReady.value && RewardedAdService.instance.loaded.value); i++) {
      await pumpFor(500);
    }
    row('AD0-ready', RewardedAdService.instance.loaded.value, state());

    for (int round = 1; round <= 2; round++) {
      final int before = RewardService.instance.interstitialCount;
      if (round == 2) {
        // Skip the 5-minute wait so the second ad can fire.
        await AdPacingService.instance.recordAdShown(now: longAgo);
      }
      // A finished touch on a counted screen.
      final Offset c = tester.getCenter(find.byType(Scaffold).first);
      await tester.tapAt(c);
      bool fired = false;
      for (int i = 0; i < 80 && !fired; i++) {
        await pumpFor(500);
        fired = RewardService.instance.interstitialCount > before;
      }
      row('AD$round-fired', fired, 'interstitial ${fired ? 'fired' : 'did NOT fire'}; ${state()}');
      if (!fired) continue;
      // The helper presses Back on the ad screen. Wait for the app to come back, then
      // for the chip (4 seconds after close, visible for 12).
      bool chip = false;
      for (int i = 0; i < 90 && !chip; i++) {
        await pumpFor(500);
        chip = find.byKey(const ValueKey<String>('rewardChip')).evaluate().isNotEmpty;
      }
      row('AD$round-chip', chip, 'chip ${chip ? 'shown' : 'NOT shown'} within 45 s of the ad firing; ${state()}');
      await pumpFor(14000);
    }
  });
}
