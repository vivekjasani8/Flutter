import 'rng.dart';

/// Scrambles a picture deterministically from [seed].
///
/// Returns the bead colour for every cell (row-major, -1 where there is no
/// cell). Each colour gets exactly as many beads as it has target cells, so
/// the level is always solvable. Beads are laid in same-colour blobs (not
/// noise), which makes for satisfying group lifts:
///
/// 1. Walk the cells along a space-filling path: 4x4 blocks visited in a
///    seeded serpentine order, serpentine inside each block.
/// 2. Split each colour's count into chunks of `chunkMin..chunkMax` beads
///    and shuffle the chunks.
/// 3. Paint the chunks along the walk.
/// 4. Break up beads that landed on their own colour by swapping them with
///    a cell where both beads end up wrong.
///
/// A colour covering more than half the picture can't be fully scrambled;
/// `tool/validate_levels.dart` reports such levels.
List<int> generateScramble({
  required int rows,
  required int cols,
  required List<int> targets,
  required int seed,
  int chunkMin = 4,
  int chunkMax = 12,
}) {
  if (targets.length != rows * cols) {
    throw ArgumentError('targets has ${targets.length} cells, not $rows*$cols');
  }
  if (chunkMin < 1 || chunkMax < chunkMin) {
    throw ArgumentError('bad chunk sizes $chunkMin..$chunkMax');
  }
  final rng = Xorshift32(seed);
  final walk = _blockSerpentineWalk(rows, cols, targets, rng);

  final counts = <int, int>{};
  for (final i in walk) {
    counts[targets[i]] = (counts[targets[i]] ?? 0) + 1;
  }
  final chunks = <(int, int)>[];
  for (final color in counts.keys.toList()..sort()) {
    var left = counts[color]!;
    while (left > 0) {
      var size = rng.nextIntRange(chunkMin, chunkMax);
      if (size > left) size = left;
      chunks.add((color, size));
      left -= size;
    }
  }
  rng.shuffle(chunks);

  final beads = List<int>.filled(rows * cols, -1);
  var w = 0;
  for (final (color, size) in chunks) {
    for (var k = 0; k < size; k++) {
      beads[walk[w++]] = color;
    }
  }
  _breakCorrectCells(beads, targets, walk, rng);
  return beads;
}

List<int> _blockSerpentineWalk(
  int rows,
  int cols,
  List<int> targets,
  Xorshift32 rng,
) {
  const b = 4;
  final blockRows = (rows + b - 1) ~/ b;
  final blockCols = (cols + b - 1) ~/ b;
  final vertical = rng.nextBool();
  final flipRows = rng.nextBool();
  final flipCols = rng.nextBool();

  final blocks = <(int, int)>[];
  if (vertical) {
    for (var j = 0; j < blockCols; j++) {
      for (var k = 0; k < blockRows; k++) {
        blocks.add((j.isEven ? k : blockRows - 1 - k, j));
      }
    }
  } else {
    for (var i = 0; i < blockRows; i++) {
      for (var k = 0; k < blockCols; k++) {
        blocks.add((i, i.isEven ? k : blockCols - 1 - k));
      }
    }
  }

  final walk = <int>[];
  for (final (bi, bj) in blocks) {
    final r0 = (flipRows ? blockRows - 1 - bi : bi) * b;
    final c0 = (flipCols ? blockCols - 1 - bj : bj) * b;
    for (var dr = 0; dr < b; dr++) {
      final r = r0 + dr;
      if (r >= rows) continue;
      for (var k = 0; k < b; k++) {
        final c = c0 + (dr.isEven ? k : b - 1 - k);
        if (c >= cols) continue;
        final i = r * cols + c;
        if (targets[i] >= 0) walk.add(i);
      }
    }
  }
  return walk;
}

void _breakCorrectCells(
  List<int> beads,
  List<int> targets,
  List<int> walk,
  Xorshift32 rng,
) {
  const triesPerCell = 50;
  for (final i in walk) {
    if (beads[i] != targets[i]) continue;
    for (var t = 0; t < triesPerCell; t++) {
      final j = walk[rng.nextInt(walk.length)];
      if (beads[i] != targets[j] && beads[j] != targets[i]) {
        final tmp = beads[i];
        beads[i] = beads[j];
        beads[j] = tmp;
        break;
      }
    }
  }
}
