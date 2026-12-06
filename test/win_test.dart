import 'package:bead_bloom/app/providers.dart';
import 'package:bead_bloom/app/widgets/coin_pill.dart';
import 'package:bead_bloom/features/play/confetti.dart';
import 'package:bead_bloom/features/play/play_screen.dart';
import 'package:bead_bloom/game/bead_game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Level complete: the coin pill counts up to the new total', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: LevelCompleteDialog(
          levelName: 'Rocket',
          outcome: LevelOutcome(taps: 100, par: 119, toolsUsed: 0),
          reward: LevelReward(
            coins: 70,
            stars: 3,
            firstClear: true,
            newBest: true,
          ),
          coins: 630,
          hasNext: true,
        ),
      ),
    );
    int shown() => tester.widget<CoinPill>(find.byType(CoinPill)).coins;
    expect(shown(), 560, reason: 'starts from the old balance');
    await tester.pump(const Duration(milliseconds: 300));
    expect(shown(), allOf(greaterThan(560), lessThan(630)));
    await tester.pump(const Duration(seconds: 1));
    expect(shown(), 630);
    expect(find.text('+70'), findsOneWidget);
  });

  testWidgets('confetti plays once and lets taps through', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Stack(
          fit: StackFit.expand,
          children: [
            Center(
              child: ElevatedButton(
                onPressed: () => taps++,
                child: const Text('Next level'),
              ),
            ),
            const ConfettiBurst(colors: [Colors.pink, Colors.amber]),
          ],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.text('Next level'));
    expect(taps, 1);
    await tester.pump(ConfettiBurst.duration);
    // A few more frames for the button's ink splash to finish too.
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(tester.hasRunningAnimations, isFalse, reason: 'it plays once');
  });
}
