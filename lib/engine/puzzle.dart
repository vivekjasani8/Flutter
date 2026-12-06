import 'level_def.dart';
import 'moves.dart';
import 'rng.dart';
import 'scramble.dart';
import 'storage.dart';

/// The game rules for one level. Pure Dart: no Flutter, no Flame.
///
/// Every action changes the model at once and returns the moves for the view
/// to animate. Beads are never created or destroyed, only moved, so beads in
/// storage always equal empty cells. See docs/PLAN.md → Core gameplay rules.
///
/// Bead ids are stable for the whole level, so the view can keep one sprite
/// per bead. Cells are stored row-major: index = row * cols + col.
class Puzzle {
  Puzzle._({
    required this.rows,
    required this.cols,
    required List<int> targets,
    required List<int> beadColors,
    required List<int> cellBeads,
    required List<int> storageBeads,
    required int capacity,
    required this.baseCapacity,
    required bool expanded,
    required Xorshift32 rng,
    this.levelId,
    int placements = 0,
    int toolsUsed = 0,
    int combo = 0,
    int bestCombo = 0,
    this.tapLimit,
  }) : _target = List.of(targets),
       _beadColor = List.unmodifiable(beadColors),
       _cellBead = List.of(cellBeads),
       _beadCell = List.filled(beadColors.length, _unplaced),
       _expanded = expanded,
       _rng = rng,
       _placements = placements,
       _toolsUsed = toolsUsed,
       _combo = combo,
       _bestCombo = bestCombo {
    _storage = Storage(_beadColor, capacity: capacity)..restore(storageBeads);
    _indexAndValidate();
  }

  /// Builds a level's starting board: every cell full, storage empty.
  factory Puzzle.fromLevel(LevelDef def, {int? seed}) {
    final s = seed ?? def.seed;
    final targets = def.targets();
    final colors = generateScramble(
      rows: def.height,
      cols: def.width,
      targets: targets,
      seed: s,
      chunkMin: def.difficulty.chunkMin,
      chunkMax: def.difficulty.chunkMax,
    );
    return Puzzle.fromColors(
      rows: def.height,
      cols: def.width,
      targets: targets,
      cellColors: colors,
      capacity: def.difficulty.traySize,
      seed: s,
      levelId: def.id,
    );
  }

  /// Builds a puzzle from a bead colour per cell (-1 = empty or no cell) and
  /// the colours in storage. Bead ids follow row-major order, then storage.
  factory Puzzle.fromColors({
    required int rows,
    required int cols,
    required List<int> targets,
    required List<int> cellColors,
    List<int> storageColors = const [],
    int capacity = 30,
    int seed = 1,
    String? levelId,
  }) {
    if (cellColors.length != rows * cols) {
      throw const FormatException('cellColors has the wrong length');
    }
    final beadColors = <int>[];
    final cellBeads = List<int>.filled(rows * cols, -1);
    for (var i = 0; i < cellColors.length; i++) {
      if (cellColors[i] >= 0) {
        cellBeads[i] = beadColors.length;
        beadColors.add(cellColors[i]);
      }
    }
    // Group stored colours into blocks, in first-appearance order.
    final blockOrder = <int>[];
    for (final c in storageColors) {
      if (!blockOrder.contains(c)) blockOrder.add(c);
    }
    final storage = <int>[];
    for (final c in blockOrder) {
      for (final s in storageColors) {
        if (s == c) {
          storage.add(beadColors.length);
          beadColors.add(s);
        }
      }
    }
    return Puzzle._(
      rows: rows,
      cols: cols,
      targets: targets,
      beadColors: beadColors,
      cellBeads: cellBeads,
      storageBeads: storage,
      capacity: capacity,
      baseCapacity: capacity,
      expanded: false,
      rng: Xorshift32(seed ^ _toolSalt),
      levelId: levelId,
    );
  }

