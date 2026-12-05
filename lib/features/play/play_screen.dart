import 'dart:async';

import 'package:flame/game.dart';
import 'package:flutter/material.dart';

import '../../core/theme/tokens.dart';
import '../../engine/engine.dart';
import '../../game/bead_game.dart';

/// The gameplay screen: a top bar, a one-line instruction, and the board.
///
/// Phase 2 version: levels are picked with the arrows in the top bar. The
/// Journey map, coins and saving arrive in Phase 3.
class PlayScreen extends StatefulWidget {
  const PlayScreen({super.key, required this.levels, this.initialIndex = 0});

  final List<LevelDef> levels;
  final int initialIndex;

  @override
  State<PlayScreen> createState() => _PlayScreenState();
}

class _PlayScreenState extends State<PlayScreen> {
  late int _index = widget.initialIndex;
  late BeadBoardGame _game = _newGame();
  String _status = 'Tap a bead to pick up its group.';
  String? _message;
  Timer? _messageTimer;
  double _lastScale = 1;

  LevelDef get _level => widget.levels[_index];

  BeadBoardGame _newGame() => BeadBoardGame(
    level: widget.levels[_index],
    events: GameEvents(
      onStatus: (s) {
        if (mounted) setState(() => _status = s);
      },
      onMessage: _toast,
      onSolved: _solved,
    ),
  );

  void _open(int index) {
    setState(() {
      _index = index.clamp(0, widget.levels.length - 1);
      _game = _newGame();
      _status = 'Tap a bead to pick up its group.';
    });
  }

  /// Shows [message] in place of the status line for a moment. (A toast at
  /// the bottom would cover the storage tray, which the player may need.)
  void _toast(String message) {
    if (!mounted) return;
    _messageTimer?.cancel();
    setState(() => _message = message);
    _messageTimer = Timer(const Duration(milliseconds: 2600), () {
      if (mounted) setState(() => _message = null);
    });
  }

  @override
  void dispose() {
    _messageTimer?.cancel();
    super.dispose();
  }

  Future<void> _solved(LevelOutcome outcome) async {
    if (!mounted) return;
    final next = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _LevelCompleteDialog(
        levelName: _level.name,
        outcome: outcome,
        hasNext: _index + 1 < widget.levels.length,
      ),
    );
    if (!mounted) return;
    _open(next == true ? _index + 1 : _index);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            _TopBar(
              level: _index + 1,
              name: _level.name,
              par: _level.difficulty.parTaps,
              onPrev: _index > 0 ? () => _open(_index - 1) : null,
              onNext: _index + 1 < widget.levels.length
                  ? () => _open(_index + 1)
                  : null,
              onHint: () => _game.showHint(),
              onRestart: () => _open(_index),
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
    required this.onPrev,
    required this.onNext,
    required this.onHint,
    required this.onRestart,
  });

  final int level;
  final String name;
  final int par;
  final VoidCallback? onPrev, onNext;
  final VoidCallback onHint, onRestart;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Previous level',
            onPressed: onPrev,
            icon: const Icon(Icons.chevron_left),
          ),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Lv.$level  $name',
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
            tooltip: 'Next level',
            onPressed: onNext,
            icon: const Icon(Icons.chevron_right),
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

/// A plain level-complete popup. The full one (coins, confetti) is Phase 3.
class _LevelCompleteDialog extends StatelessWidget {
  const _LevelCompleteDialog({
    required this.levelName,
    required this.outcome,
    required this.hasNext,
  });

  final String levelName;
  final LevelOutcome outcome;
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
            const SizedBox(height: 16),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < 3; i++)
                  Icon(
                    i < outcome.stars
                        ? Icons.star_rounded
                        : Icons.star_outline_rounded,
                    size: 44,
                    color: i < outcome.stars
                        ? AppColors.gold
                        : AppColors.panelBorder,
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '${outcome.taps} taps · par ${outcome.par}',
              style: const TextStyle(
                color: AppColors.ink,
                fontSize: AppText.body,
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Replay'),
                  ),
                ),
                if (hasNext)
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        minimumSize: const Size.fromHeight(48),
                      ),
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Next level'),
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
