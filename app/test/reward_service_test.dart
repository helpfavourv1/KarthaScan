import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:katharscan/core/services/reward_service.dart';

void main() {
  late RewardService r;
  final DateTime t0 = DateTime(2026, 11, 22, 10, 0);

  Future<void> setUpService() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    r = RewardService.forTest();
    await r.initialize(now: t0);
  }

  bool card(DateTime t) => r.shouldShowCard(now: t, adsRemoved: false, adsAllowed: true, adLoaded: true);

  test('card needs a shown interstitial first', () async {
    await setUpService();
    expect(card(t0), isFalse);
    await r.noteInterstitialShown();
    expect(card(t0), isTrue);
  });

  test('card hidden when ads removed, not allowed, or no ad loaded', () async {
    await setUpService();
    await r.noteInterstitialShown();
    expect(r.shouldShowCard(now: t0, adsRemoved: true, adsAllowed: true, adLoaded: true), isFalse);
    expect(r.shouldShowCard(now: t0, adsRemoved: false, adsAllowed: false, adLoaded: true), isFalse);
    expect(r.shouldShowCard(now: t0, adsRemoved: false, adsAllowed: true, adLoaded: false), isFalse);
  });

  test('one video starts nothing; the second starts 1 hour; card is away until it ends', () async {
    await setUpService();
    await r.noteInterstitialShown();
    expect(await r.grant(now: t0), isFalse);
    expect(r.videosWatched(t0), 1);
    expect(r.isActive(t0), isFalse);
    expect(card(t0), isTrue, reason: 'still offered after 1 of 2');
    final t1 = t0.add(const Duration(minutes: 2));
    expect(await r.grant(now: t1), isTrue);
    expect(r.videosWatched(t1), 0);
    expect(r.isActive(t1.add(const Duration(minutes: 59))), isTrue);
    expect(r.isActive(t1.add(const Duration(hours: 1))), isFalse);
    expect(card(t1.add(const Duration(minutes: 30))), isFalse);
    expect(card(t1.add(const Duration(hours: 1, minutes: 1))), isTrue);
  });

  test('a first video is forgotten after 30 minutes', () async {
    await setUpService();
    await r.grant(now: t0);
    expect(r.videosWatched(t0.add(const Duration(minutes: 29))), 1);
    expect(r.videosWatched(t0.add(const Duration(minutes: 30))), 0);
    expect(await r.grant(now: t0.add(const Duration(minutes: 31))), isFalse, reason: 'counts as a new first video');
    expect(r.isActive(t0.add(const Duration(minutes: 32))), isFalse);
  });

  test('nothing more can be earned while the hour runs, and there is no daily limit', () async {
    await setUpService();
    await r.grant(now: t0);
    await r.grant(now: t0);
    expect(await r.grant(now: t0.add(const Duration(minutes: 10))), isFalse);
    expect(r.videosWatched(t0.add(const Duration(minutes: 10))), 0);
    // Back-to-back hours all day: each needs 2 videos and each is allowed.
    var t = t0;
    for (var i = 0; i < 12; i++) {
      t = t.add(const Duration(hours: 1, minutes: 1));
      await r.grant(now: t);
      expect(await r.grant(now: t.add(const Duration(seconds: 30))), isTrue, reason: 'hour $i');
    }
  });

  test('chip shows after every interstitial, once each', () async {
    await setUpService();
    bool p() => r.shouldShowPrompt(now: t0, adsRemoved: false, adsAllowed: true, adLoaded: true);
    await r.noteInterstitialShown();
    expect(p(), isTrue, reason: '1st');
    await r.markPromptShown();
    expect(p(), isFalse, reason: 'already shown for the 1st');
    await r.noteInterstitialShown();
    expect(p(), isTrue, reason: '2nd');
  });

  test('closing the chip brings it back after 2 more interstitials, card stays', () async {
    await setUpService();
    bool p() => r.shouldShowPrompt(now: t0, adsRemoved: false, adsAllowed: true, adLoaded: true);
    await r.noteInterstitialShown();
    await r.markPromptShown();
    await r.dismissChip();
    await r.noteInterstitialShown();
    expect(p(), isFalse, reason: '1 more');
    expect(card(t0), isTrue, reason: 'the card is not hidden by the chip close');
    await r.noteInterstitialShown();
    expect(p(), isTrue, reason: '2 more');
  });

  test('card X hides card and chip until 2 more interstitials', () async {
    await setUpService();
    await r.noteInterstitialShown();
    await r.dismissCard(now: t0);
    bool p() => r.shouldShowPrompt(now: t0, adsRemoved: false, adsAllowed: true, adLoaded: true);
    expect(card(t0), isFalse);
    expect(p(), isFalse);
    await r.noteInterstitialShown();
    expect(card(t0), isFalse);
    await r.noteInterstitialShown();
    expect(card(t0), isTrue);
    expect(p(), isTrue);
  });

  test('chip is away while a reward runs', () async {
    await setUpService();
    await r.noteInterstitialShown();
    await r.grant(now: t0);
    await r.grant(now: t0);
    expect(r.shouldShowPrompt(now: t0.add(const Duration(minutes: 5)), adsRemoved: false, adsAllowed: true, adLoaded: true), isFalse);
  });

  test('state survives a restart', () async {
    await setUpService();
    await r.noteInterstitialShown();
    await r.grant(now: t0);
    final mid = RewardService.forTest();
    await mid.initialize(now: t0.add(const Duration(minutes: 5)));
    expect(mid.videosWatched(t0.add(const Duration(minutes: 5))), 1, reason: 'progress survives a restart');
    await r.grant(now: t0.add(const Duration(minutes: 6)));
    final r2 = RewardService.forTest();
    await r2.initialize(now: t0.add(const Duration(minutes: 30)));
    expect(r2.isActive(t0.add(const Duration(minutes: 30))), isTrue);
    expect(r2.interstitialSeen, isTrue);
    expect(r2.interstitialCount, 1);
  });

  group('saved-data migration', () {
    test('old long hiding windows are capped to the current rule', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'reward.interstitial_count': 3,
        'reward.hidden_until_count': 7,
        'reward.chip_hidden_until_count': 9,
      });
      final RewardService x = RewardService.forTest();
      await x.initialize(now: t0);
      expect(x.hiddenUntilCountForTest, 3 + RewardService.dismissHideInterstitials);
      expect(x.chipHiddenUntilCountForTest, 3 + RewardService.dismissHideInterstitials);
      final SharedPreferences p = await SharedPreferences.getInstance();
      expect(p.getInt('reward.schema'), RewardService.schemaVersion);
    });

    test('values already within the rule are left alone', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'reward.interstitial_count': 3,
        'reward.hidden_until_count': 4,
        'reward.chip_hidden_until_count': 0,
      });
      final RewardService x = RewardService.forTest();
      await x.initialize(now: t0);
      expect(x.hiddenUntilCountForTest, 4);
      expect(x.chipHiddenUntilCountForTest, 0);
    });

    test('current-version data is not touched again', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'reward.schema': RewardService.schemaVersion,
        'reward.interstitial_count': 1,
        'reward.hidden_until_count': 50,
      });
      final RewardService x = RewardService.forTest();
      await x.initialize(now: t0);
      expect(x.hiddenUntilCountForTest, 50);
    });

    test('the old stuck state now shows the chip after the capped window', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'reward.interstitial_count': 1,
        'reward.hidden_until_count': 5,
        'reward.chip_hidden_until_count': 5,
      });
      final RewardService x = RewardService.forTest();
      await x.initialize(now: t0);
      await x.noteInterstitialShown();
      await x.noteInterstitialShown();
      expect(x.shouldShowPrompt(now: t0, adsRemoved: false, adsAllowed: true, adLoaded: true), isTrue);
    });
  });

  test('promptBlocker names the condition that blocks the chip', () async {
    await setUpService();
    expect(r.promptBlocker(now: t0, adsRemoved: false, adsAllowed: true, adLoaded: true), 'no interstitial seen yet');
    await r.noteInterstitialShown();
    expect(r.promptBlocker(now: t0, adsRemoved: false, adsAllowed: true, adLoaded: false), 'rewarded video not loaded');
    expect(r.promptBlocker(now: t0, adsRemoved: false, adsAllowed: true, adLoaded: true), 'ok');
    await r.dismissChip();
    expect(r.promptBlocker(now: t0, adsRemoved: false, adsAllowed: true, adLoaded: true), startsWith('chip hidden'));
  });
}
