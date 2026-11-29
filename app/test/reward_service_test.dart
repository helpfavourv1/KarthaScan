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

  test('grant gives 1 hour; card is away until the reward ends, then back', () async {
    await setUpService();
    await r.noteInterstitialShown();
    await r.grant(now: t0);
    expect(r.isActive(t0.add(const Duration(minutes: 59))), isTrue);
    expect(r.isActive(t0.add(const Duration(hours: 1))), isFalse);
    expect(card(t0.add(const Duration(minutes: 30))), isFalse);
    expect(card(t0.add(const Duration(hours: 1, minutes: 1))), isTrue);
  });

  test('cap of 24 per local day resets at midnight', () async {
    await setUpService();
    await r.noteInterstitialShown();
    for (var i = 0; i < 24; i++) {
      await r.grant(now: t0.add(Duration(minutes: i * 2)));
    }
    final late = t0.add(const Duration(hours: 12));
    expect(r.claimsUsed(late), 24);
    expect(r.capReached(late), isTrue);
    expect(card(late), isFalse);
    expect(r.claimsUsed(DateTime(2026, 11, 23, 0, 5)), 0);
    expect(r.capReached(DateTime(2026, 11, 23, 0, 5)), isFalse);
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
    expect(r.shouldShowPrompt(now: t0.add(const Duration(minutes: 5)), adsRemoved: false, adsAllowed: true, adLoaded: true), isFalse);
  });

  test('state survives a restart', () async {
    await setUpService();
    await r.noteInterstitialShown();
    await r.grant(now: t0);
    final r2 = RewardService.forTest();
    await r2.initialize(now: t0.add(const Duration(minutes: 30)));
    expect(r2.isActive(t0.add(const Duration(minutes: 30))), isTrue);
    expect(r2.claimsUsed(t0), 1);
    expect(r2.interstitialSeen, isTrue);
    expect(r2.interstitialCount, 1);
  });
}
