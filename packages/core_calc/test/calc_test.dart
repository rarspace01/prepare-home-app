import 'dart:convert';
import 'dart:io';

import 'package:core_calc/core_calc.dart';
import 'package:test/test.dart';

void main() {
  final table = NeedTable.fromJson(
    jsonDecode(File('assets/need_table_v1.json').readAsStringSync())
        as Map<String, dynamic>,
  );
  const adult = PersonProfile(AgeGroup.adult);

  group('need', () {
    test('one adult, ten days equals the official table', () {
      final need = table.totalNeed(const HouseholdProfile(persons: [adult]));
      expect(need[FoodGroup.water], closeTo(20, 1e-9));
      expect(need[FoodGroup.cereals], closeTo(3.3, 1e-9));
      expect(need[FoodGroup.vegetables], closeTo(4, 1e-9));
      expect(need[FoodGroup.fruit], closeTo(2.5, 1e-9));
      expect(need[FoodGroup.dairy], closeTo(2.5, 1e-9));
      expect(need[FoodGroup.protein], closeTo(1.2, 1e-9));
      expect(need[FoodGroup.fats], closeTo(0.33, 1e-9));
      expect(need.containsKey(FoodGroup.petFood), isFalse);
    });

    test('2 adults + 2 children, ten days', () {
      const household = HouseholdProfile(
        persons: [
          adult,
          adult,
          PersonProfile(AgeGroup.preschool),
          PersonProfile(AgeGroup.child),
        ],
      );
      final need = table.totalNeed(household);
      // Water does not depend on age; food factor 1 + 1 + 0.65 + 0.75 = 3.4.
      expect(need[FoodGroup.water], closeTo(80, 1e-9));
      expect(need[FoodGroup.cereals], closeTo(3.3 * 3.4, 1e-9));
      expect(table.hasUnofficialParts(household), isTrue);
    });

    test('scales linearly with days', () {
      final a = table.totalNeed(
        const HouseholdProfile(persons: [adult], days: 14),
      );
      final b = table.totalNeed(
        const HouseholdProfile(persons: [adult], days: 28),
      );
      for (final g in a.keys) {
        expect(b[g], closeTo(a[g]! * 2, 1e-9));
      }
    });

    test('infants need water but no share of the food table', () {
      final need = table.totalNeed(
        const HouseholdProfile(persons: [PersonProfile(AgeGroup.infant)]),
      );
      expect(need[FoodGroup.water], closeTo(20, 1e-9));
      expect(need[FoodGroup.cereals], 0);
    });

    test('pregnancy and breastfeeding add energy', () {
      expect(
        table.foodFactor(const PersonProfile(AgeGroup.adult, isPregnant: true)),
        closeTo(1 + 250 / 2200, 1e-9),
      );
      expect(
        table.foodFactor(
          const PersonProfile(AgeGroup.adult, isBreastfeeding: true),
        ),
        closeTo(1 + 500 / 2200, 1e-9),
      );
    });

    test('pets add food and water', () {
      final need = table.dailyNeed(
        const HouseholdProfile(
          persons: [adult],
          pets: [PetProfile(PetType.dog, 1), PetProfile(PetType.cat, 2)],
        ),
      );
      expect(need[FoodGroup.water], closeTo(2 + 1 + 0.4, 1e-9));
      expect(need[FoodGroup.petFood], closeTo(0.54, 1e-9));
    });

    test('official flag', () {
      expect(
        table.hasUnofficialParts(const HouseholdProfile(persons: [adult])),
        isFalse,
      );
      expect(table.isOfficialDiet(DietType.vegetarian), isTrue);
      expect(table.isOfficialDiet(DietType.vegan), isFalse);
    });

    test('unknown table version is rejected', () {
      expect(() => NeedTable.fromJson({'version': 99}), throwsFormatException);
    });
  });

  group('reach', () {
    final daily = table.dailyNeed(const HouseholdProfile(persons: [adult]));
    Reach reach(Map<FoodGroup, double> stock) =>
        computeReach(dailyNeed: daily, stock: stock, targetDays: 10);

    test('plenty of pasta but no water gives 0 days', () {
      final r = reach({FoodGroup.cereals: 50});
      expect(r.days, 0);
      expect(r.limiting!.group, FoodGroup.water);
    });

    test('names the limiting group', () {
      final stock = {for (final e in daily.entries) e.key: e.value * 10};
      stock[FoodGroup.fruit] = daily[FoodGroup.fruit]! * 4.5;
      final r = reach(stock);
      expect(r.days, 4);
      expect(r.limiting!.group, FoodGroup.fruit);
      expect(r.isComplete, isFalse);
    });

    test('exactly the need covers all days and leaves no gap', () {
      final r = reach({for (final e in daily.entries) e.key: e.value * 10});
      expect(r.days, 10);
      expect(r.isComplete, isTrue);
    });

    test('groups without need are ignored', () {
      final need = table.dailyNeed(
        const HouseholdProfile(persons: [PersonProfile(AgeGroup.infant)]),
      );
      final r = computeReach(
        dailyNeed: need,
        stock: {FoodGroup.water: 6},
        targetDays: 10,
      );
      expect(r.groups.single.group, FoodGroup.water);
      expect(r.days, 3);
    });
  });

  group('calendar', () {
    test('second Thursday', () {
      expect(secondThursday(2026, 3), DateTime.utc(2026, 3, 12));
      expect(secondThursday(2026, 9), DateTime.utc(2026, 9, 10));
      expect(secondThursday(2027, 3), DateTime.utc(2027, 3, 11));
      // Month starting on a Thursday.
      expect(secondThursday(2026, 1), DateTime.utc(2026, 1, 8));
    });

    test('next and previous check date', () {
      expect(
        nextCheckDate(DateTime(2026, 3, 12, 23)),
        DateTime.utc(2026, 3, 12),
      );
      expect(nextCheckDate(DateTime(2026, 3, 13)), DateTime.utc(2026, 9, 10));
      expect(nextCheckDate(DateTime(2026, 12, 31)), DateTime.utc(2027, 3, 11));
      expect(previousCheckDate(DateTime(2026, 1, 5)), secondThursday(2025, 9));
    });

    test('daysUntil ignores time of day', () {
      expect(daysUntil(DateTime(2026, 4, 1), DateTime(2026, 3, 28, 23, 59)), 4);
      expect(daysUntil(DateTime(2026, 4, 1, 1), DateTime(2026, 4, 2)), -1);
    });
  });
}
