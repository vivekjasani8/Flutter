import 'dart:math' as math;
import 'dart:ui';

import '../core/theme/tokens.dart' show AppRadius;

/// Where everything sits on screen, in logical pixels of the game area.
///
/// The board fills the space above the storage tray. Storage is a grid of
/// [slotColumns] slots; below the slots sits the dashed Expand area (2 rows)
/// until storage is expanded. Pinch-zoom scales the board only; the tray
/// stays put. Above 20 columns the board can zoom to at least 28 px cells.
class BoardLayout {
  BoardLayout({
    required this.gameSize,
    required this.rows,
    required this.cols,
    required this.capacity,
    required this.expandedCapacity,
  }) {
    _compute();
  }

  static const int slotColumns = 15;
  static const double pad = 12;
  static const double trayPad = 8;
  static const double trayLabel = 20;
  static const double maxCell = 56;
  static const double minZoomedCell = 28;
  static const double comfortableCell = 40;

  /// The board panel's margin around the cells.
  static const double panelPad = 8;

  final Size gameSize;
  final int rows;
  final int cols;

  /// Current storage slots, and slots after Expand (equal once expanded).
  final int capacity;
  final int expandedCapacity;

  late final double slot;
  late final Rect trayRect;
  late final Rect slotsRect;
  late final Rect? expandRect;
  late final Rect boardArea;
  late final double baseCell;

  double _zoom = 1;
  Offset _pan = Offset.zero;

  // The win showcase: 0 = the normal view, 1 = the finished picture fills
  // the whole game area (the tray is hidden). It starts from the view the
  // player had (zoomed or not), captured by [beginShowcase].
  double _show = 0;
  double _fromCell = 0;
  Offset _fromOrigin = Offset.zero;

  void _compute() {
    final w = gameSize.width, h = gameSize.height;
    slot = math.min((w - 2 * pad - 2 * trayPad) / slotColumns, 30);
    final slotRows = (capacity / slotColumns).ceil();
    final allRows = (expandedCapacity / slotColumns).ceil();
    final trayW = slot * slotColumns + 2 * trayPad;
    final trayH = allRows * slot + 2 * trayPad + trayLabel;
    trayRect = Rect.fromLTWH((w - trayW) / 2, h - pad - trayH, trayW, trayH);
    slotsRect = Rect.fromLTWH(
      trayRect.left + trayPad,
      trayRect.top + trayPad + trayLabel,
      slot * slotColumns,
      slot * slotRows,
    );
    expandRect = allRows > slotRows
        ? Rect.fromLTWH(
            slotsRect.left,
            slotsRect.bottom,
            slotsRect.width,
            slot * (allRows - slotRows),
          )
        : null;
    boardArea = Rect.fromLTRB(pad, pad, w - pad, trayRect.top - pad);
    baseCell = math.max(
      4,
      math.min(
        maxCell,
        math.min((boardArea.width - 16) / cols, (boardArea.height - 16) / rows),
      ),
    );
  }

  /// How far the board may zoom in (1 = fits the screen).
  /// Boards whose cells are smaller than [comfortableCell] can zoom up to
  /// it (always above the [minZoomedCell] tap-size minimum).
  double get maxZoom =>
      baseCell >= comfortableCell ? 1 : comfortableCell / baseCell;

  bool get canZoom => maxZoom > 1.01;
  double get zoom => _zoom;
  double get cell => _show == 0
      ? baseCell * _zoom
      : lerpDouble(_fromCell, showcaseCell, _show)!;

  // ----------------------------------------------------------- win showcase

  /// How far the win showcase has run (0 to 1, already eased).
  double get showcase => _show;
  set showcase(double t) => _show = t.clamp(0.0, 1.0);

  /// Starts the showcase from the current view.
  void beginShowcase() {
    _fromCell = cell;
    _fromOrigin = origin;
  }

  /// The whole game area, where the finished picture ends up.
  Rect get fullArea =>
      Rect.fromLTRB(pad, pad, gameSize.width - pad, gameSize.height - pad);

  /// The cell size once the picture fills [fullArea].
  double get showcaseCell => math.max(
    4,
    math.min(
      maxCell,
      math.min((fullArea.width - 16) / cols, (fullArea.height - 16) / rows),
    ),
  );

