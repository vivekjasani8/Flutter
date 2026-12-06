import 'dart:math' as math;
import 'dart:ui';

/// Colour-blind mode (docs/PLAN.md → Accessibility): a small shape for each
/// bead colour, drawn on its beads and faintly on the cells that want it.
/// Shapes go by palette index, so a colour keeps its shape in every level.
enum BeadSymbol {
  dot,
  ring,
  square,
  frame,
  triangle,
  triangleDown,
  diamond,
  star,
  plus,
  cross,
  heart,
  bar,
  pillar,
  twoDots,
  chevron,
}

abstract final class BeadSymbols {
  /// One shape per palette colour, in palette order (K W E R O Y S T G D C
  /// B N P M). Colours that colour-blind players mix up get shapes that
  /// look nothing alike: red ♥ / green + / brown ◆ / dark green ▼,
  /// blue × / navy □ / purple ^, pink | / grey —.
  static const byColor = [
    BeadSymbol.square, // black
    BeadSymbol.ring, // white
    BeadSymbol.bar, // grey
    BeadSymbol.heart, // red
    BeadSymbol.triangle, // orange
    BeadSymbol.star, // yellow
    BeadSymbol.twoDots, // peach
    BeadSymbol.diamond, // brown
    BeadSymbol.plus, // green
    BeadSymbol.triangleDown, // dark green
    BeadSymbol.dot, // sky blue
    BeadSymbol.cross, // blue
    BeadSymbol.frame, // navy
    BeadSymbol.chevron, // purple
    BeadSymbol.pillar, // pink
  ];

  static BeadSymbol of(int color) => byColor[color % byColor.length];

  /// A colour that stands out on [bead]: dark on light beads, near-white
  /// on dark ones (whichever gives more contrast).
  static Color inkFor(Color bead) => bead.computeLuminance() > 0.22
      ? Color.lerp(bead, const Color(0xFF000000), 0.66)!
      : Color.lerp(bead, const Color(0xFFFFFFFF), 0.88)!;

  /// Paints [symbol] centred on [center], [size] across, in [color].
  static void paint(
    Canvas canvas,
    BeadSymbol symbol,
    Offset center,
    double size,
    Color color,
  ) {
    final u = size / 2; // shapes are drawn on a -1..1 square
    Offset p(double x, double y) => center + Offset(x * u, y * u);
    final fill = Paint()
      ..color = color
      ..isAntiAlias = true;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.28 * u
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    Path poly(List<(double, double)> pts) =>
        Path()..addPolygon([for (final (x, y) in pts) p(x, y)], true);
    Rect box(double l, double t, double r, double b) =>
        Rect.fromPoints(p(l, t), p(r, b));

    switch (symbol) {
      case BeadSymbol.dot:
        canvas.drawCircle(center, 0.62 * u, fill);
      case BeadSymbol.ring:
        canvas.drawCircle(center, 0.66 * u, stroke);
      case BeadSymbol.square:
        canvas.drawRect(box(-0.62, -0.62, 0.62, 0.62), fill);
      case BeadSymbol.frame:
        canvas.drawRect(box(-0.62, -0.62, 0.62, 0.62), stroke);
      case BeadSymbol.triangle:
        canvas.drawPath(poly([(0, -0.85), (0.88, 0.7), (-0.88, 0.7)]), fill);
      case BeadSymbol.triangleDown:
        canvas.drawPath(poly([(0, 0.85), (0.88, -0.7), (-0.88, -0.7)]), fill);
      case BeadSymbol.diamond:
        canvas.drawPath(
          poly([(0, -0.92), (0.72, 0), (0, 0.92), (-0.72, 0)]),
          fill,
        );
      case BeadSymbol.star:
        canvas.drawPath(
          poly([
            for (var i = 0; i < 10; i++)
              () {
                final a = -math.pi / 2 + i * math.pi / 5;
                final r = i.isEven ? 0.98 : 0.42;
                return (r * math.cos(a), r * math.sin(a) + 0.06);
              }(),
          ]),
          fill,
        );
      case BeadSymbol.plus:
        canvas
          ..drawRect(box(-0.22, -0.85, 0.22, 0.85), fill)
          ..drawRect(box(-0.85, -0.22, 0.85, 0.22), fill);
      case BeadSymbol.cross:
        canvas
          ..drawLine(
            p(-0.62, -0.62),
            p(0.62, 0.62),
            stroke..strokeWidth = 0.4 * u,
          )
          ..drawLine(p(0.62, -0.62), p(-0.62, 0.62), stroke);
      case BeadSymbol.heart:
        canvas
          ..drawCircle(p(-0.42, -0.28), 0.46 * u, fill)
          ..drawCircle(p(0.42, -0.28), 0.46 * u, fill)
          ..drawPath(poly([(-0.86, -0.12), (0.86, -0.12), (0, 0.88)]), fill);
      case BeadSymbol.bar:
        canvas.drawRect(box(-0.85, -0.24, 0.85, 0.24), fill);
      case BeadSymbol.pillar:
        canvas.drawRect(box(-0.24, -0.85, 0.24, 0.85), fill);
      case BeadSymbol.twoDots:
        canvas
          ..drawCircle(p(-0.46, 0), 0.34 * u, fill)
          ..drawCircle(p(0.46, 0), 0.34 * u, fill);
      case BeadSymbol.chevron:
        canvas.drawPath(
          Path()
            ..moveTo(p(-0.72, 0.4).dx, p(-0.72, 0.4).dy)
            ..lineTo(p(0, -0.4).dx, p(0, -0.4).dy)
            ..lineTo(p(0.72, 0.4).dx, p(0.72, 0.4).dy),
          stroke..strokeWidth = 0.36 * u,
        );
    }
  }
}
