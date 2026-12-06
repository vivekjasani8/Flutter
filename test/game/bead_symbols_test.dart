import 'dart:math' as math;
import 'dart:ui';

import 'package:bead_bloom/engine/engine.dart';
import 'package:bead_bloom/game/bead_art.dart';
import 'package:bead_bloom/game/bead_symbols.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('every palette colour has its own symbol', () {
    final n = BeadPalette.colors.length;
    expect(BeadSymbols.byColor, hasLength(n));
    expect(BeadSymbols.byColor.toSet(), hasLength(n), reason: 'all differ');
    expect(BeadSymbol.values, hasLength(n));
  });

  test('symbols stand out: dark on light beads, light on dark ones', () {
    double contrast(Color a, Color b) {
      final la = a.computeLuminance(), lb = b.computeLuminance();
      return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
    }

    for (var i = 0; i < BeadPalette.colors.length; i++) {
      final bead = BeadColors.of(i);
      expect(
        contrast(bead, BeadSymbols.inkFor(bead)),
        greaterThan(2.5),
        reason: BeadPalette.colors[i].name,
      );
    }
  });

  test('every symbol draws', () {
    final rec = PictureRecorder();
    final canvas = Canvas(rec);
    for (final s in BeadSymbol.values) {
      BeadSymbols.paint(
        canvas,
        s,
        const Offset(20, 20),
        16,
        const Color(0xFF000000),
      );
    }
    rec.endRecording().dispose();
  });

  test('bead images show the symbol only in colour-blind mode', () async {
    final art = BeadArt(pixelRatio: 1)..resize(40);
    Future<List<int>> pixels() async =>
        (await art.image(3, raised: true).toByteData())!.buffer.asUint8List();
    final plain = await pixels();
    art.symbols = true;
    final marked = await pixels();
    expect(marked, isNot(equals(plain)));
    art.symbols = false;
    expect(await pixels(), plain);
    art.dispose();
  });
}
