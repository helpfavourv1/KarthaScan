import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katharscan/core/services/ad_touch_counter.dart';

void main() {
  test('touches on onboarding, paywall, backup, scan capture and debug logs do not count', () {
    for (final String p in <String>['/onboarding', '/paywall', '/migration', '/manual-crop', '/debug-logs']) {
      expect(AdTouchCounter.pathCounts(p), isFalse, reason: p);
    }
  });

  test('Home, Settings, Export, Convert, folders, documents and Full screen count', () {
    for (final String p in <String>['/', '/settings', '/export', '/convert', '/folder/1', '/scan/1', '/edit/1']) {
      expect(AdTouchCounter.pathCounts(p), isTrue, reason: p);
    }
  });

  testWidgets('a progress dialog that cannot be dismissed is tracked, a normal one is not', (tester) async {
    final BlockingDialogWatcher watcher = BlockingDialogWatcher();
    BlockingDialogWatcher.blocking = 0;
    await tester.pumpWidget(MaterialApp(
      navigatorObservers: <NavigatorObserver>[watcher],
      home: Builder(
        builder: (BuildContext c) => Scaffold(
          body: Column(children: <Widget>[
            TextButton(
              key: const ValueKey<String>('busy'),
              onPressed: () => showDialog<void>(context: c, barrierDismissible: false, builder: (_) => const Center(child: CircularProgressIndicator())),
              child: const Text('busy'),
            ),
            TextButton(
              key: const ValueKey<String>('normal'),
              onPressed: () => showDialog<void>(context: c, builder: (_) => const AlertDialog(content: Text('hi'))),
              child: const Text('normal'),
            ),
          ]),
        ),
      ),
    ));
    await tester.tap(find.byKey(const ValueKey<String>('normal')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(BlockingDialogWatcher.blocking, 0);
    Navigator.of(tester.element(find.byType(AlertDialog))).pop();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byKey(const ValueKey<String>('busy')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(BlockingDialogWatcher.blocking, 1);
    Navigator.of(tester.element(find.byType(CircularProgressIndicator))).pop();
    await tester.pump(const Duration(milliseconds: 400));
    expect(BlockingDialogWatcher.blocking, 0);
  });

  testWidgets('AdExempt wraps its child without changing it', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: AdExempt(child: Text('x')))));
    expect(find.text('x'), findsOneWidget);
  });
}
