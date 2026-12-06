import 'dart:math' as math;

import '../../data/models/player_data.dart';
import '../../engine/engine.dart';

/// Dates are local calendar days, keyed `yyyy-MM-dd` (months `yyyy-MM`).
/// Phase 6 checks them against the server date so changing the phone's
/// clock doesn't unlock future days.
String dayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${_two(d.month)}-${_two(d.day)}';
String monthKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${_two(d.month)}';
String _two(int n) => n.toString().padLeft(2, '0');

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// Whether day key [a] comes before day key [b] ("yyyy-MM-dd" sorts by
/// date).
bool isBefore(String a, String b) => a.compareTo(b) < 0;

/// ISO 8601 week id of [time] in UTC, e.g. "2026-W49": the weekly
/// leaderboard's id. Matches weekId() in functions/src/logic.ts.
String isoWeekId(DateTime time) {
  final t = time.toUtc();
  final d = DateTime.utc(t.year, t.month, t.day);
  final thursday = d.add(Duration(days: 4 - d.weekday)); // Monday = 1
  final yearStart = DateTime.utc(thursday.year);
  final week = ((thursday.difference(yearStart).inDays + 1) / 7).ceil();
  return '${thursday.year}-W${week.toString().padLeft(2, '0')}';
}

/// Weekly prize for a 1-based rank (matches the server's weeklyPrize).
int weeklyPrize(int rank) => switch (rank) {
  1 => 2000,
  2 => 1500,
  3 => 1200,
  <= 5 => 900,
  <= 10 => 600,
  <= 50 => 200,
  _ => 0,
};
int daysInMonth(int year, int month) => DateTime(year, month + 1, 0).day;

// ------------------------------------------------------------- check-in

/// The 7-day check-in rewards (docs/PLAN.md → Daily check-in).
final checkInRewards = <Reward>[
  const Reward(100),
  const Reward(150),
  const Reward(100, {ToolType.magicBox: 1}),
  const Reward(100, {ToolType.flyBack: 1}),
  const Reward(100, {ToolType.magnet: 1}),
  const Reward(250),
  Reward.allTools(200, 1),
];

/// Where the player is on the 7-day track today.
class CheckInStatus {
  const CheckInStatus({required this.day, required this.claimedToday});

  /// Today's day on the track (0..6): the one to claim, or just claimed.
  final int day;
  final bool claimedToday;

  bool get canClaim => !claimedToday;

  /// Days of this week's track already claimed (shown with a tick).
  int get claimedDays => claimedToday ? day + 1 : day;

  Reward get reward => checkInRewards[day];
}

/// Decided Dec 5, 2026: missing a day restarts the track at day 1.
/// After day 7 the track starts again at day 1.
CheckInStatus checkInStatus(PlayerData p, DateTime now) {
  final today = dayKey(now);
  final yesterday = dayKey(DateTime(now.year, now.month, now.day - 1));
  final last = p.checkInLast;
  // The clock went back (changed by hand, or a flight west): today's
  // reward waits until the clock passes the last claimed day again, so
  // moving the clock back and forth pays nothing extra.
  if (last == today || (last != null && isBefore(today, last))) {
    // checkInDay is the next day to claim; today's was the one before it.
    return CheckInStatus(day: (p.checkInDay + 6) % 7, claimedToday: true);
  }
  final continuing = p.checkInLast == yesterday;
  return CheckInStatus(
    day: continuing ? p.checkInDay % 7 : 0,
    claimedToday: false,
  );
}

// -------------------------------------------------------- daily challenge

/// The daily puzzle's seed: the same for every player on the same day.
int dailySeed(DateTime day) => fnv1a32('daily-${dayKey(day)}');

/// The daily puzzle for [day]: art picked from [pool] by the seed, and
/// scrambled with the same seed. Par comes from the greedy bot.
LevelDef dailyLevel(DateTime day, List<LevelDef> pool) {
  final seed = dailySeed(day);
  final art = pool[seed % pool.length];
  final level = LevelDef(
    id: 'daily-${dayKey(day)}',
    name: art.name,
    chapter: 0,
    width: art.width,
    height: art.height,
    palette: art.palette,
    rows: art.rows,
    seed: seed,
    difficulty: art.difficulty.copyWith(parTaps: 0),
  );
  final bot = solveWithBot(Puzzle.fromLevel(level));
  return level.copyWith(
    difficulty: level.difficulty.copyWith(parTaps: parFromBotTaps(bot.taps)),
  );
}

/// Chests for playing on 7, 15, and every day of the month.
List<int> dailyChestDays(int year, int month) => [
  7,
  15,
  daysInMonth(year, month),
];

