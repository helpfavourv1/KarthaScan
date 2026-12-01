import 'core/services/ad_touch_counter.dart';
import 'core/services/reward_service.dart';
import 'core/services/rewarded_ad_service.dart';
import 'widgets/reward_offer.dart';
import 'package:flutter/cupertino.dart' show CupertinoLocalizations;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'core/services/engagement_service.dart';
import 'widgets/share_prompt_sheet.dart';
import 'dart:async' show unawaited;
import 'core/services/ad_consent_service.dart';
import 'core/services/ad_pacing_service.dart';
import 'core/services/interstitial_ad_service.dart';
import 'core/services/notification_service.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/providers/scan_provider.dart';
import 'core/providers/settings_provider.dart';
import 'core/providers/theme_provider.dart';
import 'core/utils/constants.dart';
import 'core/utils/locale_fallback.dart';
import 'l10n/app_localizations.dart';
import 'router.dart';

class KatharScanApp extends StatefulWidget {
  const KatharScanApp({super.key});

  @override
  State<KatharScanApp> createState() => _KatharScanAppState();
}

class _KatharScanAppState extends State<KatharScanApp> with WidgetsBindingObserver {
  late final GoRouter _router;
  bool _isRouterReady = false;

  @override
  void initState() {
    super.initState();
    _initializeRouter();
    WidgetsBinding.instance.addObserver(this);
    // Loads the last-ad time, then resets this launch's action counts, in that order.
    unawaited(AdPacingService.instance.start());
    unawaited(InterstitialAdService.instance.preload());
    unawaited(RewardService.instance.initialize().then((_) => RewardedAdService.instance.preload()));
    
    // Defer notification init until after the first frame is drawn to prevent BadTokenException
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(NotificationService.instance.initialize().catchError((e) {}));
    });
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    super.didChangeLocales(locales);
    // While following the phone's language, a change in the phone's settings applies at once.
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    // Ask Google's consent SDK again, so a failed check is retried and a withdrawn consent is noticed.
    if (state == AppLifecycleState.resumed) {
      unawaited(AdConsentService.instance.recheck());
      RewardedAdService.instance.retryNow();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    InterstitialAdService.instance.dispose();
    super.dispose();
  }

  Future<void> _initializeRouter() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final bool hasSeen = prefs.getBool('hasSeenOnboarding') ?? false;

    if (!mounted) return;

    setState(() {
      _router = buildRouter(initialLocation: hasSeen ? '/' : '/onboarding');
      _isRouterReady = true;
    });
    AdTouchCounter.instance.start(_router);
    AdTypingCounter.instance.start();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeProvider themeProvider = Provider.of<ThemeProvider>(context, listen: false);
    final SettingsProvider settingsProvider = Provider.of<SettingsProvider>(context, listen: false);

    if (!_isRouterReady) {
      return const SizedBox.shrink();
    }

    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[
        themeProvider.themeMode,
        themeProvider.accentColor,
        settingsProvider.settings,
      ]),
      builder: (BuildContext context, Widget? _) {
        final String languageCode = settingsProvider.settings.value.activeLanguage;
        final Locale locale = AppLocales.toLocale(languageCode);
        final bool isRtl = AppLocales.isRtl(languageCode);
        final Color accentColor = themeProvider.accentColor.value;
        final AccentPalette? match = kAccentPalettes.cast<AccentPalette?>().firstWhere((p) => p!.light == accentColor, orElse: () => null);
        AppColors.applyAccent(match ?? kAccentPalettes.first);

        return MaterialApp.router(
          title: 'KatharScan',
          debugShowCheckedModeBanner: false,
          themeMode: themeProvider.themeMode.value,
          theme: _buildTheme(Brightness.light, accentColor),
          darkTheme: _buildTheme(Brightness.dark, accentColor),
          routerConfig: _router,
          locale: locale,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: <LocalizationsDelegate<dynamic>>[
            AppLocalizations.delegate,
            FallbackLocalizationsDelegate<MaterialLocalizations>(GlobalMaterialLocalizations.delegate),
            FallbackLocalizationsDelegate<CupertinoLocalizations>(GlobalCupertinoLocalizations.delegate),
            FallbackLocalizationsDelegate<WidgetsLocalizations>(GlobalWidgetsLocalizations.delegate),
          ],
          builder: (BuildContext context, Widget? child) {
            return Directionality(
              textDirection: isRtl ? TextDirection.rtl : TextDirection.ltr,
              child: SaveFailureBanner(
                scanProvider: Provider.of<ScanProvider>(context, listen: false),
                child: EngagementPromptListener(child: RewardPromptListener(child: child ?? const SizedBox.shrink())),
              ),
            );
          },
        );
      },
    );
  }

  ThemeData _buildTheme(Brightness brightness, Color accentColor) {
    final bool isDark = brightness == Brightness.dark;
    return ThemeData(
      brightness: brightness,
      useMaterial3: true,
      scaffoldBackgroundColor: isDark ? AppColors.bgPrimaryDark : AppColors.bgPrimaryLight,
      colorScheme: ColorScheme.fromSeed(seedColor: accentColor, brightness: brightness),
      appBarTheme: AppBarTheme(
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: isDark ? AppColors.bgPrimaryDark : AppColors.bgPrimaryLight,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: isDark ? AppColors.bgSecondaryDark : AppColors.bgSecondaryLight,
      ),
    );
  }
}


class EngagementPromptListener extends StatefulWidget {
  const EngagementPromptListener({super.key, required this.child});
  final Widget child;
  @override State<EngagementPromptListener> createState() => _EngagementPromptListenerState();
}
class _EngagementPromptListenerState extends State<EngagementPromptListener> {
  @override void initState() { super.initState(); EngagementService.instance.pendingPrompt.addListener(_checkPrompt); }
  @override void dispose() { EngagementService.instance.pendingPrompt.removeListener(_checkPrompt); super.dispose(); }
  void _checkPrompt() async {
    final prompt = EngagementService.instance.pendingPrompt.value;
    if (prompt == null || !mounted) return;
    final BuildContext? sheetContext = rootOverlayContext();
    if (sheetContext == null || !sheetContext.mounted) return;
    if (prompt == PendingPrompt.share) {
      final result = await showModalBottomSheet<bool>(context: sheetContext, isScrollControlled: true, backgroundColor: Colors.transparent, builder: (ctx) => const SharePromptSheet());
      if (result == true) {
        EngagementService.instance.recordShareCompleted();
      } else {
        EngagementService.instance.recordShareDismissed();
      }
    }
  }
  @override Widget build(BuildContext context) => widget.child;
}

/// Shown above every screen while a document's latest changes could not be
/// saved, with a button that tries again.
class SaveFailureBanner extends StatelessWidget {
  const SaveFailureBanner({super.key, required this.scanProvider, required this.child});

  final ScanProvider scanProvider;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // The child stays in the same place in the tree so showing the banner never rebuilds the app.
    return Stack(
      textDirection: Directionality.of(context),
      children: <Widget>[
        child,
        ValueListenableBuilder<int>(
          valueListenable: scanProvider.failedSaves,
          builder: (BuildContext context, int failed, Widget? _) {
            if (failed == 0) return const SizedBox.shrink();
            final AppLocalizations l10n = AppLocalizations.of(context);
            return Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Material(
                color: const Color(0xFFB3261E),
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(l10n.saveFailedBanner, style: const TextStyle(color: Colors.white, fontSize: 13)),
                        ),
                        TextButton(
                          key: const ValueKey<String>('saveRetry'),
                          onPressed: () => scanProvider.retryFailedSaves(),
                          child: Text(l10n.tryAgainButton, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}
