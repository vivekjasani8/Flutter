/// The player's settings. Saved locally as JSON.
class SettingsData {
  const SettingsData({
    this.music = true,
    this.sound = true,
    this.vibration = true,
    this.notifications = true,
    this.colorBlind = false,
  });

  factory SettingsData.fromJson(Map<String, Object?> json) => SettingsData(
    music: json['music'] != false,
    sound: json['sound'] != false,
    vibration: json['vibration'] != false,
    notifications: json['notifications'] != false,
    colorBlind: json['colorBlind'] == true,
  );

  final bool music;
  final bool sound;
  final bool vibration;

  /// Daily reminders (sent from Phase 6 on).
  final bool notifications;

  /// Colour-blind mode: a symbol on each bead colour (off by default).
  final bool colorBlind;

  SettingsData copyWith({
    bool? music,
    bool? sound,
    bool? vibration,
    bool? notifications,
    bool? colorBlind,
  }) => SettingsData(
    music: music ?? this.music,
    sound: sound ?? this.sound,
    vibration: vibration ?? this.vibration,
    notifications: notifications ?? this.notifications,
    colorBlind: colorBlind ?? this.colorBlind,
  );

  Map<String, Object?> toJson() => {
    'music': music,
    'sound': sound,
    'vibration': vibration,
    'notifications': notifications,
    'colorBlind': colorBlind,
  };
}
