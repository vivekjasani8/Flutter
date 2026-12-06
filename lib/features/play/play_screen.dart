import 'dart:async';

import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/widgets/coin_pill.dart';
import '../../app/widgets/game_dialog.dart';
import '../../core/analytics.dart';
import '../../core/meta/meta_rules.dart';
import '../../core/theme/tokens.dart';
import '../../data/ads/ads.dart' show AdReward;
import '../../data/models/player_data.dart';
import '../../data/sync/online_sync.dart' show PendingCompletion;
import '../../engine/engine.dart';
import '../../game/bead_art.dart' show BeadColors;
import '../../game/bead_game.dart';
import '../settings/settings_dialog.dart';
import '../share/share_picture.dart';
import '../shop/tool_dialog.dart';
import '../shop/tool_icons.dart';
import 'confetti.dart';

/// The gameplay screen: a top bar, a one-line instruction, and the board.
///
/// A level left unfinished resumes exactly as it was: the board is saved
/// after every move. Level 1 runs the tutorial for new players.
class PlayScreen extends ConsumerStatefulWidget {
  /// A Journey level.
  const PlayScreen({super.key, required int this.index}) : date = null;

  /// The daily challenge of [date].
  const PlayScreen.daily({super.key, required DateTime this.date})
    : index = null;

  final int? index;
  final DateTime? date;

  @override
  ConsumerState<PlayScreen> createState() => _PlayScreenState();
}

class _PlayScreenState extends ConsumerState<PlayScreen> {
  late BeadBoardGame _game;

  /// Play time: earlier sessions of this level plus this one. Sent with
  /// the completion so the server can check it was humanly possible.
  Duration _timeBefore = Duration.zero;
  final _clock = Stopwatch();
  Duration get _playTime => _timeBefore + _clock.elapsed;
  late String _status;
  String? _message;
  Timer? _messageTimer;

  /// The win, recorded the moment the picture is complete, before the win
  /// zoom: leaving or the app closing mid-celebration keeps it.
  Future<LevelReward>? _won;
  double _lastScale = 1;

  /// The first undo in a level is free; later ones cost coins.
  bool _freeUndoUsed = false;

  /// The level being played: a Journey level, or the day's daily puzzle
  /// (its art and seed come from the date).
  late final LevelDef _level = widget.date == null
      ? ref.read(levelsProvider)[widget.index!]
      : dailyLevel(widget.date!, ref.read(levelsProvider));

  bool get _isDaily => widget.date != null;

  @override
  void initState() {
    super.initState();
    final saved = ref.read(playerRepositoryProvider).loadGame(_level.id);
    _start(saved);
    _log('level_start', {'resumed': saved == null ? 0 : 1});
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
    if (!_game.puzzle.isSolved) {
      _log('level_quit', {'taps': _game.puzzle.placements});
    }
    super.dispose();
  }

  /// Read once (on level_start in initState): the screen also logs while
  /// closing, when providers are no longer safe to read.
  late final GameAnalytics _analytics = ref.read(analyticsProvider);

  /// Logs an analytics event about this level.
  void _log(String event, [Map<String, Object> params = const {}]) => _analytics
      .log(event, {'level': _level.id, 'daily': _isDaily ? 1 : 0, ...params});

  /// Starts the level, from [saved] if given, else from a fresh scramble.
  void _start(Puzzle? saved) {
    final player = ref.read(playerProvider);
    final repo = ref.read(playerRepositoryProvider);
    _freeUndoUsed = false;
    _won = null;
    _timeBefore = saved == null ? Duration.zero : repo.loadElapsed(_level.id);
    _clock
      ..reset()
      ..start();
    _game = BeadBoardGame(
      level: _level,
      puzzle: saved,
      feedback: ref.read(feedbackProvider),
      expandSlots: ref.read(configProvider).expandSlots,
      symbols: ref.read(settingsProvider).colorBlind,
      // The hand follows the board, so it can pick up a resumed game too.
      tutorial: widget.index == 0 && !player.tutorialDone,
      events: GameEvents(
        onStatus: (s) {
          if (mounted) setState(() => _status = s);
        },
        onMessage: _showMessage,
        onSolved: (outcome) => unawaited(_celebrate(outcome)),
        onBoardChanged: (puzzle) {
          if (puzzle.isSolved) {
            _won ??= _recordWin(
              LevelOutcome(
                taps: puzzle.placements,
                par: _level.difficulty.parTaps,
                toolsUsed: puzzle.toolsUsed,
              ),
            );
            return;
          }
          unawaited(repo.saveGame(puzzle));
          unawaited(repo.saveElapsed(_level.id, _playTime));
        },
        onTutorialDone: () =>
            ref.read(playerProvider.notifier).markTutorialDone(),
        onExpandRequested: () => unawaited(_offerExpand()),
        onStorageFull: () => unawaited(_offerExpand(full: true)),
      ),
    );
    _status = _game.statusText();
  }

