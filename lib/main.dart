import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/theme/tokens.dart';
import 'data/repositories/level_repository.dart';
import 'engine/engine.dart';
import 'features/play/play_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Portrait only (also set in AndroidManifest.xml and Info.plist).
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(const BeadBloomApp());
}

class BeadBloomApp extends StatelessWidget {
  const BeadBloomApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Bead Bloom',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: AppColors.primary),
        scaffoldBackgroundColor: AppColors.background,
      ),
      home: const _LevelLoader(),
    );
  }
}

/// Loads the bundled levels, then opens the first one. (Phase 3 replaces
/// this with a splash screen and the Journey map.)
class _LevelLoader extends StatefulWidget {
  const _LevelLoader();

  @override
  State<_LevelLoader> createState() => _LevelLoaderState();
}

class _LevelLoaderState extends State<_LevelLoader> {
  late final Future<List<LevelDef>> _levels = LevelRepository().loadAll();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<LevelDef>>(
      future: _levels,
      builder: (context, snap) {
        final levels = snap.data;
        if (levels != null) return PlayScreen(levels: levels);
        return Scaffold(
          body: Center(
            child: snap.hasError
                ? Text('Could not load levels: ${snap.error}')
                : const Text(
                    'Bead Bloom',
                    style: TextStyle(
                      fontSize: AppText.title,
                      fontWeight: FontWeight.w700,
                      color: AppColors.secondaryText,
                    ),
                  ),
          ),
        );
      },
    );
  }
}
