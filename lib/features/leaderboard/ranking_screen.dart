import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../app/widgets/coin_pill.dart';
import '../../app/widgets/game_dialog.dart';
import '../../core/meta/meta_rules.dart';
import '../../core/theme/tokens.dart';
import '../../data/remote/leaderboard_repository.dart';

/// The leaderboards: Weekly and All Time. Score = levels completed. The top
/// 3 stand on a podium with their prizes; the player's own rank is pinned
/// at the bottom; tap anyone for their player card.
class RankingScreen extends ConsumerStatefulWidget {
  const RankingScreen({super.key});

  @override
  ConsumerState<RankingScreen> createState() => _RankingScreenState();
}

class _RankingScreenState extends ConsumerState<RankingScreen> {
  Board _board = Board.weekly;
  Future<LeaderboardPage>? _page;
  (Board, String)? _loadedFor;

  void _load(LeaderboardRepository repo, String uid, {bool force = false}) {
    if (!force && _loadedFor == (_board, uid)) return;
    _loadedFor = (_board, uid);
    // A weak connection can leave a request hanging: give up after a
    // while and offer Try again instead of spinning for ever.
    _page = repo
        .load(_board, uid: uid, now: ref.read(clockProvider)())
        .timeout(RankingScreenTimeout.value);
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(leaderboardRepoProvider);
    final uid = ref.watch(authUidProvider).value;
    final online = repo != null && uid != null;
    if (online) _load(repo, uid);

    final side = AppLayout.side(MediaQuery.sizeOf(context).width);
    return SafeArea(
      child: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(side, 10, side, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Ranking',
                    style: TextStyle(
                      color: context.colors.accent,
                      fontSize: AppText.title,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                CoinPill(coins: ref.watch(playerProvider).coins),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: side),
            child: SegmentedButton<Board>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: Board.weekly, label: Text('Weekly')),
                ButtonSegment(value: Board.allTime, label: Text('All Time')),
              ],
              selected: {_board},
              onSelectionChanged: (s) => setState(() => _board = s.first),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _board == Board.weekly
                ? 'Levels finished this week · top 50 win coins on Monday'
                : 'Levels finished, ever',
            style: TextStyle(
              color: context.colors.inkSoft,
              fontSize: AppText.label,
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: !online
                ? const _Message(
                    icon: Icons.cloud_off_rounded,
                    text:
                        'Connect to the internet to see the ranking. Your '
                        'finished levels count once you’re online.',
                  )
                : FutureBuilder<LeaderboardPage>(
                    future: _page,
                    builder: (context, snap) {
                      // While Try again runs, the spinner shows, not the
                      // last error.
                      final retrying =
                          snap.connectionState == ConnectionState.waiting;
                      if (snap.hasError && !retrying) {
                        return _Message(
                          icon: Icons.cloud_off_rounded,
                          text:
                              'Couldn’t load the ranking. Check your connection and try again.',
                          onRetry: () =>
                              setState(() => _load(repo, uid, force: true)),
                        );
                      }
                      final page = snap.data;
                      if (page == null) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      return RefreshIndicator(
                        onRefresh: () async {
                          setState(() => _load(repo, uid, force: true));
                          await _page;
                        },
                        child: _Board(
                          page: page,
                          uid: uid,
                          weekly: _board == Board.weekly,
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _Board extends StatelessWidget {
  const _Board({required this.page, required this.uid, required this.weekly});

  final LeaderboardPage page;
  final String uid;
  final bool weekly;

  void _card(BuildContext context, LeaderboardEntry e) => showDialog<void>(
    context: context,
    builder: (context) => GameDialog(
      title: e.name,
      actions: [
        PrimaryButton(label: 'Close', onPressed: () => Navigator.pop(context)),
      ],
      child: Column(
        children: [
          CircleAvatar(
            radius: 32,
            backgroundColor: context.colors.accentSoft,
            child: Icon(
              Icons.person_rounded,
              size: 36,
              color: context.colors.accent,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Rank #${e.rank} · ${e.score} ${e.score == 1 ? 'level' : 'levels'}',
            style: TextStyle(color: context.colors.ink, fontSize: AppText.body),
          ),
          if (weekly && weeklyPrize(e.rank) > 0) ...[
            const SizedBox(height: 6),
            Text(
              'On track for ${weeklyPrize(e.rank)} coins this week',
              style: TextStyle(color: context.colors.inkSoft),
            ),
          ],
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final top = page.top;
    final me = page.me;
    return Column(
      children: [
        Expanded(
          child: top.isEmpty
              ? ListView(
                  children: const [
                    SizedBox(height: 60),
                    _Message(
                      icon: Icons.emoji_events_outlined,
                      text: 'No one has finished a level yet. Be the first!',
                    ),
                  ],
                )
              : ListView(
                  padding: EdgeInsets.symmetric(
                    horizontal: AppLayout.side(
                      MediaQuery.sizeOf(context).width,
                    ),
                  ).copyWith(bottom: 12),
                  children: [
                    _Podium(
                      top: top.take(3).toList(),
                      weekly: weekly,
                      onTap: (e) => _card(context, e),
                    ),
                    for (final e in top.skip(3))
                      _Row(
                        entry: e,
                        isMe: e.uid == uid,
                        prize: weekly ? weeklyPrize(e.rank) : 0,
                        onTap: () => _card(context, e),
                      ),
                  ],
                ),
        ),
        // The player's own place, always visible.
        Container(
          key: const Key('my-rank'),
          margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
          child: me == null
              ? Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    'Finish a level to join the ranking.',
                    style: TextStyle(color: context.colors.inkSoft),
                  ),
                )
              : _Row(
                  entry: me,
                  isMe: true,
                  prize: weekly ? weeklyPrize(me.rank) : 0,
                  onTap: () => _card(context, me),
                ),
        ),
      ],
    );
  }
}

class _Podium extends StatelessWidget {
  const _Podium({required this.top, required this.weekly, required this.onTap});

  final List<LeaderboardEntry> top;
  final bool weekly;
  final void Function(LeaderboardEntry e) onTap;

  @override
  Widget build(BuildContext context) {
    // Second, first, third, left to right.
    final order = [1, 0, 2].where((i) => i < top.length).map((i) => top[i]);
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final e in order)
            Expanded(
              child: GestureDetector(
                onTap: () => onTap(e),
                child: Column(
                  children: [
                    Icon(
                      Icons.emoji_events_rounded,
                      color: switch (e.rank) {
                        1 => AppColors.gold,
                        2 => const Color(0xFFB8B8C8),
                        _ => const Color(0xFFC98F5A),
                      },
                      size: e.rank == 1 ? 40 : 32,
                    ),
                    Text(
                      e.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: context.colors.ink,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      '${e.score} levels',
                      style: TextStyle(
                        color: context.colors.inkSoft,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      height: switch (e.rank) {
                        1 => 84.0,
                        2 => 64.0,
                        _ => 50.0,
                      },
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      decoration: BoxDecoration(
                        color: e.rank == 1
                            ? AppColors.gold
                            : context.colors.accentSoft,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(AppRadius.card),
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${e.rank}',
                            style: TextStyle(
                              color: e.rank == 1
                                  ? AppColors.onGold
                                  : context.colors.ink,
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if (weekly)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const CoinIcon(size: 12),
                                const SizedBox(width: 2),
                                Text(
                                  '${weeklyPrize(e.rank)}',
                                  style: TextStyle(
                                    color: e.rank == 1
                                        ? AppColors.onGold
                                        : context.colors.ink,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.entry,
    required this.isMe,
    required this.prize,
    required this.onTap,
  });

  final LeaderboardEntry entry;
  final bool isMe;
  final int prize;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: isMe ? context.colors.accentSoft : context.colors.surface,
          borderRadius: BorderRadius.circular(AppRadius.card),
          border: Border.all(
            color: isMe ? context.colors.accent : context.colors.border,
            width: isMe ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 44,
              child: Text(
                '${entry.rank}',
                style: TextStyle(
                  color: context.colors.ink,
                  fontWeight: FontWeight.w800,
                  fontSize: AppText.body,
                ),
              ),
            ),
            Expanded(
              child: Text(
                isMe ? '${entry.name} (you)' : entry.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: context.colors.ink,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (prize > 0) ...[
              const CoinIcon(size: 14),
              const SizedBox(width: 3),
              Text(
                '$prize',
                style: TextStyle(color: context.colors.inkSoft, fontSize: 12),
              ),
              const SizedBox(width: 12),
            ],
            Text(
              '${entry.score}',
              style: TextStyle(
                color: context.colors.accent,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text, this.onRetry});

  final IconData icon;
  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 52, color: context.colors.inkSoft),
          const SizedBox(height: 10),
          Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: context.colors.inkSoft,
              fontSize: AppText.body,
            ),
          ),
          if (onRetry != null) ...[
            const SizedBox(height: 10),
            TextButton(onPressed: onRetry, child: const Text('Try again')),
          ],
        ],
      ),
    ),
  );
}

/// How long the ranking may take to load before the screen gives up.
abstract final class RankingScreenTimeout {
  static const value = Duration(seconds: 12);
}
