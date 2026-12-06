import 'dart:async';

import 'package:flame_audio/flame_audio.dart';

/// The looping music track (assets/audio/music.wav, made by
/// tool/gen_music.dart). It plays while the Music setting is on, pauses
/// when the app goes to the background and resumes when it comes back.
abstract class MusicPlayer {
  /// Starts or stops the music. Calling it again with the same value does
  /// nothing.
  void setOn(bool on);
}

/// No music. For tests and as a safe default.
class SilentMusic implements MusicPlayer {
  const SilentMusic();

  @override
  void setOn(bool on) {}
}

class AppMusic implements MusicPlayer {
  static const file = 'music.wav';
  static const volume = 0.45;

  bool _on = false;
  Future<void> _last = Future.value();

  /// Lets the music pause and resume with the app, and lets it play
  /// alongside other apps' audio instead of taking it over.
  static Future<void> initialize() async {
    try {
      // Nothing shows the music's position: don't ask the phone for it on
      // every frame while it plays.
      FlameAudio.bgm.audioPlayer.positionUpdater = null;
      await FlameAudio.bgm.initialize();
    } on Object {
      // No audio on this device: the game plays silently.
    }
  }

  @override
  void setOn(bool on) {
    if (on == _on) return;
    _on = on;
    // One change at a time, in the order they were asked for.
    _last = _last.then((_) async {
      try {
        if (on) {
          await FlameAudio.bgm.play(file, volume: volume);
        } else {
          await FlameAudio.bgm.stop();
        }
      } on Object {
        // Never let the music break the game.
      }
    });
  }
}
