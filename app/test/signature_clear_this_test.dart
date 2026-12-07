// "Clear this" on a signature must take off only the selected signature,
// never the other signatures on the same page.
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:katharscan/core/models/signature_placement.dart';
import 'package:katharscan/l10n/app_localizations.dart';
import 'package:katharscan/widgets/ink_board.dart';
import 'package:katharscan/widgets/signature_editor_bar.dart';

SignatureInk ink(String id, int seed) => SignatureInk(
      id: id,
      bytes: Uint8List.fromList(List<int>.generate(300, (int i) => (i * seed) & 0xff)),
      label: 'Signer $id',
    );

void main() {
  testWidgets('Clear this removes only the selected signature on the page', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(411, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final InkController c = InkController();
    c.inks['a'] = ink('a', 3);
    c.inks['b'] = ink('b', 7);
    c.inks['c'] = ink('c', 11);
    for (final String id in <String>['a', 'b', 'c']) {
      c.inkPlacements[id] = <int, SignaturePlacement>{0: const SignaturePlacement(pctX: 0.5, pctY: 0.5), 1: const SignaturePlacement(pctX: 0.4, pctY: 0.4)};
    }
    c.setEditInk('b');
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: SignatureOverlayControls(controller: c, pageIndex: 0, pageCount: 2),
        ),
      ),
    ));
    await tester.pump();
    final AppLocalizations l10n = AppLocalizations.of(tester.element(find.byType(SignatureOverlayControls)));
    await tester.tap(find.text(l10n.clearThis));
    await tester.pump();
    expect(c.inkPlacements['b']!.containsKey(0), isFalse);
    expect(c.inkPlacements['a']!.containsKey(0), isTrue);
    expect(c.inkPlacements['c']!.containsKey(0), isTrue);
    expect(c.inkPlacements['b']!.containsKey(1), isTrue, reason: 'other pages untouched');
  });

  testWidgets('tapping an older signature selects it, tapping another switches', (WidgetTester tester) async {
    final Uint8List png = Uint8List.fromList(img.encodePng(img.Image(width: 40, height: 16)));
    final InkController c = InkController();
    c.inks['a'] = SignatureInk(id: 'a', bytes: png, label: 'A', aspect: 2.5);
    c.inks['b'] = SignatureInk(id: 'b', bytes: png, label: 'B', aspect: 2.5);
    c.inkPlacements['a'] = <int, SignaturePlacement>{0: const SignaturePlacement(pctX: 0.5, pctY: 0.3)};
    c.inkPlacements['b'] = <int, SignaturePlacement>{0: const SignaturePlacement(pctX: 0.5, pctY: 0.6)};
    c.setEditInk('b');
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 400,
          height: 600,
          child: InkOverlayPage(
            controller: c,
            pageIndex: 0,
            imgW: 400,
            imgH: 600,
            iw: 400,
            ih: 600,
            dx: 0,
            dy: 0,
            accent: Colors.blue,
          ),
        ),
      ),
    ));
    await tester.pump();
    final Finder pics = find.byType(Image);
    expect(pics, findsNWidgets(2));
    await tester.tapAt(tester.getCenter(pics.at(0)));
    await tester.pump(const Duration(milliseconds: 400));
    expect(c.editInkId, 'a', reason: 'tap on the first signature selects it');
    await tester.tapAt(tester.getCenter(pics.at(1)));
    await tester.pump(const Duration(milliseconds: 400));
    expect(c.editInkId, 'b');
    // finger-length tap
    final Offset at = tester.getCenter(pics.at(0));
    final TestGesture g = await tester.startGesture(at);
    await tester.pump(const Duration(milliseconds: 100));
    await g.up();
    await tester.pump(const Duration(milliseconds: 400));
    expect(c.editInkId, 'a', reason: 'a held 100 ms tap selects too');
  });
}
