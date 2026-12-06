// Generates the looping music track, assets/audio/music.wav: an original,
// calm music-box tune over soft pads and a light bass, 16 bars in C major
// at 92 beats a minute (about 42 seconds), made to loop without a seam.
//
//   dart run tool/gen_music.dart
//
// It is plain 16-bit PCM at 16 kHz (about 1.3 MB) because no audio encoder
// is set up here; an OGG of the same track would be a tenth of the size.

import 'audio/synth.dart';

const _rate = 16000;
const _bpm = 92;
const _beat = 60 / _bpm;
const _bar = 4 * _beat;
const _eighth = _beat / 2;

/// One bar each: the chord (pad notes, low to high), the bass root, and
/// the tune in eighth notes ('.' is a rest; music-box notes ring on).
const _bars = [
  // A: a gentle opening phrase.
  (pad: ['C4', 'E4', 'G4'], bass: 'C3', tune: 'E5 . G5 . C6 . G5 .'),
  (pad: ['B3', 'E4', 'G4'], bass: 'E3', tune: 'B5 . G5 . E5 . G5 .'),
  (pad: ['C4', 'E4', 'A4'], bass: 'A2', tune: 'A5 . C6 . E6 . C6 A5'),
  (pad: ['C4', 'F4', 'A4'], bass: 'F3', tune: 'C6 . A5 . G5 . F5 .'),
  (pad: ['C4', 'E4', 'G4'], bass: 'C3', tune: 'G5 . E5 G5 C6 . D6 .'),
  (pad: ['C4', 'F4', 'A4'], bass: 'F3', tune: 'E6 . C6 . A5 . C6 .'),
  (pad: ['D4', 'F4', 'A4'], bass: 'D3', tune: 'D6 . C6 . A5 . F5 .'),
  (pad: ['B3', 'D4', 'G4'], bass: 'G2', tune: 'G5 . B5 . D6 . . .'),
  // B: a little higher, then home.
  (pad: ['C4', 'F4', 'A4'], bass: 'F3', tune: 'A5 . . C6 A5 . G5 .'),
  (pad: ['B3', 'D4', 'G4'], bass: 'G2', tune: 'G5 . B5 . D6 . B5 .'),
  (pad: ['B3', 'E4', 'G4'], bass: 'E3', tune: 'E6 . D6 . B5 . G5 .'),
  (pad: ['C4', 'E4', 'A4'], bass: 'A2', tune: 'A5 . . . C6 . E6 .'),
  (pad: ['D4', 'F4', 'A4'], bass: 'D3', tune: 'F6 . E6 . D6 . A5 .'),
  (pad: ['B3', 'D4', 'G4'], bass: 'G2', tune: 'B5 . D6 . G6 . D6 .'),
  (pad: ['C4', 'E4', 'G4'], bass: 'C3', tune: 'E6 . . . C6 . G5 .'),
  (pad: ['B3', 'D4', 'G4'], bass: 'G2', tune: 'D6 . B5 . G5 . . .'),
];

void main() {
  final song = Track(_rate, _bars.length * _bar);
  for (final (i, bar) in _bars.indexed) {
    final start = i * _bar;
    // Pads swell in and hand over to the next chord.
    for (final name in bar.pad) {
      song.add(
        pad(_rate, hz(midi(name)), _bar + 0.5, attack: 0.6, release: 0.7),
        start,
        gain: 0.09,
        wrap: true,
      );
    }
    // Bass: the root on beat 1, the fifth on beat 3.
    final root = midi(bar.bass);
    for (final (beat, note) in [(0, root), (2, root + 7)]) {
      song.add(
        fm(
          _rate,
          hz(note),
          1.6,
          ratio: 1,
          index: 0.9,
          decay: 2.6,
          indexDecay: 6,
        ),
        start + beat * _beat,
        gain: beat == 0 ? 0.3 : 0.2,
        wrap: true,
      );
    }
    // The tune on a music box.
    final notes = bar.tune.split(' ');
    for (final (k, name) in notes.indexed) {
      if (name == '.') continue;
      song.add(
        bell(_rate, hz(midi(name)), 1.8, decay: 3.2, bright: 0.8),
        start + k * _eighth,
        gain: 0.34,
        wrap: true,
      );
    }
    // A soft brush on beats 2 and 4, to keep it moving.
    for (final beat in [1, 3]) {
      song.add(
        noise(
          _rate,
          0.12,
          freq: 3600,
          q: 1.5,
          decay: 40,
          seed: 100 + i * 4 + beat,
        ),
        start + beat * _beat,
        gain: 0.05,
        wrap: true,
      );
    }
  }
  song
    ..reverb(mix: 0.3, room: 0.82, loop: true)
    ..lowpass(5200, loop: true)
    ..normalize(0.7)
    ..save('assets/audio/music.wav');
}