  /// Restores a game saved with [toJson]. Throws [FormatException] if the
  /// data is damaged or breaks a game rule.
  factory Puzzle.fromJson(Map<String, Object?> json) {
    T field<T>(String key) {
      final v = json[key];
      if (v is! T) {
        throw FormatException('Saved game field "$key" is missing or bad');
      }
      return v;
    }

    List<int> ints(String key) => [
      for (final e in field<List<Object?>>(key))
        e is int ? e : throw FormatException('Saved game "$key" not ints'),
    ];

    if (json['v'] != saveVersion) {
      throw FormatException('Unsupported save version ${json['v']}');
    }
    final rngState = field<int>('rng');
    if (rngState == 0) throw const FormatException('Bad RNG state');
    return Puzzle._(
      rows: field<int>('rows'),
      cols: field<int>('cols'),
      targets: ints('targets'),
      beadColors: ints('colors'),
      cellBeads: ints('cells'),
      storageBeads: ints('storage'),
      capacity: field<int>('capacity'),
      baseCapacity: field<int>('baseCapacity'),
      expanded: field<bool>('expanded'),
      rng: Xorshift32.fromState(rngState),
      levelId: json['levelId'] as String?,
      placements: field<int>('placements'),
      toolsUsed: field<int>('toolsUsed'),
      // Added later (Dec 6, 2026): older saves have none.
      combo: json['combo'] is int ? json['combo']! as int : 0,
      bestCombo: json['bestCombo'] is int ? json['bestCombo']! as int : 0,
      tapLimit: json['tapLimit'] is int ? json['tapLimit']! as int : null,
    );
  }

  static const int saveVersion = 1;
  static const int _toolSalt = 0x5BD1E995;
  static const int _unplaced = -2;
  static const int _inStorage = -1;
  static const List<(int, int)> _dirs8 = [
    (-1, -1), (-1, 0), (-1, 1), (0, -1), (0, 1), (1, -1), (1, 0), (1, 1), //
  ];

  final int rows;
  final int cols;
  final String? levelId;

  /// Storage size before any Expand.
  final int baseCapacity;

  final List<int> _target; // per cell: colour, or -1 for no cell
  final List<int> _beadColor; // per bead id
  final List<int> _cellBead; // per cell: bead id, or -1 when empty
  final List<int> _beadCell; // per bead id: cell index, or _inStorage
  late final Storage _storage;
  final Xorshift32 _rng;
  bool _expanded;
  int _placements;
  int _toolsUsed;
  int _combo;
  int _bestCombo;

  /// Brain levels: the most taps allowed (null: no limit). Saved; the
  /// screen sets it on a new game and [addTaps] raises it.
  int? tapLimit;

  /// Rule 8 on (the default) or off. Off (Settings → Auto-fill from
  /// storage), stored beads wait until the player lifts them
  /// ([liftFromStorage]) and places them. Not saved: the game sets it from
  /// the player's setting; [settleNow] catches up when it is turned on.
  bool autoSettle = true;

  void _indexAndValidate() {
    final n = rows * cols;
    if (rows < 1 || cols < 1) throw const FormatException('Empty board');
    if (_target.length != n || _cellBead.length != n) {
      throw const FormatException('Board arrays have the wrong length');
    }
    void place(int id, int where) {
      if (id < 0 || id >= _beadColor.length) {
        throw FormatException('Unknown bead id $id');
      }
      if (_beadCell[id] != _unplaced) {
        throw FormatException('Bead $id is in two places');
      }
      _beadCell[id] = where;
    }

    for (var i = 0; i < n; i++) {
      final id = _cellBead[i];
      if (id < 0) continue;
      if (_target[i] < 0) throw FormatException('Bead on a non-cell at $i');
      place(id, i);
    }
    for (final id in _storage.beads) {
      place(id, _inStorage);
    }
    if (_beadCell.contains(_unplaced)) {
      throw const FormatException('A bead is missing from the board');
    }
    final balance = <int, int>{};
    for (final t in _target) {
      if (t >= 0) balance[t] = (balance[t] ?? 0) + 1;
    }
    for (final c in _beadColor) {
      if (c < 0) throw const FormatException('Bad bead colour');
      balance[c] = (balance[c] ?? 0) - 1;
    }
    if (balance.values.any((v) => v != 0)) {
      throw const FormatException('Bead colours do not match the picture');
    }
    if (_storage.length > _storage.capacity) {
      throw const FormatException('Storage holds more than it can');
    }
    if (!_storage.isSortedInBlocks) {
      throw const FormatException('Storage is not sorted in colour blocks');
    }
  }

