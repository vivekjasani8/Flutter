// Draws the app icon from the game's own beads (BeadArt.paintBead), so the
// icon looks like the game. Writes the sources to assets/icon/ (not bundled
// in the app) and a preview at phone sizes to build/icon_preview.png:
//
//   flutter test tool/gen_icon.dart
//   dart run flutter_launcher_icons
//
// The second step turns the sources into every Android and iOS size
// (settings in flutter_launcher_icons.yaml).
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:bead_bloom/engine/engine.dart';
import 'package:bead_bloom/game/bead_art.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

/// The picture, one letter per cell (palette keys; `.` is empty). A
/// four-petal bloom with one petal bead still missing: its cell shows the
/// pale target colour, and the bead hovers above it, raised, on its way in.
const _bloom = [
  '.MM.MM.',
  'MMM.MM_',
  'MMMYMMM',
  '..YOY..',
  'MMMYMMM',
  'MMM.MMM',
  '.MM.MM.',
];

/// The missing bead: its cell, and where it hovers (in cells, up-right).
const _missing = (row: 1, col: 6);
const _hover = Offset(0.32, -0.42);

const _lilacLight = Color(0xFFF3E9FD);
const _lilac = Color(0xFFCDB6EF);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('draw the app icon', () async {
    Directory('assets/icon').createSync(recursive: true);
    Directory('build').createSync(recursive: true);

    // iOS and older Android: the whole icon, square (the system rounds it).
    await _save('assets/icon/icon.png', 1024, (c, s) {
      _background(c, s);
      _flower(c, s, width: 0.74);
    });
    // Android adaptive icon: background and foreground layers. Only the
    // middle 66 of 108 dp is sure to show, so the flower is smaller.
    await _save('assets/icon/background.png', 1024, _background);
    await _save(
      'assets/icon/foreground.png',
      1024,
      (c, s) => _flower(c, s, width: 0.5),
    );
    // Android 13 themed icons: one colour, the system tints it.
    await _save(
      'assets/icon/monochrome.png',
      1024,
      (c, s) => _flower(c, s, width: 0.5, mono: true),
    );
    // Google Play's store listing icon.
    await _save('assets/icon/play_store.png', 512, (c, s) {
      _background(c, s);
      _flower(c, s, width: 0.74);
    });

    await _preview();
  });
}

void _background(Canvas canvas, double size) {
  final rect = Offset.zero & Size.square(size);
  canvas.drawRect(
    rect,
    Paint()
      ..shader = ui.Gradient.linear(rect.topLeft, rect.bottomRight, [
        _lilacLight,
        _lilac,
      ]),
  );
}

/// The bloom, centred, [width] of the icon wide.
void _flower(
  Canvas canvas,
  double size, {
  required double width,
  bool mono = false,
}) {
  final rows = _bloom.length;
  final cols = _bloom.first.length;
  final cell = size * width / math.max(rows, cols);
  final origin = Offset(
    (size - cell * cols) / 2,
    // A little low, to leave room for the hovering bead.
    (size - cell * rows) / 2 + cell * 0.15,
  );
  final bead = cell * 0.88;
  Rect beadAt(double row, double col) => Rect.fromCenter(
    center: origin + Offset((col + 0.5) * cell, (row + 0.5) * cell),
    width: bead,
    height: bead,
  );
  final white = Paint()..color = const Color(0xFFFFFFFF);
  final round = Radius.circular(bead * 0.24);

  for (var r = 0; r < rows; r++) {
    for (var c = 0; c < cols; c++) {
      final key = _bloom[r][c];
      if (key == '.') continue;
      if (key == '_') {
        // The empty cell waiting for the missing bead.
        final color = BeadPalette.indexOf('M');
        final rect = beadAt(r.toDouble(), c.toDouble());
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, round),
          mono
              ? (Paint()..color = const Color(0x66FFFFFF))
              : (Paint()..color = BeadColors.tint(color)),
        );
        continue;
      }
      final rect = beadAt(r.toDouble(), c.toDouble());
      if (mono) {
        canvas.drawRRect(RRect.fromRectAndRadius(rect, round), white);
      } else {
        BeadArt.paintBead(
          canvas,
          rect,
          BeadPalette.indexOf(key),
          raised: false,
        );
      }
    }
  }

  // The hovering bead: raised, with a soft shadow on the cell below.
  final hover = beadAt(_missing.row + _hover.dy, _missing.col + _hover.dx);
  if (mono) {
    canvas.drawRRect(RRect.fromRectAndRadius(hover, round), white);
    return;
  }
  canvas.drawRRect(
    RRect.fromRectAndRadius(hover.shift(Offset(0, bead * 0.16)), round),
    Paint()
      ..color = const Color(0x33462D14)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, bead * 0.08),
  );
  BeadArt.paintBead(canvas, hover, BeadPalette.indexOf('M'), raised: true);
}

Future<ui.Image> _draw(int size, void Function(Canvas, double) paint) async {
  final recorder = ui.PictureRecorder();
  paint(Canvas(recorder), size.toDouble());
  final picture = recorder.endRecording();
  final image = await picture.toImage(size, size);
  picture.dispose();
  return image;
}

Future<void> _save(
  String path,
  int size,
  void Function(Canvas, double) paint,
) async {
  final image = await _draw(size, paint);
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  File(path).writeAsBytesSync(png!.buffer.asUint8List());
  image.dispose();
}

/// How the icon looks on a phone: masked as a circle and a rounded square,
/// at launcher sizes (192, 96 and 48 px).
Future<void> _preview() async {
  final full = await _draw(1024, (c, s) {
    _background(c, s);
    _flower(c, s, width: 0.74);
  });
  final layered = await _draw(1024, (c, s) {
    _background(c, s);
    _flower(c, s, width: 0.5);
  });
  const sizes = [192.0, 96.0, 48.0];
  const gap = 24.0;
  final width = sizes.fold(0.0, (w, s) => w + s + gap) * 2 + gap;
  await _save('build/icon_preview.png', width.round(), (canvas, _) {
    canvas.drawColor(const Color(0xFFFFFFFF), BlendMode.src);
    final paint = Paint()..filterQuality = FilterQuality.high;
    var x = gap;
    for (final (image, circle) in [(layered, true), (full, false)]) {
      for (final s in sizes) {
        final dst = Rect.fromLTWH(x, gap, s, s);
        canvas.save();
        // Adaptive icons show the middle 72 of 108 dp.
        final src = circle
            ? Rect.fromCenter(
                center: const Offset(512, 512),
                width: 1024 * 72 / 108,
                height: 1024 * 72 / 108,
              )
            : const Rect.fromLTWH(0, 0, 1024, 1024);
        canvas.clipRRect(
          RRect.fromRectAndRadius(
            dst,
            Radius.circular(circle ? s / 2 : s * 0.22),
          ),
        );
        canvas.drawImageRect(image, src, dst, paint);
        canvas.restore();
        x += s + gap;
      }
    }
  });
}
