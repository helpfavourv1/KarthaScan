import '../core/services/interstitial_ad_service.dart';
import 'dart:ui' show PlatformDispatcher;
import 'dart:io' show Platform;
import 'package:package_info_plus/package_info_plus.dart';

import 'package:flutter/material.dart';
import '../widgets/reward_offer.dart';
import '../core/utils/language_names.dart';
import '../core/services/ad_consent_service.dart';
import '../core/services/engagement_service.dart';
import '../widgets/conditional_banner.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/providers/scan_provider.dart';
import '../core/providers/settings_provider.dart';
import '../core/models/scan_document.dart';
import '../core/services/storage_hygiene.dart';
import '../core/providers/subscription_provider.dart';
import '../core/providers/theme_provider.dart';
import '../core/services/debug_log_service.dart';
import '../core/services/ocr_service.dart';
import '../core/services/tess_data.dart';
import '../core/utils/constants.dart';
import '../l10n/app_localizations.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final SettingsProvider _settingsProvider;
  late final ThemeProvider _themeProvider;
  late final SubscriptionProvider _subscriptionProvider;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => countAdAction()); // opening this screen
    _settingsProvider = Provider.of<SettingsProvider>(context, listen: false);
    _themeProvider = Provider.of<ThemeProvider>(context, listen: false);
    _subscriptionProvider = Provider.of<SubscriptionProvider>(context, listen: false);
  }

  Future<void> _openUrl(String url, AppLocalizations l10n) async {
    final uri = Uri.parse(url);
    bool launched = false;
    try {
      launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      launched = false;
    }
    if (!launched && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.couldNotOpenLinkError)));
    }
  }

  Future<void> _restorePurchases(AppLocalizations l10n) async {
    await _subscriptionProvider.restore();
    if (!mounted) return;
    final error = _subscriptionProvider.lastError.value;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error ?? l10n.restoreCompleteMessage)));
  }

  Future<void> _pickLanguage() async {
    final chosen = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => _LanguagePickerSheet(current: _settingsProvider.settings.value.followSystemLanguage ? AppLocales.systemLanguage : _settingsProvider.settings.value.language),
    );
    if (chosen != null) await _settingsProvider.setLanguage(chosen);
  }

  Future<void> _openOcrLanguages() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => const _OcrLanguagesSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppColors.bgPrimaryDark : AppColors.bgPrimaryLight;
    final textPrimary = isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight;
    final textSecondary = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final border = isDark ? AppColors.borderSubtleDark : AppColors.borderSubtleLight;
    final accent = isDark ? AppColors.accentDark : AppColors.accentLight;

    return Scaffold(
      bottomNavigationBar: const ConditionalBanner(),
      backgroundColor: bg,
      appBar: AppBar(backgroundColor: bg, elevation: 0, title: Text(l10n.settingsTitle, style: TextStyle(color: textPrimary))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.md),
          children: [
            _sectionLabel(l10n.appearanceSectionLabel, textSecondary),
            ListenableBuilder(
              listenable: _themeProvider.themeMode,
              builder: (context, _) => _settingsTile(
                title: l10n.themeLabel,
                trailing: DropdownButton<ThemeMode>(
                  value: _themeProvider.themeMode.value,
                  underline: const SizedBox.shrink(),
                  onChanged: (mode) { if (mode != null) _themeProvider.setThemeMode(mode); },
                  items: [
                    DropdownMenuItem(value: ThemeMode.system, child: Text(l10n.systemThemeOption)),
                    DropdownMenuItem(value: ThemeMode.light, child: Text(l10n.lightThemeOption)),
                    DropdownMenuItem(value: ThemeMode.dark, child: Text(l10n.darkThemeOption)),
                  ],
                ),
                textPrimary: textPrimary,
                border: border,
              ),
            ),
            ListenableBuilder(
              listenable: _themeProvider.accentColor,
              builder: (context, _) {
                final current = _themeProvider.accentColor.value;
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(child: Text(AppLocalizations.of(context).accentColorTitle, style: TextStyle(color: textPrimary, fontSize: AppTypography.bodySize))),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: kAccentPalettes.map((p) {
                          final isSelected = p.light == current;
                          return GestureDetector(
                            onTap: () => _themeProvider.setAccentColor(p.light),
                            child: Container(
                              width: 28, height: 28, margin: const EdgeInsets.only(left: 8),
                              decoration: BoxDecoration(
                                color: p.light, shape: BoxShape.circle,
                                border: Border.all(color: isSelected ? textPrimary : Colors.transparent, width: 2),
                              ),
                              child: isSelected ? const Icon(Icons.check, color: Colors.white, size: 16) : null,
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: AppSpacing.md),
            _sectionLabel(l10n.languageSectionLabel, textSecondary),
            ListenableBuilder(
              listenable: _settingsProvider.settings,
              builder: (context, _) => Column(
                children: [
                  _settingsTile(title: l10n.appLanguageLabel, trailing: Text(_settingsProvider.settings.value.followSystemLanguage ? l10n.languageSystemDefault : (kLanguageNativeNames[_settingsProvider.settings.value.language] ?? _settingsProvider.settings.value.language), style: TextStyle(color: textSecondary)), onTap: _pickLanguage, textPrimary: textPrimary, border: border),
                ],
              ),
            ),

            const SizedBox(height: AppSpacing.md),
            _sectionLabel(AppLocalizations.of(context).ocrSectionLabel, textSecondary),
            _settingsTile(
              title: AppLocalizations.of(context).ocrLanguagesLabel,
              trailing: Icon(Icons.chevron_right, color: textSecondary),
              onTap: _openOcrLanguages,
              textPrimary: textPrimary,
              border: border,
            ),
            const SizedBox(height: AppSpacing.md),
            _sectionLabel(AppLocalizations.of(context).captureBehaviorSectionLabel, textSecondary),
            ListenableBuilder(
              listenable: _settingsProvider.settings,
              builder: (context, _) => Column(
                children: [
                  SwitchListTile(
                    title: Text(AppLocalizations.of(context).autoCopyOcrLabel, style: TextStyle(color: textPrimary, fontSize: AppTypography.bodySize)),
                    subtitle: Text(AppLocalizations.of(context).autoCopyOcrSubtitle, style: TextStyle(color: textSecondary, fontSize: AppTypography.footnoteSize)),
                    value: _settingsProvider.settings.value.autoCopyOcr,
                    onChanged: (value) => _settingsProvider.setAutoCopyOcr(value),
                    activeThumbColor: accent,
                    tileColor: Colors.transparent,
                  ),
                  SwitchListTile(
                    title: Text(AppLocalizations.of(context).beepOnCaptureLabel, style: TextStyle(color: textPrimary, fontSize: AppTypography.bodySize)),
                    subtitle: Text(AppLocalizations.of(context).beepOnCaptureSubtitle, style: TextStyle(color: textSecondary, fontSize: AppTypography.footnoteSize)),
                    value: _settingsProvider.settings.value.beepOnCapture,
                    onChanged: (value) => _settingsProvider.setBeepOnCapture(value),
                    activeThumbColor: accent,
                    tileColor: Colors.transparent,
                  ),
                  SwitchListTile(
                    title: Text(AppLocalizations.of(context).vibrateOnCaptureLabel, style: TextStyle(color: textPrimary, fontSize: AppTypography.bodySize)),
                    subtitle: Text(AppLocalizations.of(context).vibrateOnCaptureSubtitle, style: TextStyle(color: textSecondary, fontSize: AppTypography.footnoteSize)),
                    value: _settingsProvider.settings.value.vibrateOnCapture,
                    onChanged: (value) => _settingsProvider.setVibrateOnCapture(value),
                    activeThumbColor: accent,
                    tileColor: Colors.transparent,
                  ),
                ],
              ),
            ),

            const SizedBox(height: AppSpacing.md),
            _sectionLabel(AppLocalizations.of(context).engagementSectionLabel, textSecondary),
            ListenableBuilder(
              listenable: _settingsProvider.settings,
              builder: (context, _) => Column(
                children: [
                  SwitchListTile(
                    title: Text(AppLocalizations.of(context).enableNotificationsLabel, style: TextStyle(color: textPrimary, fontSize: AppTypography.bodySize)),
                    subtitle: Text(AppLocalizations.of(context).enableNotificationsSubtitle, style: TextStyle(color: textSecondary, fontSize: AppTypography.footnoteSize)),
                    value: _settingsProvider.settings.value.enableNotifications,
                    onChanged: (value) => _settingsProvider.setEnableNotifications(value),
                    activeThumbColor: accent,
                    tileColor: Colors.transparent,
                  ),
                  SwitchListTile(
                    title: Text(AppLocalizations.of(context).enableReviewPromptsLabel, style: TextStyle(color: textPrimary, fontSize: AppTypography.bodySize)),
                    subtitle: Text(AppLocalizations.of(context).enableReviewPromptsSubtitle, style: TextStyle(color: textSecondary, fontSize: AppTypography.footnoteSize)),
                    value: _settingsProvider.settings.value.enableReviewPrompts,
                    onChanged: (value) => _settingsProvider.setEnableReviewPrompts(value),
                    activeThumbColor: accent,
                    tileColor: Colors.transparent,
                  ),
                  SwitchListTile(
                    title: Text(AppLocalizations.of(context).enableSharePromptsLabel, style: TextStyle(color: textPrimary, fontSize: AppTypography.bodySize)),
                    subtitle: Text(AppLocalizations.of(context).enableSharePromptsSubtitle, style: TextStyle(color: textSecondary, fontSize: AppTypography.footnoteSize)),
                    value: _settingsProvider.settings.value.enableSharePrompts,
                    onChanged: (value) => _settingsProvider.setEnableSharePrompts(value),
                    activeThumbColor: accent,
                    tileColor: Colors.transparent,
                  ),
                ],
              ),
            ),

            const SizedBox(height: AppSpacing.md),
            _sectionLabel(l10n.storageSectionLabel, textSecondary),
            _StorageRow(textPrimary: textPrimary, textSecondary: textSecondary, border: border, tile: _settingsTile),
            _settingsTile(title: l10n.deviceMigrationLabel, trailing: Icon(Icons.chevron_right, color: textSecondary), onTap: () => context.push('/migration'), textPrimary: textPrimary, border: border),
            const SizedBox(height: AppSpacing.md),
            _sectionLabel(l10n.subscriptionSectionLabel, textSecondary),
            ListenableBuilder(
              listenable: _subscriptionProvider.adsRemoved,
              builder: (context, _) => Column(
                children: [
                  _settingsTile(title: _subscriptionProvider.adsRemoved.value ? AppLocalizations.of(context).adsRemovedLabel : AppLocalizations.of(context).removeAdsTitle, trailing: Icon(Icons.chevron_right, color: textSecondary), onTap: () => context.push('/paywall'), textPrimary: textPrimary, border: border),
                  const SizedBox(height: AppSpacing.xs),
                  const RewardTile(),
                  _settingsTile(title: l10n.restorePurchasesButton, trailing: const SizedBox.shrink(), onTap: () => _restorePurchases(l10n), textPrimary: textPrimary, border: border),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            _sectionLabel(AppLocalizations.of(context).diagnosticsSectionLabel, textSecondary),
            ListenableBuilder(
              listenable: DebugLogService().logs,
              builder: (context, _) => _settingsTile(title: AppLocalizations.of(context).debugLogsLabel, trailing: Text(AppLocalizations.of(context).logEntriesLabel(DebugLogService().count), style: TextStyle(color: textSecondary)), onTap: () => context.push('/debug-logs'), textPrimary: textPrimary, border: border),
            ),
            const SizedBox(height: AppSpacing.md),
            _sectionLabel(l10n.aboutSectionLabel, textSecondary),
            ListTile(
              title: Text(l10n.onboardingReplayIntro, style: TextStyle(color: textPrimary)),
              trailing: Icon(Icons.chevron_right, color: textSecondary),
              onTap: () => context.push('/onboarding'),
            ),
            ListenableBuilder(
              listenable: AdConsentService.instance.privacyOptionsRequired,
              builder: (context, _) => AdConsentService.instance.privacyOptionsRequired.value
                  ? Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                      child: _settingsTile(title: l10n.privacyOptionsLabel, trailing: Icon(Icons.chevron_right, color: textSecondary), onTap: () => AdConsentService.instance.showPrivacyOptions(), textPrimary: textPrimary, border: border),
                    )
                  : const SizedBox.shrink(),
            ),
            _settingsTile(title: l10n.rateAppLabel, trailing: Icon(Icons.open_in_new, color: textSecondary, size: 16), onTap: () => EngagementService.instance.openStoreListing(), textPrimary: textPrimary, border: border),
            const SizedBox(height: AppSpacing.xs),
            _settingsTile(title: l10n.privacyPolicyLabel, trailing: Icon(Icons.open_in_new, color: textSecondary, size: 16), onTap: () => _openUrl(AppSupportContact.privacyPolicyUrl, l10n), textPrimary: textPrimary, border: border),
            const SizedBox(height: AppSpacing.xs),
            _settingsTile(title: l10n.supportLabel, trailing: Icon(Icons.open_in_new, color: textSecondary, size: 16), onTap: () => _openUrl(AppSupportContact.supportUrl, l10n), textPrimary: textPrimary, border: border),
            const SizedBox(height: AppSpacing.xs),
            _settingsTile(title: l10n.termsOfServiceLabel, trailing: Icon(Icons.open_in_new, color: textSecondary, size: 16), onTap: () => _openUrl(AppSupportContact.termsOfServiceUrl, l10n), textPrimary: textPrimary, border: border),
            const SizedBox(height: AppSpacing.xs),
            _settingsTile(title: l10n.openSourceLicensesLabel, trailing: Icon(Icons.chevron_right, color: textSecondary), onTap: () async {
              final info = await PackageInfo.fromPlatform();
              if (context.mounted) {
                showLicensePage(
                  context: context,
                  applicationName: 'KatharScan',
                  applicationVersion: info.version,
                );
              }
            }, textPrimary: textPrimary, border: border),
          ],
        ),
      ),
    );
  }

  Widget _sectionLabel(String label, Color color) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Text(label.toUpperCase(), style: TextStyle(color: color, fontSize: AppTypography.captionSize, fontWeight: FontWeight.w600, letterSpacing: 0.4)),
    );
  }

  Widget _settingsTile({required String title, required Widget trailing, required Color textPrimary, required Color border, VoidCallback? onTap}) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppShape.cardRadius),
        child: Container(
          constraints: const BoxConstraints(minHeight: AppShape.minTouchTarget),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: border, width: AppShape.cardBorderWidth))),
          child: Row(children: [Expanded(child: Text(title, style: TextStyle(color: textPrimary, fontSize: AppTypography.bodySize))), trailing]),
        ),
      ),
    );
  }
}

