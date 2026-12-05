import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/journey/journey_screen.dart';
import '../features/play/play_screen.dart';
import 'providers.dart';

/// Routes: `/` is the Journey (the hub), `/play/:index` a level.
///
/// A new player goes straight into level 1 (with the tutorial), no menus
/// first. Everyone else lands on the Journey.
final routerProvider = Provider<GoRouter>((ref) {
  final progress = ref.read(progressProvider);
  return GoRouter(
    initialLocation: progress.isNewPlayer ? '/play/0' : '/',
    routes: [
      GoRoute(path: '/', builder: (context, state) => const JourneyScreen()),
      GoRoute(
        path: '/play/:index',
        redirect: (context, state) {
          final i = int.tryParse(state.pathParameters['index'] ?? '');
          final p = ref.read(progressProvider);
          final ok =
              i != null && i >= 0 && i < p.levels.length && p.isUnlocked(i);
          return ok ? null : '/';
        },
        builder: (context, state) => PlayScreen(
          key: ValueKey(state.pathParameters['index']),
          index: int.parse(state.pathParameters['index']!),
        ),
      ),
    ],
  );
});
