import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/meta/meta_rules.dart';
import '../features/chapters/chapters_screen.dart';
import '../features/daily_challenge/daily_screen.dart';
import '../features/journey/journey_screen.dart';
import '../features/play/play_screen.dart';
import '../features/trophies/trophies_screen.dart';
import 'providers.dart';
import 'shell.dart';

/// Routes. The hub has five tabs (bottom navigation); playing, chapters
/// and the daily puzzle open full screen above it:
///
/// - `/tasks`, `/daily`, `/` (Journey), `/trophies`, `/ranking`
/// - `/play/:index` a Journey level (locked levels redirect to `/`)
/// - `/challenge/:yyyy-MM-dd` a daily puzzle (today or earlier this month)
/// - `/chapters`
///
/// A new player goes straight into level 1 (with the tutorial), no menus
/// first. Everyone else lands on the Journey.
final routerProvider = Provider<GoRouter>((ref) {
  final progress = ref.read(progressProvider);
  return GoRouter(
    initialLocation: progress.isNewPlayer ? '/play/0' : '/',
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => NavShell(shell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/tasks',
                builder: (context, state) => const ComingSoonScreen(
                  title: 'Daily Tasks',
                  icon: Icons.checklist_rounded,
                  text:
                      'Earn points for finishing pictures and using tools, '
                      'and open chests. Coming with the online update.',
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/daily',
                builder: (context, state) => const DailyScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/',
                builder: (context, state) => const JourneyScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/trophies',
                builder: (context, state) => const TrophiesScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/ranking',
                builder: (context, state) => const ComingSoonScreen(
                  title: 'Ranking',
                  icon: Icons.leaderboard_rounded,
                  text:
                      'Weekly and all-time leaderboards with prizes. '
                      'Coming with the online update.',
                ),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/chapters',
        builder: (context, state) => const ChaptersScreen(),
      ),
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
          key: ValueKey('play-${state.pathParameters['index']}'),
          index: int.parse(state.pathParameters['index']!),
        ),
      ),
      GoRoute(
        path: '/challenge/:date',
        redirect: (context, state) {
          final day = DateTime.tryParse(state.pathParameters['date'] ?? '');
          final now = ref.read(clockProvider)();
          return day != null && canPlayDaily(day, now) ? null : '/daily';
        },
        builder: (context, state) {
          final day = DateTime.parse(state.pathParameters['date']!);
          return PlayScreen.daily(
            key: ValueKey('daily-${dayKey(day)}'),
            date: day,
          );
        },
      ),
    ],
  );
});
