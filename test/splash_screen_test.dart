import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swasthya_one/splash/splash_screen.dart';

void main() {
  late int finished;
  setUp(() => finished = 0);

  Future<void> pumpSplash(
    WidgetTester tester,
    List<StartupTask> tasks, {
    bool reduceMotion = false,
  }) => tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
        child: child!,
      ),
      home: SplashScreen(tasks: tasks, onFinished: () => finished++),
    ),
  );

  Future<void> run(WidgetTester tester, int milliseconds) async {
    for (var i = 0; i < milliseconds; i += 50) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  for (final reduceMotion in [false, true]) {
    testWidgets('stays for 5 seconds when loading is quick '
        '(reduce motion: $reduceMotion)', (tester) async {
      await pumpSplash(tester, [() async {}], reduceMotion: reduceMotion);
      await run(tester, 4900);
      expect(finished, 0);
      await run(tester, 300);
      expect(finished, 1);
    });
  }

  testWidgets('waits for loading that takes longer than 5 seconds', (
    tester,
  ) async {
    final slow = Completer<void>();
    await pumpSplash(tester, [() async {}, () => slow.future]);
    await run(tester, 8000);
    expect(finished, 0);
    slow.complete();
    await run(tester, 500);
    expect(finished, 1);
  });

  testWidgets('offers a retry when loading fails', (tester) async {
    var attempts = 0;
    await pumpSplash(tester, [
      () async {
        if (attempts++ == 0) throw StateError('disk');
      },
    ]);
    await run(tester, 200);
    expect(tester.takeException(), isStateError);
    expect(find.text('Try again'), findsOneWidget);
    await run(tester, 6000);
    expect(finished, 0);

    await tester.tap(find.text('Try again'));
    await run(tester, 5200);
    expect(attempts, 2);
    expect(finished, 1);
  });

  testWidgets('touching and dragging does not change the timing', (
    tester,
  ) async {
    await pumpSplash(tester, []);
    final gesture = await tester.startGesture(const Offset(100, 100));
    await run(tester, 500);
    await gesture.moveTo(const Offset(500, 400));
    await run(tester, 500);
    await gesture.up();
    for (var i = 0; i < 8; i++) {
      await tester.tapAt(Offset(50.0 + i * 40, 200));
      await run(tester, 100);
    }
    await run(tester, 3000);
    expect(finished, 0);
    await run(tester, 500);
    expect(finished, 1);
  });
}
