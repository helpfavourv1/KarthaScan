// Page strip on a real emulator: shown with 3+ pages, tap jumps, long-press drag
// reorders (edits follow), hides while a tool is open, and what it costs the
// page area on the document screen and in Full screen.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:katharscan/core/models/scan_document.dart';
import 'package:katharscan/core/models/signature_placement.dart';
import 'package:katharscan/core/providers/scan_provider.dart';
import 'package:katharscan/core/services/local_storage.dart';
import 'package:katharscan/l10n/app_localizations.dart';
import 'package:katharscan/main.dart' as app;
import 'package:katharscan/widgets/page_edge.dart';
import 'package:katharscan/widgets/page_strip.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void note(String id, String verdict, String detail) {
  // ignore: avoid_print
  print('EMU: $id | $verdict | ${detail.replaceAll('\n', ' / ')}');
}

Future<File> pagePng(String name, int n) async {
  const int w = 900;
  const int h = 1273; // A4 shape
  final ui.ParagraphBuilder b = ui.ParagraphBuilder(ui.ParagraphStyle(fontSize: 64))
    ..pushStyle(ui.TextStyle(color: const ui.Color(0xFF000000), fontSize: 64))
    ..addText('PAGE $n ' * 30);
  final ui.Paragraph para = b.build()..layout(const ui.ParagraphConstraints(width: w - 100.0));
  final ui.PictureRecorder rec = ui.PictureRecorder();
  final ui.Canvas c = ui.Canvas(rec);
  c.drawRect(ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), ui.Paint()..color = const ui.Color(0xFFFFFFFF));
  c.drawParagraph(para, const ui.Offset(50, 50));
  final ui.Image im = await rec.endRecording().toImage(w, h);
  final ByteData? bd = await im.toByteData(format: ui.ImageByteFormat.png);
  final Directory dir = Directory(p.join((await getApplicationDocumentsDirectory()).path, 'strip_pages'))..createSync(recursive: true);
  final File f = File(p.join(dir.path, '$name.png'));
  await f.writeAsBytes(bd!.buffer.asUint8List());
  return f;
}

