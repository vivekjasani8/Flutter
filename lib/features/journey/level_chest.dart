import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../app/widgets/coin_pill.dart';
import '../../app/widgets/game_dialog.dart';
import '../../app/widgets/reward_fx.dart';
import '../../core/feedback.dart';
import '../../core/meta/meta_rules.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/player_data.dart';
import '../shop/tool_icons.dart';

/// A wooden treasure chest with gold bands, drawn in code. [open] lifts
/// the lid (0 closed, 1 open) and lets the light out.
class ChestIcon extends StatelessWidget {
  const ChestIcon({super.key, this.size = 40, this.open = 0});

  final double size;
  final double open;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size(size, size * 0.9), painter: _ChestPainter(open));
}

class _ChestPainter extends CustomPainter {
  _ChestPainter(this.open);

  final double open;

  static const _wood = Color(0xFFB86F32);
  static const _woodDark = Color(0xFF7A431A);
  static const _band = AppColors.gold;
  static const _bandEdge = AppColors.goldEdge;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final edge = w * 0.05;
    final body = Rect.fromLTWH(w * 0.06, h * 0.45, w * 0.88, h * 0.52);
    final lidH = h * 0.36;

    // Light from inside, once the lid lifts.
    if (open > 0) {
      final glow = Paint()
        ..shader =
            RadialGradient(
              colors: [
                const Color(0xFFFFF3B0).withValues(alpha: 0.95 * open),
                const Color(0x00FFE07A),
              ],
            ).createShader(
              Rect.fromCircle(center: body.topCenter, radius: w * 0.75),
            );
      canvas.drawCircle(body.topCenter, w * 0.75, glow);
    }

    // Open: the lid stands up behind the body, showing its inside, and
    // coins peek out over the front.
    if (open >= 0.5) {
      final rise = (open - 0.5) * 2;
      final top = body.top - lidH * (0.7 + 0.35 * rise);
      final inner = Path()
        ..moveTo(0, top)
        ..lineTo(w, top)
        ..lineTo(w * 0.93, body.top + h * 0.02)
        ..lineTo(w * 0.07, body.top + h * 0.02)
        ..close();
      canvas
        ..drawPath(inner, Paint()..color = _woodDark)
        ..save()
        ..clipPath(inner)
        ..drawRect(
          Rect.fromLTRB(edge * 2, top + edge * 2, w - edge * 2, body.top),
          Paint()..color = const Color(0xFF8A4D20),
        )
        ..restore();
      final rim = Rect.fromLTWH(0, top, w, h * 0.07);
      canvas
        ..drawRRect(
          RRect.fromRectAndRadius(rim, Radius.circular(w * 0.03)),
          Paint()..color = _bandEdge,
        )
        ..drawRRect(
          RRect.fromRectAndRadius(
            rim.deflate(w * 0.012),
            Radius.circular(w * 0.03),
          ),
          Paint()..color = _band,
        );
      for (final (x, y) in [
        (0.36, 0.0),
        (0.64, 0.0),
        (0.5, -0.05),
        (0.43, -0.09),
        (0.58, -0.1),
      ]) {
        final c = Offset(w * x, body.top + h * y);
        canvas
          ..drawCircle(c, w * 0.1, Paint()..color = _bandEdge)
          ..drawCircle(c, w * 0.08, Paint()..color = _band)
          ..drawCircle(
            c.translate(-w * 0.025, -w * 0.025),
            w * 0.02,
            Paint()..color = Colors.white.withValues(alpha: 0.8),
          );
      }
    }

