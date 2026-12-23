class AppSettings {
  const AppSettings({
    this.dailyGoal = 30,
    this.dailyMinutes = 60,
    this.planDays = 14,
    this.reminderHour = 19,
    this.reminderMinute = 0,
    this.notificationsEnabled = false,
    this.themeMode = 'system',
  });

  final int dailyGoal;
  final int dailyMinutes;
  final int planDays;
  final int reminderHour;
  final int reminderMinute;
  final bool notificationsEnabled;

  /// `system`, `light` ou `dark`.
  final String themeMode;

  AppSettings copyWith({
    int? dailyGoal,
    int? dailyMinutes,
    int? planDays,
    int? reminderHour,
    int? reminderMinute,
    bool? notificationsEnabled,
    String? themeMode,
  }) {
    return AppSettings(
      dailyGoal: dailyGoal ?? this.dailyGoal,
      dailyMinutes: dailyMinutes ?? this.dailyMinutes,
      planDays: planDays ?? this.planDays,
      reminderHour: reminderHour ?? this.reminderHour,
      reminderMinute: reminderMinute ?? this.reminderMinute,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
      themeMode: themeMode ?? this.themeMode,
    );
  }
}
