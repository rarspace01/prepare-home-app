/// Calendar day without time, stored as UTC midnight so that daylight saving
/// changes never shift differences.
DateTime dayOf(DateTime d) => DateTime.utc(d.year, d.month, d.day);

/// Whole days from [today] to [date]; negative if [date] is in the past.
int daysUntil(DateTime date, DateTime today) =>
    dayOf(date).difference(dayOf(today)).inDays;

DateTime secondThursday(int year, int month) {
  final first = DateTime.utc(year, month);
  final offset = (DateTime.thursday - first.weekday) % 7;
  return DateTime.utc(year, month, 1 + offset + 7);
}

/// Next half-yearly check (second Thursday in March / September) on or after
/// [from].
DateTime nextCheckDate(DateTime from) {
  final day = dayOf(from);
  for (var year = day.year; ; year++) {
    for (final month in const [3, 9]) {
      final date = secondThursday(year, month);
      if (!date.isBefore(day)) return date;
    }
  }
}

/// Most recent half-yearly check date on or before [from].
DateTime previousCheckDate(DateTime from) {
  final day = dayOf(from);
  for (var year = day.year; ; year--) {
    for (final month in const [9, 3]) {
      final date = secondThursday(year, month);
      if (!date.isAfter(day)) return date;
    }
  }
}
