import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/painting.dart';

import '../../core/theme/tokens.dart';
import '../bead_game.dart';

/// The level-1 tutorial's pointing hand: glides to [BeadBoardGame.tutorialTarget]
/// and taps there, with a ripple, until the tutorial ends.
class TutorialHand extends Component with HasGameReference<BeadBoardGame> {
  TutorialHand() : super(priority: 50);

  Offset? _pos;
  double _alpha = 0;
  double _time = 0;

  @override
  void update(double dt) {
    _time += dt;
    final target = game.tutorialTarget();
    _alpha = target == null
        ? math.max(0, _alpha - dt / 0.2)
        : math.min(1, _alpha + dt / 0.3);
    if (target != null) {
      final from = _pos ?? target;
      _pos = Offset.lerp(from, target, math.min(1, dt * 8));
    }
  }

  @override
  void render(Canvas canvas) {
    final p = _pos;
    if (p == null || _alpha <= 0) return;
    final cycle = (_time % 1.2) / 1.2; // one tap every 1.2 s
    final press = math.sin(cycle * math.pi).clamp(0.0, 1.0);

    // Ripple where the finger lands.
    canvas.drawCircle(
      p,
      10 + 18 * cycle,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = const Color(
          0xFFFFFFFF,
        ).withValues(alpha: _alpha * (1 - cycle)),
    );

    // The hand, fingertip on the target, bobbing as it taps.
    const icon = Icons.touch_app;
    final tp = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          fontSize: 44,
          color: AppColors.badge.withValues(alpha: _alpha),
          shadows: [
            Shadow(
              color: const Color(0xFFFFFFFF).withValues(alpha: _alpha),
              blurRadius: 6,
            ),
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    // The icon's fingertip sits near its top-centre-left.
    final tip = Offset(tp.width * 0.42, tp.height * 0.12);
    tp.paint(canvas, p - tip + Offset(4, 6 + 6 * (1 - press)));
    tp.dispose();
  }
}
