import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../app/widgets/coin_pill.dart';
import '../../app/widgets/game_dialog.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/player_data.dart';
import 'tool_icons.dart';

/// The tool popup: tabs for Magic Box, Fly Back and Magnet. Shows what the
/// tool does, how many you own and your coins. Buy 1, or use 1 (the popup
/// closes and returns the tool to use).
class ToolDialog extends ConsumerStatefulWidget {
  const ToolDialog({super.key, required this.initial, required this.canUse});

  final ToolType initial;

  /// Whether the tool would do anything on the board right now.
  final bool Function(ToolType tool) canUse;

  @override
  ConsumerState<ToolDialog> createState() => _ToolDialogState();
}

class _ToolDialogState extends ConsumerState<ToolDialog> {
  late ToolType _tool = widget.initial;
  String? _note;

  void _buy() {
    final ok = ref.read(playerProvider.notifier).buyTool(_tool);
    if (ok) ref.read(analyticsProvider).log('tool_bought', {'tool': _tool.key});
    setState(
      () => _note = ok ? 'Bought 1 ${_tool.title}.' : 'Not enough coins.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final player = ref.watch(playerProvider);
    final price = ref.watch(configProvider).toolPrice;
    final owned = player.tools[_tool] ?? 0;
    final usable = widget.canUse(_tool);

    return GameDialog(
      title: 'Tools',
      actions: [
        PrimaryButton(
          key: const Key('use-tool'),
          label: owned > 0 ? 'Use 1' : 'None left',
          onPressed: owned > 0 && usable
              ? () => Navigator.pop(context, _tool)
              : null,
        ),
        PrimaryButton(
          key: const Key('buy-tool'),
          label: 'Buy 1 · $price',
          leading: const CoinIcon(size: 20),
          color: AppColors.gold,
          edge: AppColors.goldEdge,
          foreground: AppColors.ink,
          onPressed: _buy,
        ),
      ],
      child: Column(
        children: [
          SegmentedButton<ToolType>(
            showSelectedIcon: false,
            segments: [
              for (final t in ToolType.values)
                ButtonSegment(
                  value: t,
                  label: Text(t.title, style: const TextStyle(fontSize: 12)),
                ),
            ],
            selected: {_tool},
            onSelectionChanged: (s) => setState(() {
              _tool = s.first;
              _note = null;
            }),
          ),
          const SizedBox(height: 16),
          Container(
            width: 76,
            height: 76,
            decoration: BoxDecoration(
              color: AppColors.secondary,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.secondaryText, width: 2),
            ),
            alignment: Alignment.center,
            child: _tool.icon(size: 40),
          ),
          const SizedBox(height: 10),
          Text(
            _tool.description,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.ink,
              fontSize: AppText.body,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'You have $owned',
                key: const Key('owned'),
                style: const TextStyle(
                  color: AppColors.ink,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 12),
              CoinPill(coins: player.coins),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _note ??
                (usable
                    ? 'Using a tool means 2 stars at most for this picture.'
                    : 'Nothing for Fly Back to do: storage is empty.'),
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.inkSoft,
              fontSize: AppText.label,
            ),
          ),
        ],
      ),
    );
  }
}
