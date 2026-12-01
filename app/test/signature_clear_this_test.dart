// "Clear this" on a signature must take off only the selected signature,
// never the other signatures on the same page.
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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
        body: ScaffoldMessenger(
          child: Align(
            alignment: Alignment.bottomCenter,
            child: SignatureOverlayControls(controller: c, pageIndex: 0, pageCount: 2),
          ),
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
}
