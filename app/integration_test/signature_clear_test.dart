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

  testWidgets('SIG Clear this on the real screen', (WidgetTester tester) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool('hasSeenOnboarding', true);
    final LocalStorageService seed = LocalStorageService();
    await seed.initialize();
    final File a = await pagePng('g1', 1);
    final File b = await pagePng('g2', 2);
    final DateTime now = DateTime.now();
    // A small real PNG for the signature picture.
    final ui.PictureRecorder rec = ui.PictureRecorder();
    final ui.Canvas cv = ui.Canvas(rec);
    cv.drawRect(const ui.Rect.fromLTWH(0, 0, 200, 80), ui.Paint()..color = const ui.Color(0xFF000000));
    final ui.Image sigImg = await rec.endRecording().toImage(200, 80);
    final Uint8List sigBytes = (await sigImg.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
    await seed.saveDocument(ScanDocument(
      id: 'sigdoc',
      title: 'Sig doc',
      pageCount: 2,
      pagePaths: <String>[a.path, b.path],
      createdAt: now,
      updatedAt: now,
      ocrText: 'PAGE',
      thumbnailPath: a.path,
      signatureInks: <SignatureInk>[SignatureInk(id: 'inkA', bytes: sigBytes, label: 'Signer 1', aspect: 2.5)],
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
    ScanDocument doc() => provider.documents.value.firstWhere((ScanDocument x) => x.id == 'sigdoc');
    String layers() => doc().signatureLayers.map((SignatureLayer l) => '${l.inkId}@p${l.pageIndex}(${l.placement.pctY.toStringAsFixed(2)})').join(' ');
    int onPage0() => doc().signatureLayers.where((SignatureLayer l) => l.pageIndex == 0).length;

    try {
      router.push('/scan/sigdoc');
      await pumpFor(2500);
      final Finder sign = find.byKey(ValueKey<String>('trayTarget:${l10n.signatureTitle}'));
      for (int i = 0; i < 3; i++) {
        await tester.ensureVisible(sign);
        await tester.tap(sign, warnIfMissed: false);
        await pumpFor(1500);
      }
      note('G-placed-three', onPage0() == 3 ? 'PASS' : 'FAIL', 'signatures on page 1: ${onPage0()} | ${layers()}');

      Finder clearThis = find.text(l10n.clearThis);
      note('G-button-visible', clearThis.evaluate().isNotEmpty ? 'PASS' : 'FAIL', 'Clear this button on screen');
      await tester.tap(clearThis.first, warnIfMissed: false);
      await pumpFor(1500);
      note('G-clear-this-newest', onPage0() == 2 ? 'PASS' : 'FAIL', 'after Clear this on the newest: ${onPage0()} left | ${layers()}');

      // Select an OLDER signature by tapping it, then Clear this again.
      final Finder pic = find.byWidgetPredicate((Widget w) => w is Image && w.image is MemoryImage);
      note('G-pics', 'INFO', 'memory pictures on screen: ${pic.evaluate().length}');
      for (int k = 0; k < pic.evaluate().length; k++) {
        final Rect r = tester.getRect(pic.at(k));
        note('G-pic-$k', 'INFO', 'x=${r.left.round()} y=${r.top.round()} w=${r.width.round()} h=${r.height.round()}');
      }
      if (pic.evaluate().length >= 2) {
        await tester.tapAt(tester.getCenter(pic.at(0)));
        await pumpFor(1000);
        note('G-after-select', 'INFO', 'Clear this visible: ${find.text(l10n.clearThis).evaluate().isNotEmpty} | ${layers()}');
        if (find.text(l10n.clearThis).evaluate().isNotEmpty) {
          await tester.tap(find.text(l10n.clearThis).first, warnIfMissed: false);
          await pumpFor(1500);
          note('G-clear-this-older', onPage0() == 1 ? 'PASS' : 'FAIL', 'after selecting the first and Clear this: ${onPage0()} left | ${layers()}');
        }
      }
    } catch (e, st) {
      note('G-error', 'FAIL', '$e ${st.toString().split('\n').take(5).join(' / ')}');
    }
    note('G-done', 'INFO', 'finished');
  });
}
