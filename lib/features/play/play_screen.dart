import 'dart:async';

import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/widgets/coin_pill.dart';
import '../../core/theme/tokens.dart';
import '../../engine/engine.dart';
import '../../game/bead_game.dart';

/// The gameplay screen: a top bar, a one-line instruction, and the board.
///
/// A level left unfinished resumes exactly as it was: the board is saved
/// after every move. Level 1 runs the tutorial for new players.
class PlayScreen extends ConsumerStatefulWidget {
  const PlayScreen({super.key, required this.index});

  final int index;

  @override
  ConsumerState<PlayScreen> createState() => _PlayScreenState();
}

class _PlayScreenState extends ConsumerState<PlayScreen> {
  late BeadBoardGame _game;
  late String _status;
  String? _message;
  Timer? _messageTimer;
  double _lastScale = 1;

  LevelDef get _level => ref.read(levelsProvider)[widget.index];

  @override
  void initState() {
    super.initState();
    final saved = ref.read(playerRepositoryProvider).loadGame(_level.id);
    _start(saved);
    if (saved != null) {
      _message = 'Welcome back! Your picture is just as you left it.';
      _messageTimer = Timer(const Duration(milliseconds: 2600), () {
        if (mounted) setState(() => _message = null);
      });
    }
  }

  @override
  void dispose() {
    _messageTimer?.cancel();
    super.dispose();
  }

  /// Starts the level, from [saved] if given, else from a fresh scramble.
  void _start(Puzzle? saved) {
    final player = ref.read(playerProvider);
    _game = BeadBoardGame(
      level: _level,
      puzzle: saved,
      // The hand follows the board, so it can pick up a resumed game too.
      tutorial: widget.index == 0 && !player.tutorialDone,
      events: GameEvents(
        onStatus: (s) {
          if (mounted) setState(() => _status = s);
        },
        onMessage: _showMessage,
        onSolved: _solved,
        onBoardChanged: (puzzle) =>
            unawaited(ref.read(playerRepositoryProvider).saveGame(puzzle)),
        onTutorialDone: () =>
            ref.read(playerProvider.notifier).markTutorialDone(),
      ),
    );
    _status = _game.statusText();
  }

  Future<void> _restart() async {
    if (_game.puzzle.placements > 0) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: AppColors.popup,
          title: const Text('Start this picture again?'),
          content: const Text('The beads go back to a new scramble.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Keep playing'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Start again'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    await ref.read(playerRepositoryProvider).clearGame(_level.id);
    if (!mounted) return;
    setState(() => _start(null));
  }

  void _leave() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/');
    }
  }

  /// Shows [message] in place of the status line for a moment. (A toast at
  /// the bottom would cover the storage tray, which the player may need.)
  void _showMessage(String message) {
    if (!mounted) return;
    _messageTimer?.cancel();
    setState(() => _message = message);
    _messageTimer = Timer(const Duration(milliseconds: 2600), () {
      if (mounted) setState(() => _message = null);
    });
  }

  Future<void> _solved(LevelOutcome outcome) async {
    final repo = ref.read(playerRepositoryProvider);
    await repo.clearGame(_level.id);
    final reward = ref
        .read(playerProvider.notifier)
        .completeLevel(_level.id, outcome.stars);
    if (!mounted) return;
    final hasNext = widget.index + 1 < ref.read(levelsProvider).length;
    final choice = await showDialog<AfterLevel>(
      context: context,
      barrierDismissible: false,
      builder: (_) => LevelCompleteDialog(
        levelName: _level.name,
        outcome: outcome,
        reward: reward,
        coins: ref.read(playerProvider).coins,
        hasNext: hasNext,
      ),
    );
    if (!mounted) return;
    switch (choice) {
      case AfterLevel.next:
        context.pushReplacement('/play/${widget.index + 1}');
      case AfterLevel.replay:
        setState(() => _start(null));
      case AfterLevel.journey || null:
        _leave();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            _TopBar(
              level: widget.index + 1,
              name: _level.name,
              par: _level.difficulty.parTaps,
              onBack: _leave,
              onHint: () => _game.showHint(),
              onRestart: _restart,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: _message == null
                      ? const Color(0x00000000)
                      : AppColors.secondaryText,
                  borderRadius: BorderRadius.circular(AppRadius.card),
                ),
                child: Text(
                  _message ?? _status,
                  key: const Key('status'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: _message == null ? AppColors.ink : AppColors.panel,
                    fontSize: AppText.label + 1,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) => _game.handleTap(d.localPosition),
                onScaleStart: (_) => _lastScale = 1,
                onScaleUpdate: (d) {
                  _game.handleScaleUpdate(
                    factor: d.scale / _lastScale,
                    focal: d.localFocalPoint,
                    delta: d.focalPointDelta,
                  );
                  _lastScale = d.scale;
                },
                onScaleEnd: (_) => _game.handleScaleEnd(),
                child: GameWidget(key: ObjectKey(_game), game: _game),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.level,
    required this.name,
    required this.par,
    required this.onBack,
    required this.onHint,
    required this.onRestart,
  });

  final int level;
  final String name;
  final int par;
  final VoidCallback onBack, onHint, onRestart;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Back to the Journey',
            onPressed: onBack,
            icon: const Icon(Icons.arrow_back_rounded),
          ),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Lv.$level  $name',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.secondaryText,
                    fontSize: AppText.popupTitle,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  'Par $par taps',
                  style: const TextStyle(
                    color: AppColors.inkSoft,
                    fontSize: AppText.label,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Restart',
            onPressed: onRestart,
            icon: const Icon(Icons.refresh),
          ),
          IconButton.filled(
            tooltip: 'Hint',
            onPressed: onHint,
            style: IconButton.styleFrom(backgroundColor: AppColors.gold),
            icon: const Icon(Icons.lightbulb_outline, color: AppColors.ink),
          ),
        ],
      ),
    );
  }
}

