// Sound effects reuse a few loaded voices: playing never makes anything
// new (making a player per sound slowed the game on Android, move by move).

import 'package:bead_bloom/core/feedback.dart';
import 'package:bead_bloom/data/models/settings_data.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeVoice implements Voice {
  _FakeVoice(this.file);

  final String file;
  int plays = 0;

  @override
  Future<void> restart() async => plays++;
}

void main() {
  late SoundBank bank;
  late List<_FakeVoice> made;
  var settings = const SettingsData();
  var clock = 0;

  setUp(() async {
    bank = SoundBank();
    made = [];
    settings = const SettingsData();
    clock = 0;
    for (final file in AppFeedback.files) {
      await bank.add(file, AppFeedback.copiesOf(file), () async {
        final v = _FakeVoice(file);
        made.add(v);
        return v;
      });
    }
  });

  AppFeedback feedback() =>
      AppFeedback(() => settings, sounds: bank, now: () => clock);

  List<int> playsOf(String file) => [
    for (final v in made)
      if (v.file == file) v.plays,
  ];

  test('a long level makes no new voices; landings take turns', () async {
    final f = feedback();
    final voices = bank.voiceCount;
    for (var i = 0; i < 600; i++) {
      f.play(Sfx.land);
      f.play(Sfx.plink, step: i % 12);
      f.play(Sfx.lift);
      clock += 50;
    }
    await Future<void>.delayed(Duration.zero);
    expect(bank.voiceCount, voices);
    expect(made, hasLength(voices));
    // 600 landings shared by 3 voices.
    expect(playsOf('land.wav'), [200, 200, 200]);
    // Steps past the top note repeat it.
    expect(playsOf('plink_7.wav').fold(0, (a, b) => a + b), 250);
    expect(playsOf('plink_0.wav'), [50]);
  });

  test('beads landing together tick once per 40 ms', () async {
    final f = feedback();
    for (var i = 0; i < 30; i++) {
      f.play(Sfx.land); // a whole group in the same moment
    }
    clock += 39;
    f.play(Sfx.land);
    clock += 1;
    f.play(Sfx.land);
    await Future<void>.delayed(Duration.zero);
    expect(playsOf('land.wav').fold(0, (a, b) => a + b), 2);
  });

  test('the Sound setting silences everything, even mid-level', () async {
    final f = feedback();
    settings = const SettingsData(sound: false);
    f.play(Sfx.win);
    settings = const SettingsData();
    clock += 100;
    f.play(Sfx.button);
    await Future<void>.delayed(Duration.zero);
    expect(playsOf('win.wav'), [0]);
    expect(playsOf('button.wav'), [1]);
  });

  test('a sound that failed to load is skipped', () async {
    final f = AppFeedback(
      () => settings,
      sounds: SoundBank(),
      now: () => clock,
    );
    expect(() => f.play(Sfx.land), returnsNormally);
  });
}