  /// Offers Expand (30 more slots, once per level) for coins, or free for
  /// watching a rewarded ad.
  Future<void> _offerExpand({bool full = false}) async {
    if (!_game.puzzle.canExpand) return;
    if (full) _log('tray_full');
    final config = ref.read(configProvider);
    final ads = ref.read(adsProvider);
    final adReady = ads.enabled && ref.read(rewardedReadyProvider);
    final choice = await showDialog<_PayWith>(
      context: context,
      builder: (context) => GameDialog(
        title: full ? 'Storage is full' : 'Expand storage',
        actions: [
          PrimaryButton(
            key: const Key('expand-coins'),
            label: 'Expand · ${config.expandPrice}',
            leading: const CoinIcon(size: 20),
            onPressed: () => Navigator.pop(context, _PayWith.coins),
          ),
          if (adReady)
            PrimaryButton(
              key: const Key('expand-ad'),
              label: 'Watch an ad: free',
              leading: const Icon(
                Icons.smart_display_rounded,
                color: AppColors.ink,
              ),
              color: AppColors.gold,
              edge: AppColors.goldEdge,
              foreground: AppColors.ink,
              onPressed: () => Navigator.pop(context, _PayWith.ad),
            ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Not now'),
          ),
        ],
        child: Text(
          '${full ? 'Place some beads on the board, or ' : ''}'
          'add ${config.expandSlots} storage slots for this level.',
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.ink, fontSize: AppText.body),
        ),
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == _PayWith.ad) {
      if (!await ads.watch(AdReward.freeExpand)) {
        _showMessage('The ad didn’t finish, so storage stays as it is.');
        return;
      }
      if (mounted && _game.expandStorage()) _log('expand_ad');
      return;
    }
    if (ref.read(playerProvider).coins < config.expandPrice) {
      _showMessage('Not enough coins to expand storage.');
      return;
    }
    // Coins go only once the slots are really added.
    if (!_game.expandStorage()) return;
    ref.read(playerProvider.notifier).spendCoins(config.expandPrice);
    _log('expand_bought');
  }

  Future<void> _openTool(ToolType tool) async {
    final chosen = await showDialog<ToolType>(
      context: context,
      builder: (_) => ToolDialog(initial: tool, canUse: _game.canUseTool),
    );
    if (chosen == null || !mounted) return;
    // Spend the tool only if it actually did something on the board.
    if ((ref.read(playerProvider).tools[chosen] ?? 0) > 0 &&
        _game.useTool(chosen)) {
      ref.read(playerProvider.notifier).useTool(chosen);
      _log('tool_used', {'tool': chosen.key});
    }
  }

  Future<void> _undo() async {
    if (!_game.canUndo) {
      _showMessage('Nothing to undo yet.');
      return;
    }
    if (!_freeUndoUsed) {
      if (_game.undo()) setState(() => _freeUndoUsed = true);
      return;
    }
    final price = ref.read(configProvider).undoPrice;
    final ok = await confirmDialog(
      context,
      title: 'Undo',
      message: 'Take back your last move?',
      confirm: 'Undo · $price',
      leading: const CoinIcon(size: 20),
    );
    if (!ok || !mounted || !_game.canUndo) return;
    if (!ref.read(playerProvider.notifier).spendCoins(price)) {
      _showMessage('Not enough coins to undo.');
      return;
    }
    _game.undo();
  }

