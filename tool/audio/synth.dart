// A small synthesis kit for the game's sounds and music: sine partials,
// FM, filtered noise, a room reverb and a WAV writer. Everything is
// original and made from scratch. Used by tool/gen_sounds.dart and
// tool/gen_music.dart.

import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:bead_bloom/engine/engine.dart' show Xorshift32;

const _twoPi = 2 * math.pi;

/// The frequency of MIDI note [m] (A4 = 69 = 440 Hz).
double hz(num m) => 440 * math.pow(2, (m - 69) / 12).toDouble();

/// The MIDI number of a note name: "C4" = 60, "F#5" = 78.
int midi(String name) {
  const steps = {'C': 0, 'D': 2, 'E': 4, 'F': 5, 'G': 7, 'A': 9, 'B': 11};
  var n = steps[name[0]]!;
  var i = 1;
  if (name[1] == '#') {
    n++;
    i = 2;
  }
  return 12 * (int.parse(name.substring(i)) + 1) + n;
}

/// A mono sound being built, [rate] samples per second.
class Track {
  Track(this.rate, double seconds)
    : samples = Float64List((seconds * rate).round());

  final int rate;
  final Float64List samples;

  int get length => samples.length;

  /// Mixes [voice] in from [at] seconds. With [wrap], what runs past the
  /// end continues at the start, so a loop's tails ring into its beginning.
  void add(Float64List voice, double at, {double gain = 1, bool wrap = false}) {
    final start = (at * rate).round();
    for (var i = 0; i < voice.length; i++) {
      var j = start + i;
      if (j >= length) {
        if (!wrap) break;
        j %= length;
      }
      samples[j] += voice[i] * gain;
    }
  }

  /// A gentle one-pole low-pass. With [loop], the filter runs over the
  /// track twice so the start continues smoothly from the end.
  void lowpass(double cutoff, {bool loop = false}) {
    final a = math.exp(-_twoPi * cutoff / rate);
    var y = 0.0;
    for (var pass = loop ? 0 : 1; pass < 2; pass++) {
      for (var i = 0; i < length; i++) {
        y = (1 - a) * samples[i] + a * y;
        if (pass == 1) samples[i] = y;
      }
    }
  }

  /// A small room (Schroeder: parallel damped combs, then all-passes).
  /// [mix] is the reverb level against the dry sound. With [loop], the
  /// room is fed the track twice and keeps the second pass, so the tail
  /// of the end rings into the start.
  void reverb({
    double mix = 0.2,
    double room = 0.8,
    double damp = 0.35,
    bool loop = false,
  }) {
    final scale = rate / 44100;
    final combs = [
      for (final d in [1116, 1188, 1277, 1356, 1422, 1491])
        _Comb((d * scale).round(), 0.7 + 0.25 * room, damp),
    ];
    final passes = [
      for (final d in [556, 441, 341, 225]) _AllPass((d * scale).round()),
    ];
    final wet = Float64List(length);
    for (var pass = loop ? 0 : 1; pass < 2; pass++) {
      for (var i = 0; i < length; i++) {
        final x = samples[i];
        var w = 0.0;
        for (final c in combs) {
          w += c.process(x);
        }
        for (final p in passes) {
          w = p.process(w);
        }
        if (pass == 1) wet[i] = w;
      }
    }
    // Scale the room to the dry sound's loudness, then mix it in.
    final ratio = _rms(samples) / math.max(1e-9, _rms(wet));
    for (var i = 0; i < length; i++) {
      samples[i] += mix * ratio * wet[i];
    }
  }

  /// Scales the loudest sample to [peak].
  void normalize(double peak) {
    var max = 0.0;
    for (final s in samples) {
      max = math.max(max, s.abs());
    }
    if (max == 0) return;
    for (var i = 0; i < length; i++) {
      samples[i] *= peak / max;
    }
  }

  /// Fades the last [seconds] to silence (no click at the end).
  void fadeOut(double seconds) {
    final n = math.min(length, (seconds * rate).round());
    for (var i = 0; i < n; i++) {
      samples[length - 1 - i] *= i / n;
    }
  }

  /// Writes a 16-bit mono PCM WAV file.
  void save(String path) {
    final data = ByteData(44 + length * 2);
    void str(int at, String s) {
      for (var i = 0; i < s.length; i++) {
        data.setUint8(at + i, s.codeUnitAt(i));
      }
    }

    str(0, 'RIFF');
    data.setUint32(4, 36 + length * 2, Endian.little);
    str(8, 'WAVE');
    str(12, 'fmt ');
    data.setUint32(16, 16, Endian.little);
    data.setUint16(20, 1, Endian.little); // PCM
    data.setUint16(22, 1, Endian.little); // mono
    data.setUint32(24, rate, Endian.little);
    data.setUint32(28, rate * 2, Endian.little);
    data.setUint16(32, 2, Endian.little);
    data.setUint16(34, 16, Endian.little);
    str(36, 'data');
    data.setUint32(40, length * 2, Endian.little);
    for (var i = 0; i < length; i++) {
      final v = (samples[i].clamp(-1.0, 1.0) * 32767).round();
      data.setInt16(44 + i * 2, v, Endian.little);
    }
    File(path).writeAsBytesSync(data.buffer.asUint8List());
    stdout.writeln('wrote $path (${(44 + length * 2) ~/ 1024} KB)');
  }
}

