import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show ValueNotifier, compute;
import 'package:flutter/material.dart';

import '../core/models/page_transform.dart';
import '../l10n/app_localizations.dart';
import 'document_canvas.dart' show PagePreviewJob, renderPagePreview;

/// A narrow column of page thumbnails on the start side of the page area.
/// Tap a thumbnail to go to that page; press and hold, then drag, to reorder.
/// Thumbnails show each page as edited, the same way the Pages manager does.
///
/// The caller decides when it is shown ([shouldShow]): 3 or more pages, and no
/// editing tool open. A small handle at the top collapses it to a slim tab.
class PageStrip extends StatefulWidget {
  const PageStrip({
    super.key,
    required this.pagePaths,
    required this.transforms,
    required this.current,
    required this.onSelect,
    required this.onReorder,
    this.overlay = false,
  });

  final List<String> pagePaths;
  final Map<int, PageTransform> transforms;
  final int current;
  final ValueChanged<int> onSelect;

  /// Already adjusted: [oldIndex] moves to [newIndex] in the final order.
  final void Function(int oldIndex, int newIndex) onReorder;

  /// True when drawn over the page (Full screen): a softer backing so the page
  /// still shows through at the strip's edges.
  final bool overlay;

  static const double width = 52;
  static const double collapsedWidth = 18;
  static const double itemExtent = 68;

  /// Collapsed or open, remembered while the app runs.
  static final ValueNotifier<bool> collapsed = ValueNotifier<bool>(false);

  static bool shouldShow({required int pageCount, required bool editing}) => pageCount >= 3 && !editing;

  @override
  State<PageStrip> createState() => _PageStripState();
}

