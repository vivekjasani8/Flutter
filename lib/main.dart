import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'app/providers.dart';
import 'core/feedback.dart';
import 'data/local/key_value_store.dart';
import 'data/repositories/level_repository.dart';
import 'firebase/online_services.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Portrait only (also set in AndroidManifest.xml and Info.plist).
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  // Both are local and quick; the native splash shows meanwhile.
  final store = await HiveStore.open();
  final levels = await LevelRepository().loadAll();
  await AppFeedback.preload();
  // Online features are extras: the game plays fully offline without them.
  await OnlineServices.start();

  runApp(
    ProviderScope(
      overrides: [
        storeProvider.overrideWithValue(store),
        levelsProvider.overrideWithValue(levels),
      ],
      child: const BeadBloomApp(),
    ),
  );
}
