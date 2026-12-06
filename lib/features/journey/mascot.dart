import 'dart:math' as math;

import 'package:flutter/material.dart';

/// "Bloomy", the placeholder mascot: a pink bead with a sprout on top.
/// Original and drawn in code; the final mascot is an open decision.
/// It bobs gently, and hops when it arrives at a new level.
class Mascot extends StatefulWidget {
  const Mascot({super.key, this.size = 56, this.hop = false});

  final double size;

  /// Play a hop when first shown (the player just unlocked this level).
  final bool hop;

  @override
  State<Mascot> createState() => _MascotState();
}

class _MascotState extends State<Mascot> with TickerProviderStateMixin {
  late final AnimationController _bob = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );
  late final AnimationController _hop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );

  @override
  void initState() {
    super.initState();
    if (widget.hop) _hop.forward();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // "Remove animations" in the phone's settings: Bloomy stands still
    // (and the screen stops redrawing for it).
    if (MediaQuery.disableAnimationsOf(context)) {
      _bob.stop();
    } else if (!_bob.isAnimating) {
      _bob.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _bob.dispose();
    _hop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Its own layers: each bob frame moves the drawn mascot instead of
    // redrawing it and the Journey path around it.
    return Semantics(
      label: 'Bloomy, the mascot',
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: Listenable.merge([_bob, _hop]),
          builder: (context, mascot) {
            final hop = math.sin(_hop.value * math.pi);
            final dy = -3 * Curves.easeInOut.transform(_bob.value) - 26 * hop;
            final squash = 1 + 0.06 * (1 - _bob.value) * (1 - hop);
            return Transform.translate(
              offset: Offset(0, dy),
              child: Transform.scale(
                scaleX: squash,
                scaleY: 2 - squash,
                alignment: Alignment.bottomCenter,
                child: mascot,
              ),
            );
          },
          child: RepaintBoundary(
            child: SizedBox.square(
              dimension: widget.size,
              child: const CustomPaint(painter: MascotPainter()),
            ),
          ),
        ),
      ),
    );
  }
}

class MascotPainter extends CustomPainter {
  const MascotPainter();

  static const body = Color(0xFFEC6FAE);
  static const bodyEdge = Color(0xFFB54883);
  static const leaf = Color(0xFF5DBB4C);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    // Shadow.
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(s * 0.5, s * 0.96),
        width: s * 0.62,
        height: s * 0.1,
      ),
      Paint()..color = Colors.black.withValues(alpha: 0.12),
    );
    // Sprout: a stem, two leaves and a tiny yellow flower.
    final stem = Paint()
      ..color = leaf
      ..strokeWidth = s * 0.05
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(s * 0.5, s * 0.3), Offset(s * 0.5, s * 0.14), stem);
    final leafPaint = Paint()..color = leaf;
    canvas
      ..save()
      ..translate(s * 0.5, s * 0.2)
      ..rotate(-0.6)
      ..drawOval(
        Rect.fromLTWH(-s * 0.2, -s * 0.05, s * 0.2, s * 0.1),
        leafPaint,
      )
      ..restore()
      ..save()
      ..translate(s * 0.5, s * 0.2)
      ..rotate(0.6)
      ..drawOval(Rect.fromLTWH(0, -s * 0.05, s * 0.2, s * 0.1), leafPaint)
      ..restore();
    canvas.drawCircle(
      Offset(s * 0.5, s * 0.11),
      s * 0.055,
      Paint()..color = const Color(0xFFF6C443),
    );

    // Body: a rounded-square bead with a darker bottom edge and a shine.
    final bodyRect = Rect.fromLTWH(s * 0.16, s * 0.28, s * 0.68, s * 0.66);
    final r = Radius.circular(s * 0.2);
    canvas.drawRRect(
      RRect.fromRectAndRadius(bodyRect, r),
      Paint()..color = bodyEdge,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          bodyRect.left,
          bodyRect.top,
          bodyRect.width,
          bodyRect.height - s * 0.06,
        ),
        r,
      ),
      Paint()..color = body,
    );
    canvas.drawOval(
      Rect.fromLTWH(s * 0.24, s * 0.33, s * 0.24, s * 0.1),
      Paint()..color = Colors.white.withValues(alpha: 0.5),
    );

    // Face.
    final eye = Paint()..color = const Color(0xFF2B2B2E);
    for (final x in [0.38, 0.62]) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(s * x, s * 0.56),
          width: s * 0.09,
          height: s * 0.12,
        ),
        eye,
      );
      canvas.drawCircle(
        Offset(s * (x + 0.015), s * 0.54),
        s * 0.018,
        Paint()..color = Colors.white,
      );
    }
    final blush = Paint()..color = const Color(0xFFFFB3CF);
    canvas
      ..drawOval(
        Rect.fromCenter(
          center: Offset(s * 0.29, s * 0.67),
          width: s * 0.1,
          height: s * 0.05,
        ),
        blush,
      )
      ..drawOval(
        Rect.fromCenter(
          center: Offset(s * 0.71, s * 0.67),
          width: s * 0.1,
          height: s * 0.05,
        ),
        blush,
      );
    canvas.drawArc(
      Rect.fromCenter(
        center: Offset(s * 0.5, s * 0.66),
        width: s * 0.14,
        height: s * 0.1,
      ),
      0.2,
      math.pi - 0.4,
      false,
      Paint()
        ..color = const Color(0xFF2B2B2E)
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.03
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(MascotPainter old) => false;
}
