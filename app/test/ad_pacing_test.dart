import 'package:flutter_test/flutter_test.dart';
import 'package:katharscan/core/services/ad_pacing_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final DateTime t0 = DateTime(2026, 11, 14, 12);
  DateTime at(int minutes, [int seconds = 0]) => t0.add(Duration(minutes: minutes, seconds: seconds));

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  group('settings', () {
    test('1 action, 3 minutes, 30 second retry', () {
      expect(AdPacingService.actionsPerAd, 1);
      expect(AdPacingService.minGap, const Duration(minutes: 3));
      expect(AdPacingService.retryAfterFailure, const Duration(seconds: 30));
    });
  });

  group('counting', () {
    test('the first counted action makes an ad pending and asks for it', () async {
      final AdPacingService s = AdPacingService.forTest();
      expect(await s.registerAction(now: t0), isTrue);
      expect(s.adPending, isTrue);
    });

    test('while pending the tally does not move', () async {
      final AdPacingService s = AdPacingService.forTest();
      await s.recordAdShown(now: t0);
      expect(await s.registerAction(now: at(1)), isFalse);
      expect(s.actionCount, 1);
      await s.registerAction(now: at(2));
      expect(s.actionCount, 1);
      expect(s.adPending, isTrue);
    });
  });

  group('the 3 minute gap', () {
    test('fires on the first counted action once 3 minutes have passed since the last ad', () async {
      final AdPacingService s = AdPacingService.forTest();
      await s.recordAdShown(now: t0);
      expect(await s.registerAction(now: at(1)), isFalse);
      expect(await s.registerAction(now: at(2, 59)), isFalse);
      expect(await s.registerAction(now: at(3)), isTrue);
    });

    test('the tally and pending flag reset only when an ad really shows', () async {
      final AdPacingService s = AdPacingService.forTest();
      await s.registerAction(now: t0);
      expect(s.adPending, isTrue);
      await s.recordAdShown(now: at(1));
      expect(s.actionCount, 0);
      expect(s.adPending, isFalse);
    });

    test('a clock set backwards does not block ads for ever', () async {
      final AdPacingService s = AdPacingService.forTest();
      await s.recordAdShown(now: t0);
      await s.registerAction(now: t0);
      expect(s.shouldAttemptNow(now: t0.subtract(const Duration(hours: 2))), isTrue);
    });

    test('no daily cap: 30 ads 3 minutes apart all show', () async {
      final AdPacingService s = AdPacingService.forTest();
      await s.recordAdShown(now: t0);
      DateTime t = t0.add(const Duration(minutes: 3));
      for (int i = 0; i < 30; i++) {
        expect(await s.registerAction(now: t), isTrue, reason: 'ad $i');
        await s.recordAdShown(now: t);
        t = t.add(const Duration(minutes: 3));
      }
    });
  });

  group('fresh install waits 3 minutes from first launch', () {
    test('first launch time is saved and no ad before 3 minutes', () async {
      final AdPacingService s = AdPacingService.forTest();
      await s.initialize(now: t0);
      expect(s.firstLaunchAt, t0);
      expect(await s.registerAction(now: at(0, 1)), isFalse);
      expect(s.adPending, isTrue, reason: 'pending, waiting for the gap');
      expect(await s.registerAction(now: at(2, 59)), isFalse);
      expect(await s.registerAction(now: at(3)), isTrue);
    });

    test('a restart inside the window keeps the saved first launch', () async {
      final AdPacingService a = AdPacingService.forTest();
      await a.initialize(now: t0);
      final AdPacingService b = AdPacingService.forTest();
      await b.initialize(now: at(3));
      expect(b.firstLaunchAt, t0);
      expect(b.canShowAd(now: at(2, 59)), isFalse);
      expect(b.canShowAd(now: at(3)), isTrue);
    });

    test('once an ad was shown the gap counts from that ad, not the launch', () async {
      final AdPacingService s = AdPacingService.forTest();
      await s.initialize(now: t0);
      await s.recordAdShown(now: at(20));
      expect(s.canShowAd(now: at(22)), isFalse);
      expect(s.canShowAd(now: at(23)), isTrue);
    });

    test('an install that already showed ads keeps its last-ad time', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{'ad_pacing.last_ad_shown': t0.toIso8601String()});
      final AdPacingService s = AdPacingService.forTest();
      await s.initialize(now: at(3));
      expect(s.canShowAd(now: at(2, 59)), isFalse);
      expect(s.canShowAd(now: at(3)), isTrue);
    });
  });

  group('failed attempts', () {
    test('retry no sooner than 30 seconds later', () async {
      final AdPacingService s = AdPacingService.forTest();
      await s.registerAction(now: t0);
      await s.recordFailedAttempt(now: t0);
      expect(await s.registerAction(now: t0.add(const Duration(seconds: 29))), isFalse);
      expect(await s.registerAction(now: t0.add(const Duration(seconds: 30))), isTrue);
    });

    test('a failed attempt keeps the ad pending', () async {
      final AdPacingService s = AdPacingService.forTest();
      await s.registerAction(now: t0);
      await s.recordFailedAttempt(now: t0);
      expect(s.adPending, isTrue);
    });

    test('a shown ad clears the failed-attempt wait', () async {
      final AdPacingService s = AdPacingService.forTest();
      await s.registerAction(now: t0);
      await s.recordFailedAttempt(now: t0);
      await s.recordAdShown(now: at(1));
      expect(s.lastFailedAttemptAt, isNull);
    });
  });

  group('saved across restarts', () {
    test('pending flag, last ad and failed attempt all survive', () async {
      final AdPacingService a = AdPacingService.forTest();
      await a.recordAdShown(now: t0);
      await a.registerAction(now: at(1));
      await a.recordFailedAttempt(now: at(2));
      final AdPacingService b = AdPacingService.forTest();
      await b.initialize();
      expect(b.adPending, isTrue);
      expect(b.shouldAttemptNow(now: at(2, 30)), isFalse);
      expect(b.shouldAttemptNow(now: at(3)), isTrue);
    });
  });
}
