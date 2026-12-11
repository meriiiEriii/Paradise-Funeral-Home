/// One overdue reminder day-mark: a reminder fires when an account is this
/// many days past due and the mark is active.
class OverdueReminderDay {
  final int day;
  final bool active;

  /// The three shipped marks can be edited or switched off, but never
  /// removed; custom marks can be removed again.
  final bool builtIn;

  const OverdueReminderDay({
    required this.day,
    this.active = true,
    this.builtIn = false,
  });

  OverdueReminderDay copyWith({int? day, bool? active}) => OverdueReminderDay(
    day: day ?? this.day,
    active: active ?? this.active,
    builtIn: builtIn,
  );

  Map<String, dynamic> toJson() => {
    'day': day,
    'active': active,
    if (builtIn) 'builtIn': true,
  };

  factory OverdueReminderDay.fromJson(Map<String, dynamic> json) {
    return OverdueReminderDay(
      day: (json['day'] as num?)?.toInt() ?? 0,
      active: json['active'] as bool? ?? true,
      builtIn: json['builtIn'] as bool? ?? false,
    );
  }
}

/// The admin's overdue reminder schedule: which day-marks are active. The
/// defaults can be edited or switched off, but never removed; custom marks
/// can be removed again.
class OverdueReminderConfig {
  final List<OverdueReminderDay> days;

  /// The shipped schedule: reminders 4, 6, and 9 days after the due date.
  static const OverdueReminderConfig defaults = OverdueReminderConfig(
    days: [
      OverdueReminderDay(day: 4, builtIn: true),
      OverdueReminderDay(day: 6, builtIn: true),
      OverdueReminderDay(day: 9, builtIn: true),
    ],
  );

  const OverdueReminderConfig({required this.days});

  /// The active day-marks, smallest first.
  List<int> get activeDays =>
      days.where((d) => d.active).map((d) => d.day).toList()..sort();

  OverdueReminderConfig copyWith({List<OverdueReminderDay>? days}) =>
      OverdueReminderConfig(days: days ?? this.days);

  Map<String, dynamic> toJson() => {
    'days': [for (final day in days) day.toJson()],
  };

  factory OverdueReminderConfig.fromJson(Map<String, dynamic> json) {
    final raw = json['days'];
    final days = <OverdueReminderDay>[];
    if (raw is List) {
      for (final item in raw) {
        if (item is Map) {
          days.add(
            OverdueReminderDay.fromJson(Map<String, dynamic>.from(item)),
          );
        }
      }
    }
    return OverdueReminderConfig(days: days);
  }
}