enum AfterLevel { next, replay, journey }

/// The Level Complete popup: stars, coins earned, and what to do next.
/// (Confetti and the zoom-out of the finished art come in Phase 7.)
class LevelCompleteDialog extends StatelessWidget {
  const LevelCompleteDialog({
    super.key,
    required this.levelName,
    required this.outcome,
    required this.reward,
    required this.coins,
    required this.hasNext,
  });

  final String levelName;
  final LevelOutcome outcome;
  final LevelReward reward;
  final int coins;
  final bool hasNext;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppColors.popup,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.popup),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Picture complete!',
              style: TextStyle(
                color: AppColors.secondaryText,
                fontSize: AppText.popupTitle,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(levelName, style: const TextStyle(color: AppColors.inkSoft)),
            const SizedBox(height: 14),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < 3; i++)
                  Icon(
                    i < outcome.stars
                        ? Icons.star_rounded
                        : Icons.star_outline_rounded,
                    size: 48,
                    color: i < outcome.stars
                        ? AppColors.gold
                        : AppColors.panelBorder,
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '${outcome.taps} taps · par ${outcome.par}'
              '${outcome.toolsUsed > 0 ? ' · tools used' : ''}',
              style: const TextStyle(
                color: AppColors.ink,
                fontSize: AppText.body,
              ),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CoinIcon(size: 26),
                const SizedBox(width: 8),
                Text(
                  reward.coins > 0 ? '+${reward.coins}' : 'No new coins',
                  key: const Key('reward'),
                  style: const TextStyle(
                    color: AppColors.ink,
                    fontSize: AppText.popupTitle,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(width: 12),
                CoinPill(coins: coins),
              ],
            ),
            if (!reward.firstClear && reward.coins == 0)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  'Replays pay out for new stars only.',
                  style: TextStyle(
                    color: AppColors.inkSoft,
                    fontSize: AppText.label,
                  ),
                ),
              ),
            const SizedBox(height: 20),
            if (hasNext)
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  minimumSize: const Size.fromHeight(52),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.button),
                  ),
                ),
                onPressed: () => Navigator.pop(context, AfterLevel.next),
                child: const Text(
                  'Next level',
                  style: TextStyle(
                    fontSize: AppText.body,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.pop(context, AfterLevel.journey),
                    child: const Text('Journey'),
                  ),
                ),
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.pop(context, AfterLevel.replay),
                    child: const Text('Replay'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
