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
  });

  factory SettingsData.fromJson(Map<String, Object?> json) => SettingsData(
    music: json['music'] != false,
    sound: json['sound'] != false,
    vibration: json['vibration'] != false,
    notifications: json['notifications'] != false,
    colorBlind: json['colorBlind'] == true,
    theme: ThemeChoice.parse(json['theme']),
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

  SettingsData copyWith({
    bool? music,
    bool? sound,
    bool? vibration,
    bool? notifications,
    bool? colorBlind,
    ThemeChoice? theme,
  }) => SettingsData(
    music: music ?? this.music,
    sound: sound ?? this.sound,
    vibration: vibration ?? this.vibration,
    notifications: notifications ?? this.notifications,
    colorBlind: colorBlind ?? this.colorBlind,
    theme: theme ?? this.theme,
  );

  Map<String, Object?> toJson() => {
    'music': music,
    'sound': sound,
    'vibration': vibration,
    'notifications': notifications,
    'colorBlind': colorBlind,
    'theme': theme.name,
  };
}
