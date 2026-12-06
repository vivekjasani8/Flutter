/// The storage tray: an ordered list of bead ids, kept sorted into colour
/// blocks (rule 9). A new bead joins the end of its colour's block. A colour
/// seen for the first time starts a new block at the end.
class Storage {
  Storage(this._beadColor, {required int capacity}) : _capacity = capacity {
    if (capacity < 1) {
      throw ArgumentError.value(capacity, 'capacity', 'must be at least 1');
    }
  }

  /// Colour of each bead id, shared with the puzzle (never modified here).
  final List<int> _beadColor;
  final List<int> _beads = [];
  int _capacity;

  int get capacity => _capacity;
  int get length => _beads.length;
  int get free => _capacity - _beads.length;
  bool get isEmpty => _beads.isEmpty;
  bool get isFull => _beads.length >= _capacity;

  /// The stored bead ids in display order.
  List<int> get beads => List.unmodifiable(_beads);

  int beadAt(int index) => _beads[index];
  int indexOf(int beadId) => _beads.indexOf(beadId);

  bool containsColor(int color) => _beads.any((b) => _beadColor[b] == color);

  int countOf(int color) => _beads.where((b) => _beadColor[b] == color).length;

  /// Adds [beadId] to the end of its colour block. Throws if full.
  void add(int beadId) {
    if (isFull) throw StateError('Storage is full');
    final color = _beadColor[beadId];
    final last = _beads.lastIndexWhere((b) => _beadColor[b] == color);
    if (last < 0) {
      _beads.add(beadId);
    } else {
      _beads.insert(last + 1, beadId);
    }
  }

  /// Removes and returns the last bead of [color], or null if there is none.
  int? take(int color) {
    final i = _beads.lastIndexWhere((b) => _beadColor[b] == color);
    return i < 0 ? null : _beads.removeAt(i);
  }

  /// Removes [beadId] (a bead lifted from storage and placed). Its colour
  /// block closes up, so storage stays sorted.
  void remove(int beadId) {
    if (!_beads.remove(beadId)) throw StateError('Bead $beadId not stored');
  }

  /// Adds [extra] slots (the Expand purchase).
  void grow(int extra) {
    if (extra < 1) throw ArgumentError.value(extra, 'extra');
    _capacity += extra;
  }

  /// Loads a saved order as-is. The caller validates it.
  void restore(List<int> beads) {
    _beads
      ..clear()
      ..addAll(beads);
  }

  /// True when every colour's beads sit in one contiguous block.
  bool get isSortedInBlocks {
    final closed = <int>{};
    int? current;
    for (final b in _beads) {
      final c = _beadColor[b];
      if (c == current) continue;
      if (current != null) closed.add(current);
      if (closed.contains(c)) return false;
      current = c;
    }
    return true;
  }
}
