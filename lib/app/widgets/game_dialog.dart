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
    return Dialog(
      backgroundColor: AppColors.popup,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.popup),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(20, 14, 8, 14),
            decoration: const BoxDecoration(
              color: AppColors.secondaryText,
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(AppRadius.popup),
              ),
            ),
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
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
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

/// The big green primary button (56 px, darker bottom edge).
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.color = AppColors.primary,
    this.edge = AppColors.primaryEdge,
    this.foreground = Colors.white,
    this.leading,
  });

  final String label;
  final VoidCallback? onPressed;
  final Color color, edge, foreground;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: Material(
        color: color,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.button),
          side: BorderSide(color: edge, width: 1.5),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.button),
          onTap: onPressed,
          child: Container(
            height: 56,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.button),
              border: Border(bottom: BorderSide(color: edge, width: 3)),
            ),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 8),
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
                        color: foreground,
                        fontSize: AppText.body + 1,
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
        style: const TextStyle(color: AppColors.ink, fontSize: AppText.body),
      ),
    ),
  );
  return ok == true;
}
