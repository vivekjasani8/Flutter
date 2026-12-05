import 'puzzle.dart';

/// The result of a bot run.
class BotResult {
  const BotResult({required this.solved, required this.taps});

  final bool solved;

  /// Placements made (a "tap" for par and stars).
  final int taps;
}

/// The greedy bot: always follows [Puzzle.hint], placing once per lift
/// (leftover beads are put back down). Used for par and level validation.
/// Mutates [puzzle]; pass a copy to keep the original.
BotResult solveWithBot(Puzzle puzzle, {int? maxTaps}) {
  final limit = maxTaps ?? puzzle.cellCount * 4 + 10;
  var taps = 0;
  while (!puzzle.isSolved) {
    if (taps >= limit) return BotResult(solved: false, taps: taps);
    final hint = puzzle.hint();
    if (hint == null) break;
    final sel = puzzle.lift(hint.tap.row, hint.tap.col);
    if (sel == null) return BotResult(solved: false, taps: taps);
    final anchor = hint.anchor;
    final result = anchor == null
        ? puzzle.placeInStorage(sel)
        : puzzle.placeAt(sel, anchor.row, anchor.col);
    if (result.isEmpty) return BotResult(solved: false, taps: taps);
    taps++;
  }
  return BotResult(solved: puzzle.isSolved, taps: taps);
}
