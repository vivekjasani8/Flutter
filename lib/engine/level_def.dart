import 'palette.dart';

/// Difficulty knobs stored in a level file.
class LevelDifficulty {
  const LevelDifficulty({
    this.chunkMin = 4,
    this.chunkMax = 12,
    this.traySize = 30,
    this.parTaps = 0,
  });

  factory LevelDifficulty.fromJson(Map<String, Object?> json) {
    int read(String key, int fallback) {
      final v = json[key];
      if (v == null) return fallback;
      if (v is! int) {
        throw FormatException('difficulty.$key must be an integer');
      }
      return v;
    }

    return LevelDifficulty(
      chunkMin: read('chunkMin', 4),
      chunkMax: read('chunkMax', 12),
      traySize: read('traySize', 30),
      parTaps: read('parTaps', 0),
    );
  }

  /// Smallest and largest same-colour chunk the scramble lays down.
  final int chunkMin;
  final int chunkMax;

  /// Storage slots at the start of the level.
  final int traySize;

  /// Taps for 3 stars. Written by `tool/validate_levels.dart --write-par`.
  final int parTaps;

  LevelDifficulty copyWith({int? parTaps}) => LevelDifficulty(
    chunkMin: chunkMin,
    chunkMax: chunkMax,
    traySize: traySize,
    parTaps: parTaps ?? this.parTaps,
  );

  Map<String, Object?> toJson() => {
    'chunkMin': chunkMin,
    'chunkMax': chunkMax,
    'traySize': traySize,
    'parTaps': parTaps,
  };
}

/// A hand-drawn level: the target picture plus the scramble seed.
///
/// `rows` has one character per cell: a palette key, or `.` for no cell
/// (so pictures can have any shape).
class LevelDef {
  LevelDef({
    required this.id,
    required this.name,
    required this.chapter,
    required this.width,
    required this.height,
    required List<String> palette,
    required List<String> rows,
    required this.seed,
    this.difficulty = const LevelDifficulty(),
  }) : palette = List.unmodifiable(palette),
       rows = List.unmodifiable(rows) {
    _validate();
  }

  factory LevelDef.fromJson(Map<String, Object?> json) {
    T field<T>(String key) {
      final v = json[key];
      if (v is! T) {
        throw FormatException('Level field "$key" is missing or not a $T');
      }
      return v;
    }

    List<String> strings(String key) => [
      for (final e in field<List<Object?>>(key))
        e is String
            ? e
            : throw FormatException('Level field "$key" must hold strings'),
    ];

    final diff = json['difficulty'];
    return LevelDef(
      id: field<String>('id'),
      name: field<String>('name'),
      chapter: field<int>('chapter'),
      width: field<int>('w'),
      height: field<int>('h'),
      palette: strings('palette'),
      rows: strings('rows'),
      seed: field<int>('seed'),
      difficulty: switch (diff) {
        null => const LevelDifficulty(),
        final Map<String, Object?> m => LevelDifficulty.fromJson(m),
        _ => throw const FormatException('difficulty must be an object'),
      },
    );
  }

  static const int maxSide = 64;

  final String id;
  final String name;
  final int chapter;
  final int width;
  final int height;
  final List<String> palette;
  final List<String> rows;
  final int seed;
  final LevelDifficulty difficulty;

  void _validate() {
    String where() => 'Level "$id"';
    if (width < 1 || height < 1 || width > maxSide || height > maxSide) {
      throw FormatException('${where()}: size ${width}x$height out of range');
    }
    if (rows.length != height) {
      throw FormatException(
        '${where()}: has ${rows.length} rows, expected $height',
      );
    }
    final keys = <String>{};
    for (final key in palette) {
      if (key.length != 1 || BeadPalette.indexOf(key) < 0) {
        throw FormatException('${where()}: unknown palette key "$key"');
      }
      if (!keys.add(key)) {
        throw FormatException('${where()}: palette key "$key" repeated');
      }
    }
    var cells = 0;
    for (var r = 0; r < height; r++) {
      final row = rows[r];
      if (row.length != width) {
        throw FormatException(
          '${where()}: row $r has ${row.length} characters, expected $width',
        );
      }
      for (var c = 0; c < width; c++) {
        final ch = row[c];
        if (ch == '.') continue;
        if (!keys.contains(ch)) {
          throw FormatException(
            '${where()}: row $r col $c uses "$ch", which is not in the palette',
          );
        }
        cells++;
      }
    }
    if (cells == 0) throw FormatException('${where()}: has no cells');
    final d = difficulty;
    if (d.chunkMin < 1 || d.chunkMax < d.chunkMin) {
      throw FormatException('${where()}: bad chunk sizes');
    }
    if (d.traySize < 1) throw FormatException('${where()}: traySize < 1');
  }

  /// The target colour of every cell, row-major; -1 where there is no cell.
  List<int> targets() => [
    for (final row in rows)
      for (var c = 0; c < width; c++)
        row[c] == '.' ? -1 : BeadPalette.indexOf(row[c]),
  ];

  /// How many cells have each target colour.
  Map<int, int> colorCounts() {
    final counts = <int, int>{};
    for (final t in targets()) {
      if (t >= 0) counts[t] = (counts[t] ?? 0) + 1;
    }
    return counts;
  }

  int get cellCount => targets().where((t) => t >= 0).length;

  LevelDef copyWith({LevelDifficulty? difficulty}) => LevelDef(
    id: id,
    name: name,
    chapter: chapter,
    width: width,
    height: height,
    palette: palette,
    rows: rows,
    seed: seed,
    difficulty: difficulty ?? this.difficulty,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'chapter': chapter,
    'w': width,
    'h': height,
    'palette': palette,
    'rows': rows,
    'difficulty': difficulty.toJson(),
    'seed': seed,
  };
}
