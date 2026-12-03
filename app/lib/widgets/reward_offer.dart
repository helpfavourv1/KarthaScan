import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/providers/subscription_provider.dart';
import '../core/services/ad_consent_service.dart';
import '../core/services/ad_touch_counter.dart';
import '../core/services/debug_log_service.dart';
import '../core/services/reward_service.dart';
import '../core/services/rewarded_ad_service.dart';
import '../l10n/app_localizations.dart';
import '../router.dart' show rootOverlay, rootOverlayContext;

String _clock(BuildContext c, DateTime t) =>
    MaterialLocalizations.of(c).formatTimeOfDay(TimeOfDay.fromDateTime(t), alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(c));

/// Every entry point goes through here: a clear confirmation first, then the ad.
Future<void> startRewardOffer(BuildContext callerContext) async {
  if (RewardService.instance.offerInProgress) return;
  RewardService.instance.offerInProgress = true;
  try {
    await _runRewardOffer(callerContext);
  } finally {
    RewardService.instance.offerInProgress = false;
  }
}

/// While ad-free: offer more videos to extend, or say why not.
Future<void> _runExtendOffer(BuildContext callerContext, {bool watchedOne = false}) async {
  final BuildContext context = rootOverlayContext() ?? callerContext;
  final AppLocalizations l10n = AppLocalizations.of(context);
  final RewardService r = RewardService.instance;
  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
  final ExtendStatus st = r.extendStatus();
  if (st == ExtendStatus.notActive) return;
  final String until = _clock(context, r.endsAt ?? DateTime.now());
  String? limit;
  if (st == ExtendStatus.hourFull) {
    limit = l10n.rewardHourDone(_clock(context, r.nextExtendAt() ?? DateTime.now()));
  } else if (st == ExtendStatus.atMax) {
    limit = l10n.rewardAtMax(until);
  }
  final bool? yes = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (BuildContext ctx) => AdExempt(child: SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
        child: Column(
          key: const ValueKey<String>('rewardExtendSheet'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(l10n.rewardAdFreeUntil(until), style: Theme.of(ctx).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(limit ?? l10n.rewardExtendPrompt),
            const SizedBox(height: 16),
            if (limit == null) FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(watchedOne ? l10n.rewardWatchMore : l10n.rewardWatch)),
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.rewardNoThanks)),
          ],
        ),
      ),
    )),
  );
  if (yes != true) return;
  if (!RewardedAdService.instance.loaded.value) {
    unawaited(RewardedAdService.instance.preload());
    messenger.showSnackBar(SnackBar(content: Text(l10n.rewardNotReady)));
    return;
  }
  final bool ok = await RewardedAdService.instance.show();
  if (!ok || !context.mounted) return;
  await _runExtendOffer(callerContext, watchedOne: true);
}

Future<void> _runRewardOffer(BuildContext callerContext) async {
  if (RewardService.instance.isActive()) return _runExtendOffer(callerContext);
  // The prompt listener sits above the app's navigator, so a sheet cannot open from
  // its own context. Always open from the navigator's own context.
  final BuildContext context = rootOverlayContext() ?? callerContext;
  final AppLocalizations l10n = AppLocalizations.of(context);
  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
  final bool? yes = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (BuildContext ctx) => AdExempt(child: SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
        child: Column(
          key: const ValueKey<String>('rewardSheet'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(l10n.rewardCardTitle, style: Theme.of(ctx).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(l10n.rewardSheetBody),
            if (RewardService.instance.videosWatched() > 0) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                l10n.rewardProgress(RewardService.instance.videosWatched(), RewardService.videosPerReward),
                key: const ValueKey<String>('rewardProgress'),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l10n.rewardWatch)),
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.rewardNoThanks)),
          ],
        ),
      ),
    )),
  );
  if (yes != true) return;
  if (!RewardedAdService.instance.loaded.value) {
    unawaited(RewardedAdService.instance.preload());
    messenger.showSnackBar(SnackBar(content: Text(l10n.rewardNotReady)));
    return;
  }
  final bool ok = await RewardedAdService.instance.show();
  if (!ok || !context.mounted) return;
  if (RewardService.instance.isActive()) {
    final DateTime end = RewardService.instance.endsAt ?? DateTime.now();
    messenger.showSnackBar(SnackBar(content: Text(l10n.rewardActiveUntil(_clock(context, end)))));
  } else {
    // First of two videos: go straight back to the offer, now showing 1 of 2.
    await _runRewardOffer(callerContext);
  }
}

bool _adsAllowed() {
  final ConsentOutcome o = AdConsentService.instance.outcome.value;
  return AdConsentService.instance.adsReady.value && o != ConsentOutcome.blocked && o != ConsentOutcome.unknown;
}

