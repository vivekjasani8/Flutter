import 'dart:async';

import 'package:flame_audio/flame_audio.dart';
import 'package:flutter/services.dart';

import '../data/models/settings_data.dart';

/// Sound effects (files in assets/audio/, made by tool/gen_sounds.dart).
/// [done]: a colour has just been finished (the colour-done wave).
enum Sfx {
  lift,
  land,
  plink,
  tool,
  win,
  full,
  button,
  done,
  coin,
  combo,
  chest,
}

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

/// One loaded sound that can be played from the start again and again.
abstract class Voice {
  Future<void> restart();
}

/// Every sound effect, loaded once into a few voices each. Playing a sound
/// restarts the next of its voices in turn, so nothing is made per sound.
///
/// Don't use `FlameAudio.play` for effects: it makes a new player for every
/// sound and never frees it. On Android a low-latency player never hears
/// that its sound ended, so each of those players also asked for its
/// position on every frame, and the game got slower with every move.
class SoundBank {
  final _voices = <String, List<Voice>>{};
  final _turn = <String, int>{};

  /// The game's sounds (filled by [AppFeedback.preload]).
  static final shared = SoundBank();

  /// Voices made so far, for tests.
  int get voiceCount => _voices.values.fold(0, (n, v) => n + v.length);

  /// Loads [copies] voices of [file] (more copies let it overlap itself).
  Future<void> add(
    String file,
    int copies,
    Future<Voice> Function() load,
  ) async {
    final voices = [for (var i = 0; i < copies; i++) await load()];
    _voices[file] = voices;
  }

  /// Plays [file] if it is loaded; a sound that failed to load is skipped.
  void play(String file) {
    final voices = _voices[file];
    if (voices == null || voices.isEmpty) return;
    final i = _turn[file] ?? 0;
    _turn[file] = (i + 1) % voices.length;
    unawaited(
      voices[i].restart().then(
        (_) {},
        onError: (Object _) {}, // never let a sound break the game
      ),
    );
  }
}

/// A low-latency player kept loaded with one sound.
class _PlayerVoice implements Voice {
  _PlayerVoice(this._player);

  final AudioPlayer _player;

  static Future<Voice> load(
    String file, {
    required double volume,
    required AudioContext context,
  }) async {
    final player = AudioPlayer()
      ..audioCache = FlameAudio.audioCache
      // Nothing reads the position: don't ask for it on every frame.
      ..positionUpdater = null;
    await player.setAudioContext(context);
    await player.setReleaseMode(ReleaseMode.stop);
    await player.setPlayerMode(PlayerMode.lowLatency);
    await player.setVolume(volume);
    await player.setSource(AssetSource(file));
    return _PlayerVoice(player);
  }

  @override
  Future<void> restart() async {
    // A low-latency player never reports the end of its sound, so it still
    // counts as playing: stop first (the sound stays loaded), then start.
    await _player.stop();
    await _player.resume();
  }
}

class AppFeedback implements GameFeedback {
  AppFeedback(this._settings, {SoundBank? sounds, int Function()? now})
    : _sounds = sounds ?? SoundBank.shared,
      _now = now ?? _clock;

  static const plinkNotes = 8;

  /// Reads the current settings (they can change while playing).
  final SettingsData Function() _settings;
  final SoundBank _sounds;
  final int Function() _now; // milliseconds
  final _lastPlayed = <String, int>{};

  static int _clock() => DateTime.now().millisecondsSinceEpoch;

  static List<String> get files => [
    for (final s in Sfx.values)
      if (s != Sfx.plink) '${s.name}.wav',
    for (var i = 0; i < plinkNotes; i++) 'plink_$i.wav',
  ];

  /// How many of [file] can sound at once. A landing group ticks quickly,
  /// and a long settle chain repeats the top note.
  static int copiesOf(String file) => switch (file) {
    'land.wav' || 'coin.wav' => 3,
    'lift.wav' || 'plink_${plinkNotes - 1}.wav' => 2,
    _ => 1,
  };

  static double volumeOf(String file) => file == 'land.wav' ? 0.4 : 0.7;

  /// Loads every sound so the first play has no delay. Sounds mix with
  /// other apps' audio: a tap never stops the player's own music.
  static Future<void> preload() async {
    try {
      final context = AudioContextConfig(
        focus: AudioContextConfigFocus.mixWithOthers,
      ).build();
      await AudioPlayer.global.setAudioContext(context);
      await FlameAudio.audioCache.loadAll(files);
      await Future.wait([
        for (final file in files)
          SoundBank.shared.add(
            file,
            copiesOf(file),
            () => _PlayerVoice.load(
              file,
              volume: volumeOf(file),
              context: context,
            ),
          ),
      ]);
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
    final now = _now();
    final gap = sfx == Sfx.land ? 40 : 15;
    if (now - (_lastPlayed[file] ?? -gap) < gap) return;
    _lastPlayed[file] = now;
    _sounds.play(file);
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