  void _openSettings() => showDialog<void>(
    context: context,
    builder: (_) => SettingsDialog(onRestart: () => unawaited(_restart())),
  );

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

  /// Records the win: stars, coins and the next level first (at once, on
  /// the move that completes the picture), then the saved board goes.
  /// Everything it needs is read now, so it finishes even if the player
  /// leaves meanwhile.
  Future<LevelReward> _recordWin(LevelOutcome outcome) async {
    _log('level_complete', {
      'taps': outcome.taps,
      'stars': outcome.stars,
      'tools_used': outcome.toolsUsed,
      'duration_s': _playTime.inSeconds,
    });
    if (_isDaily) _log('daily_complete', {'date': dayKey(widget.date!)});
    final repo = ref.read(playerRepositoryProvider);
    final notifier = ref.read(playerProvider.notifier);
    final queue = ref.read(completionQueueProvider);
    final sync = ref.read(onlineSyncProvider);
    final LevelReward reward;
    if (_isDaily) {
      final coins = notifier.completeDaily(widget.date!);
      reward = LevelReward(
        coins: coins,
        stars: outcome.stars,
        firstClear: coins > 0,
        newBest: false,
      );
    } else {
      reward = notifier.completeLevel(_level.id, outcome.stars);
    }
    await repo.clearGame(_level.id);
    if (!_isDaily) {
      // For the leaderboards: queued on the phone, sent when online.
      await queue.add(
        PendingCompletion(
          levelId: _level.id,
          taps: outcome.taps,
          toolsUsed: outcome.toolsUsed,
          durationMs: _playTime.inMilliseconds,
        ),
      );
      unawaited(sync?.flush());
    }
    return reward;
  }

  /// After the win zoom: the Level complete popup.
  Future<void> _celebrate(LevelOutcome outcome) async {
    final reward = await (_won ??= _recordWin(outcome));
    if (!mounted) return;
    final index = widget.index;
    final hasNext =
        index != null && index + 1 < ref.read(levelsProvider).length;
    final p = _game.puzzle;
    final colors = [
      for (final c in {
        for (var id = 0; id < p.beadCount; id++) p.colorOfBead(id),
      })
        BeadColors.of(c),
    ];
    final ads = ref.read(adsProvider);
    final adReady = ref.read(rewardedReadyProvider);
    final choice = await showDialog<AfterLevel>(
      context: context,
      barrierDismissible: false,
      builder: (context) => Stack(
        fit: StackFit.expand,
        children: [
          LevelCompleteDialog(
            title: _isDaily ? 'Daily puzzle done!' : 'Picture complete!',
            levelName: _level.name,
            outcome: outcome,
            reward: reward,
            coins: ref.read(playerProvider).coins,
            hasNext: hasNext,
            backLabel: _isDaily ? 'Back to Daily' : 'Journey',
            onShare: () async {
              if (await sharePicture(_level)) {
                ref.read(playerProvider.notifier).recordShare();
                _log('share_art');
              }
            },
            onDoubleCoins: adReady && ads.enabled
                ? () async {
                    if (!await ads.watch(AdReward.doubleCoins)) return false;
                    ref.read(playerProvider.notifier).addCoins(reward.coins);
                    return true;
                  }
                : null,
          ),
          if (!MediaQuery.of(context).disableAnimations)
            ConfettiBurst(colors: colors, seed: _level.seed),
        ],
      ),
    );
    if (!mounted) return;
    // Moving on from a Journey level: now and then an ad (never mid-level).
    if (index != null) {
      await ads.afterLevel(index);
      if (!mounted) return;
    }
    switch (choice) {
      case AfterLevel.next:
        context.pushReplacement('/play/${index! + 1}');
      case AfterLevel.replay:
        setState(() => _start(null));
      case AfterLevel.journey || null:
        _leave();
    }
  }

