import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme/tokens.dart';
import '../data/models/settings_data.dart' show ThemeChoice;
import 'providers.dart';
import 'router.dart';

class BeadBloomApp extends ConsumerStatefulWidget {
  const BeadBloomApp({super.key});

  @override
  ConsumerState<BeadBloomApp> createState() => _BeadBloomAppState();
}

/// Screens a notification may open.
const notificationRoutes = {'/', '/daily', '/tasks', '/trophies', '/ranking'};

// Built once: the theme changes by switching between them.
final _light = appTheme(AppPalette.light);
final _dark = appTheme(AppPalette.dark);

class _BeadBloomAppState extends ConsumerState<BeadBloomApp> {
  late final AppLifecycleListener _lifecycle;
  StreamSubscription<String>? _opened;
  late final ProviderSubscription<bool> _music;

  @override
  void initState() {
    super.initState();
    // The music follows the Music setting, from the first frame on.
    _music = ref.listenManual(
      settingsProvider.select((s) => s.music),
      (_, on) => ref.read(musicProvider).setOn(on),
      fireImmediately: true,
    );
    // Upload the save at once when the app goes to the background, so a
    // change made just before closing the app reaches the cloud.
    _lifecycle = AppLifecycleListener(
      onHide: () => ref.read(saveSyncProvider)?.flush(),
      // Back in the app: send queued completions, collect new prizes,
      // and mark today as played (no reminder tonight).
      onResume: () {
        final online = ref.read(onlineSyncProvider);
        unawaited(online?.flush());
        unawaited(online?.claimPrizes());
        unawaited(ref.read(reminderSyncProvider)?.refresh());
      },
    );
    // A tapped reminder opens its screen (the Daily tab).
    _opened = ref.read(pushServiceProvider)?.openedRoutes.listen((route) {
      if (!notificationRoutes.contains(route)) return;
      ref.read(analyticsProvider).log('notification_open', {'route': route});
      ref.read(routerProvider).go(route);
    });
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _music.close();
    unawaited(_opened?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Keeps cloud sync running for the whole app (null when offline).
    ref.watch(saveSyncProvider);
    ref.watch(onlineSyncProvider);
    ref.watch(reminderSyncProvider);
    return MaterialApp.router(
      title: 'Bead Bloom',
      debugShowCheckedModeBanner: false,
      theme: _light,
      darkTheme: _dark,
      themeMode: switch (ref.watch(settingsProvider.select((s) => s.theme))) {
        ThemeChoice.system => ThemeMode.system,
        ThemeChoice.light => ThemeMode.light,
        ThemeChoice.dark => ThemeMode.dark,
      },
      routerConfig: ref.watch(routerProvider),
    );
  }
}
