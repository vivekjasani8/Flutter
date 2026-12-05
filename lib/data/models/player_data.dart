import '../../core/economy.dart';

enum ToolType {
  magicBox('magicBox'),
  flyBack('flyBack'),
  magnet('magnet');

  const ToolType(this.key);

  /// Key in saves (and later in Firestore: `tools.magicBox`).
  final String key;
}

/// Everything the player owns and has done. Saved locally as JSON.
class PlayerData {
  const PlayerData({
    required this.coins,
    required this.tools,
    required this.stars,
    required this.tutorialDone,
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
    );
  }

  final int coins;
  final Map<ToolType, int> tools;

  /// Best stars per level id. A level is done once it has an entry.
  final Map<String, int> stars;
  final bool tutorialDone;

  bool isDone(String levelId) => (stars[levelId] ?? 0) > 0;
  int starsFor(String levelId) => stars[levelId] ?? 0;
  int get totalStars => stars.values.fold(0, (a, b) => a + b);

  PlayerData copyWith({
    int? coins,
    Map<ToolType, int>? tools,
    Map<String, int>? stars,
    bool? tutorialDone,
  }) => PlayerData(
    coins: coins ?? this.coins,
    tools: tools ?? this.tools,
    stars: stars ?? this.stars,
    tutorialDone: tutorialDone ?? this.tutorialDone,
  );

  Map<String, Object?> toJson() => {
    'v': 1,
    'coins': coins,
    'tools': {for (final e in tools.entries) e.key.key: e.value},
    'stars': stars,
    'tutorialDone': tutorialDone,
  };
}
