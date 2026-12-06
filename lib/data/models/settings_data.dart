/// Light or dark look: as the phone is set, or always one of them.
enum ThemeChoice {
  system,
  light,
  dark;

  static ThemeChoice parse(Object? name) => ThemeChoice.values.firstWhere(
    (t) => t.name == name,
    orElse: () => ThemeChoice.system,
  );
}

/// The player's settings. Saved locally as JSON.
class SettingsData {
  const SettingsData({
    this.music = true,
    this.sound = true,
    this.vibration = true,
    this.notifications = true,
    this.colorBlind = false,
    this.theme = ThemeChoice.system,
    this.autoFill = true,
  });

  factory SettingsData.fromJson(Map<String, Object?> json) => SettingsData(
    music: json['music'] != false,
    sound: json['sound'] != false,
    vibration: json['vibration'] != false,
    notifications: json['notifications'] != false,
    colorBlind: json['colorBlind'] == true,
    theme: ThemeChoice.parse(json['theme']),
    autoFill: json['autoFill'] != false,
  );

  final bool music;
  final bool sound;
  final bool vibration;

  /// Daily reminders (sent from Phase 6 on).
  final bool notifications;

  /// Colour-blind mode: a symbol on each bead colour (off by default).
  final bool colorBlind;

  /// Light or dark (follows the phone by default).
  final ThemeChoice theme;

  /// Stored beads drop into their empty cells by themselves (rule 8; on by
  /// default). Off, the player taps a colour in storage to place it.
  final bool autoFill;

  SettingsData copyWith({
    bool? music,
    bool? sound,
    bool? vibration,
    bool? notifications,
    bool? colorBlind,
    ThemeChoice? theme,
    bool? autoFill,
  }) => SettingsData(
    music: music ?? this.music,
    sound: sound ?? this.sound,
    vibration: vibration ?? this.vibration,
    notifications: notifications ?? this.notifications,
    colorBlind: colorBlind ?? this.colorBlind,
    theme: theme ?? this.theme,
    autoFill: autoFill ?? this.autoFill,
  );

  Map<String, Object?> toJson() => {
    'music': music,
    'sound': sound,
    'vibration': vibration,
    'notifications': notifications,
    'colorBlind': colorBlind,
    'theme': theme.name,
    'autoFill': autoFill,
  };
}
