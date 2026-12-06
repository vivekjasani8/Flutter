import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';

import '../../core/theme/tokens.dart';
import '../../engine/engine.dart';
import '../bead_art.dart';
import '../bead_symbols.dart';
import '../bead_game.dart';

/// The board panel and its cells: each cell shows its target colour,
/// lightened, with a hairline border. Drawn once into a [Picture] and reused
/// until the layout changes.
class BoardLayer extends Component with HasGameReference<BeadBoardGame> {
  BoardLayer() : super(priority: 0);

  Picture? _picture;
  Object? _builtFor;

  void invalidate() => _builtFor = null;

  @override
  void render(Canvas canvas) {
    final layout = game.layout;
    final key = (layout, layout.cell, layout.origin, game.art.symbols);
    if (_builtFor != key || _picture == null) {
      _picture?.dispose();
      _picture = _build();
      _builtFor = key;
    }
    canvas.save();
    canvas.clipRect(layout.viewArea.inflate(BoardLayoutPad.panel));
    canvas.drawPicture(_picture!);
    canvas.restore();
  }

  Picture _build() {
    final layout = game.layout, puzzle = game.puzzle;
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    final panel = RRect.fromRectAndRadius(
      layout.gridRect.inflate(BoardLayoutPad.panel),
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
    final symbols = game.art.symbols;
    final fill = Paint();
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.5
      ..color = AppColors.cellLine;
    for (var r = 0; r < puzzle.rows; r++) {
      for (var c = 0; c < puzzle.cols; c++) {
        final t = puzzle.targetAt(r, c);
        if (t < 0) continue;
        final rect = layout.cellRect(r, c);
        canvas.drawRect(rect, fill..color = BeadColors.tint(t));
        canvas.drawRect(rect, line);
        // Colour-blind mode: the colour this cell wants, faintly, under
        // where its bead will sit.
        if (symbols) {
          BeadSymbols.paint(
            canvas,
            BeadSymbols.of(t),
            rect.center,
            rect.width * 0.38,
            BeadColors.edge(t).withValues(alpha: 0.6),
          );
        }
      }
    }
    return recorder.endRecording();
  }

  @override
  void onRemove() {
    _picture?.dispose();
    super.onRemove();
  }
}

abstract final class BoardLayoutPad {
  static const double panel = 8;
}

/// Pulsing dashed circles on the empty cells the lifted group can go to,
/// plus the hint's anchor cell.
class TargetRings extends Component with HasGameReference<BeadBoardGame> {
  TargetRings() : super(priority: 5);

  CellPos? _hintCell;
  double _hintLeft = 0;
  double _time = 0;

  void showHint(CellPos cell) {
    _hintCell = cell;
    _hintLeft = Motion.hintSeconds;
  }

  @override
  void update(double dt) {
    _time += dt;
    if (_hintLeft > 0) {
      _hintLeft -= dt;
      if (_hintLeft <= 0) _hintCell = null;
    }
  }

  @override
  void render(Canvas canvas) {
    final layout = game.layout;
    final pulse = 0.5 + 0.5 * math.sin(_time * 2 * math.pi / 0.8);
    canvas.save();
    canvas.clipRect(layout.boardArea);
    for (final p in game.controller.targets) {
      _ring(
        canvas,
        layout.cellRect(p.row, p.col),
        BeadColors.edge(game.puzzle.targetAt(p.row, p.col)),
        pulse,
      );
    }
    final h = _hintCell;
    if (h != null) {
      _ring(
        canvas,
        layout.cellRect(h.row, h.col).inflate(layout.cell * 0.15),
        AppColors.badge,
        pulse,
      );
    }
    canvas.restore();
  }

  static void _ring(Canvas canvas, Rect cell, Color color, double pulse) {
    final radius = cell.width * (0.32 + 0.05 * pulse);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.5, cell.width * 0.06)
      ..strokeCap = StrokeCap.round
      ..color = color.withValues(alpha: 0.45 + 0.55 * pulse);
    const dashes = 10;
    final rect = Rect.fromCircle(center: cell.center, radius: radius);
    for (var i = 0; i < dashes; i++) {
      canvas.drawArc(
        rect,
        i * 2 * math.pi / dashes,
        math.pi / dashes,
        false,
        paint,
      );
    }
  }
}
