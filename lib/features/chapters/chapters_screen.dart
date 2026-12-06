import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../app/widgets/game_dialog.dart';
import '../../app/widgets/level_thumbnail.dart';
import '../../core/meta/meta_rules.dart';
import '../../core/theme/tokens.dart';
import '../daily_challenge/daily_screen.dart' show RewardDialog;

/// Chapters of 10 levels, each with a theme: art, progress, and a gift (2
/// of each tool and 200 coins) for finishing one.
class ChaptersScreen extends ConsumerWidget {
  const ChaptersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final player = ref.watch(playerProvider);
    final progress = ref.watch(progressProvider);
    final chapters = ref.watch(chaptersProvider);

    Future<void> claim(Chapter c) async {
      final reward = ref.read(playerProvider.notifier).claimChapterGift(c);
      if (reward == null) return;
      await showDialog<void>(
        context: context,
        builder: (_) =>
            RewardDialog(title: 'Chapter ${c.number} gift', reward: reward),
      );
    }

    return Scaffold(
      backgroundColor: context.colors.background,
      appBar: AppBar(
        backgroundColor: context.colors.background,
        title: Text(
          'Chapters',
          style: TextStyle(
            color: context.colors.accent,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      body: GridView.count(
        crossAxisCount: 2,
        padding: EdgeInsets.symmetric(
          horizontal: AppLayout.side(MediaQuery.sizeOf(context).width),
          vertical: 16,
        ),
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 0.72,
        children: [
          for (final c in chapters)
            _ChapterCard(
              chapter: c,
              done: c.done(player),
              unlocked: progress.isUnlocked(c.first),
              giftReady: c.giftClaimable(player),
              giftClaimed: player.chapterGifts.contains(c.number),
              onClaim: () => claim(c),
            ),
          const _ComingSoonCard(),
        ],
      ),
    );
  }
}

class _ChapterCard extends StatelessWidget {
  const _ChapterCard({
    required this.chapter,
    required this.done,
    required this.unlocked,
    required this.giftReady,
    required this.giftClaimed,
    required this.onClaim,
  });

  final Chapter chapter;
  final int done;
  final bool unlocked;
  final bool giftReady;
  final bool giftClaimed;
  final VoidCallback onClaim;

  @override
  Widget build(BuildContext context) {
    final total = chapter.levels.length;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: context.colors.border),
        boxShadow: context.colors.cardShadow,
      ),
      child: Column(
        children: [
          Text(
            'Chapter ${chapter.number}',
            style: TextStyle(
              color: context.colors.ink,
              fontWeight: FontWeight.w800,
              fontSize: AppText.body,
            ),
          ),
          Text(
            chapter.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: context.colors.inkSoft,
              fontSize: AppText.label,
            ),
          ),
          const SizedBox(height: 6),
          // The chapter's last picture is its cover. It shrinks to fit when
          // the Claim button needs the room.
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) => Center(
                child: LevelThumbnail(
                  level: chapter.levels.last,
                  // 96 on phones; bigger on a tablet's wider cards.
                  size: box.maxHeight
                      .clamp(0, math.max(96, box.maxWidth * 0.56))
                      .toDouble(),
                  dimmed: !unlocked,
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: done / total,
              minHeight: 8,
              backgroundColor: context.colors.surfaceAlt,
              color: context.colors.primary,
            ),
          ),
          const SizedBox(height: 4),
          Text('$done/$total', style: TextStyle(color: context.colors.inkSoft)),
          const SizedBox(height: 6),
          if (giftReady)
            PrimaryButton(
              key: Key('claim-chapter-${chapter.number}'),
              label: 'Claim gift',
              color: AppColors.gold,
              edge: AppColors.goldEdge,
              foreground: AppColors.onGold,
              onPressed: onClaim,
            )
          else
            Text(
              giftClaimed
                  ? 'Gift claimed'
                  : unlocked
                  ? 'Gift: finish all $total'
                  : 'Locked',
              style: TextStyle(
                color: context.colors.inkSoft,
                fontSize: AppText.label,
              ),
            ),
        ],
      ),
    );
  }
}

class _ComingSoonCard extends StatelessWidget {
  const _ComingSoonCard();

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: context.colors.surface.withValues(alpha: 0.6),
      borderRadius: BorderRadius.circular(AppRadius.card),
      border: Border.all(color: context.colors.border, width: 1.5),
    ),
    alignment: Alignment.center,
    padding: const EdgeInsets.all(12),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.lock_clock_rounded, size: 40, color: context.colors.inkSoft),
        const SizedBox(height: 8),
        Text(
          'More chapters\ncoming soon',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: context.colors.inkSoft,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );
}
