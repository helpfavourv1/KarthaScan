import 'dart:ui' as ui;
import 'dart:typed_data';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:katharscan/core/models/page_transform.dart';
import 'package:katharscan/l10n/app_localizations.dart';
import 'package:katharscan/widgets/page_strip.dart';

void main() {
  late List<String> paths;
  setUp(() async {
    final Directory dir = await Directory.systemTemp.createTemp('strip');
    paths = <String>[];
    for (int i = 0; i < 5; i++) {
      final File f = File('${dir.path}/p$i.png')..writeAsBytesSync(img.encodePng(img.Image(width: 60, height: 80)));
      paths.add(f.path);
    }
    PageStrip.collapsed.value = false;
  });

  Widget host({required int current, required void Function(int) onSelect, required void Function(int, int) onReorder, TextDirection dir = TextDirection.ltr}) => MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Directionality(
          textDirection: dir,
          child: Scaffold(
            body: SizedBox(
              height: 500,
              child: Row(children: <Widget>[
                PageStrip(pagePaths: paths, transforms: const <int, PageTransform>{}, current: current, onSelect: onSelect, onReorder: onReorder),
                const Expanded(child: SizedBox()),
              ]),
            ),
          ),
        ),
      );

  test('shows from 3 pages and never while editing', () {
    expect(PageStrip.shouldShow(pageCount: 2, editing: false), isFalse);
    expect(PageStrip.shouldShow(pageCount: 3, editing: false), isTrue);
    expect(PageStrip.shouldShow(pageCount: 9, editing: true), isFalse);
  });

  double borderOf(WidgetTester t, int i) {
    final Finder box = find.descendant(of: find.byKey(ValueKey<String>('stripPage$i')), matching: find.byType(DecoratedBox)).first;
    final BoxDecoration d = t.widget<DecoratedBox>(box).decoration as BoxDecoration;
    return (d.border! as Border).top.width;
  }

  testWidgets('the drawn border follows the tapped thumbnail (thick on exactly one)', (WidgetTester t) async {
    int current = 0;
    late StateSetter setHost;
    await t.pumpWidget(StatefulBuilder(builder: (BuildContext c, StateSetter ss) {
      setHost = ss;
      return host(current: current, onSelect: (int i) => ss(() => current = i), onReorder: (int a, int b) {});
    }));
    await t.pump(const Duration(milliseconds: 300));
    expect(borderOf(t, 0), 2.5);
    expect(borderOf(t, 2), 1);
    for (final int target in <int>[2, 1, 3, 0]) {
      final Offset c = t.getCenter(find.byKey(ValueKey<String>('stripPage$target')));
      final TestGesture g = await t.startGesture(c);
      await t.pump(const Duration(milliseconds: 100));
      await g.up();
      await t.pump(const Duration(milliseconds: 400));
      expect(current, target);
      for (int i = 0; i < 4; i++) {
        expect(borderOf(t, i), i == target ? 2.5 : 1, reason: 'after tapping $target, thumb $i');
      }
    }
    setHost(() {});
  });

  testWidgets('the border is really painted over the thumbnail (pixel check)', (WidgetTester t) async {
    final GlobalKey shot = GlobalKey();
    await t.pumpWidget(RepaintBoundary(key: shot, child: host(current: 1, onSelect: (int i) {}, onReorder: (int a, int b) {})));
    await t.pump(const Duration(milliseconds: 300));
    final Rect cur = t.getRect(find.byKey(const ValueKey<String>('stripPage1')));
    final Rect other = t.getRect(find.byKey(const ValueKey<String>('stripPage2')));
    final Color primary = Theme.of(t.element(find.byType(PageStrip))).colorScheme.primary;
    await t.runAsync(() async {
      final RenderRepaintBoundary b = shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final ui.Image im = await b.toImage();
      final ByteData bd = (await im.toByteData())!;
      Color at(double x, double y) {
        final int o = ((y.round() * im.width) + x.round()) * 4;
        return Color.fromARGB(bd.getUint8(o + 3), bd.getUint8(o), bd.getUint8(o + 1), bd.getUint8(o + 2));
      }
      // Scan across the left edge of the border box (padding is 4) for a primary-coloured pixel.
      bool hasPrimary(Rect r) {
        for (double x = r.left + 3; x <= r.left + 9; x++) {
          final Color c = at(x, r.center.dy);
          if ((c.r * 255 - primary.r * 255).abs() < 30 && (c.g * 255 - primary.g * 255).abs() < 30 && (c.b * 255 - primary.b * 255).abs() < 30) return true;
        }
        return false;
      }
      expect(hasPrimary(cur), isTrue, reason: 'current thumbnail shows the primary-colour border');
      expect(hasPrimary(other), isFalse, reason: 'other thumbnails do not');
    });
  });

  testWidgets('tap selects that page', (WidgetTester t) async {
    int? picked;
    await t.pumpWidget(host(current: 0, onSelect: (int i) => picked = i, onReorder: (int a, int b) {}));
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(find.byKey(const ValueKey<String>('stripPage2')));
    expect(picked, 2);
  });

  testWidgets('a finger-length tap (held ~100 ms) selects, a scroll or long hold does not', (WidgetTester t) async {
    int? picked;
    int count = 0;
    await t.pumpWidget(host(current: 0, onSelect: (int i) { picked = i; count++; }, onReorder: (int a, int b) {}));
    await t.pump(const Duration(milliseconds: 300));
    final Offset c = t.getCenter(find.byKey(const ValueKey<String>('stripPage3')));
    TestGesture g = await t.startGesture(c);
    await t.pump(const Duration(milliseconds: 100));
    await g.moveTo(c + const Offset(3, 3));
    await t.pump(const Duration(milliseconds: 20));
    await g.up();
    await t.pump(const Duration(milliseconds: 600));
    expect(picked, 3);
    expect(count, 1);

    // Moved well past the slop: a scroll, not a tap.
    g = await t.startGesture(c);
    await t.pump(const Duration(milliseconds: 50));
    await g.moveTo(c + const Offset(0, 40));
    await g.up();
    await t.pump(const Duration(milliseconds: 600));
    expect(count, 1);

    // Held long (drag-to-reorder territory), released in place: not a tap.
    g = await t.startGesture(c);
    await t.pump(const Duration(milliseconds: 900));
    await g.up();
    await t.pump(const Duration(milliseconds: 600));
    expect(count, 1);
  });

  testWidgets('press, hold and drag reorders with the final index', (WidgetTester t) async {
    int? from;
    int? to;
    await t.pumpWidget(host(current: 0, onSelect: (int i) {}, onReorder: (int a, int b) { from = a; to = b; }));
    await t.pump(const Duration(milliseconds: 300));
    final Offset start = t.getCenter(find.byKey(const ValueKey<String>('stripPage0')));
    final TestGesture g = await t.startGesture(start);
    await t.pump(const Duration(milliseconds: 700));
    for (int i = 1; i <= 10; i++) {
      await g.moveTo(start + Offset(0, 17.0 * i));
      await t.pump(const Duration(milliseconds: 30));
    }
    await g.up();
    await t.pumpAndSettle();
    expect(from, 0);
    expect(to, greaterThanOrEqualTo(1), reason: 'dragged down past the next page');
    expect(to, lessThan(paths.length));
  });

  testWidgets('a plain tap on the handle collapses and reopens it', (WidgetTester t) async {
    await t.pumpWidget(host(current: 0, onSelect: (int i) {}, onReorder: (int a, int b) {}));
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(find.byKey(const ValueKey<String>('pageStripClose')));
    await t.pump();
    expect(find.byKey(const ValueKey<String>('pageStrip')), findsNothing);
    expect(find.byKey(const ValueKey<String>('pageStripOpen')), findsOneWidget);
    await t.tap(find.byKey(const ValueKey<String>('pageStripOpen')));
    await t.pump();
    expect(find.byKey(const ValueKey<String>('pageStrip')), findsOneWidget);
  });

  testWidgets('strip sits on the right in a right-to-left layout', (WidgetTester t) async {
    await t.pumpWidget(host(current: 0, onSelect: (int i) {}, onReorder: (int a, int b) {}, dir: TextDirection.rtl));
    await t.pump(const Duration(milliseconds: 300));
    expect(t.getTopLeft(find.byKey(const ValueKey<String>('pageStrip'))).dx, greaterThan(100));
  });
}
