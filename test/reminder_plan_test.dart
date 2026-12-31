import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:vorratswacht/domain/reminder_plan.dart';
import 'package:vorratswacht/domain/settings.dart';
import 'package:vorratswacht/domain/stock_rules.dart';
import 'package:vorratswacht/l10n/app_localizations.dart';
import 'package:vorratswacht/services/notifications.dart';

DueEntry entry(String title, DateTime date) =>
    DueEntry(id: title, title: title, date: date, isUseBy: false);

void main() {
  const settings = AppSettings(leadTimes: [7, 1], checkEnabled: false);
  final now = DateTime(2026, 6, 1, 8);

  List<DayReminder> plan(
    List<DueEntry> entries, {
    AppSettings s = settings,
    DateTime? at,
    int max = 60,
  }) => planReminders(
    entries: entries,
    settings: s,
    now: at ?? now,
    maxCount: max,
  );

  test('nothing to remind of', () => expect(plan([]), isEmpty));

  test('lead times, expiry day, then daily until done', () {
    final p = plan([entry('Milch', DateTime.utc(2026, 6, 11))]);
    expect(p.take(5).map((r) => r.at), [
      DateTime(2026, 6, 4, 9),
      DateTime(2026, 6, 10, 9),
      DateTime(2026, 6, 11, 9),
      DateTime(2026, 6, 12, 9),
      DateTime(2026, 6, 13, 9),
    ]);
    expect(p[0].upcoming.single.title, 'Milch');
    expect(p[0].badge, 0);
    expect(p[2].today.single.title, 'Milch');
    expect(p[2].badge, 1);
    expect(p[4].expired.single.title, 'Milch');
    expect(p, hasLength(60));
  });

  test('several entries on a day share one notification', () {
    final p = plan([
      for (final n in ['A', 'B', 'C', 'D', 'E'])
        entry(n, DateTime.utc(2026, 6, 2)),
    ]);
    expect(p.first.at, DateTime(2026, 6, 1, 9));
    expect(p.first.upcoming, hasLength(5));
    expect({for (final r in p) r.at}, hasLength(p.length));
    final text = NotificationText.of(lookupL10n(const Locale('de')), p[1]);
    expect(text.title, '5 Einträge fällig');
    expect(text.body, 'Läuft heute ab: A, B, C und 2 weitere');
  });

  test('today is skipped once the time has passed', () {
    final p = plan([
      entry('X', DateTime.utc(2026, 5, 1)),
    ], at: DateTime(2026, 6, 1, 9));
    expect(p.first.at, DateTime(2026, 6, 2, 9));
  });

  test('a long expired entry does not crowd out later events', () {
    final p = plan([
      entry('Alt', DateTime.utc(2026, 1, 1)),
      entry('Spät', DateTime.utc(2026, 12, 1)),
    ], max: 20);
    expect(p, hasLength(20));
    expect(p.any((r) => r.today.any((e) => e.title == 'Spät')), isTrue);
    expect(p.first.at, DateTime(2026, 6, 1, 9));
  });

  test('half-yearly check can be switched off', () {
    final p = plan([], s: settings.copyWith(checkEnabled: true));
    expect(p.map((r) => r.at), [
      DateTime(2026, 9, 10, 9),
      DateTime(2027, 3, 11, 9),
    ]);
    expect(p.every((r) => r.halfYearCheck), isTrue);
  });

  test('keeps wall-clock time across daylight saving', () {
    final p = plan(
      [entry('X', DateTime.utc(2026, 10, 1))],
      at: DateTime(2026, 10, 24, 8),
      max: 5,
    );
    expect(p.map((r) => (r.at.day, r.at.hour)), [
      (24, 9),
      (25, 9),
      (26, 9),
      (27, 9),
      (28, 9),
    ]);
  });
}
