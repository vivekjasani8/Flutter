import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme/tokens.dart';
import '../../engine/engine.dart';
import '../../game/bead_art.dart';

/// Draws [level]'s finished picture in beads, as a PNG for sharing.
Future<Uint8List> renderPicturePng(LevelDef level, {double size = 720}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final rect = Offset.zero & Size.square(size);
  canvas.drawRRect(
    RRect.fromRectAndRadius(rect, const Radius.circular(48)),
    Paint()..color = AppColors.panel,
  );
  final margin = size * 0.08;
  final side = level.width > level.height ? level.width : level.height;
  final cell = (size - 2 * margin) / side;
  final dx = (size - cell * level.width) / 2;
  final dy = (size - cell * level.height) / 2;
  final targets = level.targets();
  for (var r = 0; r < level.height; r++) {
    for (var c = 0; c < level.width; c++) {
      final t = targets[r * level.width + c];
      if (t < 0) continue;
      final bead = Rect.fromLTWH(
        dx + c * cell + cell * 0.08,
        dy + r * cell + cell * 0.08,
        cell * 0.84,
        cell * 0.84,
      );
      BeadArt.paintBead(canvas, bead, t, raised: false);
    }
  }
  final image = await recorder.endRecording().toImage(
    size.round(),
    size.round(),
  );
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}

/// Opens the phone's share sheet with the finished picture. Returns false
/// if sharing isn't available.
Future<bool> sharePicture(LevelDef level) async {
  try {
    final png = await renderPicturePng(level);
    await SharePlus.instance.share(
      ShareParams(
        text: 'I made "${level.name}" in Bead Bloom!',
        files: [
          XFile.fromData(
            png,
            mimeType: 'image/png',
            name: 'bead-bloom-${level.id}.png',
          ),
        ],
      ),
    );
    return true;
  } on Object {
    return false;
  }
}
