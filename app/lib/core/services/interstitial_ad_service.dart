import 'dart:async' show Completer, Timer, unawaited;
import 'dart:convert';
import 'dart:io' show Platform;
import 'package:flutter/widgets.dart' show AppLifecycleState, WidgetsBinding;
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'ad_consent_service.dart';
import 'ad_pacing_service.dart';
import 'ad_touch_counter.dart';
import 'modal_moment_gate.dart';
import 'debug_log_service.dart';
import 'reward_service.dart';

class InterstitialAdService {
  InterstitialAdService._();
  static final InterstitialAdService instance = InterstitialAdService._();

  static const String _testAndroid = 'ca-app-pub-3940256099942544/1033173712';
  static const String _testIOS = 'ca-app-pub-3940256099942544/4411468910';

  InterstitialAd? _ad;
  bool _loading = false;

  String get _adUnitId => Platform.isAndroid ? _testAndroid : _testIOS;

  Future<bool> adsRemovedCached() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final s = prefs.getString('katharscan.user_settings.v1');
      if (s == null) return false;
      return (jsonDecode(s) as Map)['adsRemoved'] == true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _load() async {
    // Never request an ad before the tracking prompt and consent form are done.
    if (!AdConsentService.instance.adsReady.value) return;
    if (_loading) return;
    _loading = true;
    final Completer<void> done = Completer<void>();
    await InterstitialAd.load(
      adUnitId: _adUnitId,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _ad = ad;
          _loading = false;
          if (!done.isCompleted) done.complete();
          ad.fullScreenContentCallback = FullScreenContentCallback(
            onAdDismissedFullScreenContent: (a) { a.dispose(); ModalMomentGate.instance.release(hold: const Duration(seconds: 3)); RewardService.instance.interstitialClosed(); _load(); },
            onAdFailedToShowFullScreenContent: (a, e) { a.dispose(); ModalMomentGate.instance.release(); _load(); },
          );
        },
        onAdFailedToLoad: (e) { _ad = null; _loading = false; if (!done.isCompleted) done.complete(); },
      ),
    );
    // Wait for the answer, but never longer than 8 seconds.
    await done.future.timeout(const Duration(seconds: 8), onTimeout: () {});
  }

  bool? _removedCache;
  DateTime? _removedCacheAt;

  Future<bool> _adsRemovedFast() async {
    final DateTime now = DateTime.now();
    final DateTime? at = _removedCacheAt;
    if (_removedCache != null && at != null && now.difference(at) < const Duration(seconds: 5)) return _removedCache!;
    _removedCache = await adsRemovedCached();
    _removedCacheAt = now;
    return _removedCache!;
  }

  /// How long the screen must stay untouched before a pending ad shows.
  static const Duration calmFor = Duration(seconds: 1);

  Timer? _showTimer;

  /// A finger went down: an ad that was about to show waits for the next calm moment.
  void holdForTouch() {
    _showTimer?.cancel();
    _showTimer = null;
  }

  /// True when nothing is going on that an ad would interrupt.
  bool _isCalm() {
    if (AdTouchCounter.instance.activePointers > 0) return false;
    if (BlockingDialogWatcher.blocking > 0) return false;
    if (RewardService.instance.offerInProgress || RewardService.instance.isActive()) return false;
    final AppLifecycleState? life = WidgetsBinding.instance.lifecycleState;
    if (life != null && life != AppLifecycleState.resumed) return false;
    final views = WidgetsBinding.instance.platformDispatcher.views;
    if (views.isNotEmpty && views.first.viewInsets.bottom > 0) return false; // keyboard open
    return true;
  }

  void _log(String m) => DebugLogService().log('ads', m);

  void _scheduleShow() {
    _showTimer?.cancel();
    _showTimer = Timer(calmFor, () {
      _showTimer = null;
      // Not calm: the ad stays pending and the next finished touch tries again.
      if (!_isCalm()) {
        _log('ad waiting: not calm (touch/keyboard/progress)');
        return;
      }
      unawaited(_tryShow().catchError((_) {}));
    });
  }

  /// Called when the person finishes a counted action. It adds one to the
  /// tally and, if an ad is pending and allowed, shows it once things are calm.
  Future<void> onAction() async {
    // Ad bookkeeping must never be able to break the action it follows.
    try {
      // While a reward is running nothing counts and no ad shows.
      if (RewardService.instance.isActive()) {
        _log('action not counted: reward running');
        return;
      }
      if (await _adsRemovedFast()) return;
      final bool attempt = await AdPacingService.instance.registerAction();
      _log(attempt ? 'action counted, ad due' : 'action counted, not due yet');
      if (!attempt) return;
      _scheduleShow();
    } catch (_) {}
  }

  Future<void> _tryShow() async {
    if (!AdConsentService.instance.adsReady.value) {
      _ad?.dispose();
      _ad = null;
      _log('ad skipped: consent not ready');
      await AdPacingService.instance.recordFailedAttempt();
      return;
    }
    if (_ad == null) {
      await _load();
      if (_ad == null) {
        _log('ad skipped: none loaded');
        await AdPacingService.instance.recordFailedAttempt();
        return;
      }
    }
    // Not in the same moment as the review dialog.
    if (!ModalMomentGate.instance.tryAcquire()) {
      _log('ad skipped: another dialog is open');
      await AdPacingService.instance.recordFailedAttempt();
      return;
    }
    _log('ad fired');
    _ad!.show();
    unawaited(RewardService.instance.noteInterstitialShown());
    await AdPacingService.instance.recordAdShown();
    _ad = null;
  }

  bool _waitingForConsent = false;

  Future<void> preload() async {
    if (await adsRemovedCached()) return;
    if (!AdConsentService.instance.adsReady.value) {
      // Try again as soon as the tracking prompt and consent form are done.
      if (!_waitingForConsent) {
        _waitingForConsent = true;
        void onReady() {
          if (!AdConsentService.instance.adsReady.value) return;
          AdConsentService.instance.adsReady.removeListener(onReady);
          _waitingForConsent = false;
          unawaited(preload());
        }
        AdConsentService.instance.adsReady.addListener(onReady);
      }
      return;
    }
    await _load();
  }
  void dispose() => _ad?.dispose();
}

/// Counts one finished action toward the next full-screen ad.
void countAdAction() => unawaited(InterstitialAdService.instance.onAction());
