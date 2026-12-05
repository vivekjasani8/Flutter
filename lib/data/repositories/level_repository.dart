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
    return [
      for (final file in files)
        LevelDef.fromJson(
          jsonDecode(await _bundle.loadString('assets/levels/$file'))
              as Map<String, Object?>,
        ),
    ];
  }
}
