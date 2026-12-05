// Checks every level in assets/levels/index.json and computes par.
//
//   dart run tool/validate_levels.dart              # check (CI runs this)
//   dart run tool/validate_levels.dart --write-par  # also update parTaps
//
// A level fails when it can't be parsed or solved, has a colour with fewer
// than 3 cells, is bigger than its slot allows, starts with more than 5% of
// cells already home, has a stale parTaps, or its par jumps more than 40%
// (and more than 5 taps) from the level before. The 3 tutorial levels are
// exempt from the jump rule: they ramp up on purpose. Writes a CSV report to
// build/level_report.csv for checking the difficulty curve.

import 'dart:convert';
import 'dart:io';

import 'package:bead_bloom/engine/engine.dart';

const _maxStartLocked = 0.05;
const _tutorialLevels = 3;

/// The largest side allowed for the n-th level (1-based), per docs/PLAN.md.
int maxSideFor(int n) => n <= 3
    ? 8
    : n <= 10
    ? 12
    : n <= 30
    ? 18
    : n <= 60
    ? 24
    : 32;

void main(List<String> args) {
  final writePar = args.contains('--write-par');
  final dirIndex = args.indexOf('--dir');
  final dir = Directory(
    dirIndex >= 0 && dirIndex + 1 < args.length
        ? args[dirIndex + 1]
        : 'assets/levels',
  );

  final index = jsonDecode(File('${dir.path}/index.json').readAsStringSync());
  final files = switch (index) {
    {'levels': final List<Object?> list} => list.cast<String>(),
    _ => throw const FormatException('index.json needs a "levels" list'),
  };

  final failures = <String>[];
  final csv = StringBuffer(
    'n,id,name,width,height,cells,colours,start_locked_pct,bot_taps,par\n',
  );
  final ids = <String>{};
  var prevPar = 0;

  stdout.writeln(
    '  #  id         name             size   cells col  locked  bot  par',
  );
  for (var k = 0; k < files.length; k++) {
    final n = k + 1;
    final file = File('${dir.path}/${files[k]}');
    void fail(String why) => failures.add('${files[k]}: $why');

    final LevelDef def;
    try {
      def = LevelDef.fromJson(
        jsonDecode(file.readAsStringSync()) as Map<String, Object?>,
      );
    } on Object catch (e) {
      fail('cannot load ($e)');
      continue;
    }
    if (!ids.add(def.id)) fail('duplicate id ${def.id}');
    if ('${def.id}.json' != files[k]) {
      fail('file name should be ${def.id}.json');
    }

    final counts = def.colorCounts();
    counts.forEach((color, count) {
      if (count < 3) {
        fail('colour ${BeadPalette.keyOf(color)} has only $count cells');
      }
    });
    final side = def.width > def.height ? def.width : def.height;
    if (side > maxSideFor(n)) {
      fail(
        'size ${def.width}x${def.height} is above ${maxSideFor(n)} for level $n',
      );
    }

    final puzzle = Puzzle.fromLevel(def);
    final lockedPct = puzzle.lockedCount / puzzle.cellCount;
    if (lockedPct > _maxStartLocked) {
      fail(
        '${(lockedPct * 100).toStringAsFixed(1)}% of cells start home '
        '(max 5%); no colour should cover more than half the picture',
      );
    }

    final bot = solveWithBot(puzzle.copy());
    var par = 0;
    if (!bot.solved) {
      fail('the bot could not solve it');
    } else {
      par = parFromBotTaps(bot.taps);
      if (writePar) {
        if (def.difficulty.parTaps != par) {
          final updated = def.copyWith(
            difficulty: def.difficulty.copyWith(parTaps: par),
          );
          file.writeAsStringSync(
            '${const JsonEncoder.withIndent('  ').convert(updated.toJson())}\n',
          );
        }
      } else if (def.difficulty.parTaps != par) {
        fail(
          'parTaps is ${def.difficulty.parTaps}, should be $par '
          '(run with --write-par)',
        );
      }
      if (n > _tutorialLevels &&
          prevPar > 0 &&
          par > prevPar * 1.4 &&
          par - prevPar > 5) {
        fail('par jumps from $prevPar to $par');
      }
      prevPar = par;
    }

    final pct = (lockedPct * 100).toStringAsFixed(1);
    stdout.writeln(
      '${'$n'.padLeft(3)}  ${def.id.padRight(9)}  ${def.name.padRight(15)}  '
      '${'${def.width}x${def.height}'.padRight(5)}  '
      '${'${puzzle.cellCount}'.padLeft(5)}  ${'${counts.length}'.padLeft(3)}  '
      '${'$pct%'.padLeft(6)}  ${'${bot.taps}'.padLeft(3)}  ${'$par'.padLeft(3)}',
    );
    csv.writeln(
      '$n,${def.id},"${def.name}",${def.width},${def.height},'
      '${puzzle.cellCount},${counts.length},$pct,${bot.taps},$par',
    );
  }

  Directory('build').createSync(recursive: true);
  File('build/level_report.csv').writeAsStringSync(csv.toString());

  if (failures.isEmpty) {
    stdout.writeln('\nAll ${files.length} levels OK.');
  } else {
    stderr.writeln('\n${failures.length} problem(s):');
    for (final f in failures) {
      stderr.writeln('  - $f');
    }
    exitCode = 1;
  }
}