class _PageStripState extends State<PageStrip> {
  final ScrollController _scroll = ScrollController();
  final Map<String, Future<Uint8List?>> _thumbs = <String, Future<Uint8List?>>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _follow(animate: false));
  }

  @override
  void didUpdateWidget(PageStrip old) {
    super.didUpdateWidget(old);
    if (old.current != widget.current) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _follow(animate: true));
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Keeps the current page's thumbnail in view.
  void _follow({required bool animate}) {
    if (!mounted || !_scroll.hasClients) return;
    final double view = _scroll.position.viewportDimension;
    final double target = (widget.current * PageStrip.itemExtent - (view - PageStrip.itemExtent) / 2)
        .clamp(0.0, _scroll.position.maxScrollExtent);
    if (animate) {
      _scroll.animateTo(target, duration: const Duration(milliseconds: 180), curve: Curves.easeOut);
    } else {
      _scroll.jumpTo(target);
    }
  }

  Future<Uint8List?> _editedThumb(String path, PageTransform t) {
    return _thumbs.putIfAbsent('$path|${t.hashCode}', () async {
      final Uint8List bytes = await File(path).readAsBytes();
      return compute(renderPagePreview, PagePreviewJob(bytes, t));
    });
  }

  Widget _picture(String path, PageTransform? t) {
    final bool edited = t != null && !t.isEmpty;
    final Widget plain = Image.file(File(path), fit: BoxFit.cover, cacheWidth: 120, gaplessPlayback: true);
    final Widget pic = !edited
        ? plain
        : FutureBuilder<Uint8List?>(
            future: _editedThumb(path, t),
            builder: (BuildContext context, AsyncSnapshot<Uint8List?> snap) {
              final Uint8List? bytes = snap.data;
              if (bytes == null) return plain;
              return Image.memory(bytes, fit: BoxFit.cover, cacheWidth: 120, gaplessPlayback: true);
            },
          );
    return RotatedBox(quarterTurns: (t?.rotationTurns ?? 0) % 4, child: pic);
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final AppLocalizations l10n = AppLocalizations.of(context);
    return ValueListenableBuilder<bool>(
      valueListenable: PageStrip.collapsed,
      builder: (BuildContext context, bool collapsed, Widget? _) {
        if (collapsed) {
          return Align(
            alignment: AlignmentDirectional.topStart,
            child: Material(
              color: cs.surfaceContainerHighest.withValues(alpha: widget.overlay ? 0.85 : 1),
              borderRadius: const BorderRadiusDirectional.horizontal(end: Radius.circular(10)),
              child: InkWell(
                key: const ValueKey<String>('pageStripOpen'),
                customBorder: const RoundedRectangleBorder(borderRadius: BorderRadiusDirectional.horizontal(end: Radius.circular(10))),
                onTap: () => PageStrip.collapsed.value = false,
                child: SizedBox(
                  width: PageStrip.collapsedWidth,
                  height: 48,
                  child: Icon(Directionality.of(context) == TextDirection.rtl ? Icons.chevron_left : Icons.chevron_right, size: 18, color: cs.onSurfaceVariant),
                ),
              ),
            ),
          );
        }
        final Map<String, int> seen = <String, int>{};
        return Container(
          key: const ValueKey<String>('pageStrip'),
          width: PageStrip.width,
          margin: const EdgeInsetsDirectional.only(start: 6),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHighest.withValues(alpha: widget.overlay ? 0.88 : 0.6),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            children: <Widget>[
              InkWell(
                key: const ValueKey<String>('pageStripClose'),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(10)),
                onTap: () => PageStrip.collapsed.value = true,
                child: SizedBox(
                  height: 28,
                  width: double.infinity,
                  child: Icon(Directionality.of(context) == TextDirection.rtl ? Icons.chevron_right : Icons.chevron_left, size: 18, color: cs.onSurfaceVariant),
                ),
              ),
              Expanded(
                child: ReorderableListView.builder(
                  scrollController: _scroll,
                  buildDefaultDragHandles: false,
                  itemExtent: PageStrip.itemExtent,
                  padding: EdgeInsets.zero,
                  itemCount: widget.pagePaths.length,
                  onReorder: (int oldIndex, int newIndex) {
                    if (newIndex > oldIndex) newIndex -= 1;
                    if (newIndex == oldIndex) return;
                    widget.onReorder(oldIndex, newIndex);
                  },
                  proxyDecorator: (Widget child, int index, Animation<double> animation) =>
                      Material(color: Colors.transparent, elevation: 6, borderRadius: BorderRadius.circular(6), child: child),
                  itemBuilder: (BuildContext context, int i) {
                    final String path = widget.pagePaths[i];
                    final int n = seen.update(path, (int v) => v + 1, ifAbsent: () => 0);
                    final bool isCurrent = i == widget.current;
                    return ReorderableDelayedDragStartListener(
                      key: ValueKey<String>('strip|$path|$n'),
                      index: i,
                      child: Semantics(
                        label: l10n.pageIndicator(i + 1, widget.pagePaths.length),
                        button: true,
                        selected: isCurrent,
                        // A plain pointer check instead of a tap recogniser: next to the
                        // hold-to-drag listener a normal finger tap was never accepted.
                        child: _TapOnRelease(
                          key: ValueKey<String>('stripPage$i'),
                          onTap: () => widget.onSelect(i),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                            child: DecoratedBox(
                              // Drawn over the picture: behind it the page image hid the whole border.
                              position: DecorationPosition.foreground,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(5),
                                border: Border.all(color: isCurrent ? cs.primary : cs.outlineVariant, width: isCurrent ? 2.5 : 1),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(3),
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: <Widget>[
                                    ColoredBox(color: Colors.white, child: _picture(path, widget.transforms[i])),
                                    PositionedDirectional(
                                      end: 0,
                                      bottom: 0,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                        color: Colors.black54,
                                        child: Text('${i + 1}', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700)),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}


/// Fires [onTap] when a finger goes down and lifts again quickly without moving
/// (not a scroll, not the hold-to-drag). Does not take part in the gesture arena,
/// so it cannot be starved by the drag-to-reorder listener.
class _TapOnRelease extends StatefulWidget {
  const _TapOnRelease({super.key, required this.onTap, required this.child});

  final VoidCallback onTap;
  final Widget child;

  @override
  State<_TapOnRelease> createState() => _TapOnReleaseState();
}

class _TapOnReleaseState extends State<_TapOnRelease> {
  static const double _slop = 14;
  static const Duration _maxHold = Duration(milliseconds: 450);
  Offset? _down;
  Timer? _holdTimer;
  bool _held = false;
  bool _moved = false;

  @override
  void dispose() {
    _holdTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (PointerDownEvent e) {
        _down = e.position;
        _moved = false;
        _held = false;
        _holdTimer?.cancel();
        _holdTimer = Timer(_maxHold, () => _held = true);
      },
      onPointerMove: (PointerMoveEvent e) {
        final Offset? d = _down;
        if (d != null && (e.position - d).distance > _slop) _moved = true;
      },
      onPointerCancel: (_) {
        _down = null;
        _holdTimer?.cancel();
      },
      onPointerUp: (PointerUpEvent e) {
        final Offset? d = _down;
        _down = null;
        _holdTimer?.cancel();
        if (d == null || _moved || _held) return;
        if ((e.position - d).distance > _slop) return;
        widget.onTap();
      },
      child: widget.child,
    );
  }
}
