import 'dart:math' as math;

import 'package:core_calc/core_calc.dart';

import 'settings.dart';
import 'stock_rules.dart';

/// Everything that is announced on one day, combined into one notification.
class DayReminder {
  const DayReminder({
    required this.at,
    required this.expired,
    required this.today,
    required this.upcoming,
    required this.halfYearCheck,
  });

  /// Local wall-clock time.
  final DateTime at;
  final List<DueEntry> expired;
  final List<DueEntry> today;
  final List<DueEntry> upcoming;
  final bool halfYearCheck;

  /// Icon badge: number of entries that are due on that day.
  int get badge => expired.length + today.length;
}

/// Plans at most [maxCount] notifications, one per day.
///
/// iOS keeps only 64 pending notifications. Days with a new event (lead time
/// reached, expiry day, first day expired, half-yearly check) therefore take
/// precedence; what is left repeats expired entries daily, nearest days first.
/// The plan is renewed on every change and every app start.
List<DayReminder> planReminders({
  required List<DueEntry> entries,
  required AppSettings settings,
  required DateTime now,
  required int maxCount,
  int horizonDays = 400,
}) {
  final start = dayOf(now);
  final minutes = now.hour * 60 + now.minute;
  final firstOffset = minutes < settings.notifyMinutes ? 0 : 1;
  final leads = settings.leadTimes.toSet();

  final eventDays = <int>{};
  final offsets = {for (final e in entries) e: daysUntil(e.date, start)};
  for (final offset in offsets.values) {
    eventDays.addAll([offset, offset + 1, for (final l in leads) offset - l]);
  }
  final checkDays = <int>{};
  if (settings.checkEnabled) {
    for (
      var d = nextCheckDate(start);
      daysUntil(d, start) <= horizonDays;
      d = nextCheckDate(d.add(const Duration(days: 1)))
    ) {
      checkDays.add(daysUntil(d, start));
    }
  }
  bool inRange(int d) => d >= firstOffset && d <= horizonDays;
  final days = <int>{
    ...({
      ...eventDays,
      ...checkDays,
    }.where(inRange).toList()..sort()).take(maxCount),
  };
  if (offsets.isNotEmpty) {
    final firstExpired = offsets.values.reduce(math.min) + 1;
    for (
      var d = math.max(firstOffset, firstExpired);
      d <= horizonDays && days.length < maxCount;
      d++
    ) {
      days.add(d);
    }
  }

  return [
    for (final d in days.toList()..sort())
      DayReminder(
        at: DateTime(
          start.year,
          start.month,
          start.day + d,
          settings.notifyMinutes ~/ 60,
          settings.notifyMinutes % 60,
        ),
        expired: [
          for (final e in entries)
            if (offsets[e]! < d) e,
        ],
        today: [
          for (final e in entries)
            if (offsets[e] == d) e,
        ],
        upcoming: [
          for (final e in entries)
            if (leads.contains(offsets[e]! - d)) e,
        ],
        halfYearCheck: checkDays.contains(d),
      ),
  ];
}