  // ---------------------------------------------------------------- queries

  int _idx(int r, int c) => r * cols + c;
  CellPos _pos(int i) => CellPos(i ~/ cols, i % cols);
  bool _inBounds(int r, int c) => r >= 0 && c >= 0 && r < rows && c < cols;
  bool _lockedAt(int i) =>
      _cellBead[i] >= 0 && _beadColor[_cellBead[i]] == _target[i];
  bool _openTarget(int i, int color) => _target[i] == color && _cellBead[i] < 0;
  int _d2(int a, int b) {
    final dr = a ~/ cols - b ~/ cols;
    final dc = a % cols - b % cols;
    return dr * dr + dc * dc;
  }

  int get placements => _placements;
  int get toolsUsed => _toolsUsed;

  /// Placements in a row since storage was last used (a storage tap breaks
  /// the streak). Placing stored beads by hand and tools leave it as is.
  int get combo => _combo;

  /// The longest [combo] this game.
  int get bestCombo => _bestCombo;

  /// Taps left on a brain level (null: no limit).
  int? get tapsLeft {
    final limit = tapLimit;
    if (limit == null) return null;
    return limit > _placements ? limit - _placements : 0;
  }

  /// A brain level ran out of taps before the picture was done: placing
  /// and storing stop until [addTaps] (or a restart).
  bool get outOfTaps => tapsLeft == 0 && !isSolved;

  /// Extra taps on a brain level (bought, or from an ad).
  void addTaps(int extra) {
    final limit = tapLimit;
    if (limit != null) tapLimit = limit + extra;
  }

  bool get expanded => _expanded;
  int get beadCount => _beadColor.length;
  int get cellCount => _target.where((t) => t >= 0).length;

  bool hasCell(int r, int c) => _inBounds(r, c) && _target[_idx(r, c)] >= 0;

  /// Target colour of the cell, or -1 when there is no cell.
  int targetAt(int r, int c) => _inBounds(r, c) ? _target[_idx(r, c)] : -1;

  /// Bead id in the cell, or -1 when empty or not a cell.
  int beadAt(int r, int c) => _inBounds(r, c) ? _cellBead[_idx(r, c)] : -1;

  /// Colour of the bead in the cell, or -1.
  int colorAt(int r, int c) {
    final id = beadAt(r, c);
    return id < 0 ? -1 : _beadColor[id];
  }

  int colorOfBead(int beadId) => _beadColor[beadId];

  /// Where a bead is, or null when it is in storage.
  CellPos? cellOfBead(int beadId) {
    final i = _beadCell[beadId];
    return i < 0 ? null : _pos(i);
  }

  /// A locked cell holds a bead of its own colour. It never changes again.
  bool isLocked(int r, int c) => hasCell(r, c) && _lockedAt(_idx(r, c));

  bool isEmptyCell(int r, int c) => hasCell(r, c) && _cellBead[_idx(r, c)] < 0;

  int get emptyCount {
    var n = 0;
    for (var i = 0; i < _target.length; i++) {
      if (_target[i] >= 0 && _cellBead[i] < 0) n++;
    }
    return n;
  }

  int get lockedCount {
    var n = 0;
    for (var i = 0; i < _target.length; i++) {
      if (_target[i] >= 0 && _lockedAt(i)) n++;
    }
    return n;
  }

  bool get isSolved => lockedCount == cellCount;

  /// The picture's colours, in palette order.
  late final List<int> colors = [
    for (final t in {..._target}..remove(-1)) t,
  ]..sort();

  /// True when every cell of [color] holds its own bead: the colour is
  /// done and its beads never move again.
  bool isColorDone(int color) {
    for (var i = 0; i < _target.length; i++) {
      if (_target[i] == color && !_lockedAt(i)) return false;
    }
    return true;
  }

  /// Colours still to finish.
  int get colorsLeft => colors.where((c) => !isColorDone(c)).length;

  List<int> get storageBeads => _storage.beads;
  int get storageCapacity => _storage.capacity;
  int get storageFree => _storage.free;
  int storageCountOf(int color) => _storage.countOf(color);

