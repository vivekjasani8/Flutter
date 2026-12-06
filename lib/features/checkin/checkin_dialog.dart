import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../app/widgets/coin_pill.dart';
import '../../app/widgets/game_dialog.dart';
import '../../core/meta/meta_rules.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/player_data.dart';
import '../shop/tool_icons.dart';

/// The 7-day check-in track. One claim a day; missing a day starts the
/// track again at day 1.
class CheckInDialog extends ConsumerStatefulWidget {
  const CheckInDialog({super.key});

  @override
  ConsumerState<CheckInDialog> createState() => _CheckInDialogState();
}

class _CheckInDialogState extends ConsumerState<CheckInDialog> {
  Reward? _claimed;

  @override
  Widget build(BuildContext context) {
    final now = ref.watch(clockProvider)();
    final status = checkInStatus(ref.watch(playerProvider), now);
    return GameDialog(
      title: 'Daily Check-in',
      actions: [
        PrimaryButton(
          key: const Key('claim-checkin'),
          label: status.canClaim
              ? 'Claim day ${status.day + 1}'
              : 'Come back tomorrow',
          onPressed: status.canClaim
              ? () {
                  setState(
                    () => _claimed = ref
                        .read(playerProvider.notifier)
                        .claimCheckIn(now),
                  );
                  ref.read(analyticsProvider).log('checkin_claim', {
                    'day': status.day + 1,
                  });
                }
              : null,
        ),
      ],
      child: Column(
        children: [
          Text(
            _claimed != null
                ? 'Claimed! See you tomorrow.'
                : 'Come back every day. Miss a day and the track starts '
                      'again at day 1.',
            textAlign: TextAlign.center,
            style: TextStyle(color: context.colors.ink),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              for (var d = 0; d < 7; d++)
                _DayTile(
                  day: d,
                  reward: checkInRewards[d],
                  claimed: d < status.claimedDays,
                  today: d == status.day,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DayTile extends StatelessWidget {
  const _DayTile({
    required this.day,
    required this.reward,
    required this.claimed,
    required this.today,
  });

  final int day;
  final Reward reward;
  final bool claimed;
  final bool today;

  @override
  Widget build(BuildContext context) {
    final big = day == 6;
    return Container(
      width: big ? 150 : 70,
      height: 104,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: claimed
            ? context.colors.primary.withValues(alpha: 0.15)
            : today
            ? AppColors.gold.withValues(alpha: 0.35)
            : context.colors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(
          color: today ? AppColors.goldEdge : context.colors.border,
          width: today ? 2 : 1,
        ),
      ),
      child: Column(
        children: [
          Text(
            'Day ${day + 1}',
            style: TextStyle(
              color: context.colors.ink,
              fontWeight: FontWeight.w800,
              fontSize: 12,
            ),
          ),
          const Spacer(),
          if (claimed)
            Icon(
              Icons.check_circle_rounded,
              color: context.colors.primary,
              size: 30,
            )
          else
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 2,
              children: [
                for (final e in reward.tools.entries)
                  if (e.value > 0)
                    e.key.icon(size: 16, color: context.colors.accent),
              ],
            ),
          const Spacer(),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CoinIcon(size: 14),
              const SizedBox(width: 3),
              Text(
                '${reward.coins}',
                style: TextStyle(
                  color: context.colors.ink,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
