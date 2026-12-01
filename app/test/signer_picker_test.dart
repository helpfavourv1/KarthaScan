import 'dart:typed_data';
import 'package:flutter/foundation.dart' show VoidCallback;

import 'package:flutter_test/flutter_test.dart';
import 'package:katharscan/core/models/signature_placement.dart';
import 'package:katharscan/widgets/ink_board.dart';

SignatureInk ink(String id, int seed, {String label = 'Signer'}) => SignatureInk(
      id: id,
      bytes: Uint8List.fromList(List<int>.generate(300, (int i) => (i * seed) & 0xff)),
      label: label,
    );

void main() {
  test('copies of one signature are one entry in the list', () {
    final InkController c = InkController();
    c.inks['a'] = ink('a', 3, label: 'Signer 1');
    c.inks['b'] = ink('b', 7, label: 'Signer 2');
    c.activeInkId = 'a';
    c.placeOnPage(0);
    c.placeOnPage(0); // second copy of the same picture on the same page
    expect(c.inks.length, 3);
    expect(c.signerGroups().length, 2);
  });

  test('choosing a signer selects its placement on the current page', () {
    final InkController c = InkController();
    c.inks['a'] = ink('a', 3);
    c.inks['b'] = ink('b', 7);
    c.inkPlacements['b'] = {2: const SignaturePlacement(pctX: 0.5, pctY: 0.5)};
    c.selectSigner('b', pageIndex: 2);
    expect(c.activeInkId, 'b');
    expect(c.editInkId, 'b');
    c.selectSigner('a', pageIndex: 2); // not on this page
    expect(c.activeInkId, 'a');
    expect(c.editInkId, isNull);
  });

  test('choosing a signer picks the copy that sits on this page', () {
    final InkController c = InkController();
    c.inks['a'] = ink('a', 3);
    c.activeInkId = 'a';
    c.placeOnPage(0);
    c.placeOnPage(1);
    c.placeOnPage(1); // copy on page 1
    final String copy = c.activeInkId!;
    expect(copy, isNot('a'));
    c.selectSigner('a', pageIndex: 1);
    expect(c.editInkId, anyOf('a', copy));
    expect(c.inkPlacements[c.editInkId]!.containsKey(1), isTrue);
    expect(c.signerPlacementCount('a'), 3);
  });

  test('removing a signer removes its copies and Undo restores all', () {
    final InkController c = InkController();
    c.inks['a'] = ink('a', 3);
    c.inks['b'] = ink('b', 7);
    c.activeInkId = 'a';
    c.placeOnPage(0);
    c.placeOnPage(0);
    final VoidCallback restore = c.removeSigner('a');
    expect(c.inks.keys, ['b']);
    restore();
    expect(c.inks.length, 3);
    expect(c.signerPlacementCount('a'), 2);
  });
}