/// Settings > Storage: how much room the app uses, how much of that is temporary
/// files, and a button that clears the temporary part.
class _StorageRow extends StatefulWidget {
  const _StorageRow({required this.textPrimary, required this.textSecondary, required this.border, required this.tile});
  final Color textPrimary;
  final Color textSecondary;
  final Color border;
  final Widget Function({required String title, required Widget trailing, required Color textPrimary, required Color border, VoidCallback? onTap}) tile;

  @override
  State<_StorageRow> createState() => _StorageRowState();
}

class _StorageRowState extends State<_StorageRow> {
  StorageUsage? _usage;
  bool _busy = false;

  Set<String> _keep() {
    final Set<String> keep = <String>{};
    for (final ScanDocument d in Provider.of<ScanProvider>(context, listen: false).documents.value) {
      keep.addAll(d.pagePaths);
      keep.add(d.thumbnailPath);
    }
    return keep;
  }

  Future<void> _load() async {
    try {
      final StorageUsage u = await StorageHygiene().usage(keep: _keep());
      if (mounted) setState(() => _usage = u);
    } catch (_) {}
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _clear() async {
    if (_busy) return;
    setState(() => _busy = true);
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    try {
      final int freed = await StorageHygiene().clearTemporary(keep: _keep());
      messenger.showSnackBar(SnackBar(content: Text(l10n.storageCleared(formatBytes(freed)))));
    } catch (_) {}
    await _load();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final StorageUsage? u = _usage;
    return Column(children: <Widget>[
      widget.tile(
        title: l10n.storageAppUsedLabel,
        trailing: Text(u == null ? '…' : formatBytes(u.appBytes), key: const Key('storageAppBytes'), style: TextStyle(color: widget.textSecondary)),
        textPrimary: widget.textPrimary,
        border: widget.border,
      ),
      widget.tile(
        title: l10n.storageTempFilesLabel,
        trailing: Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
          Text(u == null ? '…' : formatBytes(u.temporaryBytes), key: const Key('storageTempBytes'), style: TextStyle(color: widget.textSecondary)),
          const SizedBox(width: 8),
          TextButton(key: const Key('storageClear'), onPressed: _busy || u == null || u.temporaryBytes == 0 ? null : _clear, child: Text(l10n.storageClearButton)),
        ]),
        textPrimary: widget.textPrimary,
        border: widget.border,
      ),
    ]);
  }
}

