/// Par: the greedy bot's taps plus 10%, rounded up.
int parFromBotTaps(int botTaps) => (botTaps * 11 + 9) ~/ 10;

/// Stars for a finished level. A "tap" is one placement (on the board or
/// into storage); lifting, switching and cancelling don't count.
///
/// 3 stars: at most par and no tools. 2 stars: at most 1.5x par.
/// 1 star: finished.
int starsFor({required int taps, required int par, required int toolsUsed}) {
  if (taps <= par && toolsUsed == 0) return 3;
  if (taps * 2 <= par * 3) return 2;
  return 1;
}
