import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/models/scan_document.dart';
import '../core/providers/scan_provider.dart';
import '../core/services/local_storage.dart';
import '../core/models/page_transform.dart';
import '../core/utils/constants.dart';
import '../l10n/app_localizations.dart';
import 'ink_board.dart';
import 'signature_editor_bar.dart';
import 'layer_control_panel.dart';
import 'document_canvas.dart';
import 'page_strip.dart';

class ScanPreviewCard extends StatefulWidget {
  final ValueNotifier<ViewCentre?>? viewCentre;
  const ScanPreviewCard({
    super.key,
    this.viewCentre,
    required this.document,
    required this.pagePaths,
    this.inkController,
    this.annotateLayers = const [],
    this.watermarkLayers = const [],
    this.stampLayers = const [],
    this.editMode = TrayEditMode.none,
    this.autoSelectAnnotateId,
    this.autoSelectWatermarkText,
    this.autoSelectStampId,
    this.onSignatureSelect,
    this.onAnnotateSelect,
    this.onWatermarkSelect,
    this.onWatermarkLayerUpdate,
    this.onDoneEditing,
    this.onShare,
    this.onAnnotateLayerUpdate,
    this.onAnnotateThisPage,
    this.onCopyAnnotateToAllPages,
    this.onClearAnnotatePage,
    this.onClearAllAnnotateLayers,
    this.onCopyWatermarkToAllPages,
    this.onClearWatermarkPage,
    this.onClearAllWatermarkLayers,
    this.onStampSelect,
    this.onStampLayerUpdate,
    this.onCopyStampToAllPages,
    this.onClearStampPage,
    this.onClearAllStampLayers,
    this.initialPage = 0,
    this.onPageChanged,
    this.onEditFullscreen,
    this.onReorderPages,
    this.leading,
    this.pageTransforms = const {},
  });

  final ScanDocument document;
  final List<String> pagePaths;
  final InkController? inkController;
  final List<AnnotateLayer> annotateLayers;
  final List<WatermarkLayer> watermarkLayers;
  final List<StampLayer> stampLayers;
  final TrayEditMode editMode;
  final String? autoSelectAnnotateId;
  final String? autoSelectWatermarkText;
  final String? autoSelectStampId;
  final VoidCallback? onSignatureSelect;
  final VoidCallback? onAnnotateSelect;
  final VoidCallback? onWatermarkSelect;
  final void Function(int pageIndex, WatermarkLayer layer)? onWatermarkLayerUpdate;
  final VoidCallback? onDoneEditing;
  final VoidCallback? onShare;
  final void Function(int pageIndex, AnnotateLayer layer)? onAnnotateLayerUpdate;
  final void Function(int pageIndex)? onAnnotateThisPage;
  final void Function(AnnotateLayer layer)? onCopyAnnotateToAllPages;
  final void Function(int pageIndex)? onClearAnnotatePage;
  final VoidCallback? onClearAllAnnotateLayers;
  final void Function(WatermarkLayer layer)? onCopyWatermarkToAllPages;
  final void Function(int pageIndex)? onClearWatermarkPage;
  final VoidCallback? onClearAllWatermarkLayers;
  final void Function(StampLayer layer)? onStampSelect;
  final void Function(int pageIndex, StampLayer layer)? onStampLayerUpdate;
  final void Function(StampLayer layer)? onCopyStampToAllPages;
  final void Function(int pageIndex)? onClearStampPage;
  final VoidCallback? onClearAllStampLayers;
  final int initialPage;
  final ValueChanged<int>? onPageChanged;
  final VoidCallback? onEditFullscreen;

  /// The page strip moved a page. Without it the strip is not shown.
  final Future<void> Function(int oldIndex, int newIndex)? onReorderPages;

  /// Shown at the start of the page row (the detail screen puts undo/redo here).
  final Widget? leading;
  final Map<int, PageTransform> pageTransforms;

  @override
  State<ScanPreviewCard> createState() => _ScanPreviewCardState();
}

class _ScanPreviewCardState extends State<ScanPreviewCard> {
  late final PageController _pageController;
  late int _currentPage;
  String? _selectedAnnotateId;
  String? _selectedWatermarkText;
  String? _selectedStampId;
  late final ScanProvider _scanProvider;
  final LocalStorageService _localStorage = LocalStorageService();

  int get _lastIndex => widget.pagePaths.isEmpty ? 0 : widget.pagePaths.length - 1;

  @override
  void initState() {
    super.initState();
    final int requested = widget.initialPage;
    _currentPage = requested < 0 ? 0 : (requested > _lastIndex ? _lastIndex : requested);
    _pageController = PageController(initialPage: _currentPage);
    _scanProvider = Provider.of<ScanProvider>(context, listen: false);
  }

