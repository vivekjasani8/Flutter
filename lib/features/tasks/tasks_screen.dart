import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../app/widgets/coin_pill.dart';
import '../../core/meta/meta_rules.dart';
import '../../core/theme/tokens.dart';
import '../daily_challenge/daily_screen.dart' show RewardDialog;

/// Daily Tasks: points for everyday actions, and chests at 30, 60 and 100
/// points. Everything resets at midnight.
class TasksScreen extends ConsumerWidget {
  const TasksScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final player = ref.watch(playerProvider);
    final now = ref.watch(clockProvider)();
    final today = player.tasks.on(dayKey(now));
    final points = taskPoints(today);
    final ready = claimableTaskChests(today);

    Future<void> open(int chest) async {
      final reward = ref.read(playerProvider.notifier).claimTaskChest(chest);
      if (reward == null) return;
      await showDialog<void>(
        context: context,
        builder: (_) =>
            RewardDialog(title: '$chest-point chest', reward: reward),
      );
    }

    final side = AppLayout.side(MediaQuery.sizeOf(context).width);
    return SafeArea(
      child: ListView(
        padding: EdgeInsets.fromLTRB(side, 10, side, 16),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Daily Tasks',
                  style: TextStyle(
                    color: context.colors.accent,
                    fontSize: AppText.title,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              CoinPill(coins: player.coins),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Earn points, open chests. Resets at midnight.',
            style: TextStyle(color: context.colors.inkSoft),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
            decoration: BoxDecoration(
              color: context.colors.surface,
              borderRadius: BorderRadius.circular(AppRadius.card),
              border: Border.all(color: context.colors.border),
              boxShadow: context.colors.cardShadow,
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Text(
                      '$points',
                      key: const Key('task-points'),
                      style: TextStyle(
                        color: context.colors.accent,
                        fontSize: AppText.title,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      ' points today',
                      style: TextStyle(color: context.colors.ink),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: (points / taskChestPoints.last).clamp(0.0, 1.0),
                    minHeight: 10,
                    backgroundColor: context.colors.surfaceAlt,
                    color: context.colors.primary,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    for (final chest in taskChestPoints)
                      _Chest(
                        points: chest,
                        coins: taskChestReward(chest).coins,
                        ready: ready.contains(chest),
                        opened: today.chests.contains(chest),
                        onOpen: () => open(chest),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          for (final task in dailyTasks)
            _TaskRow(
              title: task.title,
              points: task.points,
              progress: task.progress(today).clamp(0, task.target),
              target: task.target,
              done: task.done(today),
            ),
        ],
      ),
    );
  }
}

class _Chest extends StatelessWidget {
  const _Chest({
    required this.points,
    required this.coins,
    required this.ready,
    required this.opened,
    required this.onOpen,
  });

  final int points;
  final int coins;
  final bool ready;
  final bool opened;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: ready,
      label:
          '$points-point chest${ready
              ? ', ready'
              : opened
              ? ', opened'
              : ''}',
      excludeSemantics: true,
      child: GestureDetector(
        key: Key('task-chest-$points'),
        onTap: ready ? onOpen : null,
        child: Column(
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: ready
                    ? AppColors.gold
                    : opened
                    ? context.colors.primary.withValues(alpha: 0.2)
                    : context.colors.surfaceAlt,
                shape: BoxShape.circle,
                border: Border.all(
                  color: ready ? AppColors.goldEdge : context.colors.border,
                  width: 2,
                ),
              ),
              child: Icon(
                opened ? Icons.check_rounded : Icons.card_giftcard_rounded,
                color: opened ? context.colors.primary : context.colors.accent,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              '$points pts',
              style: TextStyle(
                color: context.colors.ink,
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
            ),
            Text(
              ready ? 'Open!' : '$coins coins',
              style: TextStyle(color: context.colors.inkSoft, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}

class _TaskRow extends StatelessWidget {
  const _TaskRow({
    required this.title,
    required this.points,
    required this.progress,
    required this.target,
    required this.done,
  });

  final String title;
  final int points;
  final int progress;
  final int target;
  final bool done;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: done
            ? context.colors.primary.withValues(alpha: 0.1)
            : context.colors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: context.colors.border),
      ),
      child: Row(
        children: [
          Icon(
            done ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
            color: done ? context.colors.primary : context.colors.border,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: context.colors.ink,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (target > 1)
                  Text(
                    '$progress/$target',
                    style: TextStyle(
                      color: context.colors.inkSoft,
                      fontSize: AppText.label,
                    ),
                  ),
              ],
            ),
          ),
          Text(
            '+$points',
            style: TextStyle(
              color: done ? context.colors.primary : context.colors.accent,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}
