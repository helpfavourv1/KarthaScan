// lib/widgets/signature_editor_bar.dart
//
// The single shared signature editing cluster (export-grade grammar):
//  - SignatureEditorBar: InkCompactBar (signer dropdown / add) + "Place here"
//  - SignatureOverlayControls: rotate/scale/copy/clear for the edited ink
// Used identically by scan detail, fullscreen editor, and export screens.
import 'package:flutter/material.dart';

import '../core/models/signature_placement.dart';
import '../l10n/app_localizations.dart';
import 'clear_feedback.dart';
import 'ink_board.dart';
import '../core/services/interstitial_ad_service.dart';

class SignatureEditorBar extends StatelessWidget {
  const SignatureEditorBar({
    super.key,
    required this.controller,
    required this.pageIndex,
    required this.accent,
    required this.surface,
    required this.textPrimary,
    required this.isDark,
    required this.onAddInk,
    required this.onPlaceHere,
  });

  final InkController controller;
  final int pageIndex;
  final Color accent;
  final Color surface;
  final Color textPrimary;
  final bool isDark;
  final VoidCallback onAddInk;
  final VoidCallback onPlaceHere;

  @override
  Widget build(BuildContext context) {
    return InkCompactBar(
      controller: controller,
      accent: accent,
      surface: surface,
      textPrimary: textPrimary,
      isDark: isDark,
      onAddInk: onAddInk,
      pageIndex: pageIndex,
    );
  }
}

class SignatureOverlayControls extends StatelessWidget {
  const SignatureOverlayControls({
    super.key,
    required this.controller,
    required this.pageIndex,
    required this.pageCount,
    this.onDone,
  });

  final InkController controller;
  final int pageIndex;
  final int pageCount;
  final VoidCallback? onDone;

  /// True when these controls will draw something for the page.
  static bool willShow(InkController controller, int pageIndex) {
    final String? id = controller.editInkId;
    return id != null && controller.inkPlacements[id]?[pageIndex] != null;
  }

  @override
  Widget build(BuildContext context) {
    final editId = controller.editInkId;
    if (editId == null) return const SizedBox.shrink();
    final pl = controller.inkPlacements[editId]?[pageIndex];
    if (pl == null) return const SizedBox.shrink();

    void doCopyAll() => controller.copyToAllPages(editId, pageIndex, pageCount);
    void cleared(BuildContext c, int n, Map<String, Map<int, SignaturePlacement>> gone) =>
        showClearedMessage(c, n, () async => controller.restorePlacements(gone), kind: clearedKindLabel(AppLocalizations.of(c), 'signature'));
    void doClearThis() {
      final Map<String, Map<int, SignaturePlacement>> gone = controller.removePlacement(editId, pageIndex);
      cleared(context, gone.isEmpty ? 0 : 1, gone);
      if (gone.isNotEmpty) countAdAction();
    }

    void doClearPage() {
      final int n = controller.clearPage(pageIndex);
      cleared(context, n, controller.lastCleared);
      if (n > 0) countAdAction();
    }

    void doClearAllPages() {
      final int n = controller.clearAll();
      cleared(context, n, controller.lastCleared);
      if (n > 0) countAdAction();
    }

    return OverlayEditControls(
      layerType: LayerType.signature,
      rotationDegrees: pl.rotationDegrees,
      scale: pl.scale,
      onRotateLeft: () => controller.updatePlacement(editId, pageIndex,
          SignaturePlacement(pctX: pl.pctX, pctY: pl.pctY, rotationDegrees: (pl.rotationDegrees - 10).clamp(-180, 180), scale: pl.scale)),
      onRotateRight: () => controller.updatePlacement(editId, pageIndex,
          SignaturePlacement(pctX: pl.pctX, pctY: pl.pctY, rotationDegrees: (pl.rotationDegrees + 10).clamp(-180, 180), scale: pl.scale)),
      onScaleDown: () => controller.updatePlacement(editId, pageIndex,
          SignaturePlacement(pctX: pl.pctX, pctY: pl.pctY, rotationDegrees: pl.rotationDegrees, scale: (pl.scale - 0.1).clamp(0.1, 5.0))),
      onScaleUp: () => controller.updatePlacement(editId, pageIndex,
          SignaturePlacement(pctX: pl.pctX, pctY: pl.pctY, rotationDegrees: pl.rotationDegrees, scale: (pl.scale + 0.1).clamp(0.1, 5.0))),
      onCopyAll: doCopyAll,
      onClearThis: doClearThis,
      onClearPage: doClearPage,
      onClearAllPages: doClearAllPages,
      onDone: onDone,
    );
  }
}
