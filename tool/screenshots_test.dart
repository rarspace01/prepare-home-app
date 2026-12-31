// Renders the README screenshots with sample data into docs/screenshots.
// Usage: flutter test --update-goldens tool/screenshots_test.dart
import 'dart:io';

import 'package:core_calc/core_calc.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vorratswacht/app.dart';
import 'package:vorratswacht/data/repository.dart';
import 'package:vorratswacht/domain/content.dart';
import 'package:vorratswacht/main.dart';
import 'package:vorratswacht/providers.dart';

import '../test/helpers.dart';

Future<void> _loadFonts() async {
  final dir =
      '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
  for (final (family, files) in [
    ('Roboto', ['Roboto-Regular.ttf', 'Roboto-Medium.ttf', 'Roboto-Bold.ttf']),
    ('MaterialIcons', ['MaterialIcons-Regular.otf']),
  ]) {
    final loader = FontLoader(family);
    for (final file in files) {
      final bytes = File('$dir/$file').readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  }
}

Future<void> _fill(Repository repo) async {
  final now = DateTime.now();
  await repo.saveHousehold(
    const HouseholdData(
      profile: HouseholdProfile(
        persons: [
          PersonProfile(AgeGroup.adult),
          PersonProfile(AgeGroup.adult),
          PersonProfile(AgeGroup.child),
        ],
      ),
    ),
  );
  await repo.updateSettings(
    (s) => s.copyWith(
      onboarded: true,
      locale: () => 'de',
      lastCheckDone: dayOf(now),
    ),
  );
  for (final (name, group, size, unit, count, days) in [
    ('Mineralwasser still', FoodGroup.water, 1.5, PackUnit.l, 30, 240),
    ('Spaghetti', FoodGroup.cereals, 500.0, PackUnit.g, 8, 420),
    ('Knäckebrot', FoodGroup.cereals, 250.0, PackUnit.g, 10, 150),
    ('Mais', FoodGroup.vegetables, 285.0, PackUnit.g, 12, 12),
    ('Tomaten, gehackt', FoodGroup.vegetables, 400.0, PackUnit.g, 14, 500),
    ('Apfelmus', FoodGroup.fruit, 700.0, PackUnit.g, 9, 380),
    ('H-Milch', FoodGroup.dairy, 1.0, PackUnit.l, 6, 25),
    ('Linsen', FoodGroup.protein, 500.0, PackUnit.g, 6, 600),
    ('Rapsöl', FoodGroup.fats, 750.0, PackUnit.ml, 1, 200),
  ]) {
    await repo.saveItem(
      testItem(
        id: name,
        name: name,
        group: group,
        size: size,
        unit: unit,
        count: count,
        date: DateTime(now.year, now.month, now.day + days),
      ),
    );
  }
  await repo.addShopping(
    'Mineralwasser',
    group: FoodGroup.water,
    qty: '2 Kisten',
  );
  await repo.addShopping('Haferflocken', group: FoodGroup.cereals);
}

void main() {
  for (final dark in [false, true]) {
    testWidgets(dark ? 'dark' : 'light', (tester) async {
      tester.view
        ..physicalSize = const Size(780, 1640)
        ..devicePixelRatio = 2;
      tester.platformDispatcher.platformBrightnessTestValue = dark
          ? Brightness.dark
          : Brightness.light;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

      final repo = testRepository();
      late NeedTable table;
      late AppContent content;
      await tester.runAsync(() async {
        await _loadFonts();
        table = await loadNeedTable();
        content = await AppContent.load(rootBundle);
        await _fill(repo);
      });
      final router = createRouter(onboarded: true);
      debugDisableShadows = false;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            repositoryProvider.overrideWithValue(repo),
            needTableProvider.overrideWithValue(table),
            contentProvider.overrideWithValue(content),
          ],
          child: VorratswachtApp(router: router),
        ),
      );
      for (final (name, path, tab) in [
        ('uebersicht', '/', null),
        if (!dark) ...[
          ('vorrat', '/stock', null),
          ('checklisten', '/lists', null),
          ('einkaufsliste', '/lists', 'Einkaufsliste'),
        ],
      ]) {
        router.go(path);
        await tester.pumpAndSettle();
        if (tab != null) {
          await tester.tap(find.text(tab));
          await tester.pumpAndSettle();
        }
        await expectLater(
          find.byType(VorratswachtApp),
          matchesGoldenFile(
            '../docs/screenshots/$name${dark ? '-dunkel' : ''}.png',
          ),
        );
      }
      debugDisableShadows = true;
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 10));
      await tester.runAsync(repo.db.close);
    });
  }
}
