/// Supply groups. [water] is measured in litres, all others in kilograms.
enum FoodGroup {
  water,
  cereals,
  vegetables,
  fruit,
  dairy,
  protein,
  fats,
  petFood;

  bool get isLiquid => this == water;
}

enum AgeGroup {
  infant,
  toddler,
  preschool,
  child,
  preteen,
  teen,
  adult,
  senior;

  /// Pregnancy / breastfeeding only makes sense for these groups.
  bool get canBePregnant => this == teen || this == adult;
}

enum DietType { standard, vegetarian, vegan }

enum PetType { dog, cat, smallMammal, bird }

/// Package units. The official table adds up litres and kilograms 1:1
/// (e.g. 2 l milk + 0.5 kg cheese = 2.5 kg), so the conversion does too.
enum PackUnit {
  g(0.001),
  kg(1),
  ml(0.001),
  l(1);

  const PackUnit(this.toBase);

  /// Factor to kilograms or litres.
  final double toBase;
}

class PersonProfile {
  const PersonProfile(
    this.ageGroup, {
    this.isPregnant = false,
    this.isBreastfeeding = false,
  });

  final AgeGroup ageGroup;
  final bool isPregnant;
  final bool isBreastfeeding;
}

class PetProfile {
  const PetProfile(this.type, this.count);

  final PetType type;
  final int count;
}

class HouseholdProfile {
  const HouseholdProfile({
    required this.persons,
    this.pets = const [],
    this.diet = DietType.standard,
    this.days = defaultDays,
  });

  static const minDays = 3;
  static const maxDays = 28;
  static const defaultDays = 10;

  final List<PersonProfile> persons;
  final List<PetProfile> pets;
  final DietType diet;
  final int days;
}
