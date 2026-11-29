import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:go_router/go_router.dart';

import 'interstitial_ad_service.dart';

/// Counts every finished touch as one action toward the next full-screen ad
/// (scroll, drag, zoom, tap, selection, tool switches, sheets, tabs, ...).
///
/// It listens to the whole app's touches at once, so no screen has to remember
/// to count. It counts when the last finger lifts, never while one is down,
/// and a new touch cancels an ad that was about to show: an ad is only ever
/// shown after the person has stopped touching for a moment.
///
/// Not counted: screens in [excludedPaths] (onboarding, paywall, backup, scan
/// capture, debug logs) and anything wrapped in [AdExempt] (the reward card,
/// chip and rows). Native ads, the share sheet and the keyboard are not
/// Flutter touches and are not seen here.
class AdTouchCounter {
  AdTouchCounter._();
  static final AdTouchCounter instance = AdTouchCounter._();

  /// Screens where touches do not count.
  static const Set<String> excludedPaths = <String>{'/onboarding', '/paywall', '/migration', '/manual-crop', '/debug-logs'};

  static bool pathCounts(String path) => !excludedPaths.contains(path);

  String currentPath = '/';
  final Set<int> _down = <int>{};
  final Set<int> _exempt = <int>{};
  bool _started = false;

  /// Fingers currently on the screen.
  int get activePointers => _down.length;

  void start(GoRouter router) {
    if (_started) return;
    _started = true;
    void sync() {
      try {
        currentPath = router.routerDelegate.currentConfiguration.uri.path;
      } catch (_) {}
    }
    router.routerDelegate.addListener(sync);
    sync();
    GestureBinding.instance.pointerRouter.addGlobalRoute(_route);
  }

  void _route(PointerEvent e) {
    if (e is PointerDownEvent) {
      _down.add(e.pointer);
      InterstitialAdService.instance.holdForTouch();
    } else if (e is PointerUpEvent || e is PointerCancelEvent) {
      _down.remove(e.pointer);
      final bool exempt = _exempt.remove(e.pointer);
      if (e is PointerUpEvent && _down.isEmpty && !exempt && pathCounts(currentPath)) {
        countAdAction();
      }
    }
  }

  void _markExempt(int pointer) => _exempt.add(pointer);
}

/// A touch that starts inside [child] is not counted toward ads.
class AdExempt extends StatelessWidget {
  const AdExempt({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (PointerDownEvent e) => AdTouchCounter.instance._markExempt(e.pointer),
        child: child,
      );
}

/// Counts leaving a text field (typing finished) as one action.
class AdTypingCounter {
  AdTypingCounter._();
  static final AdTypingCounter instance = AdTypingCounter._();
  FocusNode? _last;
  bool _started = false;

  void start() {
    if (_started) return;
    _started = true;
    FocusManager.instance.addListener(() {
      final FocusNode? now = FocusManager.instance.primaryFocus;
      final bool nowText = now?.context?.widget is EditableText;
      final FocusNode? before = _last;
      _last = nowText ? now : null;
      if (before != null && before != _last && AdTouchCounter.pathCounts(AdTouchCounter.instance.currentPath)) {
        // Wait a frame so a field-to-field jump or a sheet closing settles first.
        SchedulerBinding.instance.addPostFrameCallback((_) => countAdAction());
      }
    });
  }
}

/// Tracks pop-ups the person cannot dismiss (progress dialogs), so no ad shows over them.
class BlockingDialogWatcher extends NavigatorObserver {
  static int blocking = 0;
  static bool _isBlocking(Route<dynamic> r) => r is PopupRoute && !r.barrierDismissible;
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_isBlocking(route)) blocking++;
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_isBlocking(route) && blocking > 0) blocking--;
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_isBlocking(route) && blocking > 0) blocking--;
  }
}
