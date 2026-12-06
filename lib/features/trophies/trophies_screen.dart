import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../app/widgets/coin_pill.dart';
import '../../app/widgets/game_dialog.dart';
import '../../app/widgets/reward_fx.dart';
import '../../core/feedback.dart';
import '../../core/meta/meta_rules.dart';
import '../../core/theme/tokens.dart';

/// Trophy badges with progress bars. Each gives coins once. Monthly and
/// Hall of Fame arrive with the online features.
class TrophiesScreen extends ConsumerStatefulWidget {
  const TrophiesScreen({super.key});

  @override
  ConsumerState<TrophiesScreen> createState() => _TrophiesScreenState();
}

class _TrophiesScreenState extends ConsumerState<TrophiesScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final player = ref.watch(playerProvider);
    final chapters = ref.watch(chaptersProvider);
    final side = AppLayout.side(MediaQuery.sizeOf(context).width);
    return SafeArea(
      child: ListView(
        padding: EdgeInsets.fromLTRB(side, 10, side, 16),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Trophies',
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
          const SizedBox(height: 10),
          SegmentedButton<int>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 0, label: Text('Badges')),
              ButtonSegment(value: 1, label: Text('Monthly')),
              ButtonSegment(value: 2, label: Text('Hall of Fame')),
            ],
            selected: {_tab},
            onSelectionChanged: (s) => setState(() => _tab = s.first),
          ),
          const SizedBox(height: 12),
          if (_tab == 0)
            for (final t in trophies)
              _TrophyRow(
                trophy: t,
                progress: t.progress(player, chapters),
                target: t.target(chapters),
                claimed: player.badges.contains(t.id),
                onClaim: (from) {
                  final coins = ref
                      .read(playerProvider.notifier)
                      .claimTrophy(t, chapters);
                  if (coins == null) return;
                  final feedback = ref.read(feedbackProvider)
                    ..play(Sfx.chest)
                    ..haptic(Haptic.medium);
                  CoinBurst.play(
                    context,
                    from: from,
                    coins: coins,
                    seed: t.id.hashCode,
                    feedback: feedback,
                  );
                },
              )
          else
            Padding(
              padding: const EdgeInsets.all(32),
              child: Text(
                'Monthly trophies and the Hall of Fame arrive with the '
                'online leaderboards.',
                textAlign: TextAlign.center,
                style: TextStyle(color: context.colors.inkSoft),
              ),
            ),
        ],
      ),
    );
  }
}

class _TrophyRow extends StatelessWidget {
  const _TrophyRow({
    required this.trophy,
    required this.progress,
    required this.target,
    required this.claimed,
    required this.onClaim,
  });

  final Trophy trophy;
  final int progress;
  final int target;
  final bool claimed;

  /// Claims the coins; [from] is the claim button on screen.
  final void Function(Rect from) onClaim;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final reached = progress >= target;
    final ready = reached && !claimed;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: ready
            ? Color.alphaBlend(
                AppColors.gold.withValues(alpha: 0.12),
                c.surface,
              )
            : c.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(
          color: ready ? AppColors.goldEdge : c.border,
          width: ready ? 2 : 1,
        ),
        boxShadow: c.cardShadow,
      ),
      child: Row(
        children: [
          _TrophyBadge(reached: reached, claimed: claimed),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  trophy.title,
                  style: TextStyle(color: c.ink, fontWeight: FontWeight.w800),
                ),
                Text(
                  trophy.description,
                  style: TextStyle(color: c.inkSoft, fontSize: AppText.label),
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: (progress / target).clamp(0.0, 1.0),
                    minHeight: 7,
                    backgroundColor: c.surfaceAlt,
                    color: reached ? AppColors.gold : c.primary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${progress > target ? target : progress}/$target',
                  style: TextStyle(color: c.inkSoft, fontSize: 11),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 92,
            child: claimed
                ? const _ClaimedChip()
                : ready
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _CoinAmount(coins: trophy.coins, strong: true),
                      const SizedBox(height: 6),
                      _Breathe(
                        child: Builder(
                          builder: (button) => PrimaryButton(
                            key: Key('claim-${trophy.id}'),
                            label: 'Claim',
                            tall: false,
                            onPressed: () => onClaim(CoinBurst.rectOf(button)),
                          ),
                        ),
                      ),
                    ],
                  )
                : _CoinAmount(coins: trophy.coins, strong: false),
          ),
        ],
      ),
    );
  }
}

/// The trophy in a round badge: grey until reached, then gold; claimed
/// ones carry a green tick.
class _TrophyBadge extends StatelessWidget {
  const _TrophyBadge({required this.reached, required this.claimed});

  final bool reached;
  final bool claimed;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SizedBox(
      width: 56,
      height: 56,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 52,
            height: 52,
            margin: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              gradient: reached
                  ? const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFFFFE7A0), AppColors.gold],
                    )
                  : null,
              color: reached ? null : c.surfaceAlt,
              shape: BoxShape.circle,
              border: Border.all(
                color: reached ? AppColors.goldEdge : c.border,
                width: 2,
              ),
              boxShadow: reached && !claimed
                  ? [
                      BoxShadow(
                        color: AppColors.gold.withValues(alpha: 0.6),
                        blurRadius: 12,
                        spreadRadius: 1,
                      ),
                    ]
                  : null,
            ),
            child: Icon(
              Icons.emoji_events_rounded,
              color: reached ? AppColors.onGold : c.inkSoft,
              size: 28,
            ),
          ),
          if (claimed)
            Positioned(
              right: -2,
              bottom: -2,
              child: Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: c.primary,
                  border: Border.all(color: c.surface, width: 2),
                ),
                child: const Icon(
                  Icons.check_rounded,
                  color: Colors.white,
                  size: 14,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// "+50" with a coin: bold when it can be claimed, quiet before.
class _CoinAmount extends StatelessWidget {
  const _CoinAmount({required this.coins, required this.strong});

  final int coins;
  final bool strong;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      CoinIcon(size: strong ? 20 : 16),
      const SizedBox(width: 4),
      Text(
        strong ? '+$coins' : '$coins',
        style: TextStyle(
          color: strong ? context.colors.ink : context.colors.inkSoft,
          fontWeight: strong ? FontWeight.w900 : FontWeight.w600,
          fontSize: strong ? AppText.body : AppText.label + 1,
        ),
      ),
    ],
  );
}

/// A soft green "Claimed" chip with a tick.
class _ClaimedChip extends StatelessWidget {
  const _ClaimedChip();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      decoration: BoxDecoration(
        color: c.primary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: c.primary.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.check_circle_rounded, color: c.primary, size: 16),
          const SizedBox(width: 4),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                'Claimed',
                style: TextStyle(
                  color: c.primary,
                  fontWeight: FontWeight.w800,
                  fontSize: AppText.label,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Gently grows and shrinks its child, to draw the eye to a reward.
class _Breathe extends StatefulWidget {
  const _Breathe({required this.child});

  final Widget child;

  @override
  State<_Breathe> createState() => _BreatheState();
}

class _BreatheState extends State<_Breathe>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ScaleTransition(
    scale: Tween(
      begin: 1.0,
      end: 1.07,
    ).animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut)),
    child: widget.child,
  );
}
