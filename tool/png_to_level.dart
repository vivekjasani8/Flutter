// Converts pixel art (PNG) into a level file.
//
//   dart run tool/png_to_level.dart art/windmill.png \
//       --id c02_l01 --name "Windmill" --chapter 2 --seed 1201
//
// Every pixel snaps to the nearest bead palette colour; transparent pixels
// (alpha < 128) become "no cell". Writes assets/levels/<id>.json (or --out).
// Then add the file to assets/levels/index.json and run
// `dart run tool/validate_levels.dart --write-par`.

import 'dart:convert';
import 'dart:io';

import 'package:bead_bloom/engine/engine.dart';
import 'package:image/image.dart' as img;

void main(List<String> args) {
  if (args.isEmpty || args.first.startsWith('--')) {
    stderr.writeln(
      'Usage: dart run tool/png_to_level.dart <file.png> --id <id> '
      '--name <name> [--chapter 1] [--seed 1] [--out <file.json>]',
    );
    exitCode = 64;
    return;
  }
  String? opt(String name) {
    final i = args.indexOf('--$name');
    return i >= 0 && i + 1 < args.length ? args[i + 1] : null;
  }

  final id = opt('id');
  final name = opt('name');
  if (id == null || name == null) {
    stderr.writeln('--id and --name are required');
    exitCode = 64;
    return;
  }
  final image = img.decodePng(File(args.first).readAsBytesSync());
  if (image == null) {
    stderr.writeln('Could not read ${args.first} as a PNG');
    exitCode = 65;
    return;
  }

  final rows = <String>[];
  final used = <String, int>{};
  for (var y = 0; y < image.height; y++) {
    final row = StringBuffer();
    for (var x = 0; x < image.width; x++) {
      final p = image.getPixel(x, y);
      if (p.a < 128) {
        row.write('.');
        continue;
      }
      final key = _nearestKey(p.r.toInt(), p.g.toInt(), p.b.toInt());
      used[key] = (used[key] ?? 0) + 1;
      row.write(key);
    }
    rows.add(row.toString());
  }

  final def = LevelDef(
    id: id,
    name: name,
    chapter: int.parse(opt('chapter') ?? '1'),
    width: image.width,
    height: image.height,
    palette: used.keys.toList(),
    rows: rows,
    seed: int.parse(opt('seed') ?? '1'),
  );
  final out = File(opt('out') ?? 'assets/levels/$id.json');
  out.writeAsStringSync(
    '${const JsonEncoder.withIndent('  ').convert(def.toJson())}\n',
  );

  stdout.writeln(
    'Wrote ${out.path}: ${def.width}x${def.height}, '
    '${def.cellCount} cells, ${used.length} colours.',
  );
  final total = def.cellCount;
  used.forEach((key, count) {
    final share = (count * 100 / total).toStringAsFixed(0);
    final warn = count < 3
        ? '  <- fewer than 3 cells'
        : count * 2 > total
        ? '  <- over half the picture'
        : '';
    stdout.writeln('  $key ${count.toString().padLeft(4)} ($share%)$warn');
  });
}

String _nearestKey(int r, int g, int b) {
  var best = '';
  var bestD = 1 << 30;
  for (final c in BeadPalette.colors) {
    final dr = r - ((c.argb >> 16) & 0xFF);
    final dg = g - ((c.argb >> 8) & 0xFF);
    final db = b - (c.argb & 0xFF);
    final d = dr * dr + dg * dg + db * db;
    if (d < bestD) {
      bestD = d;
      best = c.key;
    }
  }
  return best;
}