class _LanguagePickerSheet extends StatelessWidget {
  const _LanguagePickerSheet({required this.current});
  final String current;

  static const Map<String, String> _labels = kLanguageNativeNames;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppColors.bgPrimaryDark : AppColors.bgPrimaryLight;
    final textPrimary = isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight;
    final accent = isDark ? AppColors.accentDark : AppColors.accentLight;

    return SafeArea(
      child: Container(
        decoration: BoxDecoration(color: bg, borderRadius: const BorderRadius.only(topLeft: Radius.circular(AppShape.bottomSheetTopRadius), topRight: Radius.circular(AppShape.bottomSheetTopRadius))),
        padding: const EdgeInsets.all(AppSpacing.md),
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.85),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.appLanguageLabel, style: TextStyle(color: textPrimary, fontSize: AppTypography.title1Size, fontWeight: FontWeight.w600)),
            const SizedBox(height: AppSpacing.sm),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    ListTile(
                      key: const ValueKey<String>('languageSystemDefault'),
                      title: Text(AppLocalizations.of(context).languageSystemDefault, style: TextStyle(color: textPrimary)),
                      subtitle: Text(kLanguageNativeNames[AppLocales.fromDevice(PlatformDispatcher.instance.locale)] ?? '', style: TextStyle(color: textPrimary.withValues(alpha: 0.6), fontSize: 12)),
                      trailing: current == AppLocales.systemLanguage ? Icon(Icons.check, color: accent) : null,
                      onTap: () => Navigator.of(context).pop(AppLocales.systemLanguage),
                    ),
                    ...AppLocales.supportedLanguageCodes.map((code) => ListTile(title: Text(_labels[code] ?? code, style: TextStyle(color: textPrimary)), subtitle: code == 'en' ? null : Text(kLanguageEnglishNames[code] ?? '', style: TextStyle(color: textPrimary.withValues(alpha: 0.6), fontSize: 12)), trailing: code == current ? Icon(Icons.check, color: accent) : null, onTap: () => Navigator.of(context).pop(code))),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}


