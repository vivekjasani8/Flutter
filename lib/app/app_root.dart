import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import '../core/theme/tokens.dart';
import 'app.dart';

/// The top of the app: its [ProviderScope], which [AppRootState.restart]
/// can close and open again. After the account is deleted, every screen,
/// provider and sync starts over as on a first launch, so nothing of the
/// old player is left in memory.
class AppRoot extends StatefulWidget {
  const AppRoot({
    super.key,
    required this.overrides,
    this.child = const BeadBloomApp(),
  });

  final List<Override> overrides;
  final Widget child;

  static AppRootState? maybeOf(BuildContext context) =>
      context.findAncestorStateOfType<AppRootState>();

  @override
  State<AppRoot> createState() => AppRootState();
}

class AppRootState extends State<AppRoot> {
  Key _scope = UniqueKey();
  bool _stopped = false;

  /// Closes the app (its screens and providers are disposed), runs
  /// [whileStopped] while nothing else can touch the save, then opens the
  /// app again from the start.
  Future<void> restart({Future<void> Function()? whileStopped}) async {
    setState(() => _stopped = true);
    await WidgetsBinding.instance.endOfFrame;
    try {
      await whileStopped?.call();
    } finally {
      if (mounted) {
        setState(() {
          _stopped = false;
          _scope = UniqueKey();
        });
      }
    }
    await WidgetsBinding.instance.endOfFrame;
  }

  @override
  Widget build(BuildContext context) => _stopped
      ? const ColoredBox(color: AppColors.background)
      : ProviderScope(
          key: _scope,
          overrides: widget.overrides,
          child: widget.child,
        );
}