  // ------------------------------------------------------------------ rules

  /// Rule 1 + 2: lifts the group at (r, c), or returns null for a locked,
  /// empty or missing cell. The group is every unlocked bead of the same
  /// colour connected in 8 directions, ordered nearest-first from the tap.
  Selection? lift(int r, int c) {
    if (!_inBounds(r, c)) return null;
    final start = _idx(r, c);
    final id = _cellBead[start];
    if (id < 0 || _lockedAt(start)) return null;
    final color = _beadColor[id];
    final group = _floodBeads(start, color)
      ..sort((a, b) {
        final d = _d2(a, start) - _d2(b, start);
        return d != 0 ? d : a - b; // ties: row, then column
      });
    return Selection(
      color: color,
      beadIds: [for (final i in group) _cellBead[i]],
      tapped: _pos(start),
    );
  }

  /// Auto-fill off: lifts every stored bead of [color], in storage order.
  /// Null when storage has none. Placing them works like any lifted group
  /// (rules 3 and 4), but doesn't count as a tap: with auto-fill on they
  /// would have dropped in for free.
  Selection? liftFromStorage(int color) {
    final ids = [
      for (final id in _storage.beads)
        if (_beadColor[id] == color) id,
    ];
    return ids.isEmpty
        ? null
        : Selection(color: color, beadIds: ids, tapped: null);
  }

  /// Cells of the 8-connected group of unlocked [color] beads around [start].
  List<int> _floodBeads(int start, int color) {
    final seen = <int>{start};
    final queue = <int>[start];
    for (var q = 0; q < queue.length; q++) {
      final i = queue[q];
      final r = i ~/ cols, c = i % cols;
      for (final (dr, dc) in _dirs8) {
        final nr = r + dr, nc = c + dc;
        if (!_inBounds(nr, nc)) continue;
        final j = _idx(nr, nc);
        final id = _cellBead[j];
        if (id < 0 || _beadColor[id] != color || _lockedAt(j)) continue;
        if (seen.add(j)) queue.add(j);
      }
    }
    return queue;
  }

  /// True while every bead in [s] is still where it was lifted from (on the
  /// board and unlocked, or in storage) and of its colour. A selection goes
  /// stale after a tool runs; drop it then.
  bool isSelectionValid(Selection s) =>
      s.beadIds.isNotEmpty &&
      s.beadIds.every((id) {
        if (id < 0 || id >= _beadColor.length) return false;
        if (_beadColor[id] != s.color) return false;
        final cell = _beadCell[id];
        return s.fromStorage
            ? cell == _inStorage
            : cell >= 0 && !_lockedAt(cell);
      });

  /// Empty cells that want [color]: the circled targets.
  List<CellPos> targetsFor(int color) => [
    for (var i = 0; i < _target.length; i++)
      if (_openTarget(i, color)) _pos(i),
  ];

  bool canPlaceAt(Selection s, int r, int c) =>
      _inBounds(r, c) &&
      _openTarget(_idx(r, c), s.color) &&
      isSelectionValid(s);

  /// Rule 3: the cells a placement at (r, c) fills, in fill order. The
  /// anchor first, then empty [color] cells connected to it in 8 directions,
  /// by BFS steps (ties: straight-line distance, then row, then column).
  List<CellPos> regionFrom(int r, int c, int color) => [
    for (final i in _region(_idx(r, c), color)) _pos(i),
  ];

  List<int> _region(int anchor, int color) {
    if (!_openTarget(anchor, color)) return const [];
    final steps = <int, int>{anchor: 0};
    final queue = <int>[anchor];
    for (var q = 0; q < queue.length; q++) {
      final i = queue[q];
      final r = i ~/ cols, c = i % cols;
      for (final (dr, dc) in _dirs8) {
        final nr = r + dr, nc = c + dc;
        if (!_inBounds(nr, nc)) continue;
        final j = _idx(nr, nc);
        if (!_openTarget(j, color) || steps.containsKey(j)) continue;
        steps[j] = steps[i]! + 1;
        queue.add(j);
      }
    }
    return queue..sort((a, b) {
      var d = steps[a]! - steps[b]!;
      if (d != 0) return d;
      d = _d2(a, anchor) - _d2(b, anchor);
      return d != 0 ? d : a - b;
    });
  }

