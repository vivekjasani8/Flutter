// Par for a run of seeds, starting at each level file's own seed. Use it to
// pick seeds that give a chapter a smooth difficulty curve.
//
//   dart run tool/try_seeds.dart assets/levels/c03_l*.json [--count 8]
//
// Prints `seed:par` per try; `!` means more than 5% of cells start home and
// `X` that the bot could not solve it (the validator rejects both).

import 'dart:convert';
import 'dart:io';

import 'package:bead_bloom/engine/engine.dart';

void main(List<String> args) {
  final countAt = args.indexOf('--count');
  final count = countAt >= 0 ? int.parse(args[countAt + 1]) : 8;
  final files = [
    for (var i = 0; i < args.length; i++)
      if (i != countAt && i != countAt + 1) args[i],
  ];
  for (final path in files) {
    final json =
        jsonDecode(File(path).readAsStringSync()) as Map<String, Object?>;
    final first = json['seed']! as int;
    final tries = <String>[];
    for (var seed = first; seed < first + count; seed++) {
      final puzzle = Puzzle.fromLevel(
        LevelDef.fromJson({...json, 'seed': seed}),
      );
      final bot = solveWithBot(puzzle.copy());
      final par = bot.solved ? '${parFromBotTaps(bot.taps)}' : 'X';
      final home = puzzle.lockedCount / puzzle.cellCount > 0.05 ? '!' : '';
      tries.add('$seed:$par$home');
    }
    stdout.writeln('${json['name']}: ${tries.join(' ')}');
  }
}
