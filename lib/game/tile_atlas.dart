import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

/// Small pictures (tiles) drawn once, side by side, into one image, so that
/// many copies of them can go to the screen in a single
/// [ui.Canvas.drawRawAtlas] call ([AtlasBatch]) instead of one draw each.
/// On a low-end phone a draw call costs far more than the pixels it covers
/// (docs/PLAN.md → Rendering notes).
class TileAtlas {
  TileAtlas._(this.image, this.tilePixels, this._columns, this.size);

  /// Draws [count] tiles, each [size] logical pixels square, at
  /// [pixelRatio]. [paint] draws tile `i` into the square [rect].
  factory TileAtlas.draw({
    required int count,
    required double size,
    required double pixelRatio,
    required void Function(ui.Canvas canvas, int i, ui.Rect rect) paint,
    int maxTilePixels = 256,
  }) {
    final logical = math.max(1.0, size);
    final px = (logical * pixelRatio).ceil().clamp(4, maxTilePixels);
    final columns = math.max(1, math.sqrt(count).ceil());
    final rows = math.max(1, (count / columns).ceil());
    final step = px + _gap;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    for (var i = 0; i < count; i++) {
      canvas
        ..save()
        ..translate(
          ((i % columns) * step + _gap).toDouble(),
          ((i ~/ columns) * step + _gap).toDouble(),
        )
        ..scale(px / logical);
      paint(canvas, i, ui.Offset.zero & ui.Size.square(logical));
      canvas.restore();
    }
    final picture = recorder.endRecording();
    final image = picture.toImageSync(
      columns * step + _gap,
      rows * step + _gap,
    );
    picture.dispose();
    return TileAtlas._(image, px, columns, logical);
  }

  /// Clear pixels around each tile, so smoothing never picks up a
  /// neighbour.
  static const int _gap = 2;

  final ui.Image image;

  /// A tile's width and height in [image] pixels.
  final int tilePixels;

  /// The logical size the tiles were drawn at.
  final double size;

  final int _columns;

  /// Where tile [i] sits in [image].
  ui.Rect source(int i) {
    final step = tilePixels + _gap;
    return ui.Rect.fromLTWH(
      ((i % _columns) * step + _gap).toDouble(),
      ((i ~/ _columns) * step + _gap).toDouble(),
      tilePixels.toDouble(),
      tilePixels.toDouble(),
    );
  }

  void dispose() => image.dispose();
}

/// Copies of atlas tiles collected for one [ui.Canvas.drawRawAtlas] call.
/// The lists are kept and reused, so a frame allocates nothing.
class AtlasBatch {
  Float32List _transforms = Float32List(64);
  Float32List _rects = Float32List(64);
  Int32List _colors = Int32List(16);
  bool _tinted = false;

  /// Copies added since the last [clear].
  int length = 0;

  void clear() {
    length = 0;
    _tinted = false;
  }

  /// One copy of the tile at [source], centred on [center] and [size]
  /// logical pixels square. [color], if given, tints it (see [draw]).
  void add(ui.Rect source, ui.Offset center, double size, {ui.Color? color}) {
    if (length * 4 == _transforms.length) _grow();
    final scale = size / source.width;
    final k = length * 4;
    _transforms
      ..[k] = scale
      ..[k + 1] = 0
      ..[k + 2] = center.dx - size / 2
      ..[k + 3] = center.dy - size / 2;
    _rects
      ..[k] = source.left
      ..[k + 1] = source.top
      ..[k + 2] = source.right
      ..[k + 3] = source.bottom;
    if (color != null) _tinted = true;
    _colors[length] = (color ?? const ui.Color(0xFFFFFFFF)).toARGB32();
    length++;
  }

  void _grow() {
    Float32List bigger(Float32List l) =>
        Float32List(l.length * 2)..setRange(0, l.length, l);
    _transforms = bigger(_transforms);
    _rects = bigger(_rects);
    _colors = Int32List(_colors.length * 2)
      ..setRange(0, _colors.length, _colors);
  }

  /// Draws every copy from [atlas] in one call. Tinted copies multiply the
  /// tile by their colour, so a white tile takes the colour and its alpha.
  void draw(ui.Canvas canvas, ui.Image atlas, ui.Paint paint) {
    if (length == 0) return;
    canvas.drawRawAtlas(
      atlas,
      Float32List.sublistView(_transforms, 0, length * 4),
      Float32List.sublistView(_rects, 0, length * 4),
      _tinted ? Int32List.sublistView(_colors, 0, length) : null,
      _tinted ? ui.BlendMode.modulate : null,
      null,
      paint,
    );
  }
}
