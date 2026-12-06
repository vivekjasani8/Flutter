import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/widgets/coin_pill.dart';
import '../../app/widgets/game_dialog.dart';
import '../../app/widgets/reward_fx.dart';
import '../../core/feedback.dart';
import '../../core/meta/meta_rules.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/player_data.dart';
import '../shop/tool_icons.dart';

const _months = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July', //
  'August', 'September', 'October', 'November', 'December',
];

/// The Daily Challenge: a month calendar with one puzzle per day (the same
/// puzzle for every player), and chests for playing 7, 15 and every day of
/// the month. Today and earlier days of this month can be played.
class DailyScreen extends ConsumerStatefulWidget {
  const DailyScreen({super.key});

  @override
  ConsumerState<DailyScreen> createState() => _DailyScreenState();
}

class _DailyScreenState extends ConsumerState<DailyScreen> {
  late DateTime _month = () {
    final now = ref.read(clockProvider)();
    return DateTime(now.year, now.month);
  }();

  void _play(DateTime day) => context.push('/challenge/${dayKey(day)}');

  Future<void> _openChest(int days) => RewardDialog.claim(
    context,
    title: 'Chest opened!',
    claim: () => ref
        .read(playerProvider.notifier)
        .claimDailyChest(_month.year, _month.month, days),
  );

