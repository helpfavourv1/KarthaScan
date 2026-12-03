import 'dart:async';

import 'package:flutter/foundation.dart' show ValueNotifier, visibleForTesting;
import 'package:shared_preferences/shared_preferences.dart';

import 'debug_log_service.dart';

/// "Watch 2 videos, get half an hour ad-free" bookkeeping.
///
/// Holds only state and rules, so it can be tested on a fake clock. The ad
/// itself is [RewardedAdService]; the screens are in widgets/reward_offer.dart.
///
/// - [videosPerReward] finished videos start a reward of [rewardLength]. A first
///   video is remembered for [progressHold]. While a reward runs nobody can watch
///   more, so no daily cap is needed.
/// - The Home card and the after-interstitial chip only appear when
///   [eligible]: no ad removal, no active reward, ads allowed, a rewarded ad
///   loaded and an interstitial has been shown before.
///   While a reward runs (and so until it expires) neither shows.
/// - Dismissing the card with its X hides the card only, until
///   [dismissHideInterstitials] more interstitial has been shown.
/// - The chip shows after every interstitial, whatever happened to the card.
///   Closing the chip hides nothing more ([chipDismissHideInterstitials] is 0).
class RewardService {
  RewardService._();
  @visibleForTesting
  RewardService.forTest();
  static final RewardService instance = RewardService._();

  static const Duration rewardLength = Duration(minutes: 30);
  static const int videosPerReward = 2;
  static const Duration progressHold = Duration(minutes: 15);
  static const int dismissHideInterstitials = 1;
  static const int chipDismissHideInterstitials = 0;

  /// While a reward runs, more videos can be watched to extend it.
  static const Duration extendPerVideo = Duration(minutes: 15);
  static const int extendsPerHour = 4;
  static const Duration maxAhead = Duration(hours: 24);
  static const Duration extendChipEvery = Duration(minutes: 7);

  static const String _endsKey = 'reward.ends_at';
  static const String _progressKey = 'reward.videos_watched';
  static const String _progressAtKey = 'reward.videos_watched_at';
  static const String _seenKey = 'reward.interstitial_seen';
  static const String _countKey = 'reward.interstitial_count';
  static const String _hiddenUntilCountKey = 'reward.hidden_until_count';
  static const String _promptedAtKey = 'reward.prompted_at_count';
  static const String _chipHiddenUntilKey = 'reward.chip_hidden_until_count';
  static const String _schemaKey = 'reward.schema';
  static const String _extendsKey = 'reward.extend_times';

  /// Bump when a saved value changes meaning, and add a step to [migrate].
  /// 2 = hiding windows are at most 2 interstitials long.
  /// 3 = half-hour reward, 15-minute first-video hold, card window of 1 and a
  ///     chip that is never hidden by the card or by its own close button.
  static const int schemaVersion = 3;

  DateTime? endsAt;
  final List<DateTime> _extendTimes = <DateTime>[];
  int _progress = 0;
  DateTime? _progressAt;
  /// Interstitials really shown, over the life of the install.
  int interstitialCount = 0;
  int _hiddenUntilCount = 0;
  int _promptedAtCount = 0;
  int _chipHiddenUntilCount = 0;

  /// True from the moment a reward offer is opened until it is finished, so no
  /// full-screen ad shows on top of it.
  bool offerInProgress = false;
  bool get interstitialSeen => interstitialCount > 0;

  /// True while a reward is running. Banners and interstitials listen to this.
  final ValueNotifier<bool> active = ValueNotifier<bool>(false);

  /// Bumped on every change, so screens showing the card or the status redraw.
  final ValueNotifier<int> changes = ValueNotifier<int>(0);

  /// Bumped each time an interstitial closes; the app listens to offer the message.
  final ValueNotifier<int> interstitialClosedTick = ValueNotifier<int>(0);

  Timer? _expiry;

  static String dayKey(DateTime t) => '${t.year}-${t.month}-${t.day}';
  static DateTime nextMidnight(DateTime t) => DateTime(t.year, t.month, t.day + 1);

