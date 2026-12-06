import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../app/widgets/coin_pill.dart';
import '../../app/widgets/game_dialog.dart';
import '../../app/widgets/reward_fx.dart';
import '../../core/feedback.dart';
import '../../core/meta/meta_rules.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/player_data.dart';
import '../shop/tool_icons.dart';

/// The 7-day check-in track. One claim a day; missing a day starts the
/// track again at day 1.
///
/// Every tile shows its reward (a pile of coins, or the tool). Today's tile
/// is gold and gently pulses; claimed days get a green check stamp, and
/// claiming sends the coins flying into the balance.
class CheckInDialog extends ConsumerStatefulWidget {
  const CheckInDialog({super.key});

  @override
  ConsumerState<CheckInDialog> createState() => _CheckInDialogState();
}

class _CheckInDialogState extends ConsumerState<CheckInDialog> {
  Reward? _claimed;
  final _todayTile = GlobalKey();

  void _claim(DateTime now, CheckInStatus status) {
    final reward = ref.read(playerProvider.notifier).claimCheckIn(now);
    if (reward == null) return;
    setState(() => _claimed = reward);
    ref.read(analyticsProvider).log('checkin_claim', {'day': status.day + 1});
    final feedback = ref.read(feedbackProvider)
      ..play(Sfx.chest)
      ..haptic(Haptic.medium);
    final tile = _todayTile.currentContext;
    if (tile != null) {
      CoinBurst.play(
        context,
        from: CoinBurst.rectOf(tile),
        coins: reward.coins,
        seed: status.day + 1,
        feedback: feedback,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = ref.watch(clockProvider)();
    final status = checkInStatus(ref.watch(playerProvider), now);
    final next = checkInRewards[(status.day + 1) % 7];
    return GameDialog(
      title: 'Daily Check-in',
      actions: [
        PrimaryButton(
          key: const Key('claim-checkin'),
          label: status.canClaim
              ? 'Claim day ${status.day + 1}'
              : 'Come back tomorrow',
          color: status.canClaim ? AppColors.gold : null,
          edge: status.canClaim ? AppColors.goldEdge : null,
          foreground: status.canClaim ? AppColors.onGold : null,
          leading: status.canClaim ? const CoinIcon(size: 20) : null,
          onPressed: status.canClaim ? () => _claim(now, status) : null,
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
          if (!status.canClaim) ...[
            const SizedBox(height: 4),
            Text(
              'Tomorrow: ${rewardText(next)}',
              key: const Key('checkin-next'),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: context.colors.accent,
                fontWeight: FontWeight.w700,
                fontSize: AppText.label,
              ),
            ),
          ],
          const SizedBox(height: 18),
          Wrap(
            spacing: 8,
            runSpacing: 16,
            alignment: WrapAlignment.center,
            children: [
              for (var d = 0; d < 7; d++)
                _DayTile(
                  key: d == status.day ? _todayTile : null,
                  day: d,
                  reward: checkInRewards[d],
                  claimed: d < status.claimedDays,
                  today: d == status.day,
                  justClaimed: d == status.day && _claimed != null,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// "100 coins + Magic Box", "200 coins + every tool".
String rewardText(Reward r) {
  final tools = [
    for (final e in r.tools.entries)
      if (e.value > 0) e.key,
  ];
  final coins = '${r.coins} coins';
  if (tools.isEmpty) return coins;
  if (tools.length == ToolType.values.length) return '$coins + every tool';
  return '$coins + ${tools.map((t) => t.title).join(' + ')}';
}

class _DayTile extends StatefulWidget {
  const _DayTile({
    super.key,
    required this.day,
    required this.reward,
    required this.claimed,
    required this.today,
    required this.justClaimed,
  });

  final int day;
  final Reward reward;
  final bool claimed;
  final bool today;
  final bool justClaimed;

  @override
  State<_DayTile> createState() => _DayTileState();
}

class _DayTileState extends State<_DayTile>
    with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  /// Today's reward, not claimed yet: the tile glows.
  bool get _ready => widget.today && !widget.claimed;

  @override
  void initState() {
    super.initState();
    if (_ready) _pulse.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(_DayTile old) {
    super.didUpdateWidget(old);
    if (_ready && !_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    } else if (!_ready && _pulse.isAnimating) {
      _pulse
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final ready = _ready;
    final claimed = widget.claimed;
    final ink = ready ? AppColors.onGold : c.ink;
    final content = Stack(
      clipBehavior: Clip.none,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 7, 4, 7),
          child: Column(
            children: [
              Text(
                'Day ${widget.day + 1}',
                style: TextStyle(
                  color: claimed ? c.inkSoft : ink,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
              ),
              Expanded(
                child: Center(
                  child: Opacity(
                    opacity: claimed ? 0.32 : 1,
                    child: _RewardArt(reward: widget.reward, onGold: ready),
                  ),
                ),
              ),
              Opacity(
                opacity: claimed ? 0.5 : 1,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CoinIcon(size: 14),
                    const SizedBox(width: 3),
                    Text(
                      '${widget.reward.coins}',
                      style: TextStyle(
                        color: ink,
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (claimed)
          Positioned.fill(
            child: Center(child: _CheckStamp(pop: widget.justClaimed)),
          ),
        if (ready)
          Positioned(
            top: -10,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.alert,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.white, width: 1.5),
                ),
                child: const Text(
                  'TODAY',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 9,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, child) {
        final p = Curves.easeInOut.transform(_pulse.value);
        return Transform.scale(
          scale: ready ? 1 + 0.045 * p : 1,
          child: Container(
            width: widget.day == 6 ? 150 : 70,
            height: 108,
            decoration: BoxDecoration(
              gradient: ready
                  ? const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFFFFEBB0), AppColors.gold],
                    )
                  : null,
              color: ready
                  ? null
                  : claimed
                  ? c.primary.withValues(alpha: 0.10)
                  : c.surface,
              borderRadius: BorderRadius.circular(AppRadius.card),
              border: Border.all(
                color: ready
                    ? AppColors.goldEdge
                    : claimed
                    ? c.primary.withValues(alpha: 0.45)
                    : c.border,
                width: ready ? 2 : 1.2,
              ),
              boxShadow: ready
                  ? [
                      BoxShadow(
                        color: AppColors.gold.withValues(alpha: 0.3 + 0.35 * p),
                        blurRadius: 8 + 10 * p,
                        spreadRadius: 1,
                      ),
                    ]
                  : null,
            ),
            child: child,
          ),
        );
      },
      child: content,
    );
  }
}

/// The reward at a glance: a pile of coins (bigger for bigger amounts), or
/// the tools in round badges.
class _RewardArt extends StatelessWidget {
  const _RewardArt({required this.reward, required this.onGold});

  final Reward reward;
  final bool onGold;

  @override
  Widget build(BuildContext context) {
    final tools = [
      for (final e in reward.tools.entries)
        if (e.value > 0) e.key,
    ];
    if (tools.isEmpty) {
      final size = reward.coins >= 250
          ? 30.0
          : reward.coins >= 150
          ? 26.0
          : 22.0;
      return CoinPile(size: size);
    }
    final badge = tools.length > 1 ? 36.0 : 44.0;
    return Wrap(
      spacing: 4,
      children: [
        for (final t in tools)
          Container(
            width: badge,
            height: badge,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: onGold
                  ? Colors.white.withValues(alpha: 0.85)
                  : context.colors.accentSoft,
              border: Border.all(
                color: context.colors.accent.withValues(alpha: 0.35),
                width: 1.5,
              ),
            ),
            alignment: Alignment.center,
            child: t.icon(
              size: badge * 0.58,
              color: onGold ? const Color(0xFF5A32A3) : context.colors.accent,
            ),
          ),
      ],
    );
  }
}

/// A green tick in a white ring. A fresh claim pops it in with a bounce.
class _CheckStamp extends StatelessWidget {
  const _CheckStamp({required this.pop});

  final bool pop;

  @override
  Widget build(BuildContext context) {
    final stamp = Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: context.colors.primary,
        border: Border.all(color: Colors.white, width: 2.5),
        boxShadow: [
          BoxShadow(
            color: context.colors.primaryEdge.withValues(alpha: 0.4),
            offset: const Offset(0, 2),
            blurRadius: 3,
          ),
        ],
      ),
      child: const Icon(Icons.check_rounded, color: Colors.white, size: 24),
    );
    if (!pop) return stamp;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 520),
      curve: Curves.elasticOut,
      builder: (context, s, child) =>
          Transform.scale(scale: 0.2 + 0.8 * s, child: child),
      child: stamp,
    );
  }
}
