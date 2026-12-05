import 'package:flutter/material.dart';

import '../../core/theme/tokens.dart';

/// A gold coin drawn with the accent tokens (gold with a darker edge).
class CoinIcon extends StatelessWidget {
  const CoinIcon({super.key, this.size = 22});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.gold,
        border: Border.all(color: AppColors.goldEdge, width: size * 0.1),
      ),
      alignment: Alignment.center,
      child: Container(
        width: size * 0.42,
        height: size * 0.42,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.goldEdge, width: size * 0.07),
        ),
      ),
    );
  }
}

/// The coin balance, as a cream pill with a coin.
class CoinPill extends StatelessWidget {
  const CoinPill({super.key, required this.coins});

  final int coins;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 4, 14, 4),
      decoration: BoxDecoration(
        color: AppColors.panel,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.panelBorder, width: 1.5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CoinIcon(),
          const SizedBox(width: 6),
          Text(
            '$coins',
            key: const Key('coins'),
            style: const TextStyle(
              color: AppColors.ink,
              fontSize: AppText.body,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