Listenable _all(SubscriptionProvider sub) => Listenable.merge(<Listenable>[
      RewardService.instance.changes,
      RewardService.instance.active,
      RewardedAdService.instance.loaded,
      AdConsentService.instance.adsReady,
      sub.adsRemoved,
    ]);

/// Home-list card: only when the rules in RewardService say so.
class RewardHomeCard extends StatefulWidget {
  const RewardHomeCard({super.key});
  @override
  State<RewardHomeCard> createState() => _RewardHomeCardState();
}

class _RewardHomeCardState extends State<RewardHomeCard> {
  @override
  void initState() {
    super.initState();
    unawaited(RewardedAdService.instance.preload());
  }

  @override
  Widget build(BuildContext context) {
    final SubscriptionProvider sub = Provider.of<SubscriptionProvider>(context, listen: false);
    return ListenableBuilder(
      listenable: _all(sub),
      builder: (BuildContext context, Widget? _) {
        final RewardService r = RewardService.instance;
        final bool extendMode = r.extendStatus() == ExtendStatus.available &&
            !sub.adsRemoved.value &&
            _adsAllowed() &&
            RewardedAdService.instance.loaded.value;
        final bool show = extendMode ||
            r.shouldShowCard(
              adsRemoved: sub.adsRemoved.value,
              adsAllowed: _adsAllowed(),
              adLoaded: RewardedAdService.instance.loaded.value,
            );
        if (!show) return const SizedBox.shrink();
        final AppLocalizations l10n = AppLocalizations.of(context);
        final ColorScheme cs = Theme.of(context).colorScheme;
        return AdExempt(child: Padding(
          padding: const EdgeInsets.fromLTRB(0, 4, 0, 4),
          child: Material(
            color: cs.secondaryContainer,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => startRewardOffer(context),
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(12, 4, 4, 4),
                child: Row(
                  children: <Widget>[
                    Icon(Icons.play_circle_outline, color: cs.onSecondaryContainer),
                    const SizedBox(width: 10),
                    Expanded(
                      child: extendMode
                          ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                              Text(l10n.rewardAdFreeUntil(_clock(context, r.endsAt!)), style: TextStyle(color: cs.onSecondaryContainer, fontWeight: FontWeight.w700)),
                              Text(l10n.rewardExtendPrompt, style: TextStyle(color: cs.onSecondaryContainer)),
                            ])
                          : Text(l10n.rewardCardTitle, style: TextStyle(color: cs.onSecondaryContainer, fontWeight: FontWeight.w600)),
                    ),
                    if (!extendMode)
                      IconButton(
                        icon: Icon(Icons.close, color: cs.onSecondaryContainer),
                        onPressed: () => RewardService.instance.dismissCard(),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ));
      },
    );
  }
}

/// Settings / paywall row. Always shown to non-buyers.
class RewardTile extends StatefulWidget {
  const RewardTile({super.key, this.asButton = false});
  final bool asButton;
  @override
  State<RewardTile> createState() => _RewardTileState();
}

class _RewardTileState extends State<RewardTile> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    unawaited(RewardedAdService.instance.preload());
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted && RewardService.instance.isActive()) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final SubscriptionProvider sub = Provider.of<SubscriptionProvider>(context, listen: false);
    return ListenableBuilder(
      listenable: _all(sub),
      builder: (BuildContext context, Widget? _) {
        if (sub.adsRemoved.value) return const SizedBox.shrink();
        final AppLocalizations l10n = AppLocalizations.of(context);
        final RewardService r = RewardService.instance;
        final bool active = r.isActive();
        String title = l10n.rewardWatchButton;
        String? sub2;
        if (active) {
          title = l10n.rewardAdFreeUntil(_clock(context, r.endsAt!));
          sub2 = l10n.rewardExtendPrompt;
        }
        const bool enabled = true;
        if (widget.asButton) {
          return AdExempt(child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
            OutlinedButton.icon(
              onPressed: enabled ? () => startRewardOffer(context) : null,
              icon: const Icon(Icons.play_circle_outline),
              label: Text(title, textAlign: TextAlign.center),
            ),
            if (sub2 != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(sub2, style: Theme.of(context).textTheme.bodySmall)),
          ]));
        }
        return AdExempt(child: ListTile(
          leading: const Icon(Icons.play_circle_outline),
          title: Text(title),
          subtitle: sub2 == null ? null : Text(sub2),
          enabled: enabled,
          onTap: enabled ? () => startRewardOffer(context) : null,
        ));
      },
    );
  }
}

/// Shows the short "Tired of ads?" chip after every interstitial closes,
/// when the card rules allow it.
class RewardPromptListener extends StatefulWidget {
  const RewardPromptListener({super.key, required this.child});
  final Widget child;
  @override
  State<RewardPromptListener> createState() => RewardPromptListenerState();
}

class RewardPromptListenerState extends State<RewardPromptListener> {
  @override
  void initState() {
    super.initState();
    RewardService.instance.interstitialClosedTick.addListener(_onClosed);
    _extendTimer = Timer.periodic(RewardService.extendChipEvery, (_) => _onExtendTick());
  }

