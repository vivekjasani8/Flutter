import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flame/components.dart';

import '../../core/theme/tokens.dart';
import '../../engine/engine.dart';
import '../bead_art.dart';
import '../bead_symbols.dart';
import '../bead_game.dart';
import '../tile_atlas.dart';

/// The board panel and its cells: each cell shows its target colour,
/// lightened, with a hairline border. All the cells are one triangle mesh
/// ([Vertices]), built once and reused until the layout changes, so a
/// 32×32 board is one draw call, not 2,048 (docs/PLAN.md → Rendering
/// notes). In colour-blind mode the cells' faint symbols are one more.
class BoardLayer extends Component with HasGameReference<BeadBoardGame> {
  BoardLayer() : super(priority: 0);

  Vertices? _cells;
  TileAtlas? _symbols;
  final _symbolBatch = AtlasBatch();
  Object? _builtFor;

  void invalidate() => _builtFor = null;

  @override
  void render(Canvas canvas) {
    final layout = game.layout;
    final colors = game.palette;
    final key = (layout, layout.cell, layout.origin, game.art.symbols, colors);
    if (_builtFor != key || _cells == null) {
      _build();
      _builtFor = key;
    }
    final panel = layout.panel;
    // A soft shadow under the panel (light mode; it wouldn't show on the
    // dark), then the panel and its cells, cut to its rounded window.
    if (!colors.isDark) {
      canvas.drawRRect(
        panel.shift(const Offset(0, 3)),
        _shadow
          ..color = colors.shadow
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      );
    }
    canvas
      ..save()
      ..clipRRect(panel)
      ..drawPaint(_fill..color = colors.surface)
      ..drawVertices(_cells!, BlendMode.dst, _plain);
    final symbols = _symbols;
    if (symbols != null) _symbolBatch.draw(canvas, symbols.image, _smooth);
    canvas.restore();
  }

  final _shadow = Paint();
  final _fill = Paint();
  static final _plain = Paint();
  static final _smooth = Paint()..filterQuality = FilterQuality.medium;

  /// A filled quad per cell, then the grid lines over them: one device
  /// pixel wide, as long runs, each drawn once. A line between two cells
  /// is darker than the board's outline, as when every cell had its own
  /// hairline border and shared edges were drawn twice.
  void _build() {
    _cells?.dispose();
    final layout = game.layout, puzzle = game.puzzle;
    final rows = puzzle.rows, cols = puzzle.cols;
    bool has(int r, int c) =>
        r >= 0 && c >= 0 && r < rows && c < cols && puzzle.targetAt(r, c) >= 0;
    final cells = <(Rect, int)>[
      for (var r = 0; r < rows; r++)
        for (var c = 0; c < cols; c++)
          if (has(r, c)) (layout.cellRect(r, c), puzzle.targetAt(r, c)),
    ];

    // Runs of grid line: (horizontal?, line index, from, to, shared?).
    final runs = <(bool, int, int, int, bool)>[];
    void collect(bool across, int lines, int length) {
      for (var k = 0; k <= lines; k++) {
        int? from;
        bool? shared;
        for (var i = 0; i <= length; i++) {
          final (a, b) = i == length
              ? (false, false)
              : across
              ? (has(k - 1, i), has(k, i))
              : (has(i, k - 1), has(i, k));
          final here = a || b ? a && b : null;
          if (from != null && here != shared) {
            runs.add((across, k, from, i, shared!));
            from = null;
          }
          if (here != null && from == null) {
            from = i;
            shared = here;
          }
        }
      }
    }

    collect(true, rows, cols);
    collect(false, cols, rows);

    final quads = cells.length + runs.length;
    final positions = Float32List(quads * 8);
    final colors = Int32List(quads * 4);
    final indices = Uint16List(quads * 6);
    var q = 0;
    void quad(double l, double t, double r, double b, int argb) {
      final p = q * 8, v = q * 4, i = q * 6;
      positions
        ..[p] = l
        ..[p + 1] = t
        ..[p + 2] = r
        ..[p + 3] = t
        ..[p + 4] = r
        ..[p + 5] = b
        ..[p + 6] = l
        ..[p + 7] = b;
      colors.fillRange(v, v + 4, argb);
      indices
        ..[i] = v
        ..[i + 1] = v + 1
        ..[i + 2] = v + 2
        ..[i + 3] = v
        ..[i + 4] = v + 2
        ..[i + 5] = v + 3;
      q++;
    }

    final tints = <int, int>{};
    for (final (rect, t) in cells) {
      quad(
        rect.left,
        rect.top,
        rect.right,
        rect.bottom,
        tints[t] ??= game.palette.cellTint(BeadColors.of(t)).toARGB32(),
      );
    }
    final h = 0.5 / game.art.pixelRatio; // half a device pixel
    final outline = game.palette.cellLine;
    final between = outline
        .withValues(alpha: 1 - (1 - outline.a) * (1 - outline.a))
        .toARGB32();
    final o = layout.origin, cell = layout.cell;
    for (final (across, k, from, to, shared) in runs) {
      final color = shared ? between : outline.toARGB32();
      final at = (across ? o.dy : o.dx) + k * cell;
      final a = (across ? o.dx : o.dy) + from * cell - h;
      final b = (across ? o.dx : o.dy) + to * cell + h;
      if (across) {
        quad(a, at - h, b, at + h, color);
      } else {
        quad(at - h, a, at + h, b, color);
      }
    }
    _cells = Vertices.raw(
      VertexMode.triangles,
      positions,
      colors: colors,
      indices: indices,
    );

    // Colour-blind mode: the colour each cell wants, faintly, under where
    // its bead will sit.
    _symbolBatch.clear();
    if (!game.art.symbols) {
      _symbols?.dispose();
      _symbols = null;
      return;
    }
    final used = cells.map((e) => e.$2).toSet().toList()..sort();
    final size = layout.cell * 0.38;
    var atlas = _symbols;
    // Redrawn when a zoom changes the size a lot; small changes scale.
    if (atlas == null || (size / atlas.size - 1).abs() >= 0.2) {
      atlas?.dispose();
      atlas = _symbols = TileAtlas.draw(
        count: used.length,
        size: size,
        pixelRatio: game.art.pixelRatio,
        paint: (canvas, i, rect) => BeadSymbols.paint(
          canvas,
          BeadSymbols.of(used[i]),
          rect.center,
          rect.width,
          BeadColors.edge(used[i]).withValues(alpha: 0.6),
        ),
      );
    }
    for (final (rect, t) in cells) {
      _symbolBatch.add(atlas.source(used.indexOf(t)), rect.center, size);
    }
  }