class _OcrLanguagesSheet extends StatefulWidget {
  const _OcrLanguagesSheet();

  @override
  State<_OcrLanguagesSheet> createState() => _OcrLanguagesSheetState();
}

class _OcrLanguagesSheetState extends State<_OcrLanguagesSheet> {
  static String _scriptLabel(OcrScript script, AppLocalizations l10n) {
    if (script == OcrScript.latin) return l10n.ocrScriptLatin;
    if (script == OcrScript.chinese) return l10n.ocrScriptChinese;
    if (script == OcrScript.korean) return l10n.ocrScriptKorean;
    if (script == OcrScript.japanese) return l10n.ocrScriptJapanese;
    if (script == OcrScript.devanagari) return l10n.ocrScriptDevanagari;
    return switch (script) {
      OcrScript.arabic => l10n.ocrScriptArabic,
      OcrScript.russian => l10n.ocrScriptRussian,
      OcrScript.ukrainian => l10n.ocrScriptUkrainian,
      OcrScript.greek => l10n.ocrScriptGreek,
      OcrScript.hebrew => l10n.ocrScriptHebrew,
      OcrScript.thai => l10n.ocrScriptThai,
      OcrScript.bengali => l10n.ocrScriptBengali,
      _ => script.name,
    };
  }

  OcrScript? _probing;
  final Set<OcrScript> _installed = <OcrScript>{};
  final Map<OcrScript, String> _messages = <OcrScript, String>{};

