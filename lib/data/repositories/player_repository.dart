import 'dart:async';
import 'dart:convert';

import '../../engine/engine.dart';
import '../local/key_value_store.dart';
import '../models/player_data.dart';

/// Reads and writes the player's progress and games in progress.
class PlayerRepository {
  PlayerRepository(this._store);

  static const _playerKey = 'player';
  static const _gamePrefix = 'game.';

  final KeyValueStore _store;

  /// The saved player, or null on first launch (or if the save is damaged).
  PlayerData? loadPlayer() {
    final raw = _store.read(_playerKey);
    if (raw == null) return null;
    try {
      return PlayerData.fromJson(jsonDecode(raw) as Map<String, Object?>);
    } on Object {
      return null;
    }
  }

  Future<void> savePlayer(PlayerData player) =>
      _store.write(_playerKey, jsonEncode(player.toJson()));

  /// The game in progress for [levelId], if it was left unfinished.
  /// A damaged save is dropped and the level starts fresh.
  Puzzle? loadGame(String levelId) {
    final raw = _store.read('$_gamePrefix$levelId');
    if (raw == null) return null;
    try {
      final puzzle = Puzzle.fromJson(jsonDecode(raw) as Map<String, Object?>);
      if (puzzle.levelId == levelId && !puzzle.isSolved) return puzzle;
    } on Object {
      // Fall through and drop it.
    }
    unawaited(clearGame(levelId));
    return null;
  }

  /// Saves the board after every move, so the level resumes exactly.
  Future<void> saveGame(Puzzle puzzle) {
    final id = puzzle.levelId;
    if (id == null) return Future.value();
    return _store.write('$_gamePrefix$id', jsonEncode(puzzle.toJson()));
  }

  Future<void> clearGame(String levelId) async {
    await _store.delete('$_gamePrefix$levelId');
    await _store.delete('$_timePrefix$levelId');
  }

  static const _timePrefix = 'time.';

  /// Time already spent on a level in progress (earlier sessions), so a
  /// resumed level reports its whole play time.
  Duration loadElapsed(String levelId) => Duration(
    milliseconds: int.tryParse(_store.read('$_timePrefix$levelId') ?? '') ?? 0,
  );

  Future<void> saveElapsed(String levelId, Duration elapsed) =>
      _store.write('$_timePrefix$levelId', '${elapsed.inMilliseconds}');

  bool hasGame(String levelId) => _store.read('$_gamePrefix$levelId') != null;
}
