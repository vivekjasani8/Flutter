import 'dart:async';

import 'package:flame_audio/flame_audio.dart';
import 'package:flutter/services.dart';

import '../data/models/settings_data.dart';

/// Sound effects (files in assets/audio/, made by tool/gen_sounds.dart).
enum Sfx { lift, land, plink, tool, win, full, button }

enum Haptic { light, selection, medium }

/// Sound and haptics for the game, gated by the player's settings.
abstract class GameFeedback {
  /// [step] picks the pitch for [Sfx.plink]: each bead in a settle chain
  /// sounds one note higher.
  void play(Sfx sfx, {int step = 0});
  void haptic(Haptic kind);
}

/// Plays nothing. For tests and as a safe default.
class SilentFeedback implements GameFeedback {
  const SilentFeedback();

  @override
  void play(Sfx sfx, {int step = 0}) {}

  @override
  void haptic(Haptic kind) {}
}

class AppFeedback implements GameFeedback {
  AppFeedback(this._settings);

  static const plinkNotes = 8;

  /// Reads the current settings (they can change while playing).
  final SettingsData Function() _settings;
  final _lastPlayed = <String, int>{};

  static List<String> get files => [
    for (final s in Sfx.values)
      if (s != Sfx.plink) '${s.name}.wav',
    for (var i = 0; i < plinkNotes; i++) 'plink_$i.wav',
  ];

  /// Loads every sound so the first play has no delay. Sounds mix with
  /// other apps' audio: a tap never stops the player's own music.
  static Future<void> preload() async {
    try {
      await AudioPlayer.global.setAudioContext(
        AudioContextConfig(
          focus: AudioContextConfigFocus.mixWithOthers,
        ).build(),
      );
      await FlameAudio.audioCache.loadAll(files);
    } on Object {
      // No audio on this device: the game plays silently.
    }
  }

  @override
  void play(Sfx sfx, {int step = 0}) {
    if (!_settings().sound) return;
    final file = sfx == Sfx.plink
        ? 'plink_${step.clamp(0, plinkNotes - 1)}.wav'
        : '${sfx.name}.wav';
    // Many beads land at once: one tick per 40 ms is plenty.
    final now = DateTime.now().millisecondsSinceEpoch;
    final gap = sfx == Sfx.land ? 40 : 15;
    if (now - (_lastPlayed[file] ?? 0) < gap) return;
    _lastPlayed[file] = now;
    unawaited(
      FlameAudio.play(file, volume: sfx == Sfx.land ? 0.4 : 0.7).then(
        (_) {},
        onError: (Object _) {}, // never let a sound break the game
      ),
    );
  }

  @override
  void haptic(Haptic kind) {
    if (!_settings().vibration) return;
    unawaited(switch (kind) {
      Haptic.light => HapticFeedback.lightImpact(),
      Haptic.selection => HapticFeedback.selectionClick(),
      Haptic.medium => HapticFeedback.mediumImpact(),
    });
  }
}
