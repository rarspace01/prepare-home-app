import 'dart:convert';

import 'package:core_calc/core_calc.dart';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../domain/settings.dart';
import 'database.dart';

const householdRowId = 'household';
const settingsRowId = 'settings';

/// Household together with its members, always read and written as a unit.
class HouseholdData {
  const HouseholdData({
    required this.profile,
    this.dwelling = DwellingType.apartment,
  });

  static const initial = HouseholdData(
    profile: HouseholdProfile(persons: [PersonProfile(AgeGroup.adult)]),
  );

  final HouseholdProfile profile;
  final DwellingType dwelling;
}

/// Note on writes: drift data classes omit null fields when inserted directly,
/// which would make it impossible to clear a date or a tombstone. All upserts
/// therefore go through `toCompanion(false)`.
class Repository {
  Repository(this.db, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final AppDatabase db;
  final DateTime Function() _clock;

  static const _uuid = Uuid();
  static String newId() => _uuid.v4();

  DateTime now() => _clock().toUtc();

  // --- Household -----------------------------------------------------------

  Stream<HouseholdData> watchHousehold() => db
      .customSelect('SELECT 1', readsFrom: {db.households, db.persons, db.pets})
      .watch()
      .asyncMap((_) => readHousehold());

  Future<HouseholdData> readHousehold() => db.transaction(() async {
    final row = await (db.select(
      db.households,
    )..where((t) => t.id.equals(householdRowId))).getSingleOrNull();
    if (row == null) return HouseholdData.initial;
    final persons =
        await (db.select(db.persons)
              ..where((t) => t.deletedAt.isNull())
              ..orderBy([(t) => OrderingTerm.asc(t.rowId)]))
            .get();
    final pets = await (db.select(
      db.pets,
    )..where((t) => t.deletedAt.isNull())).get();
    return HouseholdData(
      dwelling: row.dwellingType,
      profile: HouseholdProfile(
        diet: row.dietType,
        days: row.days,
        persons: [
          for (final p in persons)
            PersonProfile(
              p.ageGroup,
              isPregnant: p.isPregnant,
              isBreastfeeding: p.isBreastfeeding,
            ),
        ],
        pets: [for (final p in pets) PetProfile(p.type, p.count)],
      ),
    );
  });

  Future<void> saveHousehold(HouseholdData data) => db.transaction(() async {
    final p = data.profile;
    if (p.persons.isEmpty ||
        p.days < HouseholdProfile.minDays ||
        p.days > HouseholdProfile.maxDays ||
        p.pets.any((pet) => pet.count < 0)) {
      throw ArgumentError('Invalid household');
    }
    final t = now();
    await db
        .into(db.households)
        .insertOnConflictUpdate(
          HouseholdsCompanion.insert(
            id: householdRowId,
            updatedAt: t,
            dietType: p.diet,
            dwellingType: data.dwelling,
            days: p.days,
          ),
        );
    // Members have no identity of their own in the UI: replace them all.
    await db.delete(db.persons).go();
    await db.delete(db.pets).go();
    for (final person in p.persons) {
      final possible = person.ageGroup.canBePregnant;
      await db
          .into(db.persons)
          .insert(
            PersonsCompanion.insert(
              id: newId(),
              updatedAt: t,
              householdId: householdRowId,
              ageGroup: person.ageGroup,
              isPregnant: Value(possible && person.isPregnant),
              isBreastfeeding: Value(possible && person.isBreastfeeding),
            ),
          );
    }
    for (final pet in p.pets.where((pet) => pet.count > 0)) {
      await db
          .into(db.pets)
          .insert(
            PetsCompanion.insert(
              id: newId(),
              updatedAt: t,
              householdId: householdRowId,
              type: pet.type,
              count: pet.count,
            ),
          );
    }
  });

  // --- Stock ---------------------------------------------------------------

  Stream<List<Item>> watchItems() =>
      (db.select(db.items)
            ..where((t) => t.deletedAt.isNull())
            ..orderBy([(t) => OrderingTerm.asc(t.name.lower())]))
          .watch();

  Future<Item?> item(String id) => (db.select(
    db.items,
  )..where((t) => t.id.equals(id) & t.deletedAt.isNull())).getSingleOrNull();

  /// Inserts or replaces [item] with a fresh `updatedAt`.
  Future<void> saveItem(Item item) => db
      .into(db.items)
      .insertOnConflictUpdate(
        item
            .copyWith(updatedAt: now(), deletedAt: const Value(null))
            .toCompanion(false),
      );

  Future<void> deleteItem(Item item) => db
      .into(db.items)
      .insertOnConflictUpdate(
        item
            .copyWith(updatedAt: now(), deletedAt: Value(now()))
            .toCompanion(false),
      );

  /// Books out [packs] packages; the item disappears with the last one.
  ///
  /// Returns the id of a shopping entry created on the way, for undo.
  Future<String?> consume(Item item, int packs, {bool addToShopping = false}) =>
      db.transaction(() async {
        final current = await this.item(item.id);
        if (current == null || packs < 1) return null;
        if (packs >= current.packCount) {
          await deleteItem(current);
        } else {
          await saveItem(
            current.copyWith(packCount: current.packCount - packs),
          );
        }
        if (!addToShopping) return null;
        final existing =
            await (db.select(db.shoppingEntries)..where(
                  (t) =>
                      t.deletedAt.isNull() &
                      t.done.equals(false) &
                      t.name.equals(item.name),
                ))
                .get();
        if (existing.isNotEmpty) return null;
        return addShopping(item.name, group: item.groupId);
      });

  // --- Checklists ----------------------------------------------------------

  Stream<List<ChecklistState>> watchChecklists() => (db.select(
    db.checklistStates,
  )..where((t) => t.deletedAt.isNull())).watch();

  Future<void> saveChecklist(ChecklistState state) => db
      .into(db.checklistStates)
      .insertOnConflictUpdate(
        state.copyWith(updatedAt: now()).toCompanion(false),
      );

  Future<void> deleteChecklist(ChecklistState state) =>
      saveChecklist(state.copyWith(deletedAt: Value(now())));

  Future<void> addCustomChecklist(String listId, String title) => saveChecklist(
    ChecklistState(
      id: newId(),
      updatedAt: now(),
      listId: listId,
      title: title,
      done: false,
      note: '',
      isCustom: true,
    ),
  );

  // --- Shopping ------------------------------------------------------------

  Stream<List<ShoppingEntry>> watchShopping() =>
      (db.select(db.shoppingEntries)
            ..where((t) => t.deletedAt.isNull())
            ..orderBy([
              (t) => OrderingTerm.asc(t.done),
              (t) => OrderingTerm.asc(t.name.lower()),
            ]))
          .watch();

  Future<String> addShopping(
    String name, {
    FoodGroup? group,
    String qty = '',
  }) async {
    final id = newId();
    await db
        .into(db.shoppingEntries)
        .insert(
          ShoppingEntriesCompanion.insert(
            id: id,
            updatedAt: now(),
            name: name,
            groupId: Value(group),
            qty: Value(qty),
          ),
        );
    return id;
  }

  Future<void> saveShopping(ShoppingEntry entry) => db
      .into(db.shoppingEntries)
      .insertOnConflictUpdate(
        entry.copyWith(updatedAt: now()).toCompanion(false),
      );

  Future<void> deleteShopping(String id) =>
      (db.update(db.shoppingEntries)..where((t) => t.id.equals(id))).write(
        ShoppingEntriesCompanion(
          updatedAt: Value(now()),
          deletedAt: Value(now()),
        ),
      );

  // --- Settings ------------------------------------------------------------

  static AppSettings _parse(SettingsRow? row) => row == null
      ? const AppSettings()
      : AppSettings.fromJson(jsonDecode(row.value) as Map<String, dynamic>);

  SimpleSelectStatement<$SettingsRowsTable, SettingsRow> get _settingsQuery =>
      db.select(db.settingsRows)..where((t) => t.id.equals(settingsRowId));

  Stream<AppSettings> watchSettings() =>
      _settingsQuery.watchSingleOrNull().map(_parse);

  Future<AppSettings> readSettings() async =>
      _parse(await _settingsQuery.getSingleOrNull());

  Future<void> updateSettings(AppSettings Function(AppSettings) change) =>
      db.transaction(() async {
        final next = change(await readSettings());
        await db
            .into(db.settingsRows)
            .insertOnConflictUpdate(
              SettingsRowsCompanion.insert(
                id: settingsRowId,
                updatedAt: now(),
                value: jsonEncode(next.toJson()),
              ),
            );
      });

  // --- Barcode cache -------------------------------------------------------

  Future<CachedBarcode?> cachedBarcode(String ean) => (db.select(
    db.barcodeCache,
  )..where((t) => t.ean.equals(ean))).getSingleOrNull();

  Future<void> cacheBarcode(CachedBarcode entry) =>
      db.into(db.barcodeCache).insertOnConflictUpdate(entry.toCompanion(false));
}