  /// Rules 3 + 4 + 8: places lifted beads starting at the anchor (r, c).
  /// Source bead k goes to region cell k. Beads that don't fit stay lifted
  /// and come back as [MoveResult.remaining]. Then storage settles.
  MoveResult placeAt(Selection s, int r, int c) {
    if (!isSelectionValid(s)) {
      throw StateError('Selection is stale; lift the group again');
    }
    if (!_inBounds(r, c) || !_openTarget(_idx(r, c), s.color)) {
      throw ArgumentError('($r,$c) is not an empty cell for this colour');
    }
    if (outOfTaps && !s.fromStorage) throw StateError('No taps left');
    final region = _region(_idx(r, c), s.color);
    final n = region.length < s.size ? region.length : s.size;
    final moves = <Move>[];
    for (var k = 0; k < n; k++) {
      final id = s.beadIds[k];
      final from = _beadCell[id];
      final to = region[k];
      if (from == _inStorage) {
        _storage.remove(id);
      } else {
        _cellBead[from] = -1;
      }
      _cellBead[to] = id;
      _beadCell[id] = to;
      moves.add(
        Move(
          beadId: id,
          color: s.color,
          from: from == _inStorage ? null : _pos(from),
          to: _pos(to),
        ),
      );
    }
    // Stored beads would have dropped in for free with auto-fill on, so
    // placing them by hand is not a tap.
    if (!s.fromStorage) {
      _placements++;
      _combo++;
      if (_combo > _bestCombo) _bestCombo = _combo;
    }
    return _finish(MoveKind.place, moves, _rest(s, n));
  }

  /// Rule 6: sends lifted beads to storage, as many as fit. When storage is
  /// full nothing moves and the result is empty (show "Storage full").
  MoveResult placeInStorage(Selection s) {
    if (!isSelectionValid(s)) {
      throw StateError('Selection is stale; lift the group again');
    }
    if (s.fromStorage) throw ArgumentError('These beads are already stored');
    if (outOfTaps) throw StateError('No taps left');
    final n = _storage.free < s.size ? _storage.free : s.size;
    if (n <= 0) return MoveResult(remaining: s);
    final moves = <Move>[];
    for (var k = 0; k < n; k++) {
      final id = s.beadIds[k];
      final from = _beadCell[id];
      _cellBead[from] = -1;
      _beadCell[id] = _inStorage;
      _storage.add(id);
      moves.add(Move(beadId: id, color: s.color, from: _pos(from)));
    }
    _placements++;
    _combo = 0;
    return _finish(MoveKind.store, moves, _rest(s, n));
  }

  Selection? _rest(Selection s, int used) {
    if (used >= s.size) return null;
    final rest = s.beadIds.sublist(used);
    return Selection(
      color: s.color,
      beadIds: rest,
      tapped: s.fromStorage ? null : cellOfBead(rest.first)!,
    );
  }

  MoveResult _finish(MoveKind kind, List<Move> moves, Selection? remaining) {
    final batches = <MoveBatch>[
      if (moves.isNotEmpty) MoveBatch(kind, moves, _storage.beads),
    ];
    final settled = autoSettle ? _settle() : const <Move>[];
    if (settled.isNotEmpty) {
      batches.add(MoveBatch(MoveKind.settle, settled, _storage.beads));
    }
    return MoveResult(batches: batches, remaining: remaining);
  }

  /// Auto-fill turned on mid-game: every stored bead with an empty cell
  /// waiting drops in now (rule 8). Empty when nothing fits.
  MoveResult settleNow() {
    final settled = _settle();
    return MoveResult(
      batches: [
        if (settled.isNotEmpty)
          MoveBatch(MoveKind.settle, settled, _storage.beads),
      ],
    );
  }

