/// The player's settings. Saved locally as JSON.
class SettingsData {
  const SettingsData({
    this.music = true,
    this.sound = true,
    this.vibration = true,
    this.notifications = true,
  });

  factory SettingsData.fromJson(Map<String, Object?> json) => SettingsData(
    music: json['music'] != false,
    sound: json['sound'] != false,
    vibration: json['vibration'] != false,
    notifications: json['notifications'] != false,
  );

  final bool music;
  final bool sound;
  final bool vibration;

  /// Daily reminders (sent from Phase 6 on).
  final bool notifications;

  SettingsData copyWith({
    bool? music,
    bool? sound,
    bool? vibration,
    bool? notifications,
  }) => SettingsData(
    music: music ?? this.music,
    sound: sound ?? this.sound,
    vibration: vibration ?? this.vibration,
    notifications: notifications ?? this.notifications,
  );

  Map<String, Object?> toJson() => {
    'music': music,
    'sound': sound,
    'vibration': vibration,
    'notifications': notifications,
  };
}
