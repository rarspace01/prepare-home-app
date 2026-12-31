import 'package:core_calc/core_calc.dart';
import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'database.g.dart';

enum DwellingType { apartment, house }

enum DateType { bestBefore, useBy }

enum ItemSource { manual, scan }

/// Calendar day stored as `yyyy-MM-dd`, independent of time zones.
class DayConverter extends TypeConverter<DateTime, String>
    with JsonTypeConverter2<DateTime, String, String> {
  const DayConverter();

  @override
  DateTime fromSql(String fromDb) {
    final match = RegExp(r'^(\d{4})-(\d\d)-(\d\d)$').firstMatch(fromDb);
    if (match == null) throw FormatException('Not a calendar day', fromDb);
    return DateTime.utc(
      int.parse(match[1]!),
      int.parse(match[2]!),
      int.parse(match[3]!),
    );
  }

  @override
  String toSql(DateTime value) =>
      dayOf(value).toIso8601String().substring(0, 10);

  @override
  DateTime fromJson(String json) => fromSql(json);

  @override
  String toJson(DateTime value) => toSql(value);
}

/// Columns every synchronisable entity has.
mixin SyncColumns on Table {
  TextColumn get id => text()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('Household')
class Households extends Table with SyncColumns {
  TextColumn get dietType => textEnum<DietType>()();
  TextColumn get dwellingType => textEnum<DwellingType>()();
  IntColumn get days => integer()();
}

@DataClassName('Person')
class Persons extends Table with SyncColumns {
  TextColumn get householdId => text()();
  TextColumn get ageGroup => textEnum<AgeGroup>()();
  BoolColumn get isPregnant => boolean().withDefault(const Constant(false))();
  BoolColumn get isBreastfeeding =>
      boolean().withDefault(const Constant(false))();
}

@DataClassName('Pet')
class Pets extends Table with SyncColumns {
  TextColumn get householdId => text()();
  TextColumn get type => textEnum<PetType>()();
  IntColumn get count => integer()();
}

@DataClassName('Item')
class Items extends Table with SyncColumns {
  TextColumn get name => text()();
  TextColumn get groupId => textEnum<FoodGroup>()();
  RealColumn get packSize => real()();
  TextColumn get unit => textEnum<PackUnit>()();
  IntColumn get packCount => integer()();
  TextColumn get date => text().map(const DayConverter()).nullable()();
  TextColumn get dateType => textEnum<DateType>()();
  TextColumn get note => text().withDefault(const Constant(''))();
  TextColumn get source => textEnum<ItemSource>()();
  DateTimeColumn get createdAt => dateTime()();
}

/// State of checklist entries. Built-in entries use their stable key as id and
/// only get a row once the user touches them, so they can never be duplicated.
@DataClassName('ChecklistState')
class ChecklistStates extends Table with SyncColumns {
  TextColumn get listId => text()();
  TextColumn get title => text().nullable()();
  BoolColumn get done => boolean().withDefault(const Constant(false))();
  TextColumn get note => text().withDefault(const Constant(''))();
  TextColumn get expiryDate => text().map(const DayConverter()).nullable()();
  BoolColumn get isCustom => boolean().withDefault(const Constant(false))();
}

@DataClassName('ShoppingEntry')
class ShoppingEntries extends Table with SyncColumns {
  TextColumn get name => text()();
  TextColumn get groupId => textEnum<FoodGroup>().nullable()();
  TextColumn get qty => text().withDefault(const Constant(''))();
  BoolColumn get done => boolean().withDefault(const Constant(false))();
}

@DataClassName('SettingsRow')
class SettingsRows extends Table with SyncColumns {
  TextColumn get value => text()();
}

/// Local cache only, never part of a backup.
@DataClassName('CachedBarcode')
class BarcodeCache extends Table {
  TextColumn get ean => text()();
  TextColumn get name => text()();
  RealColumn get packSize => real().nullable()();
  TextColumn get unit => textEnum<PackUnit>().nullable()();
  DateTimeColumn get fetchedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {ean};
}

@DriftDatabase(
  tables: [
    Households,
    Persons,
    Pets,
    Items,
    ChecklistStates,
    ShoppingEntries,
    SettingsRows,
    BarcodeCache,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
    : super(executor ?? driftDatabase(name: 'vorratswacht'));

  @override
  int get schemaVersion => 1;
}