  @override
  void onRemove() {
    _cells?.dispose();
    _symbols?.dispose();
    super.onRemove();
  }
}

/// Over the resting beads: the board panel's outline and, when zoomed in,
/// a soft shade along the edges where the picture carries on out of view.
class BoardFrame extends Component with HasGameReference<BeadBoardGame> {
  BoardFrame() : super(priority: 12);

  final _edge = Paint();
  final _shade = Paint();

  @override
  void render(Canvas canvas) {
    final layout = game.layout;
    final colors = game.palette;
    final panel = layout.panel;
    if (layout.clipped && layout.showcase == 0) {
      // One blurred stroke just outside each open side, seen from inside.
      final (left, top, right, bottom) = layout.moreBeyond;
      final r = panel.outerRect;
      const reach = 16.0;
      final outside = Rect.fromLTRB(
        left ? r.left : r.left - 3 * reach,
        top ? r.top : r.top - 3 * reach,
        right ? r.right : r.right + 3 * reach,
        bottom ? r.bottom : r.bottom + 3 * reach,
      );
      canvas
        ..save()
        ..clipRRect(panel)
        ..drawRect(
          outside.inflate(reach / 2),
          _shade
            ..style = PaintingStyle.stroke
            ..strokeWidth = reach
            ..color = colors.isDark
                ? const Color(0xB3000000)
                : colors.ribbon.withValues(alpha: 0.42)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, reach / 2),
        )
        ..restore();
    }
    canvas.drawRRect(
      panel,
      _edge
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = colors.border,
    );
  }
}

/// Pulsing dashed circles on the empty cells the lifted group can go to,
/// plus the hint's anchor cell. The dashed rings are drawn once (white, in
/// each pulse size) and every circle is a tinted copy, all in one call.
class TargetRings extends Component with HasGameReference<BeadBoardGame> {
  TargetRings() : super(priority: 5);

  CellPos? _hintCell;
  double _hintLeft = 0;
  double _time = 0;
  TileAtlas? _ring;
  double _ringCell = 0; // the cell size the ring was drawn for
  final _batch = AtlasBatch();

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

  /// Pulse steps drawn ahead: the ring grows from 0.32 to 0.37 of the
  /// cell in this many sizes, each with the full stroke (scaling one ring
  /// would thin its line).
  static const int _steps = 8;

  /// Tiles 0 to 7: target rings; 8 to 15: the hint ring (around the cell,
  /// 1.3 times as wide).
  TileAtlas _ringsFor(double cell) {
    final ring = _ring;
    // Redrawn when a zoom changes the size a lot; small changes scale.
    if (ring != null && (cell / _ringCell - 1).abs() < 0.2) return ring;
    ring?.dispose();
    _ringCell = cell;
    final hint = cell * 1.3;
    return _ring = TileAtlas.draw(
      count: 2 * _steps,
      size: 2 * 0.37 * hint + math.max(1.5, hint * 0.06) + 2,
      pixelRatio: game.art.pixelRatio,
      paint: (canvas, i, rect) {
        final width = i < _steps ? cell : hint;
        final pulse = (i % _steps) / (_steps - 1);
        final paint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1.5, width * 0.06)
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xFFFFFFFF);
        final circle = Rect.fromCircle(
          center: rect.center,
          radius: width * (0.32 + 0.05 * pulse),
        );
        const dashes = 10;
        for (var d = 0; d < dashes; d++) {
          canvas.drawArc(
            circle,
            d * 2 * math.pi / dashes,
            math.pi / dashes,
            false,
            paint,
          );
        }
      },
    );
  }

  @override
  void render(Canvas canvas) {
    final layout = game.layout;
    final targets = game.controller.targets;
    final h = _hintCell;
    if (targets.isEmpty && h == null) return;
    final rings = _ringsFor(layout.cell);
    final pulse = 0.5 + 0.5 * math.sin(_time * 2 * math.pi / 0.8);
    final step = (pulse * (_steps - 1)).round();
    final size = rings.size * layout.cell / _ringCell;
    final alpha = 0.45 + 0.55 * pulse;
    _batch.clear();
    for (final p in targets) {
      _batch.add(
        rings.source(step),
        layout.cellCenter(p.row, p.col),
        size,
        color: BeadColors.edge(
          game.puzzle.targetAt(p.row, p.col),
        ).withValues(alpha: alpha),
      );
    }
    if (h != null) {
      _batch.add(
        rings.source(_steps + step),
        layout.cellCenter(h.row, h.col),
        size,
        color: game.palette.badge.withValues(alpha: alpha),
      );
    }
    canvas
      ..save()
      ..clipRRect(layout.panel);
    _batch.draw(canvas, rings.image, BoardLayer._smooth);
    canvas.restore();
  }

  @override
  void onRemove() {
    _ring?.dispose();
    super.onRemove();
  }
}
