import 'models.dart';

/// Versioned reference table, loaded from `assets/need_table_v1.json`.
class NeedTable {
  NeedTable._({
    required this.version,
    required this.baseDays,
    required this.baseKcalPerDay,
    required this.source,
    required this.sourceUrl,
    required this.waterPerPersonPerDay,
    required Map<DietType, Map<FoodGroup, double>> diets,
    required Set<DietType> officialDiets,
    required Map<AgeGroup, double> ageFactors,
    required this.pregnantExtraKcal,
    required this.breastfeedingExtraKcal,
    required Map<PetType, ({double food, double water})> pets,
  }) : _diets = diets,
       _officialDiets = officialDiets,
       _ageFactors = ageFactors,
       _pets = pets;

  static const supportedVersion = 1;

  factory NeedTable.fromJson(Map<String, dynamic> json) {
    final version = json['version'] as int;
    if (version != supportedVersion) {
      throw FormatException('Unsupported need table version $version');
    }
    final diets = json['diets'] as Map<String, dynamic>;
    final ages = json['ageFactors'] as Map<String, dynamic>;
    final pets = json['pets'] as Map<String, dynamic>;
    double d(Object? v) => (v! as num).toDouble();
    return NeedTable._(
      version: version,
      baseDays: json['baseDays'] as int,
      baseKcalPerDay: d(json['baseKcalPerDay']),
      source: json['source'] as String,
      sourceUrl: json['sourceUrl'] as String,
      waterPerPersonPerDay: d(json['waterPerPersonPerDay']),
      diets: {
        for (final diet in DietType.values)
          diet: {
            for (final e
                in ((diets[diet.name] as Map)['groups'] as Map).entries)
              FoodGroup.values.byName(e.key as String): d(e.value),
          },
      },
      officialDiets: {
        for (final diet in DietType.values)
          if ((diets[diet.name] as Map)['official'] == true) diet,
      },
      ageFactors: {for (final a in AgeGroup.values) a: d(ages[a.name])},
      pregnantExtraKcal: d(json['pregnantExtraKcal']),
      breastfeedingExtraKcal: d(json['breastfeedingExtraKcal']),
      pets: {
        for (final p in PetType.values)
          p: (
            food: d((pets[p.name] as Map)['food']),
            water: d((pets[p.name] as Map)['water']),
          ),
      },
    );
  }

  final int version;
  final int baseDays;
  final double baseKcalPerDay;
  final String source;
  final String sourceUrl;
  final double waterPerPersonPerDay;
  final double pregnantExtraKcal;
  final double breastfeedingExtraKcal;
  final Map<DietType, Map<FoodGroup, double>> _diets;
  final Set<DietType> _officialDiets;
  final Map<AgeGroup, double> _ageFactors;
  final Map<PetType, ({double food, double water})> _pets;

  bool isOfficialDiet(DietType diet) => _officialDiets.contains(diet);

  /// Share of the adult food ration for [person].
  double foodFactor(PersonProfile person) {
    var factor = _ageFactors[person.ageGroup]!;
    if (person.isPregnant) factor += pregnantExtraKcal / baseKcalPerDay;
    if (person.isBreastfeeding) {
      factor += breastfeedingExtraKcal / baseKcalPerDay;
    }
    return factor;
  }

  /// Need of the whole household for a single day (kg or l per group).
  Map<FoodGroup, double> dailyNeed(HouseholdProfile household) {
    final people = household.persons.fold(0.0, (s, p) => s + foodFactor(p));
    var water = household.persons.length * waterPerPersonPerDay;
    var petFood = 0.0;
    for (final pet in household.pets) {
      final need = _pets[pet.type]!;
      water += need.water * pet.count;
      petFood += need.food * pet.count;
    }
    return {
      FoodGroup.water: water,
      for (final e in _diets[household.diet]!.entries)
        e.key: e.value / baseDays * people,
      if (petFood > 0) FoodGroup.petFood: petFood,
    };
  }

  /// Need for the household's whole planning period.
  Map<FoodGroup, double> totalNeed(HouseholdProfile household) =>
      dailyNeed(household).map((g, v) => MapEntry(g, v * household.days));

  /// Whether any figure goes beyond the official one-adult table.
  bool hasUnofficialParts(HouseholdProfile household) =>
      !isOfficialDiet(household.diet) ||
      household.pets.any((p) => p.count > 0) ||
      household.persons.any(
        (p) =>
            p.ageGroup != AgeGroup.adult || p.isPregnant || p.isBreastfeeding,
      );
}
