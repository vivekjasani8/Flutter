import 'dart:async';

import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/widgets/coin_pill.dart';
import '../../app/widgets/game_dialog.dart';
import '../../core/analytics.dart';
import '../../core/feedback.dart';
import '../../core/meta/meta_rules.dart';
import '../../core/theme/tokens.dart';
import '../../data/ads/ads.dart' show AdReward;
import '../../data/models/player_data.dart';
import '../../data/sync/online_sync.dart' show PendingCompletion;
import '../../engine/engine.dart';
import '../../game/bead_art.dart' show BeadArt, BeadColors;
import '../../game/bead_game.dart';
import '../journey/level_chest.dart' show ChestProgress;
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

  /// The colour-done pill over the board: the colour just finished and how
  /// many are left ([serial] restarts the pop-in for each new colour).
  ({int color, int left, int serial})? _colorDone;
  Timer? _colorDoneTimer;
  int _colorDoneSerial = 0;

  /// The win, recorded the moment the picture is complete, before the win
  /// zoom: leaving or the app closing mid-celebration keeps it.
  Future<LevelReward>? _won;
  double _lastScale = 1;

  /// The first undo in a level is free; later ones cost coins.
  bool _freeUndoUsed = false;

  /// The placement streak (the badge on the board) and the last callout
  /// ("Great!"), shown for a moment at a milestone.
  int _combo = 0;
  ({String word, int combo, int serial})? _callout;
  Timer? _calloutTimer;
  int _calloutSerial = 0;

  /// The level being played: a Journey level, or the day's daily puzzle
  /// (its art and seed come from the date).
  late final LevelDef _level = widget.date == null
      ? ref.read(levelsProvider)[widget.index!]
      : dailyLevel(widget.date!, ref.read(levelsProvider));

  bool get _isDaily => widget.date != null;

  /// Brain levels have a tap limit (from chapter 2, one per chapter).
  bool get _isBrain => widget.index != null && isBrainLevel(widget.index!);

  @override
  void initState() {
    super.initState();
    final saved = ref.read(playerRepositoryProvider).loadGame(_level.id);
    _start(saved);
    _log('level_start', {'resumed': saved == null ? 0 : 1});
    if (saved == null && _isBrain) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_brainIntro());
      });
    }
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
    _colorDoneTimer?.cancel();
    _calloutTimer?.cancel();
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
    _colorDone = null;
    _callout = null;
    final puzzle = saved ?? Puzzle.fromLevel(_level);
    // A new brain level gets its limit (a game saved before brain levels
    // existed plays on without one).
    if (_isBrain && puzzle.tapLimit == null && puzzle.placements == 0) {
      puzzle.tapLimit = brainTapLimit(_level.difficulty.parTaps);
    }
    _combo = puzzle.combo;
    _timeBefore = saved == null ? Duration.zero : repo.loadElapsed(_level.id);
    _clock
      ..reset()
      ..start();
    _game = BeadBoardGame(
      level: _level,
      puzzle: puzzle,
      feedback: ref.read(feedbackProvider),
      expandSlots: ref.read(configProvider).expandSlots,
      symbols: ref.read(settingsProvider).colorBlind,
      autoFill: _autoFill(ref.read(settingsProvider).autoFill),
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
                bestCombo: puzzle.bestCombo,
              ),
            );
            return;
          }
          // The star meter follows every tap.
          if (mounted) setState(() {});
          unawaited(repo.saveGame(puzzle));
          unawaited(repo.saveElapsed(_level.id, _playTime));
        },
        onTutorialDone: () =>
            ref.read(playerProvider.notifier).markTutorialDone(),
        onExpandRequested: () => unawaited(_offerExpand()),
        onStorageFull: () => unawaited(_offerExpand(full: true)),
        onColorDone: _showColorDone,
        onCombo: _onCombo,
        onOutOfTaps: () => unawaited(_offerTaps()),
      ),
    );
    _status = _game.statusText();
  }

  /// Auto-fill is always on unless the game offers the setting.
  bool _autoFill(bool setting) =>
      setting || !ref.read(configProvider).featureManualStorage;

  /// Shows the colour-done pill for a moment.
  void _showColorDone(int color, int left) {
    if (!mounted) return;
    _colorDoneTimer?.cancel();
    setState(
      () => _colorDone = (color: color, left: left, serial: ++_colorDoneSerial),
    );
    _colorDoneTimer = Timer(const Duration(milliseconds: 1700), () {
      if (mounted) setState(() => _colorDone = null);
    });
  }

  /// The streak changed: the badge follows, and a milestone gets a callout
  /// with a chime.
  void _onCombo(int combo) {
    if (!mounted) return;
    final word = combo > _combo && !_game.puzzle.isSolved
        ? comboWord(combo)
        : null;
    setState(() => _combo = combo);
    if (word == null) return;
    ref.read(feedbackProvider)
      ..play(Sfx.combo)
      ..haptic(Haptic.light);
    _calloutTimer?.cancel();
    setState(
      () => _callout = (word: word, combo: combo, serial: ++_calloutSerial),
    );
    _calloutTimer = Timer(const Duration(milliseconds: 1300), () {
      if (mounted) setState(() => _callout = null);
    });
  }

  /// A brain level starts: the limit, and how it works.
  Future<void> _brainIntro() => showDialog<void>(
    context: context,
    builder: (context) => GameDialog(
      title: 'Brain level',
      actions: [
        PrimaryButton(
          key: const Key('brain-go'),
          label: 'Let’s go!',
          onPressed: () => Navigator.pop(context),
        ),
      ],
      child: Column(
        children: [
          const _BrainBadge(size: 64),
          const SizedBox(height: 12),
          Text(
            'Finish this picture in ${_game.puzzle.tapLimit} taps or fewer.',
            key: const Key('brain-limit'),
            textAlign: TextAlign.center,
            style: TextStyle(
              color: context.colors.ink,
              fontSize: AppText.body,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Plan each move: place whole groups and keep storage for when '
            'you need it. Tools are free taps.',
            textAlign: TextAlign.center,
            style: TextStyle(color: context.colors.inkSoft),
          ),
        ],
      ),
    ),
  );

  /// Out of taps on a brain level: more taps for coins or an ad, or start
  /// again.
  Future<void> _offerTaps() async {
    final config = ref.read(configProvider);
    final ads = ref.read(adsProvider);
    final adReady = ads.enabled && ref.read(rewardedReadyProvider);
    _log('out_of_taps');
    final choice = await showDialog<_PayWith>(
      context: context,
      builder: (context) => GameDialog(
        title: 'Out of taps!',
        actions: [
          PrimaryButton(
            key: const Key('taps-coins'),
            label: '+${config.extraTaps} taps · ${config.extraTapsPrice}',
            leading: const CoinIcon(size: 20),
            onPressed: () => Navigator.pop(context, _PayWith.coins),
          ),
          if (adReady)
            PrimaryButton.gold(
              key: const Key('taps-ad'),
              label: 'Watch an ad: +${config.extraTaps} taps',
              leading: const Icon(Icons.smart_display_rounded),
              onPressed: () => Navigator.pop(context, _PayWith.ad),
            ),
          SoftButton(
            key: const Key('taps-restart'),
            label: 'Start again',
            icon: Icons.replay_rounded,
            onPressed: () => Navigator.pop(context, _PayWith.restart),
          ),
        ],
        child: Column(
          children: [
            const _BrainBadge(size: 56),
            const SizedBox(height: 10),
            Text(
              'You used all ${_game.puzzle.tapLimit} taps. Get '
              '${config.extraTaps} more to finish the picture, or start '
              'again with a new plan.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: context.colors.ink,
                fontSize: AppText.body,
              ),
            ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    switch (choice) {
      case _PayWith.restart:
        await ref.read(playerRepositoryProvider).clearGame(_level.id);
        if (mounted) setState(() => _start(null));
      case _PayWith.ad:
        if (!await ads.watch(AdReward.extraTaps)) {
          _showMessage('The ad didn’t finish, so no extra taps.');
          return;
        }
        if (!mounted) return;
        _game.addTaps(config.extraTaps);
        _log('taps_ad');
      case _PayWith.coins:
        if (!ref
            .read(playerProvider.notifier)
            .spendCoins(config.extraTapsPrice)) {
          _showMessage('Not enough coins for more taps.');
          return;
        }
        _game.addTaps(config.extraTaps);
        _log('taps_bought');
    }
    if (mounted) setState(() {});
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
              leading: const Icon(Icons.smart_display_rounded),
              color: AppColors.gold,
              edge: AppColors.goldEdge,
              foreground: AppColors.onGold,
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
          style: TextStyle(color: context.colors.ink, fontSize: AppText.body),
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
          backgroundColor: context.colors.surface,
          title: const Text('Start this picture again?'),
          content: const Text('The beads go back to a new scramble.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Keep playing'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: context.colors.primary,
              ),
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
      final coins = notifier.completeDaily(
        widget.date!,
        bestCombo: outcome.bestCombo,
      );
      reward = LevelReward(
        coins: coins,
        stars: outcome.stars,
        firstClear: coins > 0,
        newBest: false,
        bestCombo: outcome.bestCombo,
        comboCoins: coins > 0 ? comboBonus(outcome.bestCombo) : 0,
        chestPoints: coins > 0 ? ref.read(playerProvider).chestPoints : null,
      );
    } else {
      reward = notifier.completeLevel(
        _level.id,
        outcome.stars,
        bestCombo: outcome.bestCombo,
      );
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
    // So can auto-fill: turned on, beads waiting in storage drop in.
    ref.listen(
      settingsProvider.select((s) => s.autoFill),
      (_, on) => _game.autoFill = _autoFill(on),
    );
    // The board follows the app's light or dark theme.
    _game.palette = context.colors;
    return Scaffold(
      backgroundColor: context.colors.background,
      body: SafeArea(
        child: Column(
          children: [
            _TopBar(
              title: _isDaily
                  ? 'Daily · ${_shortDate(widget.date!)}'
                  : 'Lv.${widget.index! + 1}  ${_level.name}',
              par: _level.difficulty.parTaps,
              taps: _game.puzzle.placements,
              toolsUsed: _game.puzzle.toolsUsed,
              tapsLeft: _game.puzzle.tapsLeft,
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
                      : context.colors.ribbon,
                  borderRadius: BorderRadius.circular(AppRadius.card),
                ),
                child: Text(
                  _message ?? _status,
                  key: const Key('status'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: _message == null
                        ? context.colors.inkSoft
                        : Colors.white,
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
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: GameWidget(key: ObjectKey(_game), game: _game),
                    ),
                    // Zoomed in: a button back to the whole picture.
                    Positioned(
                      top: 16,
                      right: 16,
                      child: ValueListenableBuilder<bool>(
                        valueListenable: _game.zoomed,
                        builder: (context, zoomed, _) => _ZoomOutButton(
                          visible: zoomed,
                          onTap: _game.zoomOut,
                        ),
                      ),
                    ),
                    // The placement streak.
                    Positioned(
                      top: 10,
                      left: 10,
                      child: IgnorePointer(child: _ComboBadge(combo: _combo)),
                    ),
                    // A milestone streak: "Great!" for a moment.
                    Positioned.fill(
                      child: IgnorePointer(
                        child: Align(
                          alignment: const Alignment(0, -0.45),
                          child: switch (_callout) {
                            null => const SizedBox.shrink(),
                            final c => _ComboCallout(
                              key: ValueKey(c.serial),
                              word: c.word,
                              combo: c.combo,
                            ),
                          },
                        ),
                      ),
                    ),
                    // A colour was just finished: which, and how many are
                    // left.
                    Positioned(
                      top: 14,
                      left: 64,
                      right: 64,
                      child: IgnorePointer(
                        child: Center(
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 240),
                            reverseDuration: const Duration(milliseconds: 300),
                            transitionBuilder: (child, a) => FadeTransition(
                              opacity: a,
                              child: ScaleTransition(
                                scale: Tween(begin: 0.8, end: 1.0).animate(
                                  CurvedAnimation(
                                    parent: a,
                                    curve: Curves.easeOutBack,
                                  ),
                                ),
                                child: child,
                              ),
                            ),
                            child: switch (_colorDone) {
                              null => const SizedBox.shrink(),
                              final d => _ColorDonePill(
                                key: ValueKey(d.serial),
                                color: d.color,
                                left: d.left,
                                symbols: ref.watch(settingsProvider).colorBlind,
                              ),
                            },
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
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
                  if (_game.showHint()) _log('hint_used');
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
    required this.taps,
    required this.toolsUsed,
    required this.tapsLeft,
    required this.coins,
    required this.onBack,
    required this.onSettings,
  });

  final String title;
  final int par;
  final int taps;
  final int toolsUsed;

  /// Brain levels: taps left (null: no limit).
  final int? tapsLeft;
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
                  style: TextStyle(
                    color: context.colors.accent,
                    fontSize: AppText.popupTitle,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                StarMeter(
                  taps: taps,
                  par: par,
                  toolsUsed: toolsUsed,
                  tapsLeft: tapsLeft,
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

/// The stars the player would get if the picture were finished now, live:
/// three stars that drop one by one as the taps pass par and 1.5x par (a
/// tool costs the third), a bar of taps with a mark at par, and "12/40".
/// On a brain level a chip counts the taps left in place of the bar.
class StarMeter extends StatelessWidget {
  const StarMeter({
    super.key,
    required this.taps,
    required this.par,
    required this.toolsUsed,
    this.tapsLeft,
  });

  final int taps;
  final int par;
  final int toolsUsed;
  final int? tapsLeft;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final stars = starsFor(taps: taps, par: par, toolsUsed: toolsUsed);
    // The bar runs to 1.5x par (the last star); par sits at two thirds.
    final end = (par * 3 + 1) ~/ 2;
    final fill = end == 0 ? 0.0 : (taps / end).clamp(0.0, 1.0);
    final barColor = stars == 3
        ? c.primary
        : stars == 2
        ? AppColors.gold
        : AppColors.alert;
    final left = tapsLeft;
    return Semantics(
      label:
          '$stars stars so far, $taps of par $par taps'
          '${left == null ? '' : ', $left taps left'}',
      child: ExcludeSemantics(
        child: Row(
          key: const Key('star-meter'),
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < 3; i++)
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 380),
                transitionBuilder: (child, a) => ScaleTransition(
                  scale: CurvedAnimation(parent: a, curve: Curves.easeOutBack),
                  child: child,
                ),
                child: Icon(
                  i < stars ? Icons.star_rounded : Icons.star_outline_rounded,
                  key: ValueKey(i < stars),
                  size: 17,
                  color: i < stars
                      ? AppColors.gold
                      : c.inkSoft.withValues(alpha: 0.5),
                ),
              ),
            // A brain level shows the taps left instead of the bar.
            if (left == null) ...[
              const SizedBox(width: 5),
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 64),
                  child: SizedBox(
                    width: double.infinity,
                    height: 8,
                    child: LayoutBuilder(
                      builder: (context, box) => Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Positioned.fill(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: c.surfaceAlt,
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(color: c.border),
                              ),
                            ),
                          ),
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 250),
                            curve: Curves.easeOut,
                            width: box.maxWidth * fill,
                            decoration: BoxDecoration(
                              color: barColor,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                          // Par: past this mark the third star goes.
                          Positioned(
                            left: box.maxWidth * 2 / 3 - 1,
                            top: -2,
                            bottom: -2,
                            child: Container(width: 2, color: c.ink),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 5),
              Text(
                '$taps/$par',
                key: const Key('taps'),
                style: TextStyle(
                  color: c.inkSoft,
                  fontSize: AppText.label,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
            if (left != null) ...[
              const SizedBox(width: 6),
              _TapsLeftChip(left: left),
            ],
          ],
        ),
      ),
    );
  }
}

/// Brain levels: taps left, in a chip that turns red near the end.
class _TapsLeftChip extends StatelessWidget {
  const _TapsLeftChip({required this.left});

  final int left;

  @override
  Widget build(BuildContext context) {
    final low = left <= 3;
    final c = context.colors;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.fromLTRB(4, 1, 7, 1),
      decoration: BoxDecoration(
        color: low ? AppColors.alert : c.accentSoft,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.psychology_rounded,
            size: 14,
            color: low ? Colors.white : c.accent,
          ),
          const SizedBox(width: 2),
          Text(
            '$left left',
            key: const Key('taps-left'),
            style: TextStyle(
              color: low ? Colors.white : c.accent,
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

/// The brain-level mark: a purple circle with a brain.
class _BrainBadge extends StatelessWidget {
  const _BrainBadge({this.size = 56});

  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: const BoxDecoration(
      shape: BoxShape.circle,
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF9B6BEA), Color(0xFF5A32A3)],
      ),
    ),
    child: Icon(
      Icons.psychology_rounded,
      color: Colors.white,
      size: size * 0.62,
    ),
  );
}

/// The placement streak in the board's corner: a warm badge "x5" that pops
/// on each new placement and fades when storage breaks the streak. Hidden
/// below 2.
class _ComboBadge extends StatelessWidget {
  const _ComboBadge({required this.combo});

  final int combo;

  @override
  Widget build(BuildContext context) {
    final shown = combo >= 2;
    final hot = combo >= 8;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 220),
      opacity: shown ? 1 : 0,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 260),
        transitionBuilder: (child, a) => ScaleTransition(
          scale: Tween(
            begin: 1.5,
            end: 1.0,
          ).animate(CurvedAnimation(parent: a, curve: Curves.easeOutBack)),
          child: FadeTransition(opacity: a, child: child),
        ),
        child: Container(
          key: ValueKey(shown ? combo : 0),
          padding: const EdgeInsets.fromLTRB(8, 4, 10, 4),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: hot
                  ? const [Color(0xFFFF7A59), Color(0xFFE0443E)]
                  : const [Color(0xFFFFC163), Color(0xFFF08A24)],
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white, width: 2),
            boxShadow: const [
              BoxShadow(
                color: Color(0x33000000),
                offset: Offset(0, 2),
                blurRadius: 4,
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.local_fire_department_rounded,
                color: Colors.white,
                size: 18,
              ),
              Text(
                'x${shown ? combo : 2}',
                key: const Key('combo'),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Great!" over the board at a streak milestone: it springs in, floats up
/// a little and fades.
class _ComboCallout extends StatelessWidget {
  const _ComboCallout({super.key, required this.word, required this.combo});

  final String word;
  final int combo;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 1250),
      builder: (context, t, child) {
        final grow = Curves.elasticOut.transform((t / 0.45).clamp(0.0, 1.0));
        final fade = t < 0.75 ? 1.0 : (1 - (t - 0.75) / 0.25).clamp(0.0, 1.0);
        return Opacity(
          opacity: fade,
          child: Transform.translate(
            offset: Offset(0, -18 * t),
            child: Transform.scale(scale: 0.3 + 0.7 * grow, child: child),
          ),
        );
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            word,
            key: const Key('combo-callout'),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 40,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.5,
              shadows: [
                Shadow(color: Color(0xFFE0443E), offset: Offset(0, 3)),
                Shadow(color: Color(0x88000000), blurRadius: 10),
              ],
            ),
          ),
          Container(
            margin: const EdgeInsets.only(top: 2),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
            decoration: BoxDecoration(
              color: const Color(0xFFF08A24),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white, width: 1.5),
            ),
            child: Text(
              'Combo x$combo',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w800,
              ),
            ),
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
    final c = context.colors;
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
            child: Icon(Icons.undo_rounded, color: c.accent),
          ),
          _RoundAction(
            label: 'Hint',
            onTap: onHint,
            fill: AppColors.gold,
            edge: AppColors.goldEdge,
            child: const Icon(
              Icons.lightbulb_outline_rounded,
              color: AppColors.onGold,
            ),
          ),
          for (final t in ToolType.values)
            _RoundAction(
              label: t.title,
              badge: (tools[t] ?? 0) > 0 ? '${tools[t]}' : '+',
              onTap: () => onTool(t),
              child: t.icon(size: 26, color: c.accent),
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
    this.fill,
    this.edge,
  });

  final String label;
  final VoidCallback onTap;
  final Widget child;
  final String? badge;
  final bool dim;

  /// Defaults: the soft purple with a darker purple edge.
  final Color? fill, edge;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final plus = badge == '+';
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
                      color: fill ?? c.accentSoft,
                      shape: BoxShape.circle,
                      border: Border(
                        bottom: BorderSide(
                          color: edge ?? c.accent.withValues(alpha: 0.55),
                          width: 3,
                        ),
                      ),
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
                          color: plus ? AppColors.gold : AppColors.alert,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: c.background, width: 1.5),
                        ),
                        child: Text(
                          badge!,
                          style: TextStyle(
                            color: plus ? AppColors.onGold : Colors.white,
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
                style: TextStyle(
                  color: c.ink,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Over the board's top-right corner while zoomed in: back to the whole
/// picture (pinching out works too).
/// "Red done! · 4 colours left", over the board for a moment.
class _ColorDonePill extends StatelessWidget {
  const _ColorDonePill({
    super.key,
    required this.color,
    required this.left,
    required this.symbols,
  });

  final int color;
  final int left;
  final bool symbols;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final name = BeadPalette.colors[color].name;
    return FittedBox(
      key: const Key('color-done'),
      fit: BoxFit.scaleDown,
      child: Container(
        padding: const EdgeInsets.fromLTRB(7, 6, 14, 6),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: BeadColors.of(color), width: 2),
          boxShadow: c.cardShadow,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox.square(
              dimension: 22,
              child: CustomPaint(painter: _BeadIcon(color, symbols: symbols)),
            ),
            const SizedBox(width: 8),
            Text(
              '${name[0].toUpperCase()}${name.substring(1)} done!',
              style: TextStyle(
                color: c.ink,
                fontSize: AppText.body,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              left == 1 ? '1 colour left' : '$left colours left',
              style: TextStyle(
                color: c.inkSoft,
                fontSize: AppText.label,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One bead, drawn like the beads on the board.
class _BeadIcon extends CustomPainter {
  const _BeadIcon(this.color, {required this.symbols});

  final int color;
  final bool symbols;

  @override
  void paint(Canvas canvas, Size size) => BeadArt.paintBead(
    canvas,
    Offset.zero & size,
    color,
    raised: false,
    symbol: symbols,
  );

  @override
  bool shouldRepaint(_BeadIcon old) =>
      old.color != color || old.symbols != symbols;
}

class _ZoomOutButton extends StatelessWidget {
  const _ZoomOutButton({required this.visible, required this.onTap});

  final bool visible;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AnimatedScale(
      scale: visible ? 1 : 0.6,
      duration: const Duration(milliseconds: 160),
      child: AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: const Duration(milliseconds: 160),
        child: IgnorePointer(
          ignoring: !visible,
          child: Material(
            color: c.surface.withValues(alpha: 0.92),
            shape: CircleBorder(side: BorderSide(color: c.border)),
            elevation: 3,
            shadowColor: c.shadow,
            child: IconButton(
              key: const Key('zoom-out'),
              tooltip: 'Show the whole picture',
              onPressed: onTap,
              icon: Icon(Icons.zoom_out_map_rounded, color: c.accent),
            ),
          ),
        ),
      ),
    );
  }
}

enum AfterLevel { next, replay, journey }

enum _PayWith { coins, ad, restart }

/// The Level Complete popup: stars, coins earned (the coin pill counts up
/// to the new total), and what to do next: one big button (the next level,
/// or back), with Replay and Share (and back, when there is a next level)
/// as tiles below it. The screen shows confetti over it; the board has
/// already grown the finished picture to fill the screen.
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
    final c = context.colors;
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
    void close(AfterLevel next) => Navigator.pop(context, next);
    final backIcon = backLabel == 'Journey'
        ? Icons.map_rounded
        : Icons.calendar_month_rounded;

    return Dialog(
      backgroundColor: c.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.popup),
        side: c.isDark ? BorderSide(color: c.border) : BorderSide.none,
      ),
      // Scrolls rather than overflows on a small phone with large text.
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // A ribbon with the title, the stars hanging below it.
            Container(
              color: c.ribbon,
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
              child: Column(
                children: [
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: AppText.popupTitle + 2,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    levelName,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.8),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (var i = 0; i < 3; i++)
                        Padding(
                          // The middle star sits a little higher.
                          padding: EdgeInsets.only(bottom: i == 1 ? 10 : 0),
                          child: Icon(
                            i < outcome.stars
                                ? Icons.star_rounded
                                : Icons.star_outline_rounded,
                            size: i == 1 ? 58 : 46,
                            color: i < outcome.stars
                                ? AppColors.gold
                                : Colors.white.withValues(alpha: 0.35),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: c.surfaceAlt,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '${outcome.taps} taps · par ${outcome.par}'
                          '${outcome.toolsUsed > 0 ? ' · tools used' : ''}',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: c.inkSoft,
                            fontSize: AppText.label + 1,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (outcome.bestCombo >= comboMilestones.first)
                        Container(
                          key: const Key('best-combo'),
                          padding: const EdgeInsets.fromLTRB(6, 3, 10, 3),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF08A24),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.local_fire_department_rounded,
                                color: Colors.white,
                                size: 16,
                              ),
                              Flexible(
                                child: Text(
                                  ' Best combo x${outcome.bestCombo}'
                                  '${reward.comboCoins > 0 ? ' · +${reward.comboCoins}' : ''}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: AppText.label + 1,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  // A big balance shrinks the row instead of overflowing it.
                  Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const CoinIcon(size: 28),
                          const SizedBox(width: 8),
                          Text(
                            paid > 0 ? '+$paid' : 'No new coins',
                            key: const Key('reward'),
                            style: TextStyle(
                              color: c.ink,
                              fontSize: AppText.popupTitle + 2,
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
                  ),
                  if (!reward.firstClear && reward.coins == 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        'Replays pay out for new stars only.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: c.inkSoft,
                          fontSize: AppText.label,
                        ),
                      ),
                    ),
                  if (reward.chestPoints case final points?) ...[
                    const SizedBox(height: 12),
                    ChestProgress(points: points, added: reward.firstClear),
                  ],
                  if (offerAd) ...[
                    const SizedBox(height: 12),
                    PrimaryButton.gold(
                      key: const Key('double-coins'),
                      label: 'Watch an ad: +${reward.coins} more',
                      leading: const Icon(Icons.smart_display_rounded),
                      tall: false,
                      onPressed: _watching ? null : _double,
                    ),
                  ],
                  if (_note != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        _note!,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: c.inkSoft,
                          fontSize: AppText.label,
                        ),
                      ),
                    ),
                  const SizedBox(height: 16),
                  if (hasNext)
                    PrimaryButton(
                      label: 'Next level',
                      leading: const Icon(Icons.play_arrow_rounded),
                      onPressed: () => close(AfterLevel.next),
                    )
                  else
                    PrimaryButton(
                      label: backLabel,
                      leading: Icon(backIcon),
                      onPressed: () => close(AfterLevel.journey),
                    ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      if (hasNext) ...[
                        Expanded(
                          child: _ChoiceTile(
                            icon: backIcon,
                            label: backLabel,
                            onTap: () => close(AfterLevel.journey),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        child: _ChoiceTile(
                          icon: Icons.replay_rounded,
                          label: 'Replay',
                          onTap: () => close(AfterLevel.replay),
                        ),
                      ),
                      if (onShare != null) ...[
                        const SizedBox(width: 8),
                        Expanded(
                          child: _ChoiceTile(
                            key: const Key('share'),
                            icon: Icons.share_rounded,
                            label: 'Share',
                            onTap: onShare,
                          ),
                        ),
                      ],
                    ],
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

/// A small choice under the main button: an icon over a one-line label.
class _ChoiceTile extends StatelessWidget {
  const _ChoiceTile({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final radius = BorderRadius.circular(AppRadius.button);
    return Material(
      color: c.accentSoft,
      shape: RoundedRectangleBorder(borderRadius: radius),
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: c.accent, size: 22),
              const SizedBox(height: 2),
              // One line always: a long label shrinks instead of wrapping.
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    color: c.accent,
                    fontSize: AppText.label + 1,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
