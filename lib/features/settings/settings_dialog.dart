import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../app/widgets/game_dialog.dart';
import '../../core/links.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/settings_data.dart' show ThemeChoice;
import 'account_section.dart';
import 'ads_section.dart';

/// Settings: music, sound, vibration, light or dark, colour-blind mode,
/// auto-fill from storage, notifications,
/// Remove ads and Restore purchases, the account (Google or Apple sign-in,
/// or deleting it) and the privacy policy (both stores want it reachable
/// from inside the app). In a level it also offers "Restart level"
/// ([onRestart]).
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
      secondary: Icon(icon, color: context.colors.accent),
      title: Text(
        label,
        style: TextStyle(
          color: context.colors.ink,
          fontWeight: FontWeight.w700,
        ),
      ),
      subtitle: note == null
          ? null
          : Text(note, style: const TextStyle(fontSize: AppText.label)),
      value: value,
      onChanged: set,
    );

    return GameDialog(
      title: 'Settings',
      actions: [
        if (onRestart != null)
          SoftButton(
            label: 'Restart level',
            icon: Icons.restart_alt_rounded,
            height: 50,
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
          _ThemePicker(
            value: s.theme,
            onChanged: (t) => n.update((s) => s.copyWith(theme: t)),
          ),
          toggle(
            'Colour-blind mode',
            Icons.category_rounded,
            s.colorBlind,
            (v) => n.update((s) => s.copyWith(colorBlind: v)),
            note: 'A symbol on each bead colour.',
          ),
          if (ref.watch(configProvider).featureManualStorage)
            toggle(
              'Auto-fill from storage',
              Icons.move_down_rounded,
              s.autoFill,
              (v) => n.update((s) => s.copyWith(autoFill: v)),
              note: s.autoFill
                  ? 'Stored beads fly into their empty cells by themselves.'
                  : 'Tap a colour in storage, then a circled cell.',
            ),
          toggle(
            'Notifications',
            Icons.notifications_rounded,
            s.notifications,
            (v) => n.update((s) => s.copyWith(notifications: v)),
            note: 'Daily puzzle reminders.',
          ),
          const AdsSection(),
          const AccountSection(),
          const Divider(height: 20),
          const _PrivacyLink(),
        ],
      ),
    );
  }
}

/// Opens the privacy policy (site/privacy.html) in a browser tab.
class _PrivacyLink extends ConsumerStatefulWidget {
  const _PrivacyLink();

  @override
  ConsumerState<_PrivacyLink> createState() => _PrivacyLinkState();
}

class _PrivacyLinkState extends ConsumerState<_PrivacyLink> {
  bool _failed = false;

  Future<void> _open() async {
    final opened = await ref.read(linkOpenerProvider)(AppLinks.privacy);
    if (mounted) setState(() => _failed = !opened);
  }

  @override
  Widget build(BuildContext context) {
    final page = AppLinks.privacy;
    return Semantics(
      link: true,
      child: ListTile(
        key: const Key('privacy-policy'),
        contentPadding: EdgeInsets.zero,
        leading: Icon(Icons.privacy_tip_rounded, color: context.colors.accent),
        title: Text(
          'Privacy policy',
          style: TextStyle(
            color: context.colors.ink,
            fontWeight: FontWeight.w700,
          ),
        ),
        subtitle: _failed
            ? Text(
                'Couldn’t open it. It’s at ${page.host}${page.path}',
                key: const Key('privacy-note'),
                style: const TextStyle(fontSize: AppText.label),
              )
            : null,
        trailing: Icon(
          Icons.open_in_new_rounded,
          color: context.colors.inkSoft,
          size: 20,
        ),
        onTap: _open,
      ),
    );
  }
}

/// Theme: as the phone is set (Auto), or always light or dark.
class _ThemePicker extends StatelessWidget {
  const _ThemePicker({required this.value, required this.onChanged});

  final ThemeChoice value;
  final void Function(ThemeChoice theme) onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.palette_rounded, color: c.accent),
              const SizedBox(width: 16),
              Text(
                'Theme',
                style: TextStyle(color: c.ink, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<ThemeChoice>(
              key: const Key('theme-picker'),
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: ThemeChoice.system,
                  icon: Icon(Icons.brightness_auto_rounded, size: 18),
                  label: Text('Auto', maxLines: 1),
                ),
                ButtonSegment(
                  value: ThemeChoice.light,
                  icon: Icon(Icons.light_mode_rounded, size: 18),
                  label: Text('Light', maxLines: 1),
                ),
                ButtonSegment(
                  value: ThemeChoice.dark,
                  icon: Icon(Icons.dark_mode_rounded, size: 18),
                  label: Text('Dark', maxLines: 1),
                ),
              ],
              selected: {value},
              onSelectionChanged: (s) => onChanged(s.single),
              style: const ButtonStyle(
                visualDensity: VisualDensity.compact,
                padding: WidgetStatePropertyAll(
                  EdgeInsets.symmetric(horizontal: 4),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
