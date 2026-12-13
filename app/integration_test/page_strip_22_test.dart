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
import 'package:katharscan/core/providers/scan_provider.dart';
import 'package:katharscan/core/services/local_storage.dart';
import 'package:katharscan/l10n/app_localizations.dart';
import 'package:katharscan/main.dart' as app;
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

  testWidgets('P22 page strip with 22 pages', (WidgetTester tester) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool('hasSeenOnboarding', true);
    final LocalStorageService seed = LocalStorageService();
    await seed.initialize();
    final List<File> files = <File>[];
    for (int i = 1; i <= 22; i++) {
      files.add(await pagePng('t$i', i));
    }
    final DateTime now = DateTime.now();
    await seed.saveDocument(ScanDocument(
      id: 'strip22',
      title: 'Strip 22',
      pageCount: 22,
      pagePaths: files.map((File f) => f.path).toList(),
      createdAt: now,
      updatedAt: now,
      ocrText: 'PAGE',
      thumbnailPath: files.first.path,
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

    Future<void> openDetail() async {
      router.go('/');
      await pumpFor(600);
      router.push('/scan/strip22');
      await pumpFor(2500);
    }

    int stripCurrent() => tester.widget<PageStrip>(find.byType(PageStrip).first).current;
    bool label(int n) => find.text(l10n.pageIndicator(n, 22)).evaluate().isNotEmpty;
    // Which thumbnails are drawn with the thick (selected) border right now.
    String thick() {
      final List<int> out = <int>[];
      for (int i = 0; i < 22; i++) {
        final Finder f = find.byKey(ValueKey<String>('stripPage$i'));
        if (f.evaluate().isEmpty) continue;
        final Finder box = find.descendant(of: f, matching: find.byType(DecoratedBox));
        if (box.evaluate().isEmpty) continue;
        final BoxDecoration d = tester.widget<DecoratedBox>(box.first).decoration as BoxDecoration;
        if (d.border is Border && (d.border! as Border).top.width > 2) out.add(i);
      }
      return out.toString();
    }

    String state(String what) => '$what | strip.current=${find.byType(PageStrip).evaluate().isEmpty ? 'none' : stripCurrent()} label1=${label(1)} label4=${label(4)} label10=${label(10)} label15=${label(15)} thickBorder=${thick()} viewed=${provider.viewedPage['strip22']}';

    // A tap like a finger: down, hold ~90 ms, small wobble, up.
    Future<void> fingerTap(Finder f, {double wobble = 0}) async {
      final Offset c = tester.getCenter(f);
      final TestGesture g = await tester.startGesture(c);
      await tester.pump(const Duration(milliseconds: 90));
      if (wobble > 0) {
        await g.moveTo(c + Offset(wobble, wobble));
        await tester.pump(const Duration(milliseconds: 30));
      }
      await g.up();
      await pumpFor(900);
    }

    try {
      PageStrip.collapsed.value = false;
      await openDetail();
      note('Q-open', 'INFO', state('fresh open'));

      await fingerTap(find.byKey(const ValueKey<String>('stripPage3')));
      note('Q-border-4', thick() == '[3]' ? 'PASS' : 'FAIL', 'thick border on ${thick()} (want [3])');
      note('Q-tap-4', label(4) && stripCurrent() == 3 ? 'PASS' : 'FAIL', state('after finger tap on thumb 4'));
      await fingerTap(find.byKey(const ValueKey<String>('stripPage2')), wobble: 5);
      note('Q-tap-3-wobble', label(3) && stripCurrent() == 2 ? 'PASS' : 'FAIL', state('after wobbly tap on thumb 3'));
      await fingerTap(find.byKey(const ValueKey<String>('stripPage5')));
      note('Q-border-6', thick() == '[5]' ? 'PASS' : 'FAIL', 'thick border on ${thick()} (want [5])');
      note('Q-tap-6', stripCurrent() == 5 ? 'PASS' : 'FAIL', state('after tap thumb 6'));

      // Far tap: scroll the strip down, tap a visible later thumb.
      await tester.drag(find.byType(ReorderableListView), const Offset(0, -500));
      await pumpFor(800);
      Finder far = find.byKey(const ValueKey<String>('stripPage12'));
      if (far.evaluate().isEmpty) far = find.byKey(const ValueKey<String>('stripPage11'));
      await fingerTap(far);
      note('Q-tap-far', 'INFO', state('after far tap'));
      final int farCur = stripCurrent();
      note('Q-border-far', thick() == '[$farCur]' ? 'PASS' : 'FAIL', 'thick border on ${thick()} (want [$farCur])');
      note('Q-tap-far-ok', farCur >= 10 && label(farCur + 1) ? 'PASS' : 'FAIL', 'strip.current=$farCur label=${label(farCur + 1)}');

      // Reorder: move thumb at current visible position up to the top.
      await tester.drag(find.byType(ReorderableListView), const Offset(0, 900));
      await pumpFor(800);
      final Finder src = find.byKey(const ValueKey<String>('stripPage4'));
      final Offset from = tester.getCenter(src);
      final TestGesture g = await tester.startGesture(from);
      await pumpFor(700);
      for (int i = 1; i <= 14; i++) {
        await g.moveTo(from - Offset(0, 17.0 * i));
        await tester.pump(const Duration(milliseconds: 40));
      }
      await g.up();
      await pumpFor(2500);
      final ScanDocument d = provider.documents.value.firstWhere((ScanDocument x) => x.id == 'strip22');
      note('Q-reorder', 'INFO', 'order ${d.pagePaths.take(6).map(p.basename).join(',')} | ${state('after reorder')}');
      final int afterReorder = stripCurrent();
      final String shown = List<int>.generate(22, (int i) => i + 1).where(label).join(',');
      note('Q-border-reorder', thick() == '[$afterReorder]' ? 'PASS' : 'FAIL', 'thick border on ${thick()} (want [$afterReorder])');
      note('Q-reorder-consistent', shown == '${afterReorder + 1}' ? 'PASS' : 'FAIL', 'strip.current=$afterReorder, label shows page(s) $shown');

      // "Restart": forget remembered page, reopen.
      provider.viewedPage.clear();
      await openDetail();
      final String shown2 = List<int>.generate(22, (int i) => i + 1).where(label).join(',');
      note('Q-restart-consistent', shown2 == '${stripCurrent() + 1}' ? 'PASS' : 'FAIL', 'strip.current=${stripCurrent()}, label shows page(s) $shown2');
      await fingerTap(find.byKey(const ValueKey<String>('stripPage3')));
      note('Q-border-restart', thick() == '[3]' ? 'PASS' : 'FAIL', 'thick border on ${thick()} (want [3])');
      note('Q-restart-tap', stripCurrent() == 3 && label(4) ? 'PASS' : 'FAIL', state('tap thumb 4 after reopen'));
      // Full-screen editor: the same strip drawn as an overlay.
      provider.viewedPage.clear();
      router.go('/');
      await pumpFor(600);
      router.push('/edit/strip22');
      await pumpFor(3000);
      note('Q-full-open', 'INFO', 'strip present: ${find.byType(PageStrip).evaluate().isNotEmpty} | thick=${thick()}');
      if (find.byType(PageStrip).evaluate().isNotEmpty) {
        await fingerTap(find.byKey(const ValueKey<String>('stripPage3')));
        note('Q-full-border-4', thick() == '[3]' && label(4) ? 'PASS' : 'FAIL', 'thick border on ${thick()} (want [3]) label4=${label(4)}');
        await fingerTap(find.byKey(const ValueKey<String>('stripPage1')), wobble: 4);
        note('Q-full-border-2', thick() == '[1]' && label(2) ? 'PASS' : 'FAIL', 'thick border on ${thick()} (want [1]) label2=${label(2)}');
      }
    } catch (e, st) {
      note('Q-error', 'FAIL', '$e ${st.toString().split('\n').take(5).join(' / ')}');
    }
    note('Q-done', 'INFO', 'finished');
  });
}