Reward dailyChestReward(int index) => switch (index) {
  0 => const Reward(300, {ToolType.magicBox: 1}),
  1 => Reward.allTools(500, 1),
  _ => Reward.allTools(1000, 2),
};

const int dailyReward = 100;

/// The daily challenge's state for one day.
enum DailyDay { done, playable, missedButPlayable, future }

DailyDay dailyDayState(PlayerData p, DateTime day, DateTime now) {
  final d = dateOnly(day), today = dateOnly(now);
  if ((p.dailyDone[monthKey(d)] ?? const []).contains(d.day)) {
    return DailyDay.done;
  }
  if (d.isAfter(today)) return DailyDay.future;
  return d == today ? DailyDay.playable : DailyDay.missedButPlayable;
}

/// Days of [now]'s month that can still be played (today and earlier).
bool canPlayDaily(DateTime day, DateTime now) {
  final d = dateOnly(day), today = dateOnly(now);
  return !d.isAfter(today) && d.year == today.year && d.month == today.month;
}

/// Chests of [month] ready to open.
List<int> claimableDailyChests(PlayerData p, int year, int month) {
  final key = '${year.toString().padLeft(4, '0')}-${_two(month)}';
  final played = (p.dailyDone[key] ?? const []).length;
  final claimed = p.dailyChests[key] ?? const [];
  return [
    for (final need in dailyChestDays(year, month))
      if (played >= need && !claimed.contains(need)) need,
  ];
}

// ------------------------------------------------------------- chapters

const int levelsPerChapter = 10;

/// A chapter's levels (indexes into the level list) and progress.
class Chapter {
  const Chapter(this.number, this.first, this.levels);

  final int number;

  String get name => chapterName(number);

  /// Index of the chapter's first level in the level list.
  final int first;
  final List<LevelDef> levels;

  int done(PlayerData p) => levels.where((l) => p.isDone(l.id)).length;
  bool isComplete(PlayerData p) => done(p) == levels.length;
  bool giftClaimable(PlayerData p) =>
      isComplete(p) && !p.chapterGifts.contains(number);
}

/// Levels grouped by their chapter number, in play order.
/// Chapter themes, in play order (docs/PLAN.md → Phase 7). A chapter
/// without a name here is shown as "Chapter N".
const chapterNames = [
  'First Blooms',
  'Fruit Garden',
  'Seaside',
  'Forest Friends',
  'Sweet Bakery',
  'Winter Village',
  'City Trip',
  'Night Sky',
];

String chapterName(int number) => number >= 1 && number <= chapterNames.length
    ? chapterNames[number - 1]
    : 'Chapter $number';

List<Chapter> chaptersOf(List<LevelDef> levels) {
  final out = <Chapter>[];
  for (var i = 0; i < levels.length; i++) {
    final c = levels[i].chapter;
    if (out.isEmpty || out.last.number != c) {
      out.add(Chapter(c, i, []));
    }
    out.last.levels.add(levels[i]);
  }
  return out;
}

/// Gift for finishing a chapter: 2 of each tool and 200 coins.
final chapterGift = Reward.allTools(200, 2);

// ------------------------------------------------------------- trophies

/// A trophy badge with a target. Progress counts something the player has
/// done. (Called Trophy, not Badge, to stay clear of Flutter's Badge.)
class Trophy {
  const Trophy({
    required this.id,
    required this.title,
    required this.description,
    required this.coins,
    required this.progress,
    required this.target,
  });

  final String id;
  final String title;
  final String description;
  final int coins;
  final int Function(PlayerData p, List<Chapter> chapters) progress;
  final int Function(List<Chapter> chapters) target;

  bool reached(PlayerData p, List<Chapter> c) => progress(p, c) >= target(c);
  bool claimable(PlayerData p, List<Chapter> c) =>
      reached(p, c) && !p.badges.contains(id);
}

final trophies = <Trophy>[
  Trophy(
    id: 'firstPuzzle',
    title: 'First Puzzle',
    description: 'Finish your first picture.',
    coins: 50,
    progress: (p, _) => p.levelsDone,
    target: (_) => 1,
  ),
  Trophy(
    id: 'beadFan',
    title: 'Bead Fan',
    description: 'Finish 10 pictures.',
    coins: 100,
    progress: (p, _) => p.levelsDone,
    target: (_) => 10,
  ),
  Trophy(
    id: 'beadExpert',
    title: 'Bead Expert',
    description: 'Finish 50 pictures.',
    coins: 300,
    progress: (p, _) => p.levelsDone,
    target: (_) => 50,
  ),
  Trophy(
    id: 'artisan',
    title: 'Artisan',
    description: 'Get 3 stars on 25 pictures.',
    coins: 300,
    progress: (p, _) => p.threeStarLevels,
    target: (_) => 25,
  ),
  Trophy(
    id: 'beadAce',
    title: 'Bead Ace',
    description: 'Play 30 daily challenges.',
    coins: 500,
    progress: (p, _) => p.dailiesDone,
    target: (_) => 30,
  ),
  Trophy(
    id: 'beadMaster',
    title: 'Bead Master',
    description: 'Finish every chapter.',
    coins: 1000,
    progress: (p, c) => c.where((ch) => ch.isComplete(p)).length,
    target: (c) => c.length,
  ),
];