  @override
  void initState() {
    super.initState();
    _loadInstalled();
  }

  Future<void> _loadInstalled() async {
    for (final OcrScript s in OcrScript.values) {
      if (s == OcrScript.latin) continue;
      final bool have = s.usesTesseract
          ? await TessData.isInstalled(s.tessCode!)
          : await OcrModels.ensure(s, install: false) == 'ready';
      if (have) _installed.add(s);
    }
    if (mounted) setState(() {});
  }

  Future<void> _probe(OcrScript script) async {
    setState(() => _probing = script);
    OcrService.clearFailureFor(script);
    final AppLocalizations l10n = AppLocalizations.of(context);
    try {
      final bool ok = script.usesTesseract
          ? await TessData.ensure(script.tessCode!)
          : await OcrModels.download(script);
      if (!ok) {
        // Soft failure: shown under the language, retry with the button.
        _messages[script] = script.usesTesseract
            ? (Platform.isIOS ? l10n.ocrStatusUnsupported : l10n.ocrNoInternetMessage)
            : (OcrModels.lastError[script] ?? l10n.ocrLanguagePackNotReady);
      } else {
        _messages.remove(script);
      }
    } catch (_) {
      // Non-fatal.
    }
    await _loadInstalled();
    if (mounted) setState(() => _probing = null);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppColors.bgPrimaryDark : AppColors.bgPrimaryLight;
    final textPrimary = isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight;
    final textSecondary = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final accent = isDark ? AppColors.accentDark : AppColors.accentLight;

    return SafeArea(
      child: Container(
        decoration: BoxDecoration(color: bg, borderRadius: const BorderRadius.only(topLeft: Radius.circular(AppShape.bottomSheetTopRadius), topRight: Radius.circular(AppShape.bottomSheetTopRadius))),
        padding: const EdgeInsets.all(AppSpacing.md),
        child: SingleChildScrollView(child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(AppLocalizations.of(context).ocrLanguagesLabel, style: TextStyle(color: textPrimary, fontSize: AppTypography.title1Size, fontWeight: FontWeight.w600)),
            const SizedBox(height: AppSpacing.sm),
            ...OcrScript.values.map((script) {
              final failure = OcrService.lastFailureFor(script);
              final bool isHard = failure?.$2 ?? false;
              final String status = script == OcrScript.latin
                  ? AppLocalizations.of(context).ocrStatusBuiltIn
                  : _probing == script
                      ? AppLocalizations.of(context).ocrStatusDownloading
                      : _installed.contains(script)
                          ? AppLocalizations.of(context).ocrStatusInstalled
                          : failure != null
                              ? (isHard ? AppLocalizations.of(context).ocrStatusUnsupported : failure.$1)
                              : _messages[script] ?? AppLocalizations.of(context).ocrStatusOnDemand;
              final Color statusColor = (failure != null && !_installed.contains(script)) || _messages.containsKey(script)
                  ? (isHard ? Colors.red : Colors.orange)
                  : textSecondary;
              return ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(_scriptLabel(script, AppLocalizations.of(context)), style: TextStyle(color: textPrimary)),
                subtitle: Text(status, style: TextStyle(color: statusColor, fontSize: 11)),
                trailing: _probing == script
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : (script == OcrScript.latin || _installed.contains(script))
                        ? Icon(Icons.check, color: accent)
                        : IconButton(
                            icon: Icon(failure != null ? Icons.refresh : Icons.download_for_offline_outlined, color: accent),
                            onPressed: () {
                              OcrService.clearFailureFor(script);
                              _probe(script);
                            },
                          ),
              );
            }),
            const SizedBox(height: AppSpacing.sm),
          ],
        )),
      ),
    );
  }
}