  @override
  Widget build(BuildContext context) {
    // Colour-blind mode can be switched on from Settings mid-level.
    ref.listen(
      settingsProvider.select((s) => s.colorBlind),
      (_, on) => _game.symbols = on,
    );
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            _TopBar(
              title: _isDaily
                  ? 'Daily · ${_shortDate(widget.date!)}'
                  : 'Lv.${widget.index! + 1}  ${_level.name}',
              par: _level.difficulty.parTaps,
              coins: ref.watch(playerProvider).coins,
              onBack: _leave,
              onSettings: _openSettings,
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
            // On a tablet the buttons stay together under the board.
            ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppLayout.contentWidth,
              ),
              child: _ActionBar(
                tools: ref.watch(playerProvider).tools,
                canUndo: _game.canUndo,
                undoLabel: _freeUndoUsed
                    ? '${ref.watch(configProvider).undoPrice}'
                    : 'Free',
                onUndo: () => unawaited(_undo()),
                onHint: () {
                  if (_game.showHint() != null) _log('hint_used');
                },
                onTool: (t) => unawaited(_openTool(t)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _shortDate(DateTime d) =>
    '${const ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][d.month - 1]} ${d.day}';

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.title,
    required this.par,
    required this.coins,
    required this.onBack,
    required this.onSettings,
  });

  final String title;
  final int par;
  final int coins;
  final VoidCallback onBack, onSettings;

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
                  title,
                  maxLines: 1,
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
          CoinPill(coins: coins),
          IconButton(
            tooltip: 'Settings',
            onPressed: onSettings,
            icon: const Icon(Icons.settings_rounded),
          ),
        ],
      ),
    );
  }
}

/// Undo, Hint and the three tools, under the board.
class _ActionBar extends StatelessWidget {
  const _ActionBar({
    required this.tools,
    required this.canUndo,
    required this.undoLabel,
    required this.onUndo,
    required this.onHint,
    required this.onTool,
  });

  final Map<ToolType, int> tools;
  final bool canUndo;
  final String undoLabel;
  final VoidCallback onUndo, onHint;
  final void Function(ToolType tool) onTool;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _RoundAction(
            label: 'Undo',
            badge: undoLabel,
            dim: !canUndo,
            onTap: onUndo,
            child: const Icon(
              Icons.undo_rounded,
              color: AppColors.secondaryText,
            ),
          ),
          _RoundAction(
            label: 'Hint',
            onTap: onHint,
            fill: AppColors.gold,
            edge: AppColors.goldEdge,
            child: const Icon(
              Icons.lightbulb_outline_rounded,
              color: AppColors.ink,
            ),
          ),
          for (final t in ToolType.values)
            _RoundAction(
              label: t.title,
              badge: (tools[t] ?? 0) > 0 ? '${tools[t]}' : '+',
              onTap: () => onTool(t),
              child: t.icon(size: 26),
            ),
        ],
      ),
    );
  }
}

class _RoundAction extends StatelessWidget {
  const _RoundAction({
    required this.label,
    required this.onTap,
    required this.child,
    this.badge,
    this.dim = false,
    this.fill = AppColors.secondary,
    this.edge = AppColors.secondaryText,
  });