// ------------------------------------------------------------ daily tasks

/// A Daily Task (docs/PLAN.md → Daily tasks). Points count as soon as a
/// task is done; chests at 30, 60 and 100 points are opened by the player.
class DailyTask {
  const DailyTask({
    required this.id,
    required this.title,
    required this.points,
    required this.target,
    required this.progress,
  });

  final String id;
  final String title;
  final int points;
  final int target;
  final int Function(TaskDay t) progress;

  bool done(TaskDay t) => progress(t) >= target;
}

final dailyTasks = <DailyTask>[
  DailyTask(
    id: 'finish1',
    title: 'Finish 1 picture',
    points: 10,
    target: 1,
    progress: (t) => t.pictures,
  ),
  DailyTask(
    id: 'finish5',
    title: 'Finish 5 pictures',
    points: 50,
    target: 5,
    progress: (t) => t.pictures,
  ),
  DailyTask(
    id: 'daily',
    title: 'Play today\u2019s daily challenge',
    points: 20,
    target: 1,
    progress: (t) => t.daily ? 1 : 0,
  ),
  DailyTask(
    id: 'checkIn',
    title: 'Check in',
    points: 10,
    target: 1,
    progress: (t) => t.checkIn ? 1 : 0,
  ),
  DailyTask(
    id: 'share',
    title: 'Share a picture',
    points: 10,
    target: 1,
    progress: (t) => t.shared ? 1 : 0,
  ),
  DailyTask(
    id: 'tools',
    title: 'Use each tool once',
    points: 10,
    target: 3,
    progress: (t) => t.tools.length,
  ),
];

int taskPoints(TaskDay t) => dailyTasks
    .where((task) => task.done(t))
    .fold(0, (s, task) => s + task.points);

const taskChestPoints = [30, 60, 100];

Reward taskChestReward(int points) => switch (points) {
  30 => const Reward(100),
  60 => const Reward(200, {ToolType.magnet: 1}),
  _ => Reward.allTools(300, 1),
};

/// Chests ready to open today.
List<int> claimableTaskChests(TaskDay t) => [
  for (final p in taskChestPoints)
    if (taskPoints(t) >= p && !t.chests.contains(p)) p,
];

// -------------------------------------------------------- fun and streaks

/// Brain levels: one per chapter from chapter 2 (the 7th picture: Journey
/// index 16, 26, ...). They have a tap limit ([brainTapLimit]).
bool isBrainLevel(int index) =>
    index >= levelsPerChapter && index % levelsPerChapter == 6;

/// A brain level's tap limit: par plus 40%, rounded up. Tools and placing
/// stored beads by hand don't count, and undo gives the tap back.
int brainTapLimit(int par) => (par * 14 + 9) ~/ 10;

/// A placement streak this long gets a callout over the board.
const comboMilestones = [3, 5, 8, 12, 16, 20, 25, 30];

/// The callout for reaching [combo] (a milestone), or null.
String? comboWord(int combo) {
  if (!comboMilestones.contains(combo)) return null;
  return switch (combo) {
    3 => 'Nice!',
    5 => 'Great!',
    8 => 'Amazing!',
    12 => 'Incredible!',
    _ => 'Unstoppable!',
  };
}

/// Bonus coins on a first clear for the longest placement streak: none
/// below 5, then 3 a step, at most 30 (a streak of 13).
int comboBonus(int bestCombo) =>
    bestCombo < 5 ? 0 : math.min(30, (bestCombo - 3) * 3);

/// New pictures (first clears, Journey or daily) that fill the level chest.
const chestGoal = 3;

/// The reward in level chest number [opened] (0-based): 60–150 coins, and
/// one time in three a tool too. Seeded, so it's the same on every phone.
Reward levelChestReward(int opened) {
  final rng = Xorshift32(fnv1a32('level-chest-$opened'));
  final coins = 60 + 10 * rng.nextInt(10);
  if (rng.nextInt(3) != 0) return Reward(coins);
  final tool = ToolType.values[rng.nextInt(ToolType.values.length)];
  return Reward(coins, {tool: 1});
}