  /// Auto-fill off: a stored colour that has empty cells waiting, and the
  /// cell to tap (the start of its largest empty region). Placing those
  /// beads is always right. Null when no stored bead fits anywhere yet.
  (int color, CellPos anchor)? storageHint() {
    for (final id in _storage.beads) {
      final color = _beadColor[id];
      List<int>? best;
      final seen = <int>{};
      for (var i = 0; i < _target.length; i++) {
        if (!_openTarget(i, color) || seen.contains(i)) continue;
        final region = _region(i, color);
        seen.addAll(region);
        if (best == null || region.length > best.length) best = region;
      }
      if (best != null) return (color, _pos(best.first));
    }
    return null;
  }

  /// Rule 8: every empty cell takes a stored bead of its colour, if any.
  /// One pass is enough: settling fills cells and never frees one.
  List<Move> _settle() {
    final moves = <Move>[];
    for (var i = 0; i < _target.length; i++) {
      if (_target[i] < 0 || _cellBead[i] >= 0) continue;
      final id = _storage.take(_target[i]);
      if (id == null) continue;
      _cellBead[i] = id;
      _beadCell[id] = i;
      moves.add(Move(beadId: id, color: _beadColor[id], to: _pos(i)));
    }
    return moves;
  }

  // ------------------------------------------------------------------ tools

  /// Puts the right bead into unlocked cell [i]: from storage if possible
  /// (the old bead, if any, goes to storage), otherwise by swapping with the
  /// nearest misplaced bead of that colour on the board.
  void _completeCell(int i, List<Move> moves) {
    if (_target[i] < 0 || _lockedAt(i)) return;
    final want = _target[i];
    final current = _cellBead[i];
    final stored = _storage.take(want);
    if (stored != null) {
      if (current >= 0) {
        _beadCell[current] = _inStorage;
        _storage.add(current); // a slot was just freed
        moves.add(
          Move(beadId: current, color: _beadColor[current], from: _pos(i)),
        );
      }
      _cellBead[i] = stored;
      _beadCell[stored] = i;
      moves.add(Move(beadId: stored, color: want, to: _pos(i)));
      return;
    }
    var best = -1;
    for (var d = 0; d < _target.length; d++) {
      final id = _cellBead[d];
      if (d == i || id < 0 || _beadColor[id] != want || _lockedAt(d)) continue;
      if (best < 0 || _d2(d, i) < _d2(best, i)) best = d;
    }
    if (best < 0) {
      throw StateError('No $want bead available; the board is inconsistent');
    }
    final bead = _cellBead[best];
    _cellBead[i] = bead;
    _beadCell[bead] = i;
    _cellBead[best] = current;
    if (current >= 0) _beadCell[current] = best;
    moves.add(Move(beadId: bead, color: want, from: _pos(best), to: _pos(i)));
    if (current >= 0) {
      moves.add(
        Move(
          beadId: current,
          color: _beadColor[current],
          from: _pos(i),
          to: _pos(best),
        ),
      );
    }
  }

  MoveResult _toolResult(List<Move> moves) {
    _toolsUsed++;
    return _finish(MoveKind.tool, moves, null);
  }

  /// Magic Box: completes every cell of one colour. Picks the colour with
  /// the most beads in storage, else the one with the most unlocked cells.
  /// Returns null when there is nothing to do. Drop any selection first.
  MoveResult? useMagicBox() {
    if (isSolved) return null;
    final score = <int, int>{};
    if (!_storage.isEmpty) {
      for (final id in _storage.beads) {
        score[_beadColor[id]] = (score[_beadColor[id]] ?? 0) + 1;
      }
    } else {
      for (var i = 0; i < _target.length; i++) {
        if (_target[i] >= 0 && !_lockedAt(i)) {
          score[_target[i]] = (score[_target[i]] ?? 0) + 1;
        }
      }
    }
    var color = -1;
    for (final e in score.entries) {
      if (color < 0 ||
          e.value > score[color]! ||
          (e.value == score[color]! && e.key < color)) {
        color = e.key;
      }
    }
    final moves = <Move>[];
    for (var i = 0; i < _target.length; i++) {
      if (_target[i] == color) _completeCell(i, moves);
    }
    return _toolResult(moves);
  }

