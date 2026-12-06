import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/shell.dart' show RedDot;
import '../../app/widgets/coin_pill.dart';
import '../../core/meta/meta_rules.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/player_data.dart' show Reward;
import '../checkin/checkin_dialog.dart';
import '../daily_challenge/daily_screen.dart' show RewardDialog;
import '../settings/settings_dialog.dart';
import 'level_chest.dart';
import 'mascot.dart';
import 'scenery.dart';

/// What the Journey remembers during one app session: whether today's
/// check-in popup was already offered, and which level the mascot stood at
/// (so it hops when the player has moved on).
class JourneySession {
  bool checkInOffered = false;
  int? mascotAt;
}

final journeySessionProvider = Provider<JourneySession>(
  (ref) => JourneySession(),
);

/// The Journey: a winding path of level nodes over a scenic backdrop,
/// level 1 at the bottom. Done levels show their stars, the current one a
/// PLAY button with the mascot beside it, later ones a padlock. A gate ends
/// each chapter and names the next one. Every session starts here.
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
      _rowOf(
                ref.read(chaptersProvider),
                ref.read(progressProvider).currentIndex,
              ) *
              rowHeight -
          180,
    ),
  );

  /// The path's rows, from the bottom: each chapter's levels, then its gate.
  static List<_Row> _rows(List<Chapter> chapters) => [
    for (final c in chapters) ...[
      for (var i = 0; i < c.levels.length; i++) _Row.level(c.first + i),
      _Row.gate(c),
    ],
  ];

  /// The row of level [index] (levels plus the gates below it).
  static int _rowOf(List<Chapter> chapters, int index) =>
      index + chapters.where((c) => c.first + c.levels.length <= index).length;

  @override
  void initState() {
    super.initState();
    // Once a day on opening: offer the check-in if today isn't claimed.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final session = ref.read(journeySessionProvider);
      if (!mounted || session.checkInOffered) return;
      session.checkInOffered = true;
      if (ref.read(claimablesProvider).checkIn) _openCheckIn();
      _showPrizes(); // any that arrived before the Journey opened
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  bool _showingPrizes = false;

  /// Shows weekly prizes from the server (their coins are already added).
  Future<void> _showPrizes() async {
    final prizes = ref.read(prizePopupsProvider);
    if (_showingPrizes || prizes.isEmpty || !mounted) return;
    _showingPrizes = true;
    ref.read(prizePopupsProvider.notifier).clear();
    final coins = prizes.fold(0, (sum, p) => sum + p.coins);
    final best = prizes.first;
    await showDialog<void>(
      context: context,
      builder: (_) => RewardDialog(
        title: 'Weekly prize!',
        reward: Reward(coins),
        note: best.rank == null
            ? null
            : 'You finished #${best.rank} on the weekly leaderboard.',
      ),
    );
    _showingPrizes = false;
  }

  void _openCheckIn() =>
      showDialog<void>(context: context, builder: (_) => const CheckInDialog());

  void _open(int index) {
    final progress = ref.read(progressProvider);
    if (!progress.isUnlocked(index)) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('Finish level $index first.')));
      return;
    }
    context.push('/play/$index');
  }

  /// One row of the path. On a tablet the path keeps a phone-like width
  /// in the middle of the screen; the scenery still fills it.
  Widget _band(Widget row) => Center(
    child: SizedBox(
      width: math.min(MediaQuery.sizeOf(context).width, AppLayout.contentWidth),
      height: rowHeight,
      child: row,
    ),
  );

  @override
  Widget build(BuildContext context) {
    // Weekly prizes claimed from the server: show them as they arrive.
    ref.listen(prizePopupsProvider, (_, next) {
      if (next.isNotEmpty) _showPrizes();
    });
    final progress = ref.watch(progressProvider);
    final claimables = ref.watch(claimablesProvider);
    final player = progress.player;
    final repo = ref.watch(playerRepositoryProvider);
    final levels = progress.levels;
    final current = progress.currentIndex;
    final allDone = progress.isDone(levels.length - 1);
    final chapters = ref.watch(chaptersProvider);
    final rows = _rows(chapters);
    final chapter = chapters.lastWhere(
      (c) => c.first <= current,
      orElse: () => chapters.first,
    );

    // The mascot hops when it stands at a new level.
    final session = ref.read(journeySessionProvider);
    final hop = session.mascotAt != current;
    session.mascotAt = current;

    return Scaffold(
      backgroundColor: context.colors.background,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 4, 6),
              child: Row(
                children: [
                  // On a narrow phone the title shrinks rather than being
                  // cut off.
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Bead Bloom',
                        maxLines: 1,
                        style: TextStyle(
                          color: context.colors.accent,
                          fontSize: AppText.title,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  CoinPill(coins: player.coins),
                  IconButton(
                    tooltip: 'Daily Check-in',
                    onPressed: _openCheckIn,
                    icon: RedDot(
                      show: claimables.checkIn,
                      child: const Icon(Icons.event_available_rounded),
                    ),
                  ),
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
            Semantics(
              button: true,
              label: 'Chapters',
              child: GestureDetector(
                key: const Key('open-chapters'),
                onTap: () => context.push('/chapters'),
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 16),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: context.colors.surface,
                    borderRadius: BorderRadius.circular(AppRadius.card),
                    border: Border.all(color: context.colors.border),
                    boxShadow: context.colors.cardShadow,
                  ),
                  child: Row(
                    children: [
                      RedDot(
                        show: claimables.chapterGifts,
                        child: Icon(
                          Icons.menu_book_rounded,
                          color: context.colors.accent,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Chapter ${chapter.number} · ${chapter.name}',
                              key: const Key('journey-chapter'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: context.colors.ink,
                                fontWeight: FontWeight.w700,
                                fontSize: AppText.body,
                              ),
                            ),
                            Row(
                              children: [
                                const Icon(
                                  Icons.star_rounded,
                                  color: AppColors.gold,
                                  size: 16,
                                ),
                                Text(
                                  ' ${player.totalStars}/${levels.length * 3}',
                                  style: TextStyle(
                                    color: context.colors.inkSoft,
                                    fontSize: AppText.label,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Flexible(
                                  child: Text(
                                    '${levels.where((l) => player.isDone(l.id)).length}'
                                    '/${levels.length} pictures',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: context.colors.inkSoft,
                                      fontSize: AppText.label,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        color: context.colors.inkSoft,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(painter: SceneryPainter(context.colors)),
                  ),
                  ListView.builder(
                    controller: _scroll,
                    reverse: true, // level 1 at the bottom, the path climbs
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    itemCount: rows.length,
                    itemExtent: rowHeight,
                    itemBuilder: (context, row) {
                      final r = rows[row];
                      final gate = r.chapter;
                      if (gate != null) {
                        final next = gate.number < chapters.last.number
                            ? chapterName(gate.number + 1)
                            : null;
                        return _band(
                          _ChapterGate(
                            number: gate.number,
                            x: _pathX(row),
                            label: next == null
                                ? 'More chapters coming soon'
                                : 'Chapter ${gate.number + 1} · $next',
                            open: gate.isComplete(player),
                            gift: gate.giftClaimable(player),
                            isLast: row == rows.length - 1,
                            nextX: _pathX(row + 1),
                            onTap: () => context.push('/chapters'),
                          ),
                        );
                      }
                      final i = r.level!;
                      return _band(
                        _LevelNode(
                          index: i,
                          x: _pathX(row),
                          nextX: _pathX(row + 1),
                          name: levels[i].name,
                          stars: player.starsFor(levels[i].id),
                          state: progress.isDone(i)
                              ? _NodeState.done
                              : i == current
                              ? _NodeState.current
                              : _NodeState.locked,
                          inProgress: repo.hasGame(levels[i].id),
                          brain: isBrainLevel(i),
                          isLast: false,
                          mascot: i == current && !allDone,
                          hop: hop,
                          onTap: () => _open(i),
                        ),
                      );
                    },
                  ),
                  // The level chest: fills with new pictures.
                  const Positioned(
                    right: 10,
                    bottom: 12,
                    child: LevelChestButton(),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One row of the Journey path: a level, or the gate that ends a chapter.
class _Row {
  const _Row.level(int this.level) : chapter = null;
  const _Row.gate(Chapter this.chapter) : level = null;

  final int? level;
  final Chapter? chapter;
}

/// Ends a chapter's path and names the next chapter. It opens when the
/// chapter is done, showing a gift while the chapter gift is unclaimed.
class _ChapterGate extends StatelessWidget {
  const _ChapterGate({
    required this.number,
    required this.x,
    required this.nextX,
    required this.label,
    required this.open,
    required this.gift,
    required this.isLast,
    required this.onTap,
  });

  final int number;
  final double x;
  final double nextX;
  final String label;
  final bool open;
  final bool gift;
  final bool isLast;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) => Stack(
        children: [
          if (!isLast)
            Positioned.fill(
              child: CustomPaint(
                painter: _PathPainter(
                  from: Offset(box.maxWidth * x, box.maxHeight / 2),
                  to: Offset(
                    box.maxWidth * nextX,
                    box.maxHeight / 2 - box.maxHeight,
                  ),
                  done: open,
                  colors: context.colors,
                ),
              ),
            ),
          Positioned(
            left: box.maxWidth * x - 90,
            width: 180,
            top: 14,
            child: Semantics(
              button: true,
              label: '$label, ${open ? 'open' : 'locked'}',
              excludeSemantics: true,
              child: GestureDetector(
                key: Key('chapter-gate-$number'),
                onTap: onTap,
                child: Column(
                  children: [
                    Container(
                      width: 96,
                      height: 72,
                      decoration: BoxDecoration(
                        color: open
                            ? AppColors.gold
                            : context.colors.surfaceAlt,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(48),
                          bottom: Radius.circular(8),
                        ),
                        border: Border.all(
                          color: open
                              ? AppColors.goldEdge
                              : context.colors.border,
                          width: 3,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        !open
                            ? Icons.lock_rounded
                            : gift
                            ? Icons.card_giftcard_rounded
                            : Icons.flag_rounded,
                        color: open ? AppColors.onGold : context.colors.inkSoft,
                        size: 30,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      decoration: BoxDecoration(
                        color: context.colors.surface.withValues(alpha: 0.85),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: context.colors.inkSoft,
                          fontWeight: FontWeight.w700,
                          fontSize: AppText.label,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

enum _NodeState { done, current, locked }

/// Horizontal position of path row [i] (0..1).
double _pathX(int i) => 0.5 + 0.26 * math.sin(i * math.pi / 2.5);

class _LevelNode extends StatelessWidget {
  const _LevelNode({
    required this.index,
    required this.x,
    required this.nextX,
    required this.name,
    required this.stars,
    required this.state,
    required this.inProgress,
    required this.isLast,
    required this.onTap,
    this.mascot = false,
    this.hop = false,
    this.brain = false,
  });

  final int index;

  /// A brain level (a tap limit): a purple badge on the node.
  final bool brain;

  /// Across the screen (0 to 1): this node, and the row above it.
  final double x;
  final double nextX;
  final String name;
  final int stars;
  final _NodeState state;
  final bool inProgress;
  final bool isLast;
  final VoidCallback onTap;

  /// The mascot stands beside this (the current) level.
  final bool mascot;
  final bool hop;

  @override
  Widget build(BuildContext context) {
    final current = state == _NodeState.current;
    final size = current ? 84.0 : 64.0;
    return LayoutBuilder(
      builder: (context, box) {
        final x = box.maxWidth * this.x;
        final nextX = box.maxWidth * this.nextX;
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
                    colors: context.colors,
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
                      color: context.colors.surface.withValues(alpha: 0.85),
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
                                      : context.colors.border,
                                ),
                            ],
                          )
                        : Text(
                            current && inProgress ? 'Continue' : name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: state == _NodeState.locked
                                  ? context.colors.inkSoft.withValues(
                                      alpha: 0.6,
                                    )
                                  : context.colors.ink,
                              fontWeight: FontWeight.w600,
                              fontSize: AppText.label,
                            ),
                          ),
                  ),
                ],
              ),
            ),
            if (brain)
              Positioned(
                left: x + size / 2 - 22,
                top: (box.maxHeight - size) / 2 - 12,
                child: IgnorePointer(
                  child: Container(
                    key: Key('brain-$index'),
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFF6B3FBF),
                      border: Border.all(color: Colors.white, width: 2),
                    ),
                    child: const Icon(
                      Icons.psychology_rounded,
                      color: Colors.white,
                      size: 16,
                    ),
                  ),
                ),
              ),
            if (mascot)
              Positioned(
                // Beside the node, on the side with more room.
                left: x > box.maxWidth * 0.55
                    ? x - size / 2 - 60
                    : x + size / 2 + 4,
                top: (box.maxHeight - size) / 2 + size - 62,
                child: Mascot(hop: hop),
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
      _NodeState.done => (context.colors.primary, context.colors.primaryEdge),
      _NodeState.current => (AppColors.gold, AppColors.goldEdge),
      _NodeState.locked => (
        context.colors.locked,
        Color.lerp(context.colors.locked, context.colors.inkSoft, 0.35)!,
      ),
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
            _NodeState.locked => Icon(
              Icons.lock_rounded,
              color: context.colors.inkSoft,
            ),
            _NodeState.current => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '$number',
                  style: const TextStyle(
                    color: AppColors.onGold,
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Text(
                  'PLAY',
                  style: TextStyle(
                    color: AppColors.onGold,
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
  _PathPainter({
    required this.from,
    required this.to,
    required this.done,
    required this.colors,
  });

  final Offset from, to;
  final bool done;
  final AppPalette colors;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = done ? colors.primary : colors.slotLine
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
      old.from != from ||
      old.to != to ||
      old.done != done ||
      old.colors != colors;
}
