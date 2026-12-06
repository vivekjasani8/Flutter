import 'package:hive_ce_flutter/hive_ce_flutter.dart';

/// The local save: string values by key. Hive in the app, memory in tests.
/// Local save is the source of truth; Firestore syncs from it (Phase 6).
abstract class KeyValueStore {
  String? read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
  Iterable<String> get keys;
}

/// Erases everything this phone saved about the player (their account was
/// deleted): progress, games in progress, queued results, reminder state.
/// Keys in [keep] stay (the settings).
Future<void> eraseAll(
  KeyValueStore store, {
  Set<String> keep = const {},
}) async {
  for (final key in store.keys.toList()) {
    if (!keep.contains(key)) await store.delete(key);
  }
}

class HiveStore implements KeyValueStore {
  HiveStore(this._box);

  static const boxName = 'bead_bloom';

  final Box<String> _box;

  static Future<HiveStore> open() async {
    await Hive.initFlutter();
    return HiveStore(await Hive.openBox<String>(boxName));
  }

  @override
  String? read(String key) => _box.get(key);

  @override
  Future<void> write(String key, String value) => _box.put(key, value);

  @override
  Future<void> delete(String key) => _box.delete(key);

  @override
  Iterable<String> get keys => _box.keys.cast<String>();
}

class MemoryStore implements KeyValueStore {
  final Map<String, String> data = {};

  @override
  String? read(String key) => data[key];

  @override
  Future<void> write(String key, String value) async => data[key] = value;

  @override
  Future<void> delete(String key) async => data.remove(key);

  @override
  Iterable<String> get keys => data.keys;
}
