import 'package:core_calc/core_calc.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:vorratswacht/data/database.dart';
import 'package:vorratswacht/data/repository.dart';
import 'package:vorratswacht/domain/stock_rules.dart';

import 'helpers.dart';

void main() {
  late Repository repo;
  setUp(() => repo = testRepository());
  tearDown(() => repo.db.close());

  test('household round trip', () async {
    const data = HouseholdData(
      dwelling: DwellingType.house,
      profile: HouseholdProfile(
        diet: DietType.vegan,
        days: 14,
        persons: [
          PersonProfile(AgeGroup.adult, isPregnant: true),
          PersonProfile(AgeGroup.toddler),
        ],
        pets: [PetProfile(PetType.cat, 2)],
      ),
    );
    await repo.saveHousehold(data);
    await repo.saveHousehold(data);
    final read = await repo.readHousehold();
    expect(read.dwelling, DwellingType.house);
    expect(read.profile.days, 14);
    expect(read.profile.persons.map((p) => p.ageGroup), [
      AgeGroup.adult,
      AgeGroup.toddler,
    ]);
    expect(read.profile.persons.first.isPregnant, isTrue);
    expect(read.profile.pets.single.count, 2);
  });

  test('invalid households are rejected', () {
    expect(
      repo.saveHousehold(
        const HouseholdData(profile: HouseholdProfile(persons: [])),
      ),
      throwsArgumentError,
    );
    expect(
      repo.saveHousehold(
        const HouseholdData(
          profile: HouseholdProfile(
            persons: [PersonProfile(AgeGroup.adult)],
            days: 29,
          ),
        ),
      ),
      throwsArgumentError,
    );
  });

  test(
    'consuming books out packs and removes the item with the last',
    () async {
      await repo.saveItem(testItem(count: 3));
      await repo.consume((await repo.item('i1'))!, 1);
      expect((await repo.item('i1'))!.packCount, 2);
      await repo.consume((await repo.item('i1'))!, 2);
      expect(await repo.item('i1'), isNull);
      // Kept as a tombstone.
      final row = await repo.db.select(repo.db.items).getSingle();
      expect(row.deletedAt, isNotNull);
    },
  );

  test('undo brings a consumed item back', () async {
    await repo.saveItem(testItem(count: 2));
    final before = (await repo.item('i1'))!;
    await repo.consume(before, 2);
    await repo.saveItem(before);
    expect((await repo.item('i1'))!.packCount, 2);
  });

  test('date and note can be cleared again', () async {
    await repo.saveItem(testItem(date: DateTime.utc(2027)));
    final item = (await repo.item('i1'))!;
    await repo.saveItem(item.copyWith(date: const Value(null)));
    expect((await repo.item('i1'))!.date, isNull);

    await repo.addCustomChecklist('power', 'Lampe');
    final entry = (await repo.watchChecklists().first).single;
    await repo.saveChecklist(
      entry.copyWith(expiryDate: Value(DateTime.utc(2027))),
    );
    await repo.saveChecklist(entry);
    expect((await repo.watchChecklists().first).single.expiryDate, isNull);
  });

  test('consumed items land on the shopping list only once', () async {
    await repo.saveItem(testItem(count: 3));
    final item = (await repo.item('i1'))!;
    expect(await repo.consume(item, 1, addToShopping: true), isNotNull);
    expect(await repo.consume(item, 1, addToShopping: true), isNull);
    final list = await repo.watchShopping().first;
    expect(list.single.name, 'Nudeln');
    expect(list.single.groupId, FoodGroup.cereals);
  });

  test('dates survive as calendar days', () async {
    await repo.saveItem(testItem(date: DateTime(2027, 3, 28, 23, 30)));
    expect((await repo.item('i1'))!.date, DateTime.utc(2027, 3, 28));
  });

  test('settings round trip', () async {
    await repo.updateSettings(
      (s) => s.copyWith(leadTimes: [14], offConsent: () => false),
    );
    await repo.updateSettings((s) => s.copyWith(locale: () => 'en'));
    final s = await repo.readSettings();
    expect(s.leadTimes, [14]);
    expect(s.offConsent, isFalse);
    expect(s.locale, 'en');
  });

  group('usable stock', () {
    final today = DateTime.utc(2027, 1, 10);
    test('adds up packs and units', () {
      final stock = usableStock([
        testItem(count: 3),
        testItem(size: 1, unit: PackUnit.kg),
        testItem(
          group: FoodGroup.water,
          size: 1500,
          unit: PackUnit.ml,
          count: 6,
        ),
      ], today);
      expect(stock[FoodGroup.cereals], closeTo(2.5, 1e-9));
      expect(stock[FoodGroup.water], closeTo(9, 1e-9));
    });

    test('past use-by does not count, past best-before does', () {
      final yesterday = DateTime.utc(2027, 1, 9);
      expect(usableStock([testItem(date: yesterday)], today), isNotEmpty);
      expect(
        usableStock([
          testItem(date: yesterday, dateType: DateType.useBy),
        ], today),
        isEmpty,
      );
      // The printed day itself is still fine.
      expect(
        usableStock([testItem(date: today, dateType: DateType.useBy)], today),
        isNotEmpty,
      );
    });
  });
}