  /// Fly Back: sends every stored bead home. A bead goes to an empty cell of
  /// its colour if there is one, otherwise it swaps with a wrong bead there
  /// (which goes to storage). Each step locks a cell, so this always ends,
  /// with storage empty. Returns null when storage is already empty.
  MoveResult? useFlyBack() {
    if (_storage.isEmpty) return null;
    final moves = <Move>[];
    var guard = _target.length + _beadColor.length;
    while (!_storage.isEmpty) {
      if (guard-- < 0) throw StateError('Fly Back did not finish');
      final color = _beadColor[_storage.beadAt(0)];
      var cell = -1;
      for (var i = 0; i < _target.length; i++) {
        if (_openTarget(i, color)) {
          cell = i;
          break;
        }
      }
      if (cell < 0) {
        for (var i = 0; i < _target.length; i++) {
          if (_target[i] == color && !_lockedAt(i)) {
            cell = i;
            break;
          }
        }
      }
      if (cell < 0) throw StateError('No cell for stored colour $color');
      final id = _storage.take(color)!;
      final old = _cellBead[cell];
      if (old >= 0) {
        _beadCell[old] = _inStorage;
        _storage.add(old);
        moves.add(Move(beadId: old, color: _beadColor[old], from: _pos(cell)));
      }
      _cellBead[cell] = id;
      _beadCell[id] = cell;
      moves.add(Move(beadId: id, color: color, to: _pos(cell)));
    }
    return _toolResult(moves);
  }

  /// Magnet: completes up to [count] random unlocked cells (seeded, so a
  /// saved game replays the same way). Returns null when solved.
  MoveResult? useMagnet({int count = 30}) {
    final open = [
      for (var i = 0; i < _target.length; i++)
        if (_target[i] >= 0 && !_lockedAt(i)) i,
    ];
    if (open.isEmpty) return null;
    _rng.shuffle(open);
    final moves = <Move>[];
    var done = 0;
    for (final i in open) {
      if (done >= count) break;
      if (_lockedAt(i)) continue; // locked as a side effect of a swap
      _completeCell(i, moves);
      done++;
    }
    return _toolResult(moves);
  }

  bool get canExpand => !_expanded;

  /// Expand: adds [extra] storage slots, once per level.
  bool expandStorage({int extra = 30}) {
    if (_expanded) return false;
    _storage.grow(extra);
    _expanded = true;
    return true;
  }

  // ------------------------------------------------------------------- hint

  /// The best next lift and target: the (group, empty region) pair that
  /// sends the most beads home in one placement (ties: the larger group).
  /// When no group has an empty target, lift the largest group and use
  /// storage. Null when the picture is complete.
  Hint? hint() {
    if (isSolved) return null;
    final n = _target.length;
    final regions = <int, List<List<int>>>{}; // colour -> regions
    final inRegion = List<bool>.filled(n, false);
    for (var i = 0; i < n; i++) {
      if (_target[i] < 0 || _cellBead[i] >= 0 || inRegion[i]) continue;
      final region = _region(i, _target[i]);
      for (final j in region) {
        inRegion[j] = true;
      }
      (regions[_target[i]] ??= []).add(region);
    }

    final seen = List<bool>.filled(n, false);
    List<int>? bestGroup, bestRegion;
    var bestHome = 0, bestSize = 0;
    List<int>? largest;
    for (var i = 0; i < n; i++) {
      final id = _cellBead[i];
      if (id < 0 || seen[i] || _lockedAt(i)) continue;
      final group = _floodBeads(i, _beadColor[id]);
      for (final j in group) {
        seen[j] = true;
      }
      if (largest == null || group.length > largest.length) largest = group;
      for (final region in regions[_beadColor[id]] ?? const <List<int>>[]) {
        final home = group.length < region.length
            ? group.length
            : region.length;
        if (home > bestHome || (home == bestHome && group.length > bestSize)) {
          bestHome = home;
          bestSize = group.length;
          bestGroup = group;
          bestRegion = region;
        }
      }
    }
    if (bestGroup == null || bestRegion == null) {
      if (largest == null) return null;
      final tap = largest.reduce((a, b) => a < b ? a : b);
      return Hint(tap: _pos(tap), anchor: null, beadsHome: 0);
    }
    var tap = -1, anchor = -1, best = -1;
    for (final g in bestGroup) {
      for (final t in bestRegion) {
        final d = _d2(g, t);
        if (best < 0 ||
            d < best ||
            (d == best && (g < tap || (g == tap && t < anchor)))) {
          best = d;
          tap = g;
          anchor = t;
        }
      }
    }
    return Hint(tap: _pos(tap), anchor: _pos(anchor), beadsHome: bestHome);
  }

