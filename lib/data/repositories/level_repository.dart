import 'dart:convert';

import 'package:flutter/services.dart';

import '../../engine/engine.dart';

/// Loads the bundled levels (assets/levels/index.json lists them in order).
class LevelRepository {
  LevelRepository({AssetBundle? bundle}) : _bundle = bundle ?? rootBundle;

  final AssetBundle _bundle;

  Future<List<LevelDef>> loadAll() async {
    final index =
        jsonDecode(await _bundle.loadString('assets/levels/index.json'))
            as Map<String, Object?>;
    final files = (index['levels']! as List<Object?>).cast<String>();
    // All at once: one by one, each read waits for the last (slow on a
    // low-end phone at start-up).
    final texts = await Future.wait([
      for (final file in files) _bundle.loadString('assets/levels/$file'),
    ]);
    return [
      for (final text in texts)
        LevelDef.fromJson(jsonDecode(text) as Map<String, Object?>),
    ];
  }
}
