import 'package:bead_bloom/engine/engine.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  group('Xorshift32', () {
    test('matches the reference xorshift32 (13, 17, 5) sequence', () {
      final rng = Xorshift32.fromState(1);
      expect(rng.nextU32(), 270369);
      expect(rng.nextU32(), 67634689);
    });

    test('same seed gives the same sequence; state round-trips', () {
      final a = Xorshift32(1832), b = Xorshift32(1832);
      final seqA = [for (var i = 0; i < 100; i++) a.nextU32()];
      expect([for (var i = 0; i < 100; i++) b.nextU32()], seqA);
      final restored = Xorshift32.fromState(a.state);
      expect(restored.nextU32(), a.nextU32());
    });

    test('nearby seeds give different sequences', () {
      expect(Xorshift32(1).nextU32(), isNot(Xorshift32(2).nextU32()));
    });

    test('nextInt stays in range and hits every value', () {
      final rng = Xorshift32(7);
      final seen = <int>{};
      for (var i = 0; i < 1000; i++) {
        final v = rng.nextInt(6);
        expect(v, inInclusiveRange(0, 5));
        seen.add(v);
      }
      expect(seen.length, 6);
    });
  });

  test('fnv1a32 matches known values', () {
    expect(fnv1a32(''), 0x811C9DC5);
    expect(fnv1a32('a'), 0xE40C292C);
    expect(fnv1a32('foobar'), 0xBF9CF968);
  });

  group('LevelDef', () {
    Map<String, Object?> json() => {
      'id': 't',
      'name': 'Test',
      'chapter': 1,
      'w': 3,
      'h': 2,
      'palette': ['R', 'B'],
      'rows': ['RB.', 'BRR'],
      'seed': 5,
    };

    test('parses, gives targets and round-trips', () {
      final def = LevelDef.fromJson(json());
      expect(def.targets(), [k('R'), k('B'), -1, k('B'), k('R'), k('R')]);
      expect(def.cellCount, 5);
      expect(def.difficulty.traySize, 30);
      expect(LevelDef.fromJson(def.toJson()).toJson(), def.toJson());
    });

    test('rejects bad files', () {
      expect(
        () => LevelDef.fromJson({
          ...json(),
          'rows': ['RB.', 'BR'],
        }),
        throwsFormatException,
      );
      expect(
        () => LevelDef.fromJson({
          ...json(),
          'rows': ['RG.', 'BRR'],
        }),
        throwsFormatException,
      );
      expect(
        () => LevelDef.fromJson({
          ...json(),
          'palette': ['R', 'Q'],
        }),
        throwsFormatException,
      );
      expect(
        () => LevelDef.fromJson({...json(), 'seed': 'x'}),
        throwsFormatException,
      );
    });
  });

  group('Storage', () {
    test('keeps colour blocks; new beads join their block', () {
      final colors = [k('B'), k('Y'), k('B'), k('Y'), k('R')];
      final s = Storage(colors, capacity: 10)
        ..add(0) // B
        ..add(1) // Y
        ..add(2) // B joins the B block
        ..add(4) // R starts a new block
        ..add(3); // Y joins the Y block
      expect(s.beads, [0, 2, 1, 3, 4]);
      expect(s.isSortedInBlocks, isTrue);
      expect(s.take(k('Y')), 3);
      expect(s.countOf(k('B')), 2);
      expect(s.take(k('G')), isNull);
    });

    test('refuses beads when full; grows once asked', () {
      final s = Storage([0, 0], capacity: 1)..add(0);
      expect(() => s.add(1), throwsStateError);
      s.grow(1);
      s.add(1);
      expect(s.length, 2);
    });
  });

  test('stars and par', () {
    expect(parFromBotTaps(10), 11);
    expect(parFromBotTaps(19), 21);
    expect(starsFor(taps: 11, par: 11, toolsUsed: 0), 3);
    expect(starsFor(taps: 11, par: 11, toolsUsed: 1), 2);
    expect(starsFor(taps: 16, par: 11, toolsUsed: 0), 2);
    expect(starsFor(taps: 17, par: 11, toolsUsed: 0), 1);
  });
}