double _rms(Float64List s) {
  var sum = 0.0;
  for (final v in s) {
    sum += v * v;
  }
  return math.sqrt(sum / math.max(1, s.length));
}

class _Comb {
  _Comb(int size, this.feedback, this.damp) : buf = Float64List(size);
  final Float64List buf;
  final double feedback, damp;
  int i = 0;
  double store = 0;

  double process(double x) {
    final out = buf[i];
    store = out * (1 - damp) + store * damp;
    buf[i] = x + store * feedback;
    i = (i + 1) % buf.length;
    return out;
  }
}

class _AllPass {
  _AllPass(int size) : buf = Float64List(size);
  final Float64List buf;
  int i = 0;

  double process(double x) {
    final b = buf[i];
    buf[i] = x + b * 0.5;
    i = (i + 1) % buf.length;
    return b - x;
  }
}

/// A smooth start (2 ms) so no tone clicks in.
double _attack(double t, [double seconds = 0.002]) =>
    math.min(1.0, t / seconds);

/// A music-box or glass-bell tone: a few inharmonic partials; the high ones
/// die away first. [bright] scales the upper partials.
Float64List bell(
  int rate,
  double freq,
  double seconds, {
  double decay = 6,
  double bright = 1,
}) {
  const partials = [
    (ratio: 1.0, amp: 1.0, fade: 1.0),
    (ratio: 2.0, amp: 0.22, fade: 1.7),
    (ratio: 2.76, amp: 0.3, fade: 2.6),
    (ratio: 5.4, amp: 0.1, fade: 4.5),
  ];
  final out = Float64List((seconds * rate).round());
  for (final p in partials) {
    final f = freq * p.ratio;
    if (f > rate * 0.45) continue; // above what the file can hold
    final amp = p.ratio == 1 ? p.amp : p.amp * bright;
    for (var i = 0; i < out.length; i++) {
      final t = i / rate;
      out[i] += amp * math.exp(-decay * p.fade * t) * math.sin(_twoPi * f * t);
    }
  }
  for (var i = 0; i < out.length; i++) {
    out[i] *= _attack(i / rate) / 1.4;
  }
  return out;
}

/// An FM tone: a carrier at [freq] bent by a modulator at [ratio] × freq.
/// A high [index] that falls fast gives a woody knock or a bright pluck.
/// [glide] moves the pitch over time (multiplier at t seconds).
Float64List fm(
  int rate,
  double freq,
  double seconds, {
  double ratio = 1,
  double index = 1,
  double decay = 10,
  double indexDecay = 20,
  double Function(double t)? glide,
}) {
  final out = Float64List((seconds * rate).round());
  var pc = 0.0, pm = 0.0;
  for (var i = 0; i < out.length; i++) {
    final t = i / rate;
    final f = freq * (glide?.call(t) ?? 1);
    pc += _twoPi * f / rate;
    pm += _twoPi * f * ratio / rate;
    final mod = index * math.exp(-indexDecay * t) * math.sin(pm);
    out[i] = _attack(t) * math.exp(-decay * t) * math.sin(pc + mod);
  }
  return out;
}

/// A soft pad: two slightly detuned sines and a quiet octave, with a slow
/// swell and release. [seconds] includes the release.
Float64List pad(
  int rate,
  double freq,
  double seconds, {
  double attack = 0.4,
  double release = 0.6,
}) {
  final out = Float64List((seconds * rate).round());
  for (var i = 0; i < out.length; i++) {
    final t = i / rate;
    final env =
        math.min(1.0, t / attack) * math.min(1.0, (seconds - t) / release);
    out[i] =
        env *
        (math.sin(_twoPi * freq * 0.998 * t) +
            math.sin(_twoPi * freq * 1.002 * t) +
            0.25 * math.sin(_twoPi * freq * 2 * t)) /
        2.25;
  }
  return out;
}

/// A burst of noise through a band-pass around [freq]: a click, a tick, a
/// shimmer. Seeded, so every run writes the same file.
Float64List noise(
  int rate,
  double seconds, {
  double freq = 3000,
  double q = 2,
  double decay = 60,
  int seed = 1,
}) {
  final rng = Xorshift32(seed);
  final out = Float64List((seconds * rate).round());
  final f = 2 * math.sin(math.pi * math.min(freq, rate * 0.24) / rate);
  var low = 0.0, band = 0.0;
  for (var i = 0; i < out.length; i++) {
    final t = i / rate;
    final x = rng.nextU32() / 2147483648.0 - 1;
    final high = x - low - band / q;
    band += f * high;
    low += f * band;
    out[i] = _attack(t, 0.0005) * math.exp(-decay * t) * band;
  }
  return out;
}