    // Body.
    final bodyR = RRect.fromRectAndCorners(
      body,
      bottomLeft: Radius.circular(w * 0.08),
      bottomRight: Radius.circular(w * 0.08),
    );
    canvas
      ..drawRRect(bodyR, Paint()..color = _woodDark)
      ..drawRRect(bodyR.deflate(edge), Paint()..color = _wood);
    // Wood planks.
    final plank = Paint()
      ..color = _woodDark.withValues(alpha: 0.35)
      ..strokeWidth = w * 0.025;
    canvas.drawLine(
      Offset(body.left + edge, body.top + body.height * 0.5),
      Offset(body.right - edge, body.top + body.height * 0.5),
      plank,
    );
    // Gold bands.
    for (final x in [0.2, 0.8]) {
      final band = Rect.fromCenter(
        center: Offset(w * x, body.center.dy),
        width: w * 0.11,
        height: body.height,
      );
      canvas
        ..drawRect(band, Paint()..color = _bandEdge)
        ..drawRect(band.deflate(w * 0.015), Paint()..color = _band);
    }

    // Closed lid: as it starts to open it lifts a little first.
    if (open < 0.5) {
      final lid = Rect.fromLTWH(
        w * 0.04,
        body.top - lidH - lidH * 0.5 * open,
        w * 0.92,
        lidH,
      );
      final lidR = RRect.fromRectAndCorners(
        lid,
        topLeft: Radius.circular(w * 0.3),
        topRight: Radius.circular(w * 0.3),
        bottomLeft: Radius.circular(w * 0.04),
        bottomRight: Radius.circular(w * 0.04),
      );
      canvas
        ..drawRRect(lidR, Paint()..color = _woodDark)
        ..drawRRect(lidR.deflate(edge), Paint()..color = _wood);
      for (final x in [0.2, 0.8]) {
        final band = Rect.fromCenter(
          center: Offset(w * x, lid.center.dy + lidH * 0.05),
          width: w * 0.11,
          height: lidH * 0.9,
        );
        canvas
          ..drawRect(band, Paint()..color = _bandEdge)
          ..drawRect(band.deflate(w * 0.015), Paint()..color = _band);
      }
      final rim = Rect.fromLTWH(
        lid.left,
        lid.bottom - h * 0.07,
        lid.width,
        h * 0.07,
      );
      canvas
        ..drawRRect(
          RRect.fromRectAndRadius(rim, Radius.circular(w * 0.03)),
          Paint()..color = _bandEdge,
        )
        ..drawRRect(
          RRect.fromRectAndRadius(
            rim.deflate(w * 0.012),
            Radius.circular(w * 0.03),
          ),
          Paint()..color = _band,
        );
    }

    // The lock, on the body's front.
    if (open < 0.5) {
      final lock = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(w / 2, body.top + h * 0.06),
          width: w * 0.2,
          height: h * 0.2,
        ),
        Radius.circular(w * 0.04),
      );
      canvas
        ..drawRRect(lock, Paint()..color = _bandEdge)
        ..drawRRect(lock.deflate(w * 0.02), Paint()..color = _band)
        ..drawCircle(
          Offset(w / 2, body.top + h * 0.05),
          w * 0.03,
          Paint()..color = _woodDark,
        );
    }
  }

  @override
  bool shouldRepaint(_ChestPainter old) => old.open != open;
}

/// The level chest on the Journey: a round button with the chest and a
/// gold ring that fills with each new picture. Full, it hops up and down
/// and says "Open!".
class LevelChestButton extends ConsumerStatefulWidget {
  const LevelChestButton({super.key});

  @override
  ConsumerState<LevelChestButton> createState() => _LevelChestButtonState();
}

