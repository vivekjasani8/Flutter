import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme/tokens.dart';
import 'providers.dart';
import 'router.dart';

class BeadBloomApp extends ConsumerStatefulWidget {
  const BeadBloomApp({super.key});

  @override
  ConsumerState<BeadBloomApp> createState() => _BeadBloomAppState();
}

class _BeadBloomAppState extends ConsumerState<BeadBloomApp> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Upload the save at once when the app goes to the background, so a
    // change made just before closing the app reaches the cloud.
    _lifecycle = AppLifecycleListener(
      onHide: () => ref.read(saveSyncProvider)?.flush(),
      // Back in the app: send queued completions, collect new prizes.
      onResume: () {
        final online = ref.read(onlineSyncProvider);
        unawaited(online?.flush());
        unawaited(online?.claimPrizes());
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Keeps cloud sync running for the whole app (null when offline).
    ref.watch(saveSyncProvider);
    ref.watch(onlineSyncProvider);
    return MaterialApp.router(
      title: 'Bead Bloom',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: AppColors.primary),
        scaffoldBackgroundColor: AppColors.background,
      ),
      routerConfig: ref.watch(routerProvider),
    );
  }
}