  final String label;
  final VoidCallback onTap;
  final Widget child;
  final String? badge;
  final bool dim;
  final Color fill, edge;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: badge == null ? label : '$label, $badge',
      excludeSemantics: true,
      child: GestureDetector(
        key: Key('action-$label'),
        onTap: onTap,
        child: Opacity(
          opacity: dim ? 0.45 : 1,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 50,
                    height: 50,
                    decoration: BoxDecoration(
                      color: fill,
                      shape: BoxShape.circle,
                      border: Border(bottom: BorderSide(color: edge, width: 3)),
                    ),
                    alignment: Alignment.center,
                    child: child,
                  ),
                  if (badge != null)
                    Positioned(
                      right: -6,
                      top: -4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: badge == '+'
                              ? AppColors.gold
                              : const Color(0xFFE0443E),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.white, width: 1.5),
                        ),
                        child: Text(
                          badge!,
                          style: TextStyle(
                            color: badge == '+' ? AppColors.ink : Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: const TextStyle(
                  color: AppColors.ink,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

enum AfterLevel { next, replay, journey }

enum _PayWith { coins, ad }

/// The Level Complete popup: stars, coins earned (the coin pill counts up
/// to the new total), and what to do next. The screen shows confetti over
/// it; the board has already grown the finished picture to fill the screen.
class LevelCompleteDialog extends StatefulWidget {
  const LevelCompleteDialog({
    super.key,
    required this.levelName,
    required this.outcome,
    required this.reward,
    required this.coins,
    required this.hasNext,
    this.title = 'Picture complete!',
    this.backLabel = 'Journey',
    this.onShare,
    this.onDoubleCoins,
  });

  final String title;
  final String backLabel;

  /// Shares the finished picture (also a Daily Task).
  final Future<void> Function()? onShare;

  /// Plays a rewarded ad and, if it was watched through, pays the coins
  /// once more. Null: no ad to offer.
  final Future<bool> Function()? onDoubleCoins;
  final String levelName;
  final LevelOutcome outcome;
  final LevelReward reward;
  final int coins;
  final bool hasNext;

  @override
  State<LevelCompleteDialog> createState() => _LevelCompleteDialogState();
}

class _LevelCompleteDialogState extends State<LevelCompleteDialog> {
  bool _doubled = false;
  bool _watching = false;
  String? _note;

  Future<void> _double() async {
    final watch = widget.onDoubleCoins;
    if (watch == null || _watching || _doubled) return;
    setState(() => _watching = true);
    final earned = await watch();
    if (!mounted) return;
    setState(() {
      _watching = false;
      _doubled = earned;
      _note = earned ? null : 'The ad didn’t finish, so no extra coins.';
    });
  }

  @override
  Widget build(BuildContext context) {
    return PopIn(child: _frame(context));
  }

  Widget _frame(BuildContext context) {
    final LevelCompleteDialog(
      :title,
      :levelName,
      :outcome,
      :reward,
      :hasNext,
      :backLabel,
      :onShare,
    ) = widget;
    final paid = reward.coins * (_doubled ? 2 : 1);
    final coins = widget.coins + (_doubled ? reward.coins : 0);
    final offerAd =
        widget.onDoubleCoins != null && reward.coins > 0 && !_doubled;
    return Dialog(
      backgroundColor: AppColors.popup,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.popup),
      ),
      // Scrolls rather than overflows on a small phone with large text.
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              style: const TextStyle(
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
            // A big balance shrinks the row instead of overflowing it.
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CoinIcon(size: 26),
                  const SizedBox(width: 8),
                  Text(
                    paid > 0 ? '+$paid' : 'No new coins',
                    key: const Key('reward'),
                    style: const TextStyle(
                      color: AppColors.ink,
                      fontSize: AppText.popupTitle,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(width: 12),
                  TweenAnimationBuilder<int>(
                    tween: IntTween(
                      begin: widget.coins - reward.coins,
                      end: coins,
                    ),
                    duration: const Duration(milliseconds: 900),
                    curve: Curves.easeOutCubic,
                    builder: (_, shown, _) => CoinPill(coins: shown),
                  ),
                ],
              ),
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
            if (offerAd) ...[
              const SizedBox(height: 12),
              FilledButton(
                key: const Key('double-coins'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.gold,
                  foregroundColor: AppColors.ink,
                  minimumSize: const Size.fromHeight(44),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.button),
                    side: const BorderSide(color: AppColors.goldEdge),
                  ),
                ),
                onPressed: _watching ? null : _double,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.smart_display_rounded, size: 20),
                    const SizedBox(width: 8),
                    // Shrinks to fit a small phone or large text.
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'Watch an ad: +${reward.coins} more',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (_note != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  _note!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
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
                    child: Text(backLabel),
                  ),
                ),
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.pop(context, AfterLevel.replay),
                    child: const Text('Replay'),
                  ),
                ),
                if (onShare != null)
                  Expanded(
                    child: TextButton.icon(
                      key: const Key('share'),
                      onPressed: onShare,
                      icon: const Icon(Icons.share_rounded, size: 18),
                      label: const Text('Share'),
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
