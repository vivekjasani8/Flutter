import '../../core/economy.dart';

enum ToolType {
  magicBox('magicBox'),
  flyBack('flyBack'),
  magnet('magnet');

  const ToolType(this.key);

  /// Key in saves (and later in Firestore: `tools.magicBox`).
  final String key;
}

/// Coins and tools handed out together (check-in, chests, gifts, badges).
class Reward {
  const Reward(this.coins, [this.tools = const {}]);

  /// [count] of every tool.
  Reward.allTools(this.coins, int count)
    : tools = {for (final t in ToolType.values) t: count};

  final int coins;
  final Map<ToolType, int> tools;

  bool get isEmpty => coins == 0 && tools.values.every((n) => n == 0);
}

/// Everything the player owns and has done. Saved locally as JSON.
class PlayerData {
  const PlayerData({
    required this.coins,
    required this.tools,
    required this.stars,
    required this.tutorialDone,
    this.checkInDay = 0,
    this.checkInLast,
    this.dailyDone = const {},
    this.dailyChests = const {},
    this.badges = const {},
    this.chapterGifts = const {},
    this.updatedAt = 0,
    this.tasks = const TaskDay(),
    this.chestPoints = 0,
    this.chestsOpened = 0,
  });

  /// A new player: 500 coins and 3 of each tool (by default).
  factory PlayerData.newPlayer([GameConfig config = GameConfig.defaults]) =>
      PlayerData(
        coins: config.startingCoins,
        tools: {for (final t in ToolType.values) t: config.startingToolCount},
        stars: const {},
        tutorialDone: false,
      );

  /// Reads a save, filling anything missing with new-player values, so
  /// older saves keep working when fields are added.
  factory PlayerData.fromJson(Map<String, Object?> json) {
    final fresh = PlayerData.newPlayer();
    final tools = json['tools'];
    final stars = json['stars'];
    final checkIn = json['checkIn'];
    final chest = json['chest'];
    Map<String, List<int>> monthLists(Object? raw) => {
      if (raw is Map)
        for (final e in raw.entries)
          if (e.key is String && e.value is List)
            e.key as String: [
              for (final d in e.value as List)
                if (d is int) d,
            ]..sort(),
    };
    Set<T> setOf<T>(Object? raw) => {
      if (raw is List)
        for (final x in raw)
          if (x is T) x,
    };
    return PlayerData(
      coins: json['coins'] is int ? json['coins']! as int : fresh.coins,
      tools: {
        for (final t in ToolType.values)
          t: tools is Map && tools[t.key] is int
              ? tools[t.key] as int
              : fresh.tools[t]!,
      },
      stars: {
        if (stars is Map)
          for (final e in stars.entries)
            if (e.key is String && e.value is int)
              e.key as String: e.value as int,
      },
      tutorialDone: json['tutorialDone'] == true,
      checkInDay: checkIn is Map && checkIn['day'] is int
          ? checkIn['day'] as int
          : 0,
      checkInLast: checkIn is Map && checkIn['last'] is String
          ? checkIn['last'] as String
          : null,
      dailyDone: monthLists(json['daily']),
      dailyChests: monthLists(json['dailyChests']),
      badges: setOf<String>(json['badges']),
      chapterGifts: setOf<int>(json['chapterGifts']),
      updatedAt: json['updatedAt'] is int ? json['updatedAt']! as int : 0,
      tasks: json['tasks'] is Map
          ? TaskDay.fromJson(Map<String, Object?>.from(json['tasks']! as Map))
          : const TaskDay(),
      chestPoints: chest is Map && chest['points'] is int
          ? chest['points'] as int
          : 0,
      chestsOpened: chest is Map && chest['opened'] is int
          ? chest['opened'] as int
          : 0,
    );
  }

  final int coins;
  final Map<ToolType, int> tools;

  /// Best stars per level id. A level is done once it has an entry.
  final Map<String, int> stars;
  final bool tutorialDone;

  /// Daily check-in: the day (0..6) the streak is up to, and the date
  /// (yyyy-MM-dd) of the last claim.
  final int checkInDay;
  final String? checkInLast;

  /// Daily challenges done, per month (yyyy-MM → days of the month).
  final Map<String, List<int>> dailyDone;

  /// Daily-challenge chests claimed, per month (yyyy-MM → day counts).
  final Map<String, List<int>> dailyChests;

  /// Trophy badges whose reward has been claimed.
  final Set<String> badges;

  /// Chapters whose completion gift has been claimed.
  final Set<int> chapterGifts;

  /// Today's Daily Tasks progress (resets at local midnight).
  final TaskDay tasks;

  /// The level chest: new pictures towards the next one (it opens at
  /// chestGoal), and how many have been opened (which picks the reward).
  final int chestPoints;
  final int chestsOpened;

  /// When this save last changed (ms since epoch, device clock). Used to
  /// pick between a cloud save and the local one.
  final int updatedAt;

