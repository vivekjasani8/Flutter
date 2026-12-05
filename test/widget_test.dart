import 'package:bead_bloom/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('app loads the levels, opens level 1, and the hint speaks', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1170, 2532); // a 390x844 phone
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const BeadBloomApp());
    expect(find.text('Bead Bloom'), findsOneWidget); // while loading

    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump();
    expect(find.textContaining('Lv.1'), findsOneWidget);
    expect(find.text('Tap a bead to pick up its group.'), findsOneWidget);

    // Let the game finish loading, then ask for a hint.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump(const Duration(milliseconds: 16));
    await tester.tap(find.byTooltip('Hint'));
    await tester.pump();
    expect(
      find.text('Lift the pulsing beads, then tap storage.'),
      findsOneWidget,
      reason: 'the board starts full, so the hint points at storage',
    );

    // The message gives way to the status line again.
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('Tap a bead to pick up its group.'), findsOneWidget);
  });
}