  Timer? _extendTimer;

  /// Every 7 minutes while ad-free: offer more time. Closing it hides nothing.
  void _onExtendTick() {
    if (!mounted || _chip != null) return;
    final SubscriptionProvider sub = Provider.of<SubscriptionProvider>(context, listen: false);
    final RewardService r = RewardService.instance;
    final AppLifecycleState? life = WidgetsBinding.instance.lifecycleState;
    if (life != null && life != AppLifecycleState.resumed) return;
    if (sub.adsRemoved.value || !_adsAllowed() || r.offerInProgress || BlockingDialogWatcher.blocking > 0) return;
    if (r.extendStatus() != ExtendStatus.available || !RewardedAdService.instance.loaded.value) {
      DebugLogService().log('ads', 'extend chip not shown: ${r.extendStatus().name}');
      return;
    }
    DebugLogService().log('ads', 'extend chip shown');
    showChip();
  }

  @override
  void dispose() {
    RewardService.instance.interstitialClosedTick.removeListener(_onClosed);
    _extendTimer?.cancel();
    _hideChip();
    super.dispose();
  }

  void _onClosed() {
    // Wait out the short pause after a full-screen ad, so nothing overlaps it.
    Future<void>.delayed(const Duration(seconds: 4), () async {
      if (!mounted) return;
      final SubscriptionProvider sub = Provider.of<SubscriptionProvider>(context, listen: false);
      final RewardService r = RewardService.instance;
      final String why = r.promptBlocker(
        adsRemoved: sub.adsRemoved.value,
        adsAllowed: _adsAllowed(),
        adLoaded: RewardedAdService.instance.loaded.value,
      );
      if (why != 'ok') {
        DebugLogService().log('ads', 'chip not shown: $why');
        return;
      }
      DebugLogService().log('ads', 'chip shown');
      await r.markPromptShown();
      if (!mounted) return;
      _showChip();
    });
  }

  OverlayEntry? _chip;
  Timer? _chipTimer;

  void _hideChip() {
    _chipTimer?.cancel();
    _chipTimer = null;
    _chip?.remove();
    _chip = null;
  }

  /// A floating chip near the top (clear of Share / Export and the banner). It stays
  /// about 12 seconds, has a close button, and other messages cannot replace it.
  void _showChip() => showChip();

  @visibleForTesting
  void showChip() {
    final BuildContext? ctx = rootOverlayContext();
    final OverlayState? overlay = rootOverlay();
    if (ctx == null || !ctx.mounted || overlay == null) return;
    _hideChip();
    final AppLocalizations l10n = AppLocalizations.of(ctx);
    final bool extend = RewardService.instance.isActive();
    final double top = MediaQuery.paddingOf(ctx).top + kToolbarHeight + 4;
    _chip = OverlayEntry(
      builder: (BuildContext c) => Positioned(
        top: top,
        left: 12,
        right: 12,
        child: AdExempt(child: Material(
          key: const ValueKey<String>('rewardChip'),
          elevation: 6,
          borderRadius: BorderRadius.circular(14),
          color: Theme.of(c).colorScheme.inverseSurface,
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(14, 4, 4, 4),
            child: Row(children: <Widget>[
              Expanded(
                child: extend
                    ? Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: <Widget>[
                        Text(l10n.rewardAdFreeUntil(_clock(c, RewardService.instance.endsAt ?? DateTime.now())), style: TextStyle(color: Theme.of(c).colorScheme.onInverseSurface, fontSize: 14, fontWeight: FontWeight.w700)),
                        Text(l10n.rewardExtendPrompt, style: TextStyle(color: Theme.of(c).colorScheme.onInverseSurface, fontSize: 13)),
                      ])
                    : Text(l10n.rewardPrompt, style: TextStyle(color: Theme.of(c).colorScheme.onInverseSurface, fontSize: 14, fontWeight: FontWeight.w600)),
              ),
              FilledButton(
                key: const ValueKey<String>('rewardChipWatch'),
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(c).colorScheme.onInverseSurface,
                  foregroundColor: Theme.of(c).colorScheme.inverseSurface,
                  textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  minimumSize: const Size(0, 40),
                ),
                onPressed: () {
                  _hideChip();
                  unawaited(startRewardOffer(c));
                },
                child: Text(l10n.rewardWatch),
              ),
              IconButton(
                key: const ValueKey<String>('rewardChipClose'),
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.close, size: 18, color: Theme.of(c).colorScheme.onInverseSurface),
                onPressed: () {
                  _hideChip();
                  unawaited(RewardService.instance.dismissChip());
                },
              ),
            ]),
          ),
        )),
      ),
    );
    overlay.insert(_chip!);
    _chipTimer = Timer(const Duration(seconds: 12), _hideChip);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
