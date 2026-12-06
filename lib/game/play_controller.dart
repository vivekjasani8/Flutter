import '../engine/engine.dart';

/// What a tap did. The view animates it; the model has already changed.
sealed class TapOutcome {
  const TapOutcome();
}

enum IgnoreReason { nothingThere, locked, nothingLifted, notATarget }

/// Nothing happened.
class Ignored extends TapOutcome {
  const Ignored(this.reason);
  final IgnoreReason reason;
}

/// Rule 1 (and rule 7, switching): [selection] is now lifted. [putDown] is
/// the group that was lifted before, if any; it goes back down.
class Lifted extends TapOutcome {
  const Lifted(this.selection, {this.putDown});
  final Selection selection;
  final Selection? putDown;
}

/// Rule 7: the lifted group was tapped again and goes back down.
class PutDown extends TapOutcome {
  const PutDown(this.selection);
  final Selection selection;
}

/// Rules 3, 4, 6, 8: beads moved. [previous] is the selection before the
/// move; [MoveResult.remaining] is what is still lifted.
class Moved extends TapOutcome {
  const Moved(this.result, this.previous);
  final MoveResult result;
  final Selection previous;
}

/// Rule 6: storage tapped but it has no free slot. Nothing moved.
class StorageFull extends TapOutcome {
  const StorageFull(this.selection);
  final Selection selection;
}

/// A brain level has no taps left: the tap would have placed or stored
/// [selection], so nothing moved. The screen offers more taps.
class OutOfTaps extends TapOutcome {
  const OutOfTaps(this.selection);
  final Selection selection;
}

/// Turns taps into engine calls, following the agreed rules. Holds the
/// lifted group (a selection is UI state: never saved).
class PlayController {
  PlayController(this.puzzle);

  final Puzzle puzzle;
  Selection? _selection;

  Selection? get selection => _selection;

  /// Empty cells the lifted group can go to (the circled targets).
  List<CellPos> get targets {
    final s = _selection;
    return s == null ? const [] : puzzle.targetsFor(s.color);
  }

  TapOutcome tapCell(int row, int col) {
    final current = _selection;
    if (!puzzle.hasCell(row, col)) {
      return const Ignored(IgnoreReason.nothingThere);
    }

    final bead = puzzle.beadAt(row, col);
    if (bead >= 0) {
      if (puzzle.isLocked(row, col)) return const Ignored(IgnoreReason.locked);
      if (current != null && current.beadIds.contains(bead)) {
        _selection = null;
        return PutDown(current);
      }
      final lifted = puzzle.lift(row, col)!;
      _selection = lifted;
      return Lifted(lifted, putDown: current);
    }

    // An empty cell: place there if it is a circled target.
    if (current == null) return const Ignored(IgnoreReason.nothingLifted);
    if (!puzzle.canPlaceAt(current, row, col)) {
      return const Ignored(IgnoreReason.notATarget);
    }
    if (puzzle.outOfTaps && !current.fromStorage) return OutOfTaps(current);
    final result = puzzle.placeAt(current, row, col);
    _selection = result.remaining;
    return Moved(result, current);
  }

  /// Storage tapped. [color] is the stored colour under the finger, if any.
  /// Lifted board beads go to storage (rule 6). With auto-fill off, a tap
  /// on a stored colour lifts those beads instead, and tapping storage
  /// again puts them back down (or switches to the colour tapped).
  TapOutcome tapStorage({int? color}) {
    final current = _selection;
    if (current != null && current.fromStorage) {
      _selection = null;
      final other = color == null || color == current.color
          ? null
          : puzzle.liftFromStorage(color);
      if (other == null) return PutDown(current);
      _selection = other;
      return Lifted(other, putDown: current);
    }
    if (current == null) {
      if (color == null || puzzle.autoSettle) {
        return const Ignored(IgnoreReason.nothingLifted);
      }
      final lifted = puzzle.liftFromStorage(color);
      if (lifted == null) return const Ignored(IgnoreReason.nothingThere);
      _selection = lifted;
      return Lifted(lifted);
    }
    if (puzzle.outOfTaps) return OutOfTaps(current);
    final result = puzzle.placeInStorage(current);
    if (result.isEmpty) return StorageFull(current);
    _selection = result.remaining;
    return Moved(result, current);
  }

  /// Puts the lifted group down (before a tool runs, or on leaving).
  Selection? putDown() {
    final s = _selection;
    _selection = null;
    return s;
  }
}
