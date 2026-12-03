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

  test('one video starts nothing; the second starts half an hour; card is away until it ends', () async {
    await setUpService();
    await r.noteInterstitialShown();
    expect(await r.grant(now: t0), isFalse);
    expect(r.videosWatched(t0), 1);
    expect(r.isActive(t0), isFalse);
    expect(card(t0), isTrue, reason: 'still offered after 1 of 2');
    final t1 = t0.add(const Duration(minutes: 2));
    expect(await r.grant(now: t1), isTrue);
    expect(r.videosWatched(t1), 0);
    expect(r.isActive(t1.add(const Duration(minutes: 29))), isTrue);
    expect(r.isActive(t1.add(const Duration(minutes: 30))), isFalse);
    expect(card(t1.add(const Duration(minutes: 15))), isFalse);
    expect(card(t1.add(const Duration(minutes: 31))), isTrue);
  });

  test('a first video is forgotten after 15 minutes', () async {
    await setUpService();
    await r.grant(now: t0);
    expect(r.videosWatched(t0.add(const Duration(minutes: 14))), 1);
    expect(r.videosWatched(t0.add(const Duration(minutes: 15))), 0);
    expect(await r.grant(now: t0.add(const Duration(minutes: 16))), isFalse, reason: 'counts as a new first video');
    expect(r.isActive(t0.add(const Duration(minutes: 17))), isFalse);
  });

  test('nothing more can be earned while the half hour runs, and there is no daily limit', () async {
    await setUpService();
    await r.grant(now: t0);
    await r.grant(now: t0);
    expect(await r.grant(now: t0.add(const Duration(minutes: 10))), isFalse);
    expect(r.videosWatched(t0.add(const Duration(minutes: 10))), 0);
    // Back-to-back half hours all day: each needs 2 videos and each is allowed.
    var t = t0;
    for (var i = 0; i < 12; i++) {
      t = t.add(const Duration(minutes: 31));
      await r.grant(now: t);
      expect(await r.grant(now: t.add(const Duration(seconds: 30))), isTrue, reason: 'half hour $i');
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

  test('closing the chip hides nothing: it shows after the next interstitial too', () async {
    await setUpService();
    bool p() => r.shouldShowPrompt(now: t0, adsRemoved: false, adsAllowed: true, adLoaded: true);
    await r.noteInterstitialShown();
    await r.markPromptShown();
    await r.dismissChip();
    await r.noteInterstitialShown();
    expect(p(), isTrue);
    expect(card(t0), isTrue, reason: 'the card is not hidden by the chip close');
  });

  test('card X hides the card for 1 interstitial and never hides the chip', () async {
    await setUpService();
    await r.noteInterstitialShown();
    await r.dismissCard(now: t0);
    bool p() => r.shouldShowPrompt(now: t0, adsRemoved: false, adsAllowed: true, adLoaded: true);
    expect(card(t0), isFalse);
    expect(p(), isTrue, reason: 'the chip does not depend on the card');
    await r.markPromptShown();
    await r.noteInterstitialShown();
    expect(card(t0), isTrue, reason: 'card back after 1 more interstitial');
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
    Future<RewardService> load(Map<String, Object> v) async {
      SharedPreferences.setMockInitialValues(v);
      final RewardService x = RewardService.forTest();
      await x.initialize(now: t0);
      return x;
    }

    test('version 1 data: card window capped to 1, chip window cleared', () async {
      final RewardService x = await load(<String, Object>{
        'reward.interstitial_count': 3,
        'reward.hidden_until_count': 7,
        'reward.chip_hidden_until_count': 9,
      });
      expect(x.hiddenUntilCountForTest, 3 + RewardService.dismissHideInterstitials);
      expect(x.chipHiddenUntilCountForTest, 0);
      expect((await SharedPreferences.getInstance()).getInt('reward.schema'), RewardService.schemaVersion);
    });

    test('version 2 data gets the version 3 step only', () async {
      final RewardService x = await load(<String, Object>{
        'reward.schema': 2,
        'reward.interstitial_count': 3,
        'reward.hidden_until_count': 5,
        'reward.chip_hidden_until_count': 5,
      });
      expect(x.hiddenUntilCountForTest, 4);
      expect(x.chipHiddenUntilCountForTest, 0);
    });

    test('a running 1-hour reward is cut to the new half hour', () async {
      final RewardService x = await load(<String, Object>{
        'reward.schema': 2,
        'reward.ends_at': t0.add(const Duration(minutes: 55)).toIso8601String(),
      });
      expect(x.endsAt, t0.add(RewardService.rewardLength));
      expect(x.isActive(t0.add(const Duration(minutes: 29))), isTrue);
      expect(x.isActive(t0.add(const Duration(minutes: 31))), isFalse);
    });

    test('a reward already shorter than the cap is left alone', () async {
      final DateTime end = t0.add(const Duration(minutes: 10));
      final RewardService x = await load(<String, Object>{'reward.schema': 2, 'reward.ends_at': end.toIso8601String()});
      expect(x.endsAt, end);
    });

    test('a saved first video older than 15 minutes is dropped', () async {
      final RewardService x = await load(<String, Object>{
        'reward.schema': 2,
        'reward.videos_watched': 1,
        'reward.videos_watched_at': t0.subtract(const Duration(minutes: 20)).toIso8601String(),
      });
      expect(x.videosWatched(t0), 0);
      final RewardService y = await load(<String, Object>{
        'reward.schema': 2,
        'reward.videos_watched': 1,
        'reward.videos_watched_at': t0.subtract(const Duration(minutes: 5)).toIso8601String(),
      });
      expect(y.videosWatched(t0), 1);
    });

    test('current-version data is not touched again', () async {
      final RewardService x = await load(<String, Object>{
        'reward.schema': RewardService.schemaVersion,
        'reward.interstitial_count': 1,
        'reward.hidden_until_count': 50,
      });
      expect(x.hiddenUntilCountForTest, 50);
    });

    test('the old stuck state shows the chip again straight after a new interstitial', () async {
      final RewardService x = await load(<String, Object>{
        'reward.interstitial_count': 1,
        'reward.hidden_until_count': 5,
        'reward.chip_hidden_until_count': 5,
      });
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
    await r.markPromptShown();
    expect(r.promptBlocker(now: t0, adsRemoved: false, adsAllowed: true, adLoaded: true), 'already shown for this interstitial');
  });

  group('extending', () {
    Future<void> startReward() async {
      await setUpService();
      await r.grant(now: t0);
      await r.grant(now: t0);
    }

    test('not available without a running reward', () async {
      await setUpService();
      expect(r.extendStatus(t0), ExtendStatus.notActive);
      expect(await r.extend(now: t0), isFalse);
    });

    test('each video adds 15 minutes', () async {
      await startReward();
      final DateTime before = r.endsAt!;
      expect(await r.extend(now: t0), isTrue);
      expect(r.endsAt, before.add(const Duration(minutes: 15)));
    });

    test('4 per hour, then the next time is when the oldest leaves the hour', () async {
      await startReward();
      for (int i = 0; i < 4; i++) {
        expect(await r.extend(now: t0.add(Duration(minutes: i))), isTrue);
      }
      final DateTime t = t0.add(const Duration(minutes: 10));
      expect(r.extendStatus(t), ExtendStatus.hourFull);
      expect(await r.extend(now: t), isFalse);
      expect(r.nextExtendAt(t), t0.add(const Duration(hours: 1)));
      final DateTime later = t0.add(const Duration(hours: 1, minutes: 1));
      expect(r.extendStatus(later), ExtendStatus.available);
    });

    test('never more than 24 hours ahead, last video adds only what fits', () async {
      await startReward();
      r.endsAt = t0.add(const Duration(hours: 23, minutes: 50));
      expect(await r.extend(now: t0), isTrue);
      expect(r.endsAt, t0.add(const Duration(hours: 24)));
      expect(r.extendStatus(t0), ExtendStatus.atMax);
      expect(await r.extend(now: t0), isFalse);
    });

    test('watch times survive a restart', () async {
      await startReward();
      await r.extend(now: t0);
      final RewardService again = RewardService.forTest();
      await again.initialize(now: t0);
      expect(again.endsAt, r.endsAt);
      for (int i = 0; i < 3; i++) {
        await again.extend(now: t0);
      }
      expect(again.extendStatus(t0), ExtendStatus.hourFull);
    });
  });
}
