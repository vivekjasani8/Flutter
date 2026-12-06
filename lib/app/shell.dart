import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/theme/tokens.dart';
import 'providers.dart';

/// The hub's frame: the current tab, and the bottom navigation
/// (Tasks · Daily · Journey · Trophies · Ranking) with a red dot wherever
/// something is waiting to be claimed.
class NavShell extends ConsumerWidget {
  const NavShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  static const journeyTab = 2;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(claimablesProvider);
    void go(int i) =>
        shell.goBranch(i, initialLocation: i == shell.currentIndex);
    return Scaffold(
      backgroundColor: context.colors.background,
      body: shell,
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          height: 72,
          decoration: BoxDecoration(
            color: context.colors.surface,
            border: Border(
              top: BorderSide(color: context.colors.border, width: 1.5),
            ),
          ),
          child: Row(
            children: [
              _Tab(
                icon: Icons.checklist_rounded,
                label: 'Tasks',
                dot: c.tasks,
                selected: shell.currentIndex == 0,
                onTap: () => go(0),
              ),
              _Tab(
                icon: Icons.calendar_month_rounded,
                label: 'Daily',
                dot: c.daily,
                selected: shell.currentIndex == 1,
                onTap: () => go(1),
              ),
              _JourneyTab(
                selected: shell.currentIndex == journeyTab,
                dot: c.checkIn || c.chapterGifts || c.chest,
                onTap: () => go(journeyTab),
              ),
              _Tab(
                icon: Icons.emoji_events_rounded,
                label: 'Trophies',
                dot: c.trophies,
                selected: shell.currentIndex == 3,
                onTap: () => go(3),
              ),
              _Tab(
                icon: Icons.leaderboard_rounded,
                label: 'Ranking',
                selected: shell.currentIndex == 4,
                onTap: () {
                  ref.read(analyticsProvider).log('leaderboard_open');
                  go(4);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.dot = false,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final bool dot;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? context.colors.accent : context.colors.inkSoft;
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        label: dot ? '$label, something to claim' : label,
        excludeSemantics: true,
        child: InkWell(
          key: Key('tab-$label'),
          onTap: onTap,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              RedDot(
                show: dot,
                child: Icon(icon, color: color, size: 26),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: TextStyle(
                  color: color,
                  fontSize: 11,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The large centre button.
class _JourneyTab extends StatelessWidget {
  const _JourneyTab({
    required this.selected,
    required this.dot,
    required this.onTap,
  });

  final bool selected;
  final bool dot;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        label: 'Journey',
        excludeSemantics: true,
        child: GestureDetector(
          key: const Key('tab-Journey'),
          onTap: onTap,
          child: Transform.translate(
            offset: const Offset(0, -14),
            child: Center(
              child: RedDot(
                show: dot,
                child: Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: selected
                        ? context.colors.primary
                        : context.colors.accentSoft,
                    shape: BoxShape.circle,
                    border: Border.all(color: context.colors.surface, width: 4),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.map_rounded,
                    size: 30,
                    color: selected ? Colors.white : context.colors.accent,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A small red dot on the top-right of [child] when [show] is true.
class RedDot extends StatelessWidget {
  const RedDot({super.key, required this.show, required this.child});

  final bool show;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        if (show)
          Positioned(
            right: -3,
            top: -2,
            child: Container(
              width: 11,
              height: 11,
              decoration: BoxDecoration(
                color: const Color(0xFFE0443E),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 1.5),
              ),
            ),
          ),
      ],
    );
  }
}

/// Placeholder for tabs whose content arrives in a later phase.
class ComingSoonScreen extends StatelessWidget {
  const ComingSoonScreen({
    super.key,
    required this.title,
    required this.icon,
    required this.text,
  });

  final String title;
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 64, color: context.colors.accent),
              const SizedBox(height: 12),
              Text(
                title,
                style: TextStyle(
                  color: context.colors.accent,
                  fontSize: AppText.title,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                text,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: context.colors.inkSoft,
                  fontSize: AppText.body,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
