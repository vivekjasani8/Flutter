/// A cell position. Matrix indices are always `[row][col]`.
class CellPos {
  const CellPos(this.row, this.col);

  final int row;
  final int col;

  @override
  bool operator ==(Object other) =>
      other is CellPos && other.row == row && other.col == col;

  @override
  int get hashCode => Object.hash(row, col);

  @override
  String toString() => '($row,$col)';
}

/// One bead flying from one place to another. A null [from] or [to] means
/// storage; the storage slot is the bead's index in the batch's
/// [MoveBatch.storageAfter].
class Move {
  const Move({required this.beadId, required this.color, this.from, this.to});

  final int beadId;
  final int color;
  final CellPos? from;
  final CellPos? to;

  bool get fromStorage => from == null;
  bool get toStorage => to == null;

  @override
  String toString() =>
      'Move(#$beadId ${from ?? 'storage'} -> ${to ?? 'storage'})';
}

enum MoveKind {
  /// Lifted beads placed on the board.
  place,

  /// Lifted beads sent to storage.
  store,

  /// Stored beads dropping into empty cells (rule 8).
  settle,

  /// Beads moved by a tool (Magic Box, Fly Back, Magnet).
  tool,
}

/// Moves to animate together. Play [moves] in order (a bead may appear more
/// than once in a tool batch), then lay storage out as [storageAfter].
class MoveBatch {
  const MoveBatch(this.kind, this.moves, this.storageAfter);

  final MoveKind kind;
  final List<Move> moves;

  /// Bead ids in storage after this batch, in display order.
  final List<int> storageAfter;
}

/// What one player action did: batches to animate in order, plus the beads
/// still lifted (rule 4), if any.
class MoveResult {
  const MoveResult({this.batches = const [], this.remaining});

  final List<MoveBatch> batches;
  final Selection? remaining;

  /// True when nothing moved (for example, storage was full).
  bool get isEmpty => batches.isEmpty;

  /// Beads moved by the player's action itself (not counting settle).
  int get movedCount => batches.isEmpty || batches.first.kind == MoveKind.settle
      ? 0
      : batches.first.moves.length;
}

/// A lifted group (rule 1). [beadIds] are in source order (rule 2): the
/// first one leaves first. A selection is UI state and is never saved.
class Selection {
  const Selection({
    required this.color,
    required this.beadIds,
    required this.tapped,
  });

  final int color;
  final List<int> beadIds;

  /// Where the player tapped to lift the group. Null for beads lifted from
  /// storage ([Puzzle.liftFromStorage], with auto-fill off).
  final CellPos? tapped;

  /// True when the beads were lifted from storage, not from the board.
  bool get fromStorage => tapped == null;

  int get size => beadIds.length;
}

/// The hint: lift the group at [tap], then tap [anchor], or tap storage when
/// [anchor] is null. [beadsHome] is how many beads that sends home.
class Hint {
  const Hint({
    required this.tap,
    required this.anchor,
    required this.beadsHome,
  });

  final CellPos tap;
  final CellPos? anchor;
  final int beadsHome;

  @override
  String toString() => 'Hint(lift $tap, place at ${anchor ?? 'storage'})';
}
