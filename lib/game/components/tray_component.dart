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

  // Kept between frames: text layout and path building are the expensive
  // parts of drawing the tray, and they only change with the layout or
  // the storage count.
  final _label = _CachedText(color: AppColors.inkSoft, size: 12);
  final _expandText = _CachedText(color: AppColors.inkSoft, size: 14);
  Object? _pathsFor;
  Path _slots = Path();
  Path _dashes = Path();

  void _draw(Canvas canvas) {
    final layout = game.layout, puzzle = game.puzzle;
    final inset = layout.slot * 0.08;
    final expand = layout.expandRect;
    final area = expand == null
        ? null
        : RRect.fromRectAndRadius(
            expand.deflate(inset),
            Radius.circular(layout.slot * 0.3),
          );
    final key = (layout, layout.trayRect, puzzle.storageCapacity, area);
    if (key != _pathsFor) {
      _pathsFor = key;
      _slots = Path();
      for (var i = 0; i < puzzle.storageCapacity; i++) {
        final r = Rect.fromCenter(
          center: layout.slotCenter(i),
          width: layout.slot - 2 * inset,
          height: layout.slot - 2 * inset,
        );
        _slots.addRRect(
          RRect.fromRectAndRadius(r, Radius.circular(layout.slot * 0.2)),
        );
      }
      _dashes = area == null ? Path() : _dashed(area);
    }

    final panel = RRect.fromRectAndRadius(
      layout.trayRect,
      const Radius.circular(AppRadius.card),
    );
    canvas
      ..drawRRect(panel, _panelFill)
      ..drawRRect(panel, _panelBorder);
    _label
        .layout(
          'Storage ${puzzle.storageBeads.length}/${puzzle.storageCapacity}',
        )
        .paint(canvas, Offset(layout.slotsRect.left, layout.trayRect.top + 6));
    canvas.drawPath(_slots, _slotPaint);

    if (area != null && puzzle.canExpand) {
      final pulse = _expandPulse > 0 ? 0.5 + 0.5 * math.sin(_time * 12) : 0.0;
      canvas
        ..drawRRect(
          area,
          Paint()
            ..color = AppColors.panelInset.withValues(alpha: 0.6 + 0.4 * pulse),
        )
        ..drawPath(
          _dashes,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5 + pulse
            ..color = Color.lerp(AppColors.slotDash, AppColors.primary, pulse)!,
        );
      final text = _expandText.layout('+ Expand storage');
      text.paint(canvas, area.center - Offset(text.width / 2, text.height / 2));
    }
  }

  static final _panelFill = Paint()..color = AppColors.panel;
  static final _panelBorder = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2
    ..color = AppColors.panelBorder;
  static final _slotPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1
    ..color = AppColors.slotDash;

  /// 6-long dashes every 10 along [rrect]'s outline, as one path.
  static Path _dashed(RRect rrect) {
    final dashes = Path();
    for (final metric in (Path()..addRRect(rrect)).computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 10) {
        dashes.addPath(metric.extractPath(d, d + 6), Offset.zero);
      }
    }
    return dashes;
  }

  @override
  void onRemove() {
    _label.dispose();
    _expandText.dispose();
    super.onRemove();
  }
}

/// A line of text laid out once and kept until the words change.
class _CachedText {
  _CachedText({required this.color, required this.size, this.weight});

  final Color color;
  final double size;
  final FontWeight? weight;
  String? _text;
  TextPainter? _painter;

  TextPainter layout(String text) {
    final painter = _painter;
    if (painter != null && text == _text) return painter;
    painter?.dispose();
    _text = text;
    return _painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: size,
          fontWeight: weight ?? FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
  }

  void dispose() => _painter?.dispose();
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
    final tp = _text.layout('×$count');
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
      _fill,
    );
    tp.paint(canvas, Offset(rect.left + 7, rect.top + 2));
  }

  final _text = _CachedText(
    color: const Color(0xFFFFFFFF),
    size: 13,
    weight: FontWeight.w700,
  );
  static final _fill = Paint()..color = AppColors.badge;

  @override
  void onRemove() {
    _text.dispose();
    super.onRemove();
  }
}
