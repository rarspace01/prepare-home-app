import 'package:core_calc/core_calc.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'data/backup.dart';
import 'data/database.dart';
import 'data/repository.dart';
import 'domain/content.dart';
import 'domain/settings.dart';
import 'domain/stock_rules.dart';
import 'services/notifications.dart';
import 'services/open_food_facts.dart';

/// Overridden in `main` once loaded.
final needTableProvider = Provider<NeedTable>(
  (_) => throw UnimplementedError(),
);
final contentProvider = Provider<AppContent>((_) => throw UnimplementedError());
final repositoryProvider = Provider<Repository>(
  (_) => throw UnimplementedError(),
);

final backupProvider = Provider(
  (ref) => BackupService(ref.watch(repositoryProvider)),
);
final foodFactsProvider = Provider(
  (ref) => OpenFoodFacts(ref.watch(repositoryProvider)),
);

/// Current calendar day; refreshed when the app returns to the foreground.
class TodayNotifier extends Notifier<DateTime> {
  @override
  DateTime build() {
    final listener = AppLifecycleListener(onResume: refresh);
    ref.onDispose(listener.dispose);
    return dayOf(DateTime.now());
  }

  void refresh() => state = dayOf(DateTime.now());
}

final todayProvider = NotifierProvider<TodayNotifier, DateTime>(
  TodayNotifier.new,
);

final settingsProvider = StreamProvider<AppSettings>(
  (ref) => ref.watch(repositoryProvider).watchSettings(),
);
final householdProvider = StreamProvider<HouseholdData>(
  (ref) => ref.watch(repositoryProvider).watchHousehold(),
);
final itemsProvider = StreamProvider<List<Item>>(
  (ref) => ref.watch(repositoryProvider).watchItems(),
);
final shoppingProvider = StreamProvider<List<ShoppingEntry>>(
  (ref) => ref.watch(repositoryProvider).watchShopping(),
);
final checklistStatesProvider = StreamProvider<List<ChecklistState>>(
  (ref) => ref.watch(repositoryProvider).watchChecklists(),
);

/// Settings with defaults while the database is still opening.
final appSettingsProvider = Provider<AppSettings>(
  (ref) => ref.watch(settingsProvider).value ?? const AppSettings(),
);

/// Effective app language, `de` or `en`.
final languageProvider = Provider<String>((ref) {
  final chosen = ref.watch(appSettingsProvider.select((s) => s.locale));
  final system = WidgetsBinding.instance.platformDispatcher.locale.languageCode;
  return chosen ?? (system == 'de' ? 'de' : 'en');
});

/// Null in tests.
final schedulerProvider = Provider<ReminderScheduler?>((_) => null);

final reachProvider = Provider<Reach?>((ref) {
  final household = ref.watch(householdProvider).value;
  final items = ref.watch(itemsProvider).value;
  if (household == null || items == null) return null;
  return computeReach(
    dailyNeed: ref.watch(needTableProvider).dailyNeed(household.profile),
    stock: usableStock(items, ref.watch(todayProvider)),
    targetDays: household.profile.days,
  );
});

/// Catalogue entry or custom entry merged with its saved state.
class ChecklistItem {
  const ChecklistItem({
    required this.state,
    required this.title,
    required this.expires,
  });

  final ChecklistState state;
  final String title;

  /// Offer an expiry date even if none is set yet.
  final bool expires;
}

class Checklist {
  const Checklist(this.id, this.title, this.items);

  final String id;
  final String title;
  final List<ChecklistItem> items;

  int get done => items.where((i) => i.state.done).length;
}

final checklistsProvider = Provider<List<Checklist>>((ref) {
  final languageCode = ref.watch(languageProvider);
  final states = ref.watch(checklistStatesProvider).value ?? const [];
  final byId = {for (final s in states) s.id: s};
  final isHouse =
      ref.watch(householdProvider).value?.dwelling == DwellingType.house;
  return [
    for (final list in ref.watch(contentProvider).checklists)
      Checklist(list.id, list.title.of(languageCode), [
        for (final entry in list.entries)
          if (isHouse || !entry.onlyForHouse)
            ChecklistItem(
              title: entry.title.of(languageCode),
              expires: entry.expires,
              state:
                  byId[entry.key] ??
                  ChecklistState(
                    id: entry.key,
                    updatedAt: DateTime.utc(2000),
                    listId: list.id,
                    done: false,
                    note: '',
                    isCustom: false,
                  ),
            ),
        for (final s in states)
          if (s.isCustom && s.listId == list.id)
            ChecklistItem(state: s, title: s.title!, expires: true),
      ]),
  ];
});

/// Everything with an expiry date, sorted by date.
final dueEntriesProvider = Provider<List<DueEntry>>((ref) {
  final items = ref.watch(itemsProvider).value ?? const [];
  return [
    for (final i in items)
      if (i.date != null)
        DueEntry(
          id: i.id,
          title: i.name,
          date: i.date!,
          isUseBy: i.dateType == DateType.useBy,
        ),
    for (final list in ref.watch(checklistsProvider))
      for (final c in list.items)
        if (c.state.expiryDate != null)
          DueEntry(
            id: c.state.id,
            title: c.title,
            date: c.state.expiryDate!,
            isUseBy: false,
            checklistId: list.id,
          ),
  ]..sort((a, b) => a.date.compareTo(b.date));
});

/// Whether the system lets us show notifications; null while unknown.
final notificationsAllowedProvider = FutureProvider<bool?>((ref) async {
  ref.watch(resumeProvider);
  return ref.watch(schedulerProvider)?.isAllowed();
});

/// Counts returns to the foreground.
class ResumeNotifier extends Notifier<int> {
  @override
  int build() {
    final listener = AppLifecycleListener(onResume: () => state++);
    ref.onDispose(listener.dispose);
    return 0;
  }
}

final resumeProvider = NotifierProvider<ResumeNotifier, int>(
  ResumeNotifier.new,
);

/// Asks for the notification permission and has reminders replanned.
///
/// Takes the container because the calling screen may be gone by the time the
/// user has answered.
Future<void> askForNotifications(ProviderContainer container) async {
  final scheduler = container.read(schedulerProvider);
  if (scheduler == null) return;
  await scheduler.requestPermission();
  container.invalidate(notificationsAllowedProvider);
}
