import 'package:flutter/material.dart';

import '../../core/theme/tokens.dart';

/// Popups grow in: from 90% to full size with a slight overshoot, in
/// 200 ms (docs/PLAN.md → Animation and feel).
class PopIn extends StatelessWidget {
  const PopIn({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0.9, end: 1),
    duration: const Duration(milliseconds: 200),
    curve: Curves.easeOutBack,
    builder: (_, scale, child) => Transform.scale(scale: scale, child: child),
    child: child,
  );
}

/// The shared popup frame (docs/PLAN.md → Popups): a title ribbon, a close
/// button, the body, and the buttons. Every popup in the game uses it.
class GameDialog extends StatelessWidget {
  const GameDialog({
    super.key,
    required this.title,
    required this.child,
    this.actions = const [],
    this.closable = true,
  });

  final String title;
  final Widget child;
  final List<Widget> actions;
  final bool closable;

  @override
  Widget build(BuildContext context) {
    return PopIn(child: _frame(context));
  }

  Widget _frame(BuildContext context) {
    final c = context.colors;
    return Dialog(
      backgroundColor: c.surface,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.popup),
        side: c.isDark ? BorderSide(color: c.border) : BorderSide.none,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: EdgeInsets.fromLTRB(20, 12, closable ? 6 : 20, 12),
            color: c.ribbon,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: AppText.popupTitle,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (closable)
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(context),
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.white.withValues(alpha: 0.14),
                    ),
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                  ),
              ],
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: child,
            ),
          ),
          if (actions.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, a) in actions.indexed) ...[
                    if (i > 0) const SizedBox(height: 8),
                    a,
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// The game's chunky button (darker bottom edge): green by default, or any
/// [color] with its [edge]. [tall] is the 56 px main button of a popup;
/// otherwise it is 46 px.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.color,
    this.edge,
    this.foreground,
    this.leading,
    this.tall = true,
  });

  /// A gold button (ads, gifts, buying with coins).
  const PrimaryButton.gold({
    super.key,
    required this.label,
    required this.onPressed,
    this.leading,
    this.tall = true,
  }) : color = AppColors.gold,
       edge = AppColors.goldEdge,
       foreground = AppColors.onGold;

  final String label;
  final VoidCallback? onPressed;

  /// Defaults: the theme's green with white text.
  final Color? color, edge, foreground;
  final Widget? leading;
  final bool tall;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final fill = color ?? c.primary;
    final bottom = edge ?? c.primaryEdge;
    final ink = foreground ?? Colors.white;
    final enabled = onPressed != null;
    final radius = BorderRadius.circular(AppRadius.button);
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: Material(
        color: fill,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: bottom, width: 1.5),
        ),
        child: InkWell(
          borderRadius: radius,
          onTap: onPressed,
          child: Container(
            height: tall ? 56 : 46,
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border(bottom: BorderSide(color: bottom, width: 3)),
            ),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: IconTheme.merge(
              data: IconThemeData(color: ink, size: 22),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (leading != null) ...[leading!, const SizedBox(width: 8)],
                  // Shrinks to fit narrow buttons and large text sizes.
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        maxLines: 1,
                        style: TextStyle(
                          color: ink,
                          fontSize: tall ? AppText.body + 1 : AppText.body,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A quieter button: soft purple, purple text, an optional icon. Used for
/// the second choices in a popup (Replay, Share, Restart level).
class SoftButton extends StatelessWidget {
  const SoftButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.height = 46,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final radius = BorderRadius.circular(AppRadius.button);
    return Opacity(
      opacity: onPressed == null ? 0.45 : 1,
      child: Material(
        color: c.accentSoft,
        shape: RoundedRectangleBorder(borderRadius: radius),
        child: InkWell(
          borderRadius: radius,
          onTap: onPressed,
          child: SizedBox(
            height: height,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 20, color: c.accent),
                    const SizedBox(width: 6),
                  ],
                  // One line always: shrinks rather than wrapping.
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        maxLines: 1,
                        style: TextStyle(
                          color: c.accent,
                          fontSize: AppText.body,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Asks a yes/no question in the game's popup style.
Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirm,
  String cancel = 'Not now',
  Widget? leading,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => GameDialog(
      title: title,
      actions: [
        PrimaryButton(
          label: confirm,
          leading: leading,
          onPressed: () => Navigator.pop(context, true),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(cancel),
        ),
      ],
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: TextStyle(color: context.colors.ink, fontSize: AppText.body),
      ),
    ),
  );
  return ok == true;
}