  bool isDone(String levelId) => (stars[levelId] ?? 0) > 0;
  int starsFor(String levelId) => stars[levelId] ?? 0;
  int get totalStars => stars.values.fold(0, (a, b) => a + b);
  int get levelsDone => stars.values.where((s) => s > 0).length;
  int get threeStarLevels => stars.values.where((s) => s >= 3).length;
  int get dailiesDone =>
      dailyDone.values.fold(0, (sum, days) => sum + days.length);

  /// Adds [reward]'s coins and tools.
  PlayerData withReward(Reward reward) => copyWith(
    coins: coins + reward.coins,
    tools: {
      for (final t in ToolType.values)
        t: (tools[t] ?? 0) + (reward.tools[t] ?? 0),
    },
  );

  PlayerData copyWith({
    int? coins,
    Map<ToolType, int>? tools,
    Map<String, int>? stars,
    bool? tutorialDone,
    int? checkInDay,
    String? checkInLast,
    Map<String, List<int>>? dailyDone,
    Map<String, List<int>>? dailyChests,
    Set<String>? badges,
    Set<int>? chapterGifts,
    int? updatedAt,
    TaskDay? tasks,
    int? chestPoints,
    int? chestsOpened,
  }) => PlayerData(
    coins: coins ?? this.coins,
    tools: tools ?? this.tools,
    stars: stars ?? this.stars,
    tutorialDone: tutorialDone ?? this.tutorialDone,
    checkInDay: checkInDay ?? this.checkInDay,
    checkInLast: checkInLast ?? this.checkInLast,
    dailyDone: dailyDone ?? this.dailyDone,
    dailyChests: dailyChests ?? this.dailyChests,
    badges: badges ?? this.badges,
    chapterGifts: chapterGifts ?? this.chapterGifts,
    updatedAt: updatedAt ?? this.updatedAt,
    tasks: tasks ?? this.tasks,
    chestPoints: chestPoints ?? this.chestPoints,
    chestsOpened: chestsOpened ?? this.chestsOpened,
  );

  Map<String, Object?> toJson() => {
    'v': 1,
    'coins': coins,
    'tools': {for (final e in tools.entries) e.key.key: e.value},
    'stars': stars,
    'tutorialDone': tutorialDone,
    'checkIn': {'day': checkInDay, 'last': checkInLast},
    'daily': dailyDone,
    'dailyChests': dailyChests,
    'badges': badges.toList()..sort(),
    'chapterGifts': chapterGifts.toList()..sort(),
    'updatedAt': updatedAt,
    'tasks': tasks.toJson(),
    'chest': {'points': chestPoints, 'opened': chestsOpened},
  };
}

/// One day of Daily Tasks progress. [day] is the date it belongs to
/// (yyyy-MM-dd); on a new day everything starts again from zero.
class TaskDay {
  const TaskDay({
    this.day,
    this.pictures = 0,
    this.daily = false,
    this.checkIn = false,
    this.shared = false,
    this.tools = const {},
    this.chests = const [],
  });

  factory TaskDay.fromJson(Map<String, Object?> j) => TaskDay(
    day: j['day'] as String?,
    pictures: j['pictures'] is int ? j['pictures']! as int : 0,
    daily: j['daily'] == true,
    checkIn: j['checkIn'] == true,
    shared: j['shared'] == true,
    tools: {
      if (j['tools'] is List)
        for (final t in j['tools']! as List)
          if (t is String) t,
    },
    chests: [
      if (j['chests'] is List)
        for (final c in j['chests']! as List)
          if (c is int) c,
    ],
  );

  final String? day;

  /// Pictures finished today (Journey levels, replays and daily puzzles).
  final int pictures;
  final bool daily;
  final bool checkIn;
  final bool shared;

  /// Tool keys used today.
  final Set<String> tools;

  /// Point chests opened today (30, 60, 100).
  final List<int> chests;

  /// This progress if it is for [today], otherwise a fresh day. If the
  /// clock went back to an earlier day, the progress is kept: tasks only
  /// start over on a later day, so moving the clock back and forth can't
  /// refill them.
  TaskDay on(String today) {
    final day = this.day;
    return day != null && today.compareTo(day) <= 0
        ? this
        : TaskDay(day: today);
  }

  TaskDay copyWith({
    int? pictures,
    bool? daily,
    bool? checkIn,
    bool? shared,
    Set<String>? tools,
    List<int>? chests,
  }) => TaskDay(
    day: day,
    pictures: pictures ?? this.pictures,
    daily: daily ?? this.daily,
    checkIn: checkIn ?? this.checkIn,
    shared: shared ?? this.shared,
    tools: tools ?? this.tools,
    chests: chests ?? this.chests,
  );

  Map<String, Object?> toJson() => {
    'day': day,
    'pictures': pictures,
    'daily': daily,
    'checkIn': checkIn,
    'shared': shared,
    'tools': tools.toList()..sort(),
    'chests': chests,
  };
}
