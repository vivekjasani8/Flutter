import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderOffstage;

import '../../core/theme/tokens.dart';

/// A gold coin drawn with the accent tokens (gold with a darker edge). On a
/// gold button, [ring] draws a light rim so the coin still stands out.
class CoinIcon extends StatelessWidget {
  const CoinIcon({super.key, this.size = 22, this.ring});

  final double size;
  final Color? ring;

  @override
  Widget build(BuildContext context) {
    final coin = Container(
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
    final ring = this.ring;
    if (ring == null) return coin;
    return Container(
      padding: EdgeInsets.all(size * 0.08),
      decoration: BoxDecoration(shape: BoxShape.circle, color: ring),
      child: coin,
    );
  }
}

/// A little pile of coins: a coin reward at a glance.
class CoinPile extends StatelessWidget {
  const CoinPile({super.key, this.size = 22});

  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size * 1.6,
    height: size * 1.35,
    child: Stack(
      children: [
        Positioned(left: 0, bottom: 0, child: CoinIcon(size: size * 0.85)),
        Positioned(right: 0, bottom: 0, child: CoinIcon(size: size * 0.85)),
        Positioned(
          left: size * 0.3,
          top: 0,
          child: CoinIcon(size: size),
        ),
      ],
    ),
  );
}

/// The coin balance, as a pill with a coin. When the balance changes the
/// number counts up (or down) to the new value. Coins from a claim fly
/// into the pill on screen ([visibleTarget]) and it bumps as they land.
class CoinPill extends StatefulWidget {
  const CoinPill({super.key, required this.coins});

  final int coins;

  static final _shown = <_CoinPillState>[];

  /// Where the coin balance shows on screen now (global coordinates), or
  /// null when no pill is showing. With several (a popup over a screen),
  /// the newest one.
  static Rect? visibleTarget() {
    for (final s in _shown.reversed) {
      final rect = s._rectIfShowing();
      if (rect != null) return rect;
    }
    return null;
  }

  /// A coin landed: every pill on screen gives a little bump (and starts
  /// counting up, if it was waiting for coins to arrive).
  static void bump() {
    _incoming = 0;
    for (final s in _shown) {
      s._bump();
    }
  }

  /// No coins are coming after all: every pill shows its balance.
  static void release() {
    _incoming = 0;
    for (final s in _shown) {
      s._catchUp();
    }
  }

  /// Coins are on their way ([CoinBurst]): a balance that goes up waits
  /// for the first one to land before it counts up.
  static void expectCoins() => _incoming++;

  static int _incoming = 0;

  @override
  State<CoinPill> createState() => _CoinPillState();
}

class _CoinPillState extends State<CoinPill>
    with SingleTickerProviderStateMixin {
  late final _bumpAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );

  /// The balance the number counts towards.
  late int _target = widget.coins;

  @override
  void initState() {
    super.initState();
    CoinPill._shown.add(this);
  }

  @override
  void didUpdateWidget(CoinPill old) {
    super.didUpdateWidget(old);
    if (widget.coins < _target || CoinPill._incoming == 0) {
      _target = widget.coins;
    }
  }

  @override
  void dispose() {
    CoinPill._shown.remove(this);
    _bumpAnim.dispose();
    super.dispose();
  }

  void _bump() {
    if (!mounted) return;
    _bumpAnim.forward(from: 0);
    _catchUp();
  }

  void _catchUp() {
    if (mounted && _target != widget.coins) {
      setState(() => _target = widget.coins);
    }
  }

  Rect? _rectIfShowing() {
    if (!mounted || !TickerMode.getValuesNotifier(context).value.enabled) {
      return null;
    }
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    for (var p = box.parent; p != null; p = p.parent) {
      if (p is RenderOffstage && p.offstage) return null;
    }
    return box.localToGlobal(Offset.zero) & box.size;
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: TweenSequence([
        TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.14), weight: 1),
        TweenSequenceItem(tween: Tween(begin: 1.14, end: 1.0), weight: 1),
      ]).animate(CurvedAnimation(parent: _bumpAnim, curve: Curves.easeOut)),
      child: Container(
        padding: const EdgeInsets.fromLTRB(6, 4, 14, 4),
        decoration: BoxDecoration(
          color: context.colors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: context.colors.border, width: 1.5),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CoinIcon(),
            const SizedBox(width: 6),
            TweenAnimationBuilder<double>(
              tween: Tween(end: _target.toDouble()),
              duration: const Duration(milliseconds: 900),
              curve: Curves.easeOutCubic,
              builder: (context, value, _) => Text(
                '${value.round()}',
                key: const Key('coins'),
                style: TextStyle(
                  color: context.colors.ink,
                  fontSize: AppText.body,
                  fontWeight: FontWeight.w700,
                  fontFeatures: [const FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