  @override
  Widget build(BuildContext context) {
    final player = ref.watch(playerProvider);
    final now = ref.watch(clockProvider)();
    final thisMonth = DateTime(now.year, now.month);
    final played = (player.dailyDone[monthKey(_month)] ?? const []).length;
    final chests = dailyChestDays(_month.year, _month.month);
    final claimable = claimableDailyChests(player, _month.year, _month.month);
    final claimed = player.dailyChests[monthKey(_month)] ?? const [];
    final todayState = dailyDayState(player, now, now);

    final side = AppLayout.side(MediaQuery.sizeOf(context).width);
    return SafeArea(
      child: ListView(
        padding: EdgeInsets.fromLTRB(side, 10, side, 16),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Daily Challenge',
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
            'One puzzle a day, the same for everyone. 100 coins each.',
            style: TextStyle(color: context.colors.inkSoft),
          ),
          const SizedBox(height: 12),
          _Panel(
            child: Column(
              children: [
                Row(
                  children: [
                    IconButton(
                      tooltip: 'Previous month',
                      onPressed: () => setState(
                        () => _month = DateTime(_month.year, _month.month - 1),
                      ),
                      icon: const Icon(Icons.chevron_left_rounded),
                    ),
                    Expanded(
                      child: Text(
                        '${_months[_month.month - 1]} ${_month.year}',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: context.colors.ink,
                          fontWeight: FontWeight.w800,
                          fontSize: AppText.body,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Next month',
                      onPressed: _month.isBefore(thisMonth)
                          ? () => setState(
                              () => _month = DateTime(
                                _month.year,
                                _month.month + 1,
                              ),
                            )
                          : null,
                      icon: const Icon(Icons.chevron_right_rounded),
                    ),
                  ],
                ),
                _Calendar(
                  month: _month,
                  player: player,
                  now: now,
                  onPlay: _play,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Played $played ${played == 1 ? 'day' : 'days'} this month',
                  style: TextStyle(
                    color: context.colors.ink,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    for (final (i, need) in chests.indexed)
                      _Chest(
                        days: need,
                        reward: dailyChestReward(i),
                        ready: claimable.contains(need),
                        opened: claimed.contains(need),
                        onOpen: () => _openChest(need),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          PrimaryButton(
            key: const Key('play-today'),
            label: todayState == DailyDay.done
                ? 'Today’s puzzle is done'
                : 'Play today',
            onPressed: todayState == DailyDay.done ? null : () => _play(now),
          ),
        ],
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: context.colors.surface,
      borderRadius: BorderRadius.circular(AppRadius.card),
      border: Border.all(color: context.colors.border),
      boxShadow: context.colors.cardShadow,
    ),
    child: child,
  );
}

class _Calendar extends StatelessWidget {
  const _Calendar({
    required this.month,
    required this.player,
    required this.now,
    required this.onPlay,
  });

  final DateTime month;
  final PlayerData player;
  final DateTime now;
  final void Function(DateTime day) onPlay;

  @override
  Widget build(BuildContext context) {
    final lead = DateTime(month.year, month.month).weekday - 1; // Monday first
    final days = daysInMonth(month.year, month.month);
    final today = dateOnly(now);
    return Column(
      children: [
        Row(
          children: [
            for (final w in const ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
              Expanded(
                child: Center(
                  child: Text(
                    w,
                    style: TextStyle(
                      color: context.colors.inkSoft,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        GridView.count(
          crossAxisCount: 7,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 4,
          crossAxisSpacing: 4,
          children: [
            for (var i = 0; i < lead; i++) const SizedBox(),
            for (var d = 1; d <= days; d++)
              _DayCell(
                day: DateTime(month.year, month.month, d),
                state: dailyDayState(
                  player,
                  DateTime(month.year, month.month, d),
                  now,
                ),
                isToday: DateTime(month.year, month.month, d) == today,
                playable: canPlayDaily(
                  DateTime(month.year, month.month, d),
                  now,
                ),
                onPlay: onPlay,
              ),
          ],
        ),
      ],
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.state,
    required this.isToday,
    required this.playable,
    required this.onPlay,
  });

  final DateTime day;
  final DailyDay state;
  final bool isToday;
  final bool playable;
  final void Function(DateTime day) onPlay;

  @override
  Widget build(BuildContext context) {
    final done = state == DailyDay.done;
    final canTap = playable && !done;
    return Semantics(
      button: canTap,
      label: 'Day ${day.day}${done ? ', done' : ''}${isToday ? ', today' : ''}',
      excludeSemantics: true,
      child: GestureDetector(
        key: Key('day-${day.day}'),
        onTap: canTap ? () => onPlay(day) : null,
        child: Container(
          decoration: BoxDecoration(
            color: done
                ? context.colors.primary
                : isToday
                ? AppColors.gold
                : playable
                ? context.colors.accentSoft
                : const Color(0x00000000),
            shape: BoxShape.circle,
            border: isToday
                ? Border.all(color: AppColors.goldEdge, width: 2)
                : null,
          ),
          alignment: Alignment.center,
          child: done
              ? const Icon(Icons.check_rounded, color: Colors.white, size: 20)
              : Text(
                  '${day.day}',
                  style: TextStyle(
                    color: isToday
                        ? AppColors.onGold
                        : state == DailyDay.future
                        ? context.colors.inkSoft.withValues(alpha: 0.5)
                        : context.colors.ink,
                    fontWeight: isToday ? FontWeight.w800 : FontWeight.w600,
                  ),
                ),
        ),
      ),
    );
  }
}

class _Chest extends StatelessWidget {
  const _Chest({
    required this.days,
    required this.reward,
    required this.ready,
    required this.opened,
    required this.onOpen,
  });

  final int days;
  final Reward reward;
  final bool ready;
  final bool opened;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: Key('chest-$days'),
      onTap: ready ? onOpen : null,
      child: Column(
        children: [
          Container(
            width: 58,
            height: 58,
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
              size: 30,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '$days days',
            style: TextStyle(
              color: context.colors.ink,
              fontWeight: FontWeight.w700,
              fontSize: 12,
            ),
          ),
          Text(
            ready ? 'Open!' : '${reward.coins} coins',
            style: TextStyle(color: context.colors.inkSoft, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

/// Shows what a chest, gift or badge gave. As it opens, the coins burst
/// out of it and fly into the balance.
class RewardDialog extends ConsumerStatefulWidget {
  const RewardDialog({
    super.key,
    required this.title,
    required this.reward,
    this.note,
  });

  final String title;
  final Reward reward;

  /// A line under the reward (for example the leaderboard rank).
  final String? note;

  /// Runs [claim] and, if it gave something, shows it. The coin balance
  /// waits for the coins to fly in instead of counting up at once.
  static Future<void> claim(
    BuildContext context, {
    required String title,
    required Reward? Function() claim,
  }) async {
    CoinPill.expectCoins();
    final reward = claim();
    if (reward == null || !context.mounted) {
      CoinPill.release();
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (_) => RewardDialog(title: title, reward: reward),
    );
  }

  @override
  ConsumerState<RewardDialog> createState() => _RewardDialogState();
}

class _RewardDialogState extends ConsumerState<RewardDialog> {
  final _coins = GlobalKey();

  @override
  void initState() {
    super.initState();
    // Once the popup has grown in, the coins fly out of it.
    Future<void>.delayed(const Duration(milliseconds: 260), () {
      if (!mounted) {
        CoinPill.release();
        return;
      }
      final box = _coins.currentContext?.findRenderObject();
      if (box is! RenderBox || !box.hasSize) {
        CoinPill.release();
        return;
      }
      final feedback = ref.read(feedbackProvider)
        ..play(Sfx.chest)
        ..haptic(Haptic.medium);
      CoinBurst.play(
        context,
        from: box.localToGlobal(Offset.zero) & box.size,
        coins: widget.reward.coins,
        seed: widget.reward.coins + widget.title.length,
        feedback: feedback,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final reward = widget.reward;
    return GameDialog(
      title: widget.title,
      actions: [
        PrimaryButton(label: 'Great!', onPressed: () => Navigator.pop(context)),
      ],
      child: Column(
        children: [
          Row(
            key: _coins,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const CoinPile(size: 34),
              const SizedBox(width: 10),
              Text(
                '+${reward.coins}',
                style: TextStyle(
                  color: context.colors.ink,
                  fontSize: AppText.title + 4,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
          if (widget.note != null) ...[
            const SizedBox(height: 8),
            Text(
              widget.note!,
              textAlign: TextAlign.center,
              style: TextStyle(color: context.colors.ink),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              for (final e in reward.tools.entries)
                if (e.value > 0)
                  Container(
                    padding: const EdgeInsets.fromLTRB(6, 6, 12, 6),
                    decoration: BoxDecoration(
                      color: context.colors.accentSoft,
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        e.key.icon(size: 24, color: context.colors.accent),
                        Text(
                          ' ×${e.value}',
                          style: TextStyle(
                            color: context.colors.ink,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
            ],
          ),
        ],
      ),
    );
  }
}