  // ------------------------------------------------------------ save, check

  /// A self-contained save of the game in progress (not the selection).
  Map<String, Object?> toJson() => {
    'v': saveVersion,
    'levelId': ?levelId,
    'rows': rows,
    'cols': cols,
    'targets': List.of(_target),
    'colors': List.of(_beadColor),
    'cells': List.of(_cellBead),
    'storage': _storage.beads,
    'capacity': _storage.capacity,
    'baseCapacity': baseCapacity,
    'expanded': _expanded,
    'rng': _rng.state,
    'placements': _placements,
    'toolsUsed': _toolsUsed,
    'combo': _combo,
    'bestCombo': _bestCombo,
    'tapLimit': ?tapLimit,
  };

  /// An independent copy (for undo and for trying moves out).
  Puzzle copy() => Puzzle.fromJson(toJson())..autoSettle = autoSettle;

  /// Undo: puts the beads back where they were in [snapshot], an earlier
  /// [copy] of this same game. Bead ids, and so the view's sprites, stay
  /// valid. Storage size (a bought Expand), the tap limit (bought taps)
  /// and the tool RNG are kept; tools can't be undone, so take a new
  /// snapshot after using one. Taps and the combo go back too.
  void restoreFrom(Puzzle snapshot) {
    var same =
        snapshot.rows == rows &&
        snapshot.cols == cols &&
        snapshot._beadColor.length == _beadColor.length;
    for (var i = 0; same && i < _target.length; i++) {
      same = snapshot._target[i] == _target[i];
    }
    for (var id = 0; same && id < _beadColor.length; id++) {
      same = snapshot._beadColor[id] == _beadColor[id];
    }
    if (!same) throw ArgumentError('Snapshot is from a different game');
    if (snapshot._storage.length > _storage.capacity) {
      throw ArgumentError('Snapshot storage does not fit');
    }
    _cellBead.setAll(0, snapshot._cellBead);
    _beadCell.setAll(0, snapshot._beadCell);
    _storage.restore(snapshot._storage.beads);
    _placements = snapshot._placements;
    _toolsUsed = snapshot._toolsUsed;
    _combo = snapshot._combo;
    _bestCombo = snapshot._bestCombo;
  }

  /// Checks every game rule that must always hold. Empty when all is well.
  /// Tests call this after every action.
  List<String> checkInvariants() {
    final problems = <String>[];
    if (_storage.length != emptyCount) {
      problems.add('storage ${_storage.length} != empty cells $emptyCount');
    }
    if (_storage.length > _storage.capacity) problems.add('storage overfull');
    if (!_storage.isSortedInBlocks) problems.add('storage not in blocks');
    if (_combo > _placements || _combo > _bestCombo || _combo < 0) {
      problems.add('combo $_combo out of range (best $_bestCombo)');
    }
    final balance = <int, int>{};
    for (final t in _target) {
      if (t >= 0) balance[t] = (balance[t] ?? 0) + 1;
    }
    for (final c in _beadColor) {
      balance[c] = (balance[c] ?? 0) - 1;
    }
    if (balance.values.any((v) => v != 0)) {
      problems.add('colour counts changed');
    }
    for (var id = 0; id < _beadColor.length; id++) {
      final cell = _beadCell[id];
      if (cell == _inStorage) {
        if (!_storage.beads.contains(id)) problems.add('bead $id lost');
      } else if (cell < 0 || _cellBead[cell] != id) {
        problems.add('bead $id index broken');
      }
    }
    for (var i = 0; i < _target.length; i++) {
      if (_target[i] < 0 && _cellBead[i] >= 0) problems.add('bead off board');
      if (autoSettle &&
          _target[i] >= 0 &&
          _cellBead[i] < 0 &&
          _storage.containsColor(_target[i])) {
        problems.add('stored bead fits empty cell ${_pos(i)} (not settled)');
      }
    }
    return problems;
  }
}
