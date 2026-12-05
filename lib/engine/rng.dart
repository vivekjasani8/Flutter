import 'dart:convert';

/// Deterministic 32-bit xorshift random number generator.
///
/// The whole game uses this one generator, so the same seed gives the same
/// board on Android and iOS. Daily challenges and leaderboards rely on that.
/// All arithmetic is masked to 32 bits.
class Xorshift32 {
  /// Creates a generator from any integer seed. The seed is mixed first, so
  /// nearby seeds (1, 2, 3...) still give unrelated sequences.
  Xorshift32(int seed) : _state = _mix(seed);

  /// Restores a generator from a saved [state] (see [state]).
  Xorshift32.fromState(int state) : _state = state & _mask {
    if (_state == 0) {
      throw ArgumentError.value(state, 'state', 'must be non-zero');
    }
  }

  static const int _mask = 0xFFFFFFFF;
  static const int _range = 0x100000000;

  int _state;

  /// The current internal state, for saving and restoring a game.
  int get state => _state;

  /// The murmur3 32-bit finaliser: a bijection, so only 0 maps to 0.
  static int _mix(int seed) {
    var h = seed & _mask;
    h ^= h >> 16;
    h = (h * 0x85EBCA6B) & _mask;
    h ^= h >> 13;
    h = (h * 0xC2B2AE35) & _mask;
    h ^= h >> 16;
    return h == 0 ? 0x6D2B79F5 : h;
  }

  /// The next value in `[0, 2^32)`.
  int nextU32() {
    var x = _state;
    x ^= (x << 13) & _mask;
    x ^= x >> 17;
    x ^= (x << 5) & _mask;
    _state = x & _mask;
    return _state;
  }

  /// A uniform integer in `[0, max)`, without modulo bias.
  int nextInt(int max) {
    if (max <= 0) {
      throw RangeError.value(max, 'max', 'must be positive');
    }
    final limit = _range - (_range % max);
    while (true) {
      final v = nextU32();
      if (v < limit) return v % max;
    }
  }

  /// A uniform integer in `[min, maxInclusive]`.
  int nextIntRange(int min, int maxInclusive) =>
      min + nextInt(maxInclusive - min + 1);

  /// A fair coin flip (uses the high bit, the strongest one in xorshift).
  bool nextBool() => (nextU32() >> 31) == 1;

  /// Shuffles [list] in place (Fisher–Yates).
  void shuffle<T>(List<T> list) {
    for (var i = list.length - 1; i > 0; i--) {
      final j = nextInt(i + 1);
      final tmp = list[i];
      list[i] = list[j];
      list[j] = tmp;
    }
  }
}

/// 32-bit FNV-1a hash of [text] (UTF-8). Used for daily-challenge seeds:
/// `fnv1a32('daily-2026-12-05')`.
int fnv1a32(String text) {
  var h = 0x811C9DC5;
  for (final b in utf8.encode(text)) {
    h ^= b;
    h = (h * 0x01000193) & 0xFFFFFFFF;
  }
  return h;
}
