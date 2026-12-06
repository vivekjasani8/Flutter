import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../app/widgets/game_dialog.dart';
import '../../core/theme/tokens.dart';
import 'account_section.dart';

/// Settings: music, sound, vibration, colour-blind mode, notifications and
/// the account (Google or Apple sign-in, or deleting it). In a level it also offers
/// "Restart level" ([onRestart]). Restoring purchases is added in Phase 8.
class SettingsDialog extends ConsumerWidget {
  const SettingsDialog({super.key, this.onRestart});

  final VoidCallback? onRestart;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final n = ref.read(settingsProvider.notifier);

    Widget toggle(
      String label,
      IconData icon,
      bool value,
      void Function(bool v) set, {
      String? note,
    }) => SwitchListTile(
      contentPadding: EdgeInsets.zero,
      secondary: Icon(icon, color: AppColors.secondaryText),
      title: Text(
        label,
        style: const TextStyle(
          color: AppColors.ink,
          fontWeight: FontWeight.w700,
        ),
      ),
      subtitle: note == null
          ? null
          : Text(note, style: const TextStyle(fontSize: AppText.label)),
      value: value,
      activeThumbColor: AppColors.primary,
      onChanged: set,
    );

    return GameDialog(
      title: 'Settings',
      actions: [
        if (onRestart != null)
          PrimaryButton(
            label: 'Restart level',
            color: AppColors.secondary,
            edge: AppColors.secondaryText,
            foreground: AppColors.secondaryText,
            onPressed: () {
              Navigator.pop(context);
              onRestart!();
            },
          ),
      ],
      child: Column(
        children: [
          toggle(
            'Music',
            Icons.music_note_rounded,
            s.music,
            (v) => n.update((s) => s.copyWith(music: v)),
          ),
          toggle(
            'Sound',
            Icons.volume_up_rounded,
            s.sound,
            (v) => n.update((s) => s.copyWith(sound: v)),
          ),
          toggle(
            'Vibration',
            Icons.vibration_rounded,
            s.vibration,
            (v) => n.update((s) => s.copyWith(vibration: v)),
          ),
          toggle(
            'Colour-blind mode',
            Icons.category_rounded,
            s.colorBlind,
            (v) => n.update((s) => s.copyWith(colorBlind: v)),
            note: 'A symbol on each bead colour.',
          ),
          toggle(
            'Notifications',
            Icons.notifications_rounded,
            s.notifications,
            (v) => n.update((s) => s.copyWith(notifications: v)),
            note: 'Daily puzzle reminders.',
          ),
          const AccountSection(),
        ],
      ),
    );
  }
}