void main() {
  final IntegrationTestWidgetsFlutterBinding binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('P1 page strip', (WidgetTester tester) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool('hasSeenOnboarding', true);
    final LocalStorageService seed = LocalStorageService();
    await seed.initialize();
    final File a = await pagePng('s1', 1);
    final File b = await pagePng('s2', 2);
    final File c = await pagePng('s3', 3);
    final DateTime now = DateTime.now();
    await seed.saveDocument(ScanDocument(
      id: 'strip_doc',
      title: 'Strip document',
      pageCount: 3,
      pagePaths: <String>[a.path, b.path, c.path],
      createdAt: now,
      updatedAt: now,
      ocrText: 'PAGE 1 PAGE 2 PAGE 3',
      thumbnailPath: a.path,
      watermarkLayers: const <WatermarkLayer>[
        WatermarkLayer(id: 'wm1', pageIndex: 0, text: 'FIRSTPAGEMARK', placement: SignaturePlacement(pctX: 0.5, pctY: 0.5), opacity: 0.8),
      ],
    ));

    Future<void> pumpFor(int ms) async {
      for (int i = 0; i < ms ~/ 100; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await app.main();
    await pumpFor(4000);
    final BuildContext ctx = tester.element(find.byType(Scaffold).first);
    final GoRouter router = GoRouter.of(ctx);
    final AppLocalizations l10n = AppLocalizations.of(ctx);
    final ScanProvider provider = Provider.of<ScanProvider>(ctx, listen: false);

    Future<void> go(String route) async {
      router.go('/');
      await pumpFor(600);
      router.push(route);
      await pumpFor(2500);
    }

    Size? pageSize() {
      final Iterable<PageEdgeOverlay> o = tester.widgetList<PageEdgeOverlay>(find.byType(PageEdgeOverlay));
      return o.isEmpty ? null : o.first.pageSize;
    }

    String sz(Size? s) => s == null ? 'none' : '${s.width.round()}x${s.height.round()}';
    Rect? rectOf(Finder f) {
      if (f.evaluate().isEmpty) return null;
      final RenderObject? ro = f.evaluate().first.renderObject;
      if (ro is! RenderBox || !ro.attached) return null;
      return ro.localToGlobal(Offset.zero) & ro.size;
    }

    String fmt(Rect? r) => r == null ? 'none' : 'x=${r.left.round()} w=${r.width.round()} y=${r.top.round()}..${r.bottom.round()} h=${r.height.round()}';

    ScanDocument doc() => provider.documents.value.firstWhere((ScanDocument d) => d.id == 'strip_doc');

    try {
      // 1. Document screen
      PageStrip.collapsed.value = false;
      await go('/scan/strip_doc');
      note('P-detail-shown', find.byKey(const ValueKey<String>('pageStrip')).evaluate().isNotEmpty ? 'PASS' : 'FAIL', 'strip present with 3 pages');
      final Size? withStrip = pageSize();
      note('P-detail-measure-open', 'INFO', 'strip ${fmt(rectOf(find.byKey(const ValueKey<String>('pageStrip'))))} | page ${sz(withStrip)}');
      await tester.tap(find.byKey(const ValueKey<String>('pageStripClose')));
      await pumpFor(800);
      final Size? collapsedSz = pageSize();
      note('P-detail-measure-collapsed', 'INFO', 'tab ${fmt(rectOf(find.byKey(const ValueKey<String>('pageStripOpen'))))} | page ${sz(collapsedSz)}');
      if (withStrip != null && collapsedSz != null) {
        note('P-detail-cost', 'INFO', 'page height lost to the open strip: ${(collapsedSz.height - withStrip.height).round()} dp (${((collapsedSz.height - withStrip.height) / collapsedSz.height * 100).toStringAsFixed(1)}%)');
      }
      await tester.tap(find.byKey(const ValueKey<String>('pageStripOpen')));
      await pumpFor(800);

      // 2. Tap thumbnail 3
      await tester.tap(find.byKey(const ValueKey<String>('stripPage2')), warnIfMissed: false);
      await pumpFor(1200);
      note('P-tap-jump', find.text(l10n.pageIndicator(3, 3)).evaluate().isNotEmpty ? 'PASS' : 'FAIL', 'label shows page 3 of 3');
      await tester.tap(find.byKey(const ValueKey<String>('stripPage0')), warnIfMissed: false);
      await pumpFor(1200);
      note('P-tap-back', find.text(l10n.pageIndicator(1, 3)).evaluate().isNotEmpty ? 'PASS' : 'FAIL', 'label shows page 1 of 3');

      // 3. Reorder: page 1 to the end, its watermark must follow
      final Offset from = tester.getCenter(find.byKey(const ValueKey<String>('stripPage0')));
      final TestGesture g = await tester.startGesture(from);
      await pumpFor(700);
      for (int i = 1; i <= 16; i++) {
        await g.moveTo(from + Offset(0, 17.0 * i));
        await tester.pump(const Duration(milliseconds: 40));
      }
      await g.up();
      await pumpFor(2500);
      final ScanDocument d = doc();
      final bool order = d.pagePaths.length == 3 && d.pagePaths[2] == a.path && d.pagePaths[0] == b.path;
      note('P-reorder-order', order ? 'PASS' : 'FAIL', 'paths now ${d.pagePaths.map(p.basename).join(',')}');
      final bool mark = d.watermarkLayers.isNotEmpty && d.watermarkLayers.first.pageIndex == 2;
      note('P-reorder-edits-follow', mark ? 'PASS' : 'FAIL', 'watermark pageIndex=${d.watermarkLayers.isEmpty ? 'none' : d.watermarkLayers.first.pageIndex}');
      note('P-reorder-view', find.text(l10n.pageIndicator(3, 3)).evaluate().isNotEmpty ? 'PASS' : 'FAIL', 'view follows the moved page to 3 of 3');

      // 4. Hidden while a tool is open
      final Finder tool = find.byKey(ValueKey<String>('trayTarget:${l10n.signatureTitle}'));
      if (tool.evaluate().isNotEmpty) {
        await tester.ensureVisible(tool);
        await tester.tap(tool, warnIfMissed: false);
        await pumpFor(1500);
        note('P-hidden-while-editing', find.byKey(const ValueKey<String>('pageStrip')).evaluate().isEmpty ? 'PASS' : 'FAIL', 'strip gone with a tool open');
      } else {
        note('P-hidden-while-editing', 'FAIL', 'tray item not found');
      }

      // 5. Full screen overlay
      PageStrip.collapsed.value = false;
      await go('/edit/strip_doc');
      note('P-full-shown', find.byKey(const ValueKey<String>('pageStrip')).evaluate().isNotEmpty ? 'PASS' : 'FAIL', 'strip present in Full screen');
      final Size? fOpen = pageSize();
      await tester.tap(find.byKey(const ValueKey<String>('pageStripClose')));
      await pumpFor(800);
      final Size? fClosed = pageSize();
      note('P-full-cost', fOpen == fClosed ? 'PASS' : 'FAIL', 'page open ${sz(fOpen)} vs collapsed ${sz(fClosed)} (overlay should not resize the page)');
      PageStrip.collapsed.value = false;
    } catch (e, st) {
      note('P-error', 'FAIL', '$e ${st.toString().split('\n').take(5).join(' / ')}');
    }
    note('P-done', 'INFO', 'finished');
  });
}