  @override
  void didUpdateWidget(ScanPreviewCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Another screen moved to a different page: follow it.
    if (widget.initialPage != oldWidget.initialPage && widget.initialPage != _currentPage) {
      final int target = widget.initialPage < 0 ? 0 : (widget.initialPage > _lastIndex ? _lastIndex : widget.initialPage);
      // Not now: moving the pager while the screen is being built would call back
      // into setState during the build.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _pageController.hasClients && target != _currentPage) _pageController.jumpToPage(target);
      });
    }
    if (widget.autoSelectAnnotateId != null && widget.autoSelectAnnotateId != oldWidget.autoSelectAnnotateId) {
      setState(() => _selectedAnnotateId = widget.autoSelectAnnotateId);
    }
    if (widget.autoSelectWatermarkText != null && widget.autoSelectWatermarkText != oldWidget.autoSelectWatermarkText) {
      setState(() => _selectedWatermarkText = widget.autoSelectWatermarkText);
    }
    if (widget.autoSelectStampId != null && widget.autoSelectStampId != oldWidget.autoSelectStampId) {
      setState(() => _selectedStampId = widget.autoSelectStampId);
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _goToPage(int index) {
    _pageController.animateToPage(index, duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
  }

  /// From the page strip: neighbours slide, far pages jump.
  void _stripSelect(int index) {
    if (!_pageController.hasClients || index == _currentPage) return;
    if ((index - _currentPage).abs() <= 1) {
      _goToPage(index);
    } else {
      _pageController.jumpToPage(index);
    }
  }

  Future<void> _stripReorder(int oldIndex, int newIndex) async {
    await widget.onReorderPages?.call(oldIndex, newIndex);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _pageController.hasClients) _pageController.jumpToPage(newIndex.clamp(0, _lastIndex));
    });
  }

  Widget _buildSignatureControls() {
    final controller = widget.inkController;
    if (controller == null) return const SizedBox.shrink();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
          child: InkCompactBar(
            controller: controller,
            accent: isDark ? AppColors.accentDark : AppColors.accentLight,
            surface: isDark ? AppColors.bgSecondaryDark : AppColors.bgSecondaryLight,
            textPrimary: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight,
            isDark: isDark,
            pageIndex: _currentPage,
            onAddInk: () async {
              final inkId = await controller.addInk(context, _localStorage);
              if (inkId != null && mounted) {
                controller.placeOnPage(_currentPage);
                setState(() {});
              }
            },
          ),
        ),
        SignatureOverlayControls(
          controller: controller,
          pageIndex: _currentPage,
          pageCount: widget.pagePaths.length,
          onDone: widget.onDoneEditing,
        ),
      ],
    );
  }



  /// True when the controls under the page draw their own Done button, so the
  /// chip in the top row is not shown twice.
  bool get _controlsHaveDone {
    if (widget.editMode == TrayEditMode.signature) {
      final InkController? c = widget.inkController;
      return c != null && SignatureOverlayControls.willShow(c, _currentPage);
    }
    return LayerControlPanel.willShow(widget.document, _currentPage, widget.editMode);
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Color bg = isDark ? AppColors.bgPrimaryDark : AppColors.bgPrimaryLight;
    final Color textSecondary = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final Color accent = isDark ? AppColors.accentDark : AppColors.accentLight;

    if (widget.pagePaths.isEmpty) {
      return ColoredBox(
        color: bg,
        child: Center(
          child: Text(l10n.scanPreviewNoPages, style: TextStyle(color: textSecondary, fontSize: AppTypography.bodySize)),
        ),
      );
    }

    return ColoredBox(
      color: bg,
      child: Column(
        children: <Widget>[
          PreviewHeaderRow(
            leading: widget.leading,
            current: _currentPage,
            total: widget.pagePaths.length,
            onPrev: _currentPage > 0 ? () => _goToPage(_currentPage - 1) : null,
            onNext: _currentPage < _lastIndex ? () => _goToPage(_currentPage + 1) : null,
            onFullscreen: widget.onEditFullscreen,
            onDone: (widget.editMode != TrayEditMode.none && widget.onDoneEditing != null && !_controlsHaveDone) ? widget.onDoneEditing : null,
            accent: accent,
            textSecondary: textSecondary,
          ),
          Expanded(
            child: Row(children: <Widget>[
              if (widget.onReorderPages != null && PageStrip.shouldShow(pageCount: widget.pagePaths.length, editing: widget.editMode != TrayEditMode.none))
                PageStrip(
                  pagePaths: widget.pagePaths,
                  transforms: widget.pageTransforms,
                  current: _currentPage,
                  onSelect: _stripSelect,
                  onReorder: (int o, int n) => unawaited(_stripReorder(o, n)),
                ),
              Expanded(child: DocumentCanvas(
                viewCentre: widget.viewCentre,
                pagePaths: widget.pagePaths,
                inkController: widget.inkController,
                annotateLayers: widget.annotateLayers,
                watermarkLayers: widget.watermarkLayers,
                stampLayers: widget.stampLayers,
                selectedAnnotateId: _selectedAnnotateId,
                selectedWatermarkText: _selectedWatermarkText,
                selectedStampId: _selectedStampId,
                onAnnotateSelect: (layer) => setState(() { _selectedAnnotateId = layer.id; _selectedWatermarkText = null; _selectedStampId = null; widget.onAnnotateSelect?.call(); }),
                onAnnotateUpdate: widget.onAnnotateLayerUpdate,
                onSignatureSelect: () {
                  setState(() {});
                  widget.onSignatureSelect?.call();
                },
                onWatermarkSelect: widget.onWatermarkSelect,
                onWatermarkSelected: (layer) => setState(() { _selectedWatermarkText = layer.id; _selectedAnnotateId = null; _selectedStampId = null; }),
                onWatermarkLayerUpdate: widget.onWatermarkLayerUpdate,
                onStampSelected: (layer) { setState(() { _selectedStampId = layer.id; _selectedAnnotateId = null; _selectedWatermarkText = null; }); widget.onStampSelect?.call(layer); },
                onStampLayerUpdate: widget.onStampLayerUpdate,
                physics: const NeverScrollableScrollPhysics(),
                swipeEnabled: widget.editMode == TrayEditMode.none,
                pageController: _pageController,
                initialPage: _currentPage,
                onPageChanged: (index) {
                  setState(() => _currentPage = index);
                  widget.onPageChanged?.call(index);
                },
                pageTransforms: widget.pageTransforms,
              )),
            ]),
          ),
          // The control rows grow and shrink smoothly; the page area takes what is left.
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            alignment: Alignment.topCenter,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
          if (widget.editMode == TrayEditMode.signature && widget.inkController != null)
            _buildSignatureControls(),
          LayerControlPanel(
            document: widget.document,
            pageIndex: _currentPage,
            editMode: widget.editMode,
            scanProvider: _scanProvider,
            selectedAnnotateId: _selectedAnnotateId,
            selectedWatermarkText: _selectedWatermarkText,
            selectedStampId: _selectedStampId,
            onDone: widget.onDoneEditing,
          ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}





/// The row above a page: undo/redo, page arrows and label, Fullscreen, Done.
/// Everything keeps its natural size, like the export screen's row. Only if the
/// phone is too narrow for all of it does the whole row scale down together.
class PreviewHeaderRow extends StatelessWidget {
  const PreviewHeaderRow({
    super.key,
    required this.leading,
    required this.current,
    required this.total,
    required this.onPrev,
    required this.onNext,
    required this.onFullscreen,
    required this.onDone,
    required this.accent,
    required this.textSecondary,
  });

  final Widget? leading;
  final int current;
  final int total;
  final VoidCallback? onPrev;
  final VoidCallback? onNext;
  final VoidCallback? onFullscreen;
  final VoidCallback? onDone;
  final Color accent;
  final Color textSecondary;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      child: SizedBox(
        width: double.infinity,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (leading != null) leading!,
              IconButton(
                key: const ValueKey<String>('detailPagePrev'),
                visualDensity: VisualDensity.compact,
                onPressed: onPrev,
                icon: Icon(Icons.chevron_left, color: onPrev != null ? accent : textSecondary),
              ),
              Text(
                l10n.pageIndicator(current + 1, total),
                key: const ValueKey<String>('detailPageLabel'),
                maxLines: 1,
                style: TextStyle(color: textSecondary, fontSize: AppTypography.footnoteSize),
              ),
              IconButton(
                key: const ValueKey<String>('detailPageNext'),
                visualDensity: VisualDensity.compact,
                onPressed: onNext,
                icon: Icon(Icons.chevron_right, color: onNext != null ? accent : textSecondary),
              ),
              if (onFullscreen != null) ...<Widget>[
                const SizedBox(width: 4),
                ActionChip(
                  key: const ValueKey<String>('detailFullscreen'),
                  visualDensity: VisualDensity.compact,
                  avatar: Icon(Icons.open_in_full, size: 14, color: accent),
                  label: Text(l10n.fullscreenLabel, maxLines: 1, style: const TextStyle(fontSize: 12)),
                  onPressed: onFullscreen,
                ),
              ],
              if (onDone != null) ...<Widget>[
                const SizedBox(width: 4),
                ActionChip(
                  avatar: const Icon(Icons.check, size: 14),
                  label: Text(l10n.commonDone, maxLines: 1, style: const TextStyle(fontSize: 11)),
                  onPressed: onDone,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