  Future<void> initialize({DateTime? now}) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    endsAt = DateTime.tryParse(prefs.getString(_endsKey) ?? '');
    _progress = prefs.getInt(_progressKey) ?? 0;
    _progressAt = DateTime.tryParse(prefs.getString(_progressAtKey) ?? '');
    interstitialCount = prefs.getInt(_countKey) ?? ((prefs.getBool(_seenKey) ?? false) ? 1 : 0);
    _hiddenUntilCount = prefs.getInt(_hiddenUntilCountKey) ?? 0;
    _promptedAtCount = prefs.getInt(_promptedAtKey) ?? 0;
    _chipHiddenUntilCount = prefs.getInt(_chipHiddenUntilKey) ?? 0;
    _extendTimes
      ..clear()
      ..addAll((prefs.getStringList(_extendsKey) ?? <String>[]).map(DateTime.tryParse).whereType<DateTime>());
    final int saved = prefs.getInt(_schemaKey) ?? 1;
    if (saved < schemaVersion) {
      migrate(saved, now: now ?? DateTime.now());
      await _save();
    }
    _refreshActive(now ?? DateTime.now());
  }

  /// Brings values saved by an older build up to the current rules.
  /// One step per version, so a phone that skipped builds still ends up right.
  @visibleForTesting
  void migrate(int from, {required DateTime now}) {
    if (from < 2) {
      // Older builds hid the card/chip for 4+ interstitials.
      final int maxUntil = interstitialCount + 2;
      if (_hiddenUntilCount > maxUntil) _hiddenUntilCount = maxUntil;
      if (_chipHiddenUntilCount > maxUntil) _chipHiddenUntilCount = maxUntil;
    }
    if (from < 3) {
      // The card hides for 1 interstitial now, and the chip is never hidden.
      final int maxCard = interstitialCount + dismissHideInterstitials;
      if (_hiddenUntilCount > maxCard) _hiddenUntilCount = maxCard;
      _chipHiddenUntilCount = 0;
      // A reward earned as 1 hour can't outlast the new half hour.
      final DateTime cap = now.add(rewardLength);
      if (endsAt != null && endsAt!.isAfter(cap)) endsAt = cap;
      // A saved first video older than the new hold is dropped.
      if (_progressAt != null && now.difference(_progressAt!) >= progressHold) {
        _progress = 0;
        _progressAt = null;
      }
    }
  }

  @visibleForTesting
  int get hiddenUntilCountForTest => _hiddenUntilCount;
  @visibleForTesting
  int get chipHiddenUntilCountForTest => _chipHiddenUntilCount;

  Future<void> _save() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    if (endsAt != null) await prefs.setString(_endsKey, endsAt!.toIso8601String());
    await prefs.setInt(_progressKey, _progress);
    if (_progressAt != null) await prefs.setString(_progressAtKey, _progressAt!.toIso8601String());
    await prefs.setInt(_countKey, interstitialCount);
    await prefs.setBool(_seenKey, interstitialSeen);
    await prefs.setInt(_hiddenUntilCountKey, _hiddenUntilCount);
    await prefs.setInt(_promptedAtKey, _promptedAtCount);
    await prefs.setInt(_chipHiddenUntilKey, _chipHiddenUntilCount);
    await prefs.setStringList(_extendsKey, _extendTimes.map((DateTime d) => d.toIso8601String()).toList());
    await prefs.setInt(_schemaKey, schemaVersion);
  }

  void _notify() => changes.value++;

  void _refreshActive(DateTime now) {
    final bool on = isActive(now);
    active.value = on;
    _expiry?.cancel();
    if (on) {
      final Duration left = endsAt!.difference(now);
      _expiry = Timer(left + const Duration(seconds: 1), () {
        _refreshActive(DateTime.now());
        _notify();
      });
    }
    _notify();
  }

  /// True while a claimed reward has not run out.
  bool isActive([DateTime? now]) {
    final DateTime? e = endsAt;
    if (e == null) return false;
    return (now ?? DateTime.now()).isBefore(e);
  }

  Duration timeLeft([DateTime? now]) {
    final DateTime? e = endsAt;
    if (e == null) return Duration.zero;
    final Duration d = e.difference(now ?? DateTime.now());
    return d.isNegative ? Duration.zero : d;
  }

  /// Videos finished toward the next reward (0 or 1), forgotten after [progressHold].
  int videosWatched([DateTime? now]) {
    final DateTime t = now ?? DateTime.now();
    final DateTime? at = _progressAt;
    if (_progress == 0 || at == null) return 0;
    final Duration age = t.difference(at);
    if (age >= progressHold) return 0;
    return _progress;
  }

  /// The person watched a whole video. Returns true when this one started the reward.
  Future<bool> grant({DateTime? now}) async {
    final DateTime t = now ?? DateTime.now();
    if (isActive(t)) return false;
    final int done = videosWatched(t) + 1;
    if (done >= videosPerReward) {
      _progress = 0;
      _progressAt = null;
      endsAt = t.add(rewardLength);
      await _save();
      _refreshActive(t);
      return true;
    }
    _progress = done;
    _progressAt = t;
    await _save();
    _notify();
    return false;
  }

  List<DateTime> _recentExtends(DateTime t) =>
      _extendTimes.where((DateTime d) => t.difference(d) < const Duration(hours: 1) && !d.isAfter(t)).toList()..sort();

  /// Whether another extension video may be watched right now.
  ExtendStatus extendStatus([DateTime? now]) {
    final DateTime t = now ?? DateTime.now();
    if (!isActive(t)) return ExtendStatus.notActive;
    if (timeLeft(t) >= maxAhead) return ExtendStatus.atMax;
    if (_recentExtends(t).length >= extendsPerHour) return ExtendStatus.hourFull;
    return ExtendStatus.available;
  }

  /// When the next extension video is allowed, once 4 were watched in the hour.
  DateTime? nextExtendAt([DateTime? now]) {
    final DateTime t = now ?? DateTime.now();
    final List<DateTime> r = _recentExtends(t);
    if (r.length < extendsPerHour) return null;
    return r.first.add(const Duration(hours: 1));
  }

  /// A finished video while a reward runs adds time, never past [maxAhead].
  /// Returns true when time was added.
  Future<bool> extend({DateTime? now}) async {
    final DateTime t = now ?? DateTime.now();
    if (extendStatus(t) != ExtendStatus.available) return false;
    final DateTime cap = t.add(maxAhead);
    DateTime next = endsAt!.add(extendPerVideo);
    if (next.isAfter(cap)) next = cap;
    endsAt = next;
    _extendTimes
      ..removeWhere((DateTime d) => t.difference(d) >= const Duration(hours: 1))
      ..add(t);
    DebugLogService().log('ads', 'reward extended, ad-free until $next');
    await _save();
    _refreshActive(t);
    return true;
  }

  /// The X on the Home card: card and chip stay away for the next few interstitials.
  Future<void> dismissCard({DateTime? now}) async {
    _hiddenUntilCount = interstitialCount + dismissHideInterstitials;
    await _save();
    _notify();
  }

  /// An interstitial really showed: counts toward the chip schedule, and the
  /// card may appear from now on.
  Future<void> noteInterstitialShown() async {
    interstitialCount++;
    DebugLogService().log('ads', 'interstitial counted, total $interstitialCount');
    await _save();
    _notify();
  }

  /// The conditions shared by the card and the after-interstitial message.
  bool eligible({
    DateTime? now,
    required bool adsRemoved,
    required bool adsAllowed,
    required bool adLoaded,
  }) {
    final DateTime t = now ?? DateTime.now();
    return !adsRemoved && adsAllowed && adLoaded && interstitialSeen && !isActive(t);
  }

  bool _outsideHiddenWindow(DateTime t) => interstitialCount >= _hiddenUntilCount;

  bool shouldShowCard({
    DateTime? now,
    required bool adsRemoved,
    required bool adsAllowed,
    required bool adLoaded,
  }) {
    final DateTime t = now ?? DateTime.now();
    return eligible(now: t, adsRemoved: adsRemoved, adsAllowed: adsAllowed, adLoaded: adLoaded) && _outsideHiddenWindow(t);
  }

  bool shouldShowPrompt({
    DateTime? now,
    required bool adsRemoved,
    required bool adsAllowed,
    required bool adLoaded,
  }) {
    final DateTime t = now ?? DateTime.now();
    return eligible(now: t, adsRemoved: adsRemoved, adsAllowed: adsAllowed, adLoaded: adLoaded) &&
        interstitialCount >= _chipHiddenUntilCount &&
        _promptedAtCount != interstitialCount;
  }

  /// Which condition blocks the chip right now, or 'ok'. For Debug Logs.
  String promptBlocker({
    DateTime? now,
    required bool adsRemoved,
    required bool adsAllowed,
    required bool adLoaded,
  }) {
    final DateTime t = now ?? DateTime.now();
    if (adsRemoved) return 'ads removed';
    if (!adsAllowed) return 'ads not allowed (consent)';
    if (!adLoaded) return 'rewarded video not loaded';
    if (!interstitialSeen) return 'no interstitial seen yet';
    if (isActive(t)) return 'reward running';
    if (interstitialCount < _chipHiddenUntilCount) return 'chip hidden until interstitial $_chipHiddenUntilCount (now $interstitialCount)';
    if (_promptedAtCount == interstitialCount) return 'already shown for this interstitial';
    return 'ok';
  }

  /// The close button on the chip: it comes back after the next few interstitials.
  Future<void> dismissChip() async {
    if (chipDismissHideInterstitials <= 0) return;
    _chipHiddenUntilCount = interstitialCount + chipDismissHideInterstitials;
    await _save();
  }

  Future<void> markPromptShown({DateTime? now}) async {
    _promptedAtCount = interstitialCount;
    await _save();
  }

  /// Called when an interstitial closes.
  void interstitialClosed() {
    DebugLogService().log('ads', 'interstitial closed');
    interstitialClosedTick.value++;
  }
}

enum ExtendStatus { notActive, available, hourFull, atMax }
