// Generates the sound effects in assets/audio/: glass beads on a wooden
// board and music-box bells in C major. All original, synthesised by
// tool/audio/synth.dart. The music track is tool/gen_music.dart.
//
//   dart run tool/gen_sounds.dart

import 'audio/synth.dart';

const _rate = 22050;
const _dir = 'assets/audio';

void main() {
  // Button: a soft wooden tick.
  Track(_rate, 0.06)
    ..add(
      fm(_rate, 1100, 0.06, ratio: 1.5, index: 1.4, decay: 80, indexDecay: 140),
      0,
    )
    ..add(noise(_rate, 0.02, freq: 4200, decay: 260, seed: 11), 0, gain: 0.6)
    ..fadeOut(0.01)
    ..normalize(0.32)
    ..save('$_dir/button.wav');

  // Lift: a little rising "bloop" as the beads come up.
  Track(_rate, 0.12)
    ..add(
      fm(
        _rate,
        420,
        0.12,
        ratio: 1,
        index: 1.6,
        decay: 22,
        indexDecay: 30,
        glide: (t) => 1 + 0.9 * (t / 0.12),
      ),
      0,
    )
    ..add(noise(_rate, 0.015, freq: 3000, decay: 300, seed: 12), 0, gain: 0.25)
    ..fadeOut(0.02)
    ..normalize(0.42)
    ..save('$_dir/lift.wav');

  // Land: a glass bead clicking onto wood: a bright ping, a woody body and
  // a short tick.
  Track(_rate, 0.08)
    ..add(bell(_rate, 2350, 0.08, decay: 55, bright: 0.6), 0, gain: 0.5)
    ..add(
      fm(_rate, 540, 0.08, ratio: 1.41, index: 2, decay: 60, indexDecay: 90),
      0,
      gain: 0.6,
    )
    ..add(noise(_rate, 0.01, freq: 5000, decay: 500, seed: 13), 0, gain: 0.5)
    ..fadeOut(0.015)
    ..normalize(0.4)
    ..save('$_dir/land.wav');

  // Settle chain: music-box notes rising up the C major pentatonic scale,
  // one per bead that drops home.
  const chain = ['G5', 'A5', 'C6', 'D6', 'E6', 'G6', 'A6', 'C7'];
  for (final (i, name) in chain.indexed) {
    Track(_rate, 0.42)
      ..add(bell(_rate, hz(midi(name)), 0.42, decay: 7), 0)
      ..reverb(mix: 0.18, room: 0.6)
      ..fadeOut(0.08)
      ..normalize(0.5)
      ..save('$_dir/plink_$i.wav');
  }

  // Tool: a quick upward sparkle with a shimmer.
  final tool = Track(_rate, 0.56);
  for (final (i, name) in ['C6', 'E6', 'G6', 'A6', 'C7', 'E7'].indexed) {
    tool.add(
      bell(_rate, hz(midi(name)), 0.35, decay: 12, bright: 0.7),
      0.035 * i,
      gain: 0.5 + 0.08 * i,
    );
  }
  tool
    ..add(
      noise(_rate, 0.45, freq: 5200, q: 4, decay: 8, seed: 14),
      0.05,
      gain: 0.25,
    )
    ..reverb(mix: 0.3, room: 0.7)
    ..fadeOut(0.15)
    ..normalize(0.5)
    ..save('$_dir/tool.wav');

  // Colour done: two bright bells a fifth apart, with a soft glint on top.
  // Shorter and lighter than the win, so it rewards without stopping play.
  Track(_rate, 0.6)
    ..add(bell(_rate, hz(midi('E6')), 0.45, decay: 8, bright: 0.6), 0)
    ..add(bell(_rate, hz(midi('B6')), 0.5, decay: 7, bright: 0.6), 0.07)
    ..add(
      bell(_rate, hz(midi('E7')), 0.3, decay: 12, bright: 0.4),
      0.14,
      gain: 0.35,
    )
    ..add(
      noise(_rate, 0.3, freq: 6000, q: 4, decay: 12, seed: 15),
      0.07,
      gain: 0.12,
    )
    ..reverb(mix: 0.25, room: 0.65)
    ..fadeOut(0.12)
    ..normalize(0.45)
    ..save('$_dir/done.wav');

  // Coin: a small bright clink as a reward coin lands in the balance. Two
  // inharmonic partials make it sound metallic rather than bell-like.
  Track(_rate, 0.22)
    ..add(bell(_rate, 2960, 0.2, decay: 22, bright: 0.8), 0, gain: 0.7)
    ..add(bell(_rate, 4190, 0.16, decay: 30, bright: 0.6), 0.012, gain: 0.45)
    ..add(noise(_rate, 0.012, freq: 7000, decay: 600, seed: 16), 0, gain: 0.4)
    ..fadeOut(0.04)
    ..normalize(0.3)
    ..save('$_dir/coin.wav');

  // Combo: a quick bright rising triad, for a streak of good moves.
  final combo = Track(_rate, 0.5);
  for (final (i, name) in ['G6', 'B6', 'D7'].indexed) {
    combo.add(
      bell(_rate, hz(midi(name)), 0.3, decay: 11, bright: 0.7),
      0.05 * i,
      gain: 0.6 + 0.1 * i,
    );
  }
  combo
    ..add(
      noise(_rate, 0.25, freq: 6500, q: 4, decay: 14, seed: 17),
      0.1,
      gain: 0.15,
    )
    ..reverb(mix: 0.22, room: 0.6)
    ..fadeOut(0.1)
    ..normalize(0.45)
    ..save('$_dir/combo.wav');

  // Chest: a wooden lid thump, then a sparkle and a bright chord as it opens.
  final chest = Track(_rate, 1.0);
  chest
    ..add(
      fm(_rate, 160, 0.18, ratio: 1.41, index: 2.4, decay: 26, indexDecay: 40),
      0,
      gain: 0.8,
    )
    ..add(noise(_rate, 0.03, freq: 1800, decay: 120, seed: 18), 0, gain: 0.5);
  for (final (i, name) in ['C6', 'E6', 'G6', 'C7', 'E7', 'G7'].indexed) {
    chest.add(
      bell(_rate, hz(midi(name)), 0.4, decay: 9, bright: 0.6),
      0.12 + 0.04 * i,
      gain: 0.4 + 0.05 * i,
    );
  }
  for (final name in ['C6', 'G6', 'E7']) {
    chest.add(bell(_rate, hz(midi(name)), 0.6, decay: 4.5), 0.38, gain: 0.4);
  }
  chest
    ..add(
      noise(_rate, 0.5, freq: 5800, q: 4, decay: 7, seed: 19),
      0.14,
      gain: 0.2,
    )
    ..reverb(mix: 0.28, room: 0.7)
    ..fadeOut(0.2)
    ..normalize(0.5)
    ..save('$_dir/chest.wav');

  // Win: a rising arpeggio that blooms into a chord, with glints on top.
  final win = Track(_rate, 1.1);
  for (final (i, name) in ['C5', 'E5', 'G5'].indexed) {
    win.add(bell(_rate, hz(midi(name)), 0.6, decay: 5), 0.1 * i, gain: 0.7);
  }
  for (final name in ['C6', 'E6', 'G6']) {
    win.add(bell(_rate, hz(midi(name)), 0.8, decay: 3.5), 0.32, gain: 0.55);
  }
  win.add(
    fm(
      _rate,
      hz(midi('C3')),
      0.8,
      ratio: 2,
      index: 0.8,
      decay: 4,
      indexDecay: 8,
    ),
    0.32,
    gain: 0.5,
  );
  for (final (i, name) in ['A6', 'C7', 'E7', 'G7'].indexed) {
    win.add(
      bell(_rate, hz(midi(name)), 0.3, decay: 10, bright: 0.5),
      0.45 + 0.07 * i,
      gain: 0.25,
    );
  }
  win
    ..reverb(mix: 0.28, room: 0.75)
    ..fadeOut(0.25)
    ..normalize(0.6)
    ..save('$_dir/win.wav');

  // Storage full: a gentle two-note wooden "bonk-bonk", downwards.
  Track(_rate, 0.32)
    ..add(
      fm(
        _rate,
        hz(midi('E4')),
        0.16,
        ratio: 1.4,
        index: 2.2,
        decay: 24,
        indexDecay: 40,
      ),
      0,
    )
    ..add(
      fm(
        _rate,
        hz(midi('C4')),
        0.22,
        ratio: 1.4,
        index: 2.2,
        decay: 20,
        indexDecay: 40,
      ),
      0.1,
    )
    ..fadeOut(0.05)
    ..normalize(0.48)
    ..save('$_dir/full.wav');
}
