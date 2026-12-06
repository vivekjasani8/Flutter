import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/meta/meta_rules.dart';

enum Board { weekly, allTime }

class LeaderboardEntry {
  const LeaderboardEntry({
    required this.uid,
    required this.name,
    required this.score,
    required this.rank,
  });

  final String uid;
  final String name;

  /// Levels completed (this week, or ever).
  final int score;
  final int rank;
}

class LeaderboardPage {
  const LeaderboardPage({required this.top, this.me, this.week});

  /// The top 50, best first.
  final List<LeaderboardEntry> top;

  /// The player's own entry, or null before they finish a level.
  final LeaderboardEntry? me;

  /// The weekly board's ISO week, e.g. "2026-W49".
  final String? week;
}

abstract class LeaderboardRepository {
  Future<LeaderboardPage> load(
    Board board, {
    required String uid,
    required DateTime now,
  });
}

/// Leaderboards in Firestore, written by the completeLevel function:
/// `leaderboards/weekly_{yyyy-Www}/entries/{uid}` and
/// `leaderboards/allTime/entries/{uid}`, each `{name, score, updatedAt}`.
///
/// Cheap on reads (docs/PLAN.md): the top 50 is one query, the player's own
/// rank is a count() of better scores, and pages are cached for a minute.
class FirestoreLeaderboardRepository implements LeaderboardRepository {
  FirestoreLeaderboardRepository(this._db);

  static const size = 50;
  static const cacheFor = Duration(seconds: 60);

  final FirebaseFirestore _db;
  final _cache = <String, (DateTime, LeaderboardPage)>{};

  @override
  Future<LeaderboardPage> load(
    Board board, {
    required String uid,
    required DateTime now,
  }) async {
    final week = board == Board.weekly ? isoWeekId(now) : null;
    final id = week == null ? 'allTime' : 'weekly_$week';
    final cached = _cache[id];
    if (cached != null && DateTime.now().difference(cached.$1) < cacheFor) {
      return cached.$2;
    }

    final entries = _db.collection('leaderboards/$id/entries');
    final top = await entries
        .orderBy('score', descending: true)
        .orderBy('updatedAt')
        .limit(size)
        .get();
    final list = [
      for (final (i, d) in top.docs.indexed)
        LeaderboardEntry(
          uid: d.id,
          name: (d.data()['name'] as String?) ?? 'Player',
          score: (d.data()['score'] as num?)?.toInt() ?? 0,
          rank: i + 1,
        ),
    ];

    LeaderboardEntry? me;
    for (final e in list) {
      if (e.uid == uid) me = e;
    }
    if (me == null) {
      final mine = await entries.doc(uid).get();
      final score = (mine.data()?['score'] as num?)?.toInt();
      if (score != null) {
        final better = await entries
            .where('score', isGreaterThan: score)
            .count()
            .get();
        me = LeaderboardEntry(
          uid: uid,
          name: (mine.data()?['name'] as String?) ?? 'You',
          score: score,
          rank: (better.count ?? 0) + 1,
        );
      }
    }

    final page = LeaderboardPage(top: list, me: me, week: week);
    _cache[id] = (DateTime.now(), page);
    return page;
  }
}