  /// Where the board may draw: [boardArea], growing into [fullArea] as the
  /// showcase runs.
  Rect get viewArea =>
      _show == 0 ? boardArea : Rect.lerp(boardArea, fullArea, _show)!;

  /// Size of a bead on the board (80% of the cell) and in storage.
  double get beadSize => cell * 0.8;
  double get storageBeadSize => slot * 0.82;

  Size get gridSize => Size(cols * cell, rows * cell);

  /// Top-left of the grid.
  Offset get origin {
    if (_show == 0) {
      return boardArea.center -
          Offset(gridSize.width / 2, gridSize.height / 2) +
          _pan;
    }
    final s = showcaseCell;
    final end = fullArea.center - Offset(cols * s / 2, rows * s / 2);
    return Offset.lerp(_fromOrigin, end, _show)!;
  }

  /// The grid area (cells only).
  Rect get gridRect => origin & gridSize;

  /// The board panel: the cells with a margin. Zoomed in, it is cut to the
  /// view, so the board sits in a rounded window instead of running off
  /// the screen's edges.
  Rect get panelRect =>
      gridRect.inflate(panelPad).intersect(viewArea.inflate(panelPad / 2));

  RRect get panel =>
      RRect.fromRectAndRadius(panelRect, const Radius.circular(AppRadius.card));

  /// True when part of the board is out of view (zoomed in).
  bool get clipped {
    final whole = gridRect.inflate(panelPad), shown = panelRect;
    return shown.width < whole.width - 0.5 || shown.height < whole.height - 0.5;
  }

  /// Which sides of the board run on past the view: left, top, right,
  /// bottom.
  (bool, bool, bool, bool) get moreBeyond {
    final whole = gridRect.inflate(panelPad), shown = panelRect;
    return (
      whole.left < shown.left - 0.5,
      whole.top < shown.top - 0.5,
      whole.right > shown.right + 0.5,
      whole.bottom > shown.bottom + 0.5,
    );
  }

  Offset cellCenter(int row, int col) =>
      origin + Offset((col + 0.5) * cell, (row + 0.5) * cell);

  Rect cellRect(int row, int col) =>
      Rect.fromLTWH(origin.dx + col * cell, origin.dy + row * cell, cell, cell);

  /// The cell under [p], or null.
  (int, int)? cellAt(Offset p) {
    if (!boardArea.contains(p)) return null;
    final local = p - origin;
    final c = (local.dx / cell).floor(), r = (local.dy / cell).floor();
    if (r < 0 || c < 0 || r >= rows || c >= cols) return null;
    return (r, c);
  }

  Offset slotCenter(int index) => Offset(
    slotsRect.left + (index % slotColumns + 0.5) * slot,
    slotsRect.top + (index ~/ slotColumns + 0.5) * slot,
  );

  /// Zooms by [factor] around [focal], then pans by [delta]. Returns true if
  /// anything changed.
  bool zoomAndPan({
    double factor = 1,
    Offset focal = Offset.zero,
    Offset delta = Offset.zero,
  }) {
    final oldZoom = _zoom, oldPan = _pan;
    final newZoom = (_zoom * factor).clamp(1.0, maxZoom);
    // Keep the point under the fingers still while zooming.
    final before = (focal - origin) / cell;
    _zoom = newZoom;
    final after = origin + before * cell;
    _pan += focal - after + delta;
    _clampPan();
    return _zoom != oldZoom || _pan != oldPan;
  }

  /// Sets the zoom and pan directly (the zoom-out animation).
  void setView(double zoom, Offset pan) {
    _zoom = zoom.clamp(1.0, maxZoom);
    _pan = pan;
    _clampPan();
  }

  Offset get pan => _pan;

  void _clampPan() {
    final maxX = math.max(0.0, (gridSize.width - boardArea.width) / 2 + 8);
    final maxY = math.max(0.0, (gridSize.height - boardArea.height) / 2 + 8);
    _pan = Offset(_pan.dx.clamp(-maxX, maxX), _pan.dy.clamp(-maxY, maxY));
  }

  /// Carries zoom and pan over to a new layout (after a resize or Expand).
  void copyViewFrom(BoardLayout other) {
    _zoom = other._zoom.clamp(1.0, maxZoom);
    _pan = other._pan;
    _clampPan();
    _show = other._show;
    _fromCell = other._fromCell;
    _fromOrigin = other._fromOrigin;
  }
}
