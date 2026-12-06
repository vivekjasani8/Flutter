import 'dart:async';

import 'package:bead_bloom/app/providers.dart';
import 'package:bead_bloom/data/local/key_value_store.dart';
import 'package:bead_bloom/data/remote/leaderboard_repository.dart';
import 'package:bead_bloom/features/leaderboard/ranking_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'engine/helpers.dart';

/// A connection that never answers.
class HangingBoards implements LeaderboardRepository {
  var calls = 0;

  @override
  Future<LeaderboardPage> load(
    Board board, {
    required String uid,
    required DateTime now,
  }) {
    calls++;
    return Completer<LeaderboardPage>().future;
  }
}

class FakeBoards implements LeaderboardRepository {
  final asked = <Board>[];

  @override
  Future<LeaderboardPage> load(
    Board board, {
    required String uid,
    required DateTime now,
  }) async {
    asked.add(board);
    final weekly = board == Board.weekly;
    return LeaderboardPage(
      week: weekly ? '2026-W49' : null,
      top: [
        for (var i = 1; i <= 12; i++)
          LeaderboardEntry(
            uid: 'u$i',
            name: weekly ? 'Weekly $i' : 'Ever $i',
            score: 30 - i,
            rank: i,
          ),
      ],
      me: const LeaderboardEntry(uid: 'me', name: 'Vivek', score: 3, rank: 505),
    );
  }
}

Future<void> pumpRanking(
  WidgetTester tester, {
  LeaderboardRepository? repo,
  String? uid = 'me',
}) async {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        storeProvider.overrideWithValue(MemoryStore()),
        levelsProvider.overrideWithValue(sampleLevels()),
        leaderboardRepoProvider.overrideWithValue(repo),
        authUidProvider.overrideWith((ref) => Stream.value(uid)),
      ],
      child: const MaterialApp(home: Scaffold(body: RankingScreen())),
    ),
  );
  await tester.pump();
  await tester.pump();
}

void main() {
  testWidgets('weekly podium, prizes, and my pinned rank', (tester) async {
    final repo = FakeBoards();
    await pumpRanking(tester, repo: repo);
    expect(find.text('Weekly 1'), findsOneWidget);
    expect(find.text('Weekly 2'), findsOneWidget);
    expect(find.text('2000'), findsOneWidget, reason: 'first place prize');
    expect(
      find.descendant(
        of: find.byKey(const Key('my-rank')),
        matching: find.text('505'),
      ),
      findsOneWidget,
    );
    expect(find.text('Vivek (you)'), findsOneWidget);

    await tester.tap(find.text('All Time'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Ever 1'), findsOneWidget);
    expect(find.text('2000'), findsNothing, reason: 'no prizes all-time');
    expect(repo.asked, [Board.weekly, Board.allTime]);

    await tester.tap(find.text('Ever 2'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Rank #2'), findsOneWidget);
  });

  testWidgets('offline: says to connect', (tester) async {
    await pumpRanking(tester, repo: null);
    expect(find.textContaining('Connect to the internet'), findsOneWidget);
  });

  testWidgets('a request that never answers gives up and offers a retry', (
    tester,
  ) async {
    final repo = HangingBoards();
    await pumpRanking(tester, repo: repo);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.pump(RankingScreenTimeout.value);
    await tester.pump();
    expect(find.textContaining('Couldn’t load the ranking'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await tester.pump();
    expect(repo.calls, 2);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.pump(RankingScreenTimeout.value); // let the timer end
  });
}
