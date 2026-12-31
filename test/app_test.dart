import 'dart:async';

import 'package:core_calc/core_calc.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vorratswacht/app.dart';
import 'package:vorratswacht/data/database.dart';
import 'package:vorratswacht/data/repository.dart';
import 'package:vorratswacht/domain/content.dart';
import 'package:vorratswacht/domain/reminder_plan.dart';
import 'package:vorratswacht/l10n/app_localizations.dart';
import 'package:vorratswacht/main.dart';
import 'package:vorratswacht/providers.dart';
import 'package:vorratswacht/services/notifications.dart';

import 'helpers.dart';

class FakeScheduler implements ReminderScheduler {
  final answer = Completer<bool>();
  final plans = <List<DayReminder>>[];
  int badge = -1;

  @override
  Future<void> init({void Function()? onOpen}) async {}

  @override
  Future<bool> requestPermission() => answer.future;

  @override
  Future<bool> isAllowed() async => answer.isCompleted;

  @override
  Future<void> apply(
    List<DayReminder> plan,
    L10n l, {
    required int badgeNow,
  }) async {
    plans.add(plan);
    badge = badgeNow;
  }
}

void main() {
  late Repository repo;

  Future<void> start(
    WidgetTester tester, {
    bool onboarded = true,
    String locale = 'de',
    Size size = const Size(400, 850),
    ReminderScheduler? scheduler,
  }) async {
    tester.view
      ..physicalSize = size * 2
      ..devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    repo = testRepository();
    late NeedTable table;
    late AppContent content;
    await tester.runAsync(() async {
      table = await loadNeedTable();
      content = await AppContent.load(rootBundle);
      if (onboarded) await repo.saveHousehold(HouseholdData.initial);
      await repo.updateSettings(
        (s) => s.copyWith(
          onboarded: onboarded,
          locale: () => locale,
          checkEnabled: false,
        ),
      );
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
          needTableProvider.overrideWithValue(table),
          contentProvider.overrideWithValue(content),
          schedulerProvider.overrideWithValue(scheduler),
        ],
        child: VorratswachtApp(router: createRouter(onboarded: onboarded)),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Unmount first, so that drift can close its streams.
  Future<void> stop(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
    await tester.runAsync(repo.db.close);
  }

  String textOf(WidgetTester tester, String key) =>
      tester.widget<Text>(find.byKey(Key(key))).data!;

  testWidgets('onboarding stores the household and opens the overview', (
    tester,
  ) async {
    await start(tester, onboarded: false);
    expect(find.text('Willkommen bei Vorratswacht'), findsOneWidget);
    await tester.ensureVisible(find.byTooltip('Erwachsene erhöhen'));
    await tester.tap(find.byTooltip('Erwachsene erhöhen'));
    await tester.pump();
    await tester.scrollUntilVisible(find.text('Los geht’s'), 300);
    await tester.tap(find.text('Los geht’s'));
    await tester.pumpAndSettle();
    expect(textOf(tester, 'reach-days'), '0 Tage');
    expect((await repo.readHousehold()).profile.persons, hasLength(2));
    expect((await repo.readSettings()).onboarded, isTrue);
    await stop(tester);
  });

  testWidgets('reminders are planned after permission and on changes', (
    tester,
  ) async {
    final scheduler = FakeScheduler();
    await start(tester, onboarded: false, scheduler: scheduler);
    await tester.scrollUntilVisible(find.text('Los geht’s'), 300);
    await tester.tap(find.text('Los geht’s'));
    await tester.pumpAndSettle();
    // Answer only after the welcome screen is gone.
    scheduler.answer.complete(true);
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
    expect(scheduler.plans.last, isEmpty);

    final today = DateTime.now();
    await repo.saveItem(
      testItem(date: DateTime(today.year, today.month, today.day - 1)),
    );
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(scheduler.plans.last.first.expired.single.title, 'Nudeln');
    expect(scheduler.badge, 1);

    await repo.deleteItem((await liveItems(repo)).single);
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(scheduler.plans.last, isEmpty);
    expect(scheduler.badge, 0);
    await stop(tester);
  });

  testWidgets('reach reacts live to stock changes', (tester) async {
    await start(tester);
    await repo.saveItem(testItem(size: 50, unit: PackUnit.kg));
    await tester.pumpAndSettle();
    expect(textOf(tester, 'reach-days'), '0 Tage');
    expect(textOf(tester, 'reach-limit'), 'Als Erstes geht aus: Trinkwasser');

    for (final g in FoodGroup.values) {
      await repo.saveItem(
        testItem(
          id: g.name,
          name: g.name,
          group: g,
          size: 5,
          unit: PackUnit.kg,
        ),
      );
    }
    await tester.pumpAndSettle();
    // 5 l water / 2 l per day.
    expect(textOf(tester, 'reach-days'), '2 Tage');
    await stop(tester);
  });

  testWidgets('add an item through the form', (tester) async {
    await start(tester);
    await tester.tap(find.text('Vorrat').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Artikel hinzufügen'));
    await tester.pumpAndSettle();
    // Validation blocks empty forms.
    await tester.tap(find.text('Speichern').first);
    await tester.pumpAndSettle();
    expect(find.text('Bitte ausfüllen'), findsNWidgets(2));

    await tester.enterText(find.byKey(const Key('item-name')), 'Mineralwasser');
    await tester.tap(find.byKey(const Key('item-group')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Trinkwasser').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('item-size')), '1,5');
    await tester.tap(find.byTooltip('Packungen erhöhen'));
    await tester.pump();
    await tester.tap(find.text('Speichern').first);
    await tester.pumpAndSettle();
    expect(find.text('2 × 1,5 l'), findsOneWidget);
    final item = (await liveItems(repo)).single;
    expect(item.unit, PackUnit.l);
    expect(item.packSize, 1.5);
    await stop(tester);
  });

  testWidgets('swipe books out one pack, undo restores it', (tester) async {
    await start(tester);
    await repo.saveItem(testItem(count: 3));
    await tester.tap(find.text('Vorrat').last);
    await tester.pumpAndSettle();
    await tester.drag(find.text('Nudeln'), const Offset(-350, 0));
    await tester.pumpAndSettle();
    expect((await repo.item('i1'))!.packCount, 2);
    await tester.tap(find.text('Rückgängig'));
    await tester.pumpAndSettle();
    expect((await repo.item('i1'))!.packCount, 3);
    await tester.drag(find.text('Nudeln'), const Offset(350, 0));
    await tester.pumpAndSettle();
    expect(await repo.item('i1'), isNull);
    await stop(tester);
  });

  testWidgets('house-only checklist entries follow the dwelling type', (
    tester,
  ) async {
    await start(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
    );
    int count() => container
        .read(checklistsProvider)
        .fold(0, (s, l) => s + l.items.length);
    final flat = count();
    await repo.saveHousehold(
      HouseholdData(
        profile: HouseholdData.initial.profile,
        dwelling: DwellingType.house,
      ),
    );
    await tester.pumpAndSettle();
    expect(count(), greaterThan(flat));
    await stop(tester);
  });

  testWidgets('shopping entry moves into the stock', (tester) async {
    await start(tester);
    await repo.addShopping('Reis', group: FoodGroup.cereals);
    await tester.tap(find.text('Listen').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Einkaufsliste'));
    await tester.pumpAndSettle();
    await tester.drag(find.text('Reis'), const Offset(350, 0));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('item-size')), '500');
    await tester.tap(find.text('Speichern').first);
    await tester.pumpAndSettle();
    expect((await liveItems(repo)).single.name, 'Reis');
    expect(await liveShopping(repo), isEmpty);
    await stop(tester);
  });

  for (final (locale, size, scale) in [
    ('de', const Size(320, 640), 2.0),
    ('en', const Size(360, 740), 1.0),
    ('de', const Size(1100, 800), 1.0),
  ]) {
    testWidgets('all screens fit: $locale $size x$scale', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await start(tester, locale: locale, size: size);
      await repo.saveItem(
        testItem(
          name: 'Vollkornknäckebrot mit Sesam und Kürbiskernen',
          count: 12,
          date: DateTime.utc(2020, 5, 1),
          dateType: DateType.useBy,
        ),
      );
      await repo.addShopping('Mineralwasser still', qty: '6 x 1,5 l');
      final router = createRouterOf(tester);
      for (final path in [
        '/',
        '/stock',
        '/lists',
        '/more',
        '/welcome',
        '/item/new',
        '/item/i1',
        '/checklist/power',
        '/household',
        '/check',
        '/guide',
        '/settings',
        '/backup',
        '/about',
      ]) {
        router.go(path);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: path);
        final scrollable = find.byType(ListView);
        if (scrollable.evaluate().isNotEmpty) {
          await tester.drag(scrollable.first, const Offset(0, -1500));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: '$path scrolled');
        }
      }
      await stop(tester);
    });
  }

  testWidgets('meets accessibility guidelines', (tester) async {
    final semantics = tester.ensureSemantics();
    await start(tester);
    await repo.saveItem(testItem(date: DateTime.utc(2020), count: 2));
    for (final path in ['/', '/stock', '/lists', '/more', '/settings']) {
      createRouterOf(tester).go(path);
      await tester.pumpAndSettle();
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
    }
    semantics.dispose();
    await stop(tester);
  });
}
