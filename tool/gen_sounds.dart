// Generates the placeholder sound effects in assets/audio/ (original, made
// from simple tones). Phase 7 replaces them with final sounds.
//
//   dart run tool/gen_sounds.dart

import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

const _rate = 22050;

void main() {
  final dir = Directory('assets/audio')..createSync(recursive: true);
  void save(String name, List<double> samples) {
    File('${dir.path}/$name.wav').writeAsBytesSync(_wav(samples));
    stdout.writeln('wrote $name.wav (${samples.length * 2 + 44} bytes)');
  }

  // Lift: a quick upward blip.
  save('lift', _tone(0.08, (t) => 520 + 420 * t / 0.08, decay: 30));
  // Land: a soft tick.
  save('land', _tone(0.04, (t) => 1100, decay: 90, volume: 0.35));
  // Settle chain: bell-like plinks rising up a major scale.
  const scale = [784.0, 880.0, 988.0, 1047.0, 1175.0, 1319.0, 1397.0, 1568.0];
  for (var i = 0; i < scale.length; i++) {
    save('plink_$i', _bell(scale[i], 0.22));
  }
  // Tool: a quick sparkle.
  save(
    'tool',
    _mix([
      for (final (i, f) in [1047.0, 1319.0, 1568.0, 2093.0].indexed)
        _delay(_bell(f, 0.18, volume: 0.35), 0.05 * i),
    ]),
  );
  // Win: a rising arpeggio.
  save(
    'win',
    _mix([
      for (final (i, f) in [523.0, 659.0, 784.0, 1047.0].indexed)
        _delay(_bell(f, 0.45, volume: 0.45), 0.12 * i),
    ]),
  );
  // Storage full: a soft low bonk.
  save('full', _tone(0.16, (t) => 240 - 80 * t / 0.16, decay: 16, volume: 0.5));
  // Button: a light click.
  save('button', _tone(0.03, (t) => 800, decay: 120, volume: 0.3));
}

List<double> _tone(
  double seconds,
  double Function(double t) freq, {
  double decay = 20,
  double volume = 0.5,
}) {
  final n = (seconds * _rate).round();
  final out = List<double>.filled(n, 0);
  var phase = 0.0;
  for (var i = 0; i < n; i++) {
    final t = i / _rate;
    phase += 2 * math.pi * freq(t) / _rate;
    final attack = math.min(1.0, t / 0.004);
    out[i] = volume * attack * math.exp(-decay * t) * math.sin(phase);
  }
  return out;
}

List<double> _bell(double f, double seconds, {double volume = 0.5}) {
  final n = (seconds * _rate).round();
  return [
    for (var i = 0; i < n; i++)
      () {
        final t = i / _rate;
        final env = math.min(1.0, t / 0.003) * math.exp(-14 * t);
        return volume *
            env *
            (math.sin(2 * math.pi * f * t) +
                0.3 * math.sin(2 * math.pi * 2 * f * t) +
                0.1 * math.sin(2 * math.pi * 3 * f * t)) /
            1.4;
      }(),
  ];
}

List<double> _delay(List<double> s, double seconds) => [
  ...List<double>.filled((seconds * _rate).round(), 0),
  ...s,
];

List<double> _mix(List<List<double>> parts) {
  final n = parts.map((p) => p.length).reduce(math.max);
  final out = List<double>.filled(n, 0);
  for (final p in parts) {
    for (var i = 0; i < p.length; i++) {
      out[i] += p[i];
    }
  }
  return out;
}

/// 16-bit mono PCM WAV.
Uint8List _wav(List<double> samples) {
  final data = ByteData(44 + samples.length * 2);
  void str(int at, String s) {
    for (var i = 0; i < s.length; i++) {
      data.setUint8(at + i, s.codeUnitAt(i));
    }
  }

  str(0, 'RIFF');
  data.setUint32(4, 36 + samples.length * 2, Endian.little);
  str(8, 'WAVE');
  str(12, 'fmt ');
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, 1, Endian.little); // PCM
  data.setUint16(22, 1, Endian.little); // mono
  data.setUint32(24, _rate, Endian.little);
  data.setUint32(28, _rate * 2, Endian.little);
  data.setUint16(32, 2, Endian.little);
  data.setUint16(34, 16, Endian.little);
  str(36, 'data');
  data.setUint32(40, samples.length * 2, Endian.little);
  for (var i = 0; i < samples.length; i++) {
    final v = (samples[i].clamp(-1.0, 1.0) * 32767).round();
    data.setInt16(44 + i * 2, v, Endian.little);
  }
  return data.buffer.asUint8List();
}
