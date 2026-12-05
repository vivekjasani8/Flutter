// Plays a level in the terminal, to try the rules without any UI.
//
//   dart run tool/play.dart assets/levels/c01_l01.json
//
// Each cell shows two characters: the bead's colour key, then the cell's
// target key in lower case. "R." is a red bead that is home (locked),
// "Rc" a red bead on a sky-blue cell, "_c" an empty sky-blue cell.

import 'dart:convert';
import 'dart:io';

import 'package:bead_bloom/engine/engine.dart';

void main(List<String> args) {
  final path = args.isEmpty ? 'assets/levels/c01_l01.json' : args.first;
  final def = LevelDef.fromJson(
    jsonDecode(File(path).readAsStringSync()) as Map<String, Object?>,
  );
  final p = Puzzle.fromLevel(def);
  Selection? lifted;
  stdout.writeln('${def.name} (${def.id}), par ${def.difficulty.parTaps}');
  stdout.writeln(
    'Commands: l <row> <col> lift | p <row> <col> place | s storage | '
    'd put down | h hint | m magnet | f fly back | x magic box | '
    'e expand | b bot | q quit',
  );

  while (!p.isSolved) {
    _draw(p, lifted);
    stdout.write('> ');
    final line = stdin.readLineSync();
    if (line == null) return;
    // Strip a byte-order mark: Windows PowerShell adds one to piped input.
    final parts = line.replaceAll('﻿', '').trim().split(RegExp(r'\s+'));
    int at(int i) => i < parts.length ? int.tryParse(parts[i]) ?? -1 : -1;
    try {
      switch (parts.first) {
        case 'q':
          return;
        case 'l':
          lifted = p.lift(at(1), at(2));
          stdout.writeln(
            lifted == null
                ? 'Nothing to lift there.'
                : 'Lifted ${lifted.size} ${_name(lifted.color)} beads. '
                      'Targets: ${p.targetsFor(lifted.color).join(' ')}',
          );
        case 'p':
          final s = lifted;
          if (s == null || !p.canPlaceAt(s, at(1), at(2))) {
            stdout.writeln(
              'Lift a group, then pick an empty cell of its colour.',
            );
            break;
          }
          lifted = _report(p.placeAt(s, at(1), at(2)));
        case 's':
          final s = lifted;
          if (s == null) {
            stdout.writeln('Lift a group first.');
            break;
          }
          final r = p.placeInStorage(s);
          if (r.isEmpty) stdout.writeln('Storage full.');
          lifted = _report(r);
        case 'd':
          lifted = null;
        case 'h':
          stdout.writeln(p.hint());
        case 'm' || 'f' || 'x':
          lifted = null;
          final r = switch (parts.first) {
            'm' => p.useMagnet(),
            'f' => p.useFlyBack(),
            _ => p.useMagicBox(),
          };
          stdout.writeln(r == null ? 'Nothing to do.' : 'Tool used.');
          if (r != null) _report(r);
        case 'e':
          stdout.writeln(
            p.expandStorage() ? 'Storage expanded.' : 'Already expanded.',
          );
        case 'b':
          lifted = null;
          final r = solveWithBot(p);
          stdout.writeln('Bot: ${r.taps} taps, solved: ${r.solved}');
        default:
          stdout.writeln('Unknown command.');
      }
    } on Object catch (e) {
      stdout.writeln('Error: $e');
    }
  }
  _draw(p, null);
  final par = def.difficulty.parTaps;
  final stars = starsFor(taps: p.placements, par: par, toolsUsed: p.toolsUsed);
  stdout.writeln('Picture complete in ${p.placements} taps: $stars stars.');
}

Selection? _report(MoveResult r) {
  for (final b in r.batches) {
    stdout.writeln('  ${b.kind.name}: ${b.moves.length} bead(s)');
  }
  final rest = r.remaining;
  if (rest != null) stdout.writeln('  ${rest.size} still lifted.');
  return rest;
}

String _name(int color) => BeadPalette.colors[color].name;

void _draw(Puzzle p, Selection? lifted) {
  final up = <int>{...?lifted?.beadIds};
  final header = StringBuffer('    ');
  for (var c = 0; c < p.cols; c++) {
    header.write('${c.toString().padLeft(2)} ');
  }
  stdout.writeln(header);
  for (var r = 0; r < p.rows; r++) {
    final line = StringBuffer('${r.toString().padLeft(2)}  ');
    for (var c = 0; c < p.cols; c++) {
      if (!p.hasCell(r, c)) {
        line.write('   ');
        continue;
      }
      final target = BeadPalette.keyOf(p.targetAt(r, c)).toLowerCase();
      final bead = p.beadAt(r, c);
      if (bead < 0) {
        line.write('_$target ');
      } else {
        final key = BeadPalette.keyOf(p.colorOfBead(bead));
        line.write(
          p.isLocked(r, c)
              ? '$key. '
              : '$key$target${up.contains(bead) ? '^' : ' '}',
        );
      }
    }
    stdout.writeln(line);
  }
  final stored = p.storageBeads.map((b) => BeadPalette.keyOf(p.colorOfBead(b)));
  stdout.writeln(
    'Storage ${p.storageBeads.length}/${p.storageCapacity}: ${stored.join()}'
    '   taps ${p.placements}',
  );
}
