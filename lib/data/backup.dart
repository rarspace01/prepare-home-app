import 'dart:convert';

import 'package:core_calc/core_calc.dart';
import 'package:drift/drift.dart';

import '../domain/settings.dart';
import 'database.dart';
import 'repository.dart';

enum ImportMode { overwrite, merge }

enum BackupError { invalid, tooNew }

class BackupException implements Exception {
  const BackupException(this.error, [this.detail]);

  final BackupError error;
  final Object? detail;

  @override
  String toString() => 'BackupException(${error.name}, $detail)';
}

/// Upgrades a decoded backup from the version in the key to the next one.
typedef BackupMigration = Map<String, dynamic> Function(Map<String, dynamic>);

/// Fully validated content of a backup file.
class BackupContent {
  const BackupContent._({
    required this.exportedAt,
    required this.households,
    required this.persons,
    required this.pets,
    required this.items,
    required this.checklists,
    required this.shopping,
    required this.settings,
  });

  final DateTime exportedAt;
  final List<Household> households;
  final List<Person> persons;
  final List<Pet> pets;
  final List<Item> items;
  final List<ChecklistState> checklists;
  final List<ShoppingEntry> shopping;
  final List<SettingsRow> settings;

  int get itemCount => items.where((i) => i.deletedAt == null).length;
}

class BackupService {
  BackupService(this.repo);

  static const appId = 'vorratswacht';
  static const schemaVersion = 1;
  static const _migrations = <int, BackupMigration>{};

  final Repository repo;

  AppDatabase get _db => repo.db;

  /// Deleted rows are exported as tombstones so that merging a backup does not
  /// bring them back.
  Future<String> export() => _db.transaction(() async {
    Future<List<Map<String, dynamic>>> rows<D extends DataClass>(
      TableInfo<Table, D> table,
    ) async => [for (final r in await _db.select(table).get()) r.toJson()];
    return const JsonEncoder.withIndent(' ').convert({
      'app': appId,
      'schemaVersion': schemaVersion,
      'exportedAt': repo.now().toIso8601String(),
      'households': await rows(_db.households),
      'persons': await rows(_db.persons),
      'pets': await rows(_db.pets),
      'items': await rows(_db.items),
      'checklists': await rows(_db.checklistStates),
      'shopping': await rows(_db.shoppingEntries),
      'settings': await rows(_db.settingsRows),
    });
  });

  /// Parses and validates without touching the database.
  static BackupContent parse(String source) {
    try {
      var json = jsonDecode(source) as Map<String, dynamic>;
      if (json['app'] != appId) {
        throw const BackupException(BackupError.invalid, 'app');
      }
      var version = json['schemaVersion'] as int;
      if (version > schemaVersion) {
        throw const BackupException(BackupError.tooNew);
      }
      for (; version < schemaVersion; version++) {
        json = _migrations[version]!(json);
      }
      List<T> list<T>(String key, T Function(Map<String, dynamic>) f) => [
        for (final row in json[key] as List) f(row as Map<String, dynamic>),
      ];
      final content = BackupContent._(
        exportedAt: DateTime.parse(json['exportedAt'] as String),
        households: list('households', Household.fromJson),
        persons: list('persons', Person.fromJson),
        pets: list('pets', Pet.fromJson),
        items: list('items', Item.fromJson),
        checklists: list('checklists', ChecklistState.fromJson),
        shopping: list('shopping', ShoppingEntry.fromJson),
        settings: list('settings', SettingsRow.fromJson),
      );
      _validate(content);
      return content;
    } on BackupException {
      rethrow;
    } catch (e) {
      // Wrong types surface as TypeError, broken JSON as FormatException.
      throw BackupException(BackupError.invalid, e);
    }
  }

  static void _validate(BackupContent c) {
    void check(bool ok, String what) {
      if (!ok) throw BackupException(BackupError.invalid, what);
    }

    check(c.households.length <= 1, 'households');
    for (final h in c.households) {
      check(h.id == householdRowId, 'household id');
      check(
        h.days >= HouseholdProfile.minDays &&
            h.days <= HouseholdProfile.maxDays,
        'days',
      );
      check(c.persons.any((p) => p.deletedAt == null), 'persons');
    }
    check(c.pets.every((p) => p.count > 0), 'pets');
    for (final i in c.items) {
      check(i.name.trim().isNotEmpty, 'item name');
      check(i.packSize.isFinite && i.packSize > 0, 'packSize');
      check(i.packCount > 0, 'packCount');
    }
    for (final e in c.checklists) {
      check(!e.isCustom || (e.title ?? '').isNotEmpty, 'checklist title');
    }
    for (final s in c.settings) {
      check(s.id == settingsRowId, 'settings id');
      AppSettings.fromJson(jsonDecode(s.value) as Map<String, dynamic>);
    }
  }

  Future<void> restore(BackupContent c, ImportMode mode) => _db.transaction(
    () async {
      final local = await repo.readSettings();
      final localHousehold = await _db.select(_db.households).getSingleOrNull();
      final overwrite = mode == ImportMode.overwrite;

      if (overwrite) {
        await _db.delete(_db.items).go();
        await _db.delete(_db.checklistStates).go();
        await _db.delete(_db.shoppingEntries).go();
      }
      await _merge(_db.items, c.items, (r) => r.id, (r) => r.updatedAt);
      await _merge(
        _db.checklistStates,
        c.checklists,
        (r) => r.id,
        (r) => r.updatedAt,
      );
      await _merge(
        _db.shoppingEntries,
        c.shopping,
        (r) => r.id,
        (r) => r.updatedAt,
      );

      // The household is one unit: merging single persons from two devices
      // would count the same people twice.
      final household = c.households.firstOrNull;
      if (household != null &&
          (overwrite ||
              localHousehold == null ||
              household.updatedAt.isAfter(localHousehold.updatedAt))) {
        await _db.delete(_db.households).go();
        await _db.delete(_db.persons).go();
        await _db.delete(_db.pets).go();
        await _db.batch((b) {
          b.insertAll(_db.households, c.households);
          b.insertAll(_db.persons, c.persons);
          b.insertAll(_db.pets, c.pets);
        });
      }

      final settings = c.settings.firstOrNull;
      if (overwrite && settings != null) {
        final imported = AppSettings.fromJson(
          jsonDecode(settings.value) as Map<String, dynamic>,
        );
        // Consent is given on this device, never by a file.
        await repo.updateSettings(
          (_) => imported.copyWith(
            offConsent: () => local.offConsent,
            onboarded: local.onboarded || household != null,
          ),
        );
      } else if (household != null) {
        await repo.updateSettings((s) => s.copyWith(onboarded: true));
      }
    },
  );

  /// Last writer wins per row.
  Future<void> _merge<T extends Table, D extends DataClass>(
    TableInfo<T, D> table,
    List<D> incoming,
    String Function(D) id,
    DateTime Function(D) updatedAt,
  ) async {
    final existing = {
      for (final row in await _db.select(table).get()) id(row): updatedAt(row),
    };
    await _db.batch((b) {
      for (final row in incoming) {
        final mine = existing[id(row)];
        if (mine == null || updatedAt(row).isAfter(mine)) {
          b.insert(
            table,
            row as Insertable<D>,
            mode: InsertMode.insertOrReplace,
          );
        }
      }
    });
  }
}
