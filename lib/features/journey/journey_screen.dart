import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/widgets/coin_pill.dart';
import '../../core/theme/tokens.dart';
import '../settings/settings_dialog.dart';

/// The Journey: a winding path of level nodes, level 1 at the bottom. Done
/// levels show their stars, the current one a PLAY button, later ones a
/// padlock. Phase 5 replaces the plain background with the scenic map.
class JourneyScreen extends ConsumerStatefulWidget {
  const JourneyScreen({super.key});

  @override
  ConsumerState<JourneyScreen> createState() => _JourneyScreenState();
}

class _JourneyScreenState extends ConsumerState<JourneyScreen> {
  static const double rowHeight = 132;

  // Scrolled so the current level sits near the middle on first build.
  late final ScrollController _scroll = ScrollController(
    initialScrollOffset: math.max(
      0,
      ref.read(progressProvider).currentIndex * rowHeight - 180,
    ),
  );

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _open(int index) {
    final progress = ref.read(progressProvider);
    if (!progress.isUnlocked(index)) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Finish level $index first.'),
            behavior: SnackBarBehavior.floating,
            backgroundColor: AppColors.secondaryText,
          ),
        );
      return;
    }
    context.push('/play/$index');
  }

  @override
  Widget build(BuildContext context) {
    final progress = ref.watch(progressProvider);
    final player = progress.player;
    final repo = ref.watch(playerRepositoryProvider);
    final levels = progress.levels;
    final current = progress.currentIndex;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 4, 6),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Bead Bloom',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.secondaryText,
                        fontSize: AppText.title,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  CoinPill(coins: player.coins),
                  IconButton(
                    tooltip: 'Settings',
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (_) => const SettingsDialog(),
                    ),
                    icon: const Icon(Icons.settings_rounded),
                  ),
                ],
              ),
            ),
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 16),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.panel,
                borderRadius: BorderRadius.circular(AppRadius.card),
                border: Border.all(color: AppColors.panelBorder, width: 1.5),
              ),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Chapter 1',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.ink,
                        fontWeight: FontWeight.w700,
                        fontSize: AppText.body,
                      ),
                    ),
                  ),
                  const Icon(Icons.star_rounded, color: AppColors.gold),
                  Text(
                    '${player.totalStars}/${levels.length * 3}',
                    style: const TextStyle(color: AppColors.inkSoft),
                  ),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Text(
                      '${levels.where((l) => player.isDone(l.id)).length}'
                      '/${levels.length} pictures',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: AppColors.inkSoft),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                controller: _scroll,
                reverse: true, // level 1 at the bottom, the path climbs
                padding: const EdgeInsets.symmetric(vertical: 24),
                itemCount: levels.length,
                itemExtent: rowHeight,
                itemBuilder: (context, i) => _LevelNode(
                  index: i,
                  name: levels[i].name,
                  stars: player.starsFor(levels[i].id),
                  state: progress.isDone(i)
                      ? _NodeState.done
                      : i == current
                      ? _NodeState.current
                      : _NodeState.locked,
                  inProgress: repo.hasGame(levels[i].id),
                  isLast: i == levels.length - 1,
                  onTap: () => _open(i),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum _NodeState { done, current, locked }

/// Horizontal position of node [i] along the winding path (0..1).
double _pathX(int i) => 0.5 + 0.26 * math.sin(i * math.pi / 2.5);

class _LevelNode extends StatelessWidget {
  const _LevelNode({
    required this.index,
    required this.name,
    required this.stars,
    required this.state,
    required this.inProgress,
    required this.isLast,
    required this.onTap,
  });

  final int index;
  final String name;
  final int stars;
  final _NodeState state;
  final bool inProgress;
  final bool isLast;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final current = state == _NodeState.current;
    final size = current ? 84.0 : 64.0;
    return LayoutBuilder(
      builder: (context, box) {
        final x = box.maxWidth * _pathX(index);
        final nextX = box.maxWidth * _pathX(index + 1);
        return Stack(
          clipBehavior: Clip.none,
          children: [
            // Dotted path up to the next level (the list is reversed, so
            // the next level is drawn above this one).
            if (!isLast)
              Positioned.fill(
                child: CustomPaint(
                  painter: _PathPainter(
                    from: Offset(x, box.maxHeight / 2),
                    to: Offset(nextX, box.maxHeight / 2 - box.maxHeight),
                    done: state == _NodeState.done,
                  ),
                ),
              ),
            Positioned(
              left: x - 70,
              width: 140,
              top: (box.maxHeight - size) / 2 - 8,
              child: Column(
                children: [
                  _NodeButton(
                    key: Key('level-$index'),
                    number: index + 1,
                    size: size,
                    state: state,
                    onTap: onTap,
                  ),
                  const SizedBox(height: 4),
                  // A backing in the page colour, so the dotted path
                  // coming up from the level below doesn't cross the label.
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.background,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: state == _NodeState.done
                        ? Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (var s = 0; s < 3; s++)
                                Icon(
                                  s < stars
                                      ? Icons.star_rounded
                                      : Icons.star_outline_rounded,
                                  size: 18,
                                  color: s < stars
                                      ? AppColors.gold
                                      : AppColors.panelBorder,
                                ),
                            ],
                          )
                        : Text(
                            current && inProgress ? 'Continue' : name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: state == _NodeState.locked
                                  ? AppColors.inkSoft.withValues(alpha: 0.6)
                                  : AppColors.ink,
                              fontWeight: FontWeight.w600,
                              fontSize: AppText.label,
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _NodeButton extends StatelessWidget {
  const _NodeButton({
    super.key,
    required this.number,
    required this.size,
    required this.state,
    required this.onTap,
  });

  final int number;
  final double size;
  final _NodeState state;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (fill, edge) = switch (state) {
      _NodeState.done => (AppColors.primary, AppColors.primaryEdge),
      _NodeState.current => (AppColors.gold, AppColors.goldEdge),
      _NodeState.locked => (const Color(0xFFD9D2E3), const Color(0xFFB3A9C2)),
    };
    return Semantics(
      button: true,
      excludeSemantics: true,
      label: switch (state) {
        _NodeState.done => 'Level $number, done',
        _NodeState.current => 'Level $number, play',
        _NodeState.locked => 'Level $number, locked',
      },
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: fill,
            shape: BoxShape.circle,
            border: Border(bottom: BorderSide(color: edge, width: 5)),
            boxShadow: [BoxShadow(color: edge, spreadRadius: 1.5)],
          ),
          alignment: Alignment.center,
          child: switch (state) {
            _NodeState.locked => const Icon(
              Icons.lock_rounded,
              color: Color(0xFF8E83A0),
            ),
            _NodeState.current => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '$number',
                  style: const TextStyle(
                    color: AppColors.ink,
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Text(
                  'PLAY',
                  style: TextStyle(
                    color: AppColors.ink,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1,
                  ),
                ),
              ],
            ),
            _NodeState.done => Text(
              '$number',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.w800,
              ),
            ),
          },
        ),
      ),
    );
  }
}

class _PathPainter extends CustomPainter {
  _PathPainter({required this.from, required this.to, required this.done});

  final Offset from, to;
  final bool done;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = done ? AppColors.primary : AppColors.panelBorder
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 5;
    const step = 14.0;
    final length = (to - from).distance;
    final dir = (to - from) / length;
    for (var d = 0.0; d < length; d += step) {
      canvas.drawCircle(from + dir * d, 3.5, paint);
    }
  }

  @override
  bool shouldRepaint(_PathPainter old) =>
      old.from != from || old.to != to || old.done != done;
}
