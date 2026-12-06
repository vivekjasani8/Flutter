import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../app/widgets/coin_pill.dart';
import '../../app/widgets/game_dialog.dart';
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
              const Expanded(
                child: Text(
                  'Trophies',
                  style: TextStyle(
                    color: AppColors.secondaryText,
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
                onClaim: () =>
                    ref.read(playerProvider.notifier).claimTrophy(t, chapters),
              )
          else
            const Padding(
              padding: EdgeInsets.all(32),
              child: Text(
                'Monthly trophies and the Hall of Fame arrive with the '
                'online leaderboards.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.inkSoft),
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
  final VoidCallback onClaim;

  @override
  Widget build(BuildContext context) {
    final reached = progress >= target;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.panel,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.panelBorder, width: 1.5),
      ),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: reached ? AppColors.gold : AppColors.panelInset,
              shape: BoxShape.circle,
              border: Border.all(
                color: reached ? AppColors.goldEdge : AppColors.panelBorder,
                width: 2,
              ),
            ),
            child: Icon(
              Icons.emoji_events_rounded,
              color: reached ? AppColors.ink : AppColors.inkSoft,
              size: 28,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  trophy.title,
                  style: const TextStyle(
                    color: AppColors.ink,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  trophy.description,
                  style: const TextStyle(
                    color: AppColors.inkSoft,
                    fontSize: AppText.label,
                  ),
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: (progress / target).clamp(0.0, 1.0),
                    minHeight: 7,
                    backgroundColor: AppColors.panelInset,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${progress > target ? target : progress}/$target',
                  style: const TextStyle(
                    color: AppColors.inkSoft,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 92,
            child: claimed
                ? const Text(
                    'Claimed',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w800,
                    ),
                  )
                : reached
                ? PrimaryButton(
                    key: Key('claim-${trophy.id}'),
                    label: '+${trophy.coins}',
                    leading: const CoinIcon(size: 16),
                    color: AppColors.gold,
                    edge: AppColors.goldEdge,
                    foreground: AppColors.ink,
                    onPressed: onClaim,
                  )
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const CoinIcon(size: 16),
                      const SizedBox(width: 4),
                      Text(
                        '${trophy.coins}',
                        style: const TextStyle(color: AppColors.inkSoft),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
