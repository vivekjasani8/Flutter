import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flutter/painting.dart';

import '../../core/theme/tokens.dart';
import '../bead_game.dart';

/// The storage tray: a cream panel with dashed slots, a count label, and the
/// dashed Expand area below the slots until storage is expanded.
class TrayComponent extends Component with HasGameReference<BeadBoardGame> {
  TrayComponent() : super(priority: 15);

  double _expandPulse = 0;
  double _time = 0;

  /// Draws attention to Expand (storage full).
  void pulseExpand() => _expandPulse = 1.6;

  @override
  void update(double dt) {
    _time += dt;
    if (_expandPulse > 0) _expandPulse = math.max(0, _expandPulse - dt);
  }

  @override
  void render(Canvas canvas) {
    // The win showcase fades the tray out and lets it sink a little.
    final show = game.layout.showcase;
    if (show >= 1) return;
    if (show == 0) return _draw(canvas);
    canvas.saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, 1 - show));
    canvas.translate(0, 24 * show);
    _draw(canvas);
    canvas.restore();
  }

  void _draw(Canvas canvas) {
    final layout = game.layout, puzzle = game.puzzle;
    final panel = RRect.fromRectAndRadius(
      layout.trayRect,
      const Radius.circular(AppRadius.card),
    );
    canvas.drawRRect(panel, Paint()..color = AppColors.panel);
    canvas.drawRRect(
      panel,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = AppColors.panelBorder,
    );

    _text(
      canvas,
      'Storage ${puzzle.storageBeads.length}/${puzzle.storageCapacity}',
      Offset(layout.slotsRect.left, layout.trayRect.top + 6),
      AppColors.inkSoft,
      12,
    );

    final slotPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = AppColors.slotDash;
    final inset = layout.slot * 0.08;
    for (var i = 0; i < puzzle.storageCapacity; i++) {
      final c = layout.slotCenter(i);
      final r = Rect.fromCenter(
        center: c,
        width: layout.slot - 2 * inset,
        height: layout.slot - 2 * inset,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(r, Radius.circular(layout.slot * 0.2)),
        slotPaint,
      );
    }

    final expand = layout.expandRect;
    if (expand != null && puzzle.canExpand) {
      final pulse = _expandPulse > 0 ? 0.5 + 0.5 * math.sin(_time * 12) : 0.0;
      final area = RRect.fromRectAndRadius(
        expand.deflate(inset),
        Radius.circular(layout.slot * 0.3),
      );
      canvas.drawRRect(
        area,
        Paint()
          ..color = AppColors.panelInset.withValues(alpha: 0.6 + 0.4 * pulse),
      );
      _dashedRRect(
        canvas,
        area,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5 + pulse
          ..color = Color.lerp(AppColors.slotDash, AppColors.primary, pulse)!,
      );
      _text(
        canvas,
        '+ Expand storage',
        expand.center,
        AppColors.inkSoft,
        14,
        centered: true,
      );
    }
  }

  static void _text(
    Canvas canvas,
    String s,
    Offset at,
    Color color,
    double size, {
    bool centered = false,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(
          color: color,
          fontSize: size,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, centered ? at - Offset(tp.width / 2, tp.height / 2) : at);
    tp.dispose();
  }

  static void _dashedRRect(Canvas canvas, RRect rrect, Paint paint) {
    final path = Path()..addRRect(rrect);
    for (final metric in path.computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        canvas.drawPath(metric.extractPath(d, d + 6), paint);
        d += 10;
      }
    }
  }
}

/// The ×N badge over a lifted group.
class CountBadge extends Component with HasGameReference<BeadBoardGame> {
  CountBadge() : super(priority: 40);

  @override
  void render(Canvas canvas) {
    final s = game.controller.selection;
    if (s == null || s.beadIds.isEmpty) return;
    final count = s.size;
    // Above the first bead to leave (the one the player tapped).
    // On the top-right corner of the first bead to leave (the tapped one),
    // so it doesn't hide the bead above.
    final lead = game.sprite(s.beadIds.first);
    final half = game.layout.beadSize * 0.55;
    final a = lead.center + Offset(half, -half - 6);
    final tp = TextPainter(
      text: TextSpan(
        text: '×$count',
        style: const TextStyle(
          color: Color(0xFFFFFFFF),
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final w = tp.width + 14, h = tp.height + 4;
    final maxX = game.size.x - w - 2;
    final rect = Rect.fromLTWH(
      (a.dx - w / 2).clamp(2.0, maxX < 2 ? 2.0 : maxX),
      math.max(2.0, a.dy - h / 2),
      w,
      h,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(h / 2)),
      Paint()..color = AppColors.badge,
    );
    tp.paint(canvas, Offset(rect.left + 7, rect.top + 2));
    tp.dispose();
  }
}
