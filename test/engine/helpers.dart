import 'dart:convert';
import 'dart:io';

import 'package:bead_bloom/engine/engine.dart';

/// Palette index for a level-file key, e.g. `k('B')`.
int k(String key) => BeadPalette.indexOf(key);

/// Builds a board from pictures. [targets]: palette keys, `.` for no cell.
/// [beads]: palette keys, `_` for an empty cell, `.` for no cell.
/// [storage]: colours in storage.
Puzzle board(
  List<String> targets,
  List<String> beads, {
  String storage = '',
  int capacity = 30,
  int seed = 1,
}) {
  final rows = targets.length, cols = targets.first.length;
  return Puzzle.fromColors(
    rows: rows,
    cols: cols,
    targets: [
      for (final row in targets)
        for (final ch in row.split('')) ch == '.' ? -1 : k(ch),
    ],
    cellColors: [
      for (final row in beads)
        for (final ch in row.split('')) ch == '.' || ch == '_' ? -1 : k(ch),
    ],
    storageColors: [
      for (final ch in storage.split(''))
        if (ch.isNotEmpty) k(ch),
    ],
    capacity: capacity,
    seed: seed,
  );
}

/// Where each bead of a selection sits, in source order.
List<CellPos> cellsOf(Puzzle p, Selection s) => [
  for (final id in s.beadIds) p.cellOfBead(id)!,
];

/// The sample levels shipped in assets/levels, in play order.
List<LevelDef> sampleLevels() {
  final index =
      jsonDecode(File('assets/levels/index.json').readAsStringSync())
          as Map<String, Object?>;
  return [
    for (final f in (index['levels']! as List<Object?>).cast<String>())
      LevelDef.fromJson(
        jsonDecode(File('assets/levels/$f').readAsStringSync())
            as Map<String, Object?>,
      ),
  ];
}

/// The example agreed in chat: a 3x3 blue block on the left, a blue target
/// area on the right whose middle column (col 4) is already done, so the two
/// empty columns (3 and 5) are not connected. Storage holds 6 yellow.
Puzzle example() => board(
  ['YYYBBB', 'YYYBBB', 'YYYBBB', 'BBBTTT'],
  ['BBB_B_', 'BBB_B_', 'BBB_B_', 'YYYTTT'],
  storage: 'YYYYYY',
);