class _LevelChestButtonState extends ConsumerState<LevelChestButton>
    with SingleTickerProviderStateMixin {
  late final _hop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void dispose() {
    _hop.dispose();
    super.dispose();
  }

  Future<void> _tap(bool ready, int points) async {
    if (ready) {
      await LevelChestDialog.open(context, ref);
      return;
    }
    final left = chestGoal - points;
    await showDialog<void>(
      context: context,
      builder: (context) => GameDialog(
        title: 'Level chest',
        actions: [
          PrimaryButton(
            label: 'Got it',
            onPressed: () => Navigator.pop(context),
          ),
        ],
        child: Column(
          children: [
            const ChestIcon(size: 72),
            const SizedBox(height: 12),
            Text(
              'Finish $left more new ${left == 1 ? 'picture' : 'pictures'} '
              '(Journey or daily) to open it. Every chest has coins, and '
              'sometimes a tool.',
              textAlign: TextAlign.center,
              style: TextStyle(color: context.colors.ink),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final points = ref.watch(playerProvider.select((p) => p.chestPoints));
    final ready = points >= chestGoal;
    if (ready && !_hop.isAnimating) {
      _hop.repeat(reverse: true);
    } else if (!ready && _hop.isAnimating) {
      _hop
        ..stop()
        ..value = 0;
    }
    final c = context.colors;
    return Semantics(
      button: true,
      label: ready
          ? 'Level chest, ready to open'
          : 'Level chest, $points of $chestGoal pictures',
      child: GestureDetector(
        key: const Key('level-chest'),
        onTap: () => unawaited(_tap(ready, points)),
        child: AnimatedBuilder(
          animation: _hop,
          builder: (context, child) => Transform.translate(
            offset: Offset(0, -6 * Curves.easeOut.transform(_hop.value)),
            child: child,
          ),
          child: ExcludeSemantics(
            child: SizedBox(
              width: 68,
              height: 80,
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.topCenter,
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: c.surface,
                      boxShadow: [
                        BoxShadow(
                          color: ready
                              ? AppColors.gold.withValues(alpha: 0.7)
                              : c.shadow,
                          blurRadius: ready ? 14 : 6,
                          offset: ready ? Offset.zero : const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        SizedBox(
                          width: 58,
                          height: 58,
                          child: CircularProgressIndicator(
                            value: math.min(points, chestGoal) / chestGoal,
                            strokeWidth: 4,
                            backgroundColor: c.surfaceAlt,
                            color: AppColors.gold,
                          ),
                        ),
                        const ChestIcon(size: 36),
                      ],
                    ),
                  ),
                  Positioned(
                    bottom: 0,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: ready ? AppColors.alert : c.ribbon,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.white, width: 1.5),
                      ),
                      child: Text(
                        ready ? 'Open!' : '$points/$chestGoal',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Opening the level chest: it wobbles, the lid flies open with a burst of
/// light, and the reward shows while the coins fly to the balance.
class LevelChestDialog extends ConsumerStatefulWidget {
  const LevelChestDialog({super.key, required this.reward});

  final Reward reward;

  /// Opens the chest (if it is full) and shows it.
  static Future<void> open(BuildContext context, WidgetRef ref) async {
    CoinPill.expectCoins();
    final reward = ref.read(playerProvider.notifier).openLevelChest();
    if (reward == null || !context.mounted) {
      CoinPill.release();
      return;
    }
    ref.read(analyticsProvider).log('level_chest_open', {
      'coins': reward.coins,
    });
    await showDialog<void>(
      context: context,
      builder: (_) => LevelChestDialog(reward: reward),
    );
  }

  @override
  ConsumerState<LevelChestDialog> createState() => _LevelChestDialogState();
}

class _LevelChestDialogState extends ConsumerState<LevelChestDialog>
    with SingleTickerProviderStateMixin {
  static const _wobble = 0.45; // of the timeline
  static const _lift = 0.62;

  late final _clock = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );
  final _chest = GlobalKey();
  bool _burst = false;

  @override
  void initState() {
    super.initState();
    ref.read(feedbackProvider).haptic(Haptic.light);
    _clock
      ..addListener(_tick)
      ..forward();
  }

  void _tick() {
    if (_burst || _clock.value < _lift) return;
    _burst = true;
    final feedback = ref.read(feedbackProvider)
      ..play(Sfx.chest)
      ..haptic(Haptic.medium);
    final box = _chest.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) {
      CoinPill.release();
      return;
    }
    CoinBurst.play(
      context,
      from: box.localToGlobal(Offset.zero) & box.size,
      coins: widget.reward.coins,
      seed: widget.reward.coins,
      feedback: feedback,
    );
    setState(() {});
  }

  @override
  void dispose() {
    if (!_burst) CoinPill.release();
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reward = widget.reward;
    final tools = [
      for (final e in reward.tools.entries)
        if (e.value > 0) e,
    ];
    return GameDialog(
      title: 'Level chest',
      actions: [
        PrimaryButton(
          key: const Key('chest-great'),
          label: 'Great!',
          onPressed: () => Navigator.pop(context),
        ),
      ],
      child: Column(
        children: [
          AnimatedBuilder(
            animation: _clock,
            builder: (context, _) {
              final t = _clock.value;
              // Wobble faster and faster, then the lid lifts.
              final w = (t / _wobble).clamp(0.0, 1.0);
              final angle = t < _wobble
                  ? math.sin(w * w * 9 * math.pi) * 0.12 * (0.4 + 0.6 * w)
                  : 0.0;
              final open = Curves.easeOutBack
                  .transform(((t - _wobble) / (_lift - _wobble)).clamp(0, 1))
                  .clamp(0.0, 1.0);
              final pop = t < _wobble
                  ? 1.0
                  : 1 +
                        0.12 *
                            math.sin(((t - _wobble) / (1 - _wobble)) * math.pi);
              return Transform.rotate(
                angle: angle,
                child: Transform.scale(
                  scale: pop,
                  child: ChestIcon(key: _chest, size: 110, open: open),
                ),
              );
            },
          ),
          const SizedBox(height: 6),
          AnimatedOpacity(
            duration: const Duration(milliseconds: 250),
            opacity: _burst ? 1 : 0,
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const CoinPile(size: 30),
                    const SizedBox(width: 8),
                    Text(
                      '+${reward.coins}',
                      key: const Key('chest-coins'),
                      style: TextStyle(
                        color: context.colors.ink,
                        fontSize: AppText.title,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
                for (final e in tools) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.fromLTRB(6, 6, 12, 6),
                    decoration: BoxDecoration(
                      color: context.colors.accentSoft,
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        e.key.icon(size: 24, color: context.colors.accent),
                        Text(
                          ' ${e.key.title} ×${e.value}',
                          style: TextStyle(
                            color: context.colors.ink,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The chest's progress on the Level complete popup: the ring of the
/// Journey's chest as a bar, filling up to this win's new point.
class ChestProgress extends StatelessWidget {
  const ChestProgress({super.key, required this.points, required this.added});

  /// Points after this win.
  final int points;

  /// This win added a point (the bar grows from the one before).
  final bool added;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final ready = points >= chestGoal;
    final now = math.min(points, chestGoal) / chestGoal;
    final before = added ? math.max(0, points - 1) / chestGoal : now;
    return Container(
      key: const Key('chest-progress'),
      padding: const EdgeInsets.fromLTRB(10, 8, 12, 8),
      decoration: BoxDecoration(
        color: ready
            ? Color.alphaBlend(
                AppColors.gold.withValues(alpha: 0.18),
                c.surface,
              )
            : c.surfaceAlt,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: ready ? Border.all(color: AppColors.goldEdge) : null,
      ),
      child: Row(
        children: [
          const ChestIcon(size: 34),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ready
                      ? 'Chest ready! Open it on the Journey.'
                      : 'Level chest ${math.min(points, chestGoal)}/$chestGoal',
                  style: TextStyle(
                    color: c.ink,
                    fontWeight: FontWeight.w800,
                    fontSize: AppText.label,
                  ),
                ),
                const SizedBox(height: 5),
                ClipRRect(
                  borderRadius: BorderRadius.circular(5),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: before, end: now),
                    duration: const Duration(milliseconds: 900),
                    curve: Curves.easeOutCubic,
                    builder: (context, v, _) => LinearProgressIndicator(
                      value: v,
                      minHeight: 8,
                      backgroundColor: c.surface,
                      color: AppColors.gold,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
