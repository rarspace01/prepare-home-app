import 'dart:convert';

import 'package:core_calc/core_calc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vorratswacht/data/backup.dart';
import 'package:vorratswacht/data/repository.dart';

import 'helpers.dart';

void main() {
  late Repository repo;
  late BackupService backup;
  setUp(() {
    repo = testRepository();
    backup = BackupService(repo);
  });
  tearDown(() => repo.db.close());

  Future<void> fill(Repository r) async {
    await r.saveHousehold(
      const HouseholdData(
        profile: HouseholdProfile(
          persons: [
            PersonProfile(AgeGroup.adult),
            PersonProfile(AgeGroup.child),
          ],
          pets: [PetProfile(PetType.dog, 1)],
          days: 14,
        ),
      ),
    );
    await r.saveItem(testItem(date: DateTime.utc(2027, 5, 1)));
    await r.addShopping('Reis', group: FoodGroup.cereals, qty: '2 kg');
    await r.addCustomChecklist('power', 'Laterne');
    await r.updateSettings(
      (s) => s.copyWith(leadTimes: [60], offConsent: () => true),
    );
  }

  Matcher failsWith(BackupError error) =>
      throwsA(isA<BackupException>().having((e) => e.error, 'error', error));

  test('overwrite restores everything on an empty device', () async {
    await fill(repo);
    final json = await backup.export();

    final other = testRepository();
    addTearDown(other.db.close);
    await other.saveItem(testItem(id: 'old', name: 'Weg damit'));
    await BackupService(other)
        .restore(BackupService.parse(json), ImportMode.overwrite);

    final items = await other.watchItems().first;
    expect(items.single.name, 'Nudeln');
    expect(items.single.date, DateTime.utc(2027, 5, 1));
    expect((await other.watchShopping().first).single.qty, '2 kg');
    expect((await other.watchChecklists().first).single.title, 'Laterne');
    final household = (await other.readHousehold()).profile;
    expect(household.persons, hasLength(2));
    expect(household.days, 14);
    final settings = await other.readSettings();
    expect(settings.leadTimes, [60]);
    expect(settings.onboarded, isTrue);
    expect(settings.offConsent, isNull, reason: 'consent is per device');
  });

  test('merge: last writer wins, nothing is duplicated', () async {
    await fill(repo);
    await repo.saveItem(testItem(id: 'i2', name: 'Alt im Backup'));
    final content = BackupService.parse(await backup.export());

    // Later local changes: i1 is deleted, i2 is renamed, i3 is new.
    await repo.deleteItem((await repo.item('i1'))!);
    await repo.saveItem(testItem(id: 'i2', name: 'Lokal neuer'));
    await repo.saveItem(testItem(id: 'i3', name: 'Nur lokal'));

    await backup.restore(content, ImportMode.merge);
    await backup.restore(content, ImportMode.merge);
    final names = (await repo.watchItems().first).map((i) => i.name);
    expect(names, unorderedEquals(['Lokal neuer', 'Nur lokal']));
    expect((await repo.readHousehold()).profile.persons, hasLength(2));
    expect(await repo.watchShopping().first, hasLength(1));
  });

  test('merge takes over newer entries and tombstones', () async {
    await repo.saveItem(testItem());
    await repo.saveItem(testItem(id: 'i2', name: 'Alt'));
    final other = testRepository(start: DateTime.utc(2026, 12, 20));
    addTearDown(other.db.close);
    await other.saveItem(testItem(id: 'i2', name: 'Neu'));
    await other.saveItem(testItem());
    await other.deleteItem((await other.item('i1'))!);

    await backup.restore(
      BackupService.parse(await BackupService(other).export()),
      ImportMode.merge,
    );
    expect((await repo.watchItems().first).single.name, 'Neu');
  });

  group('validation', () {
    late Map<String, dynamic> json;
    setUp(() async {
      await fill(repo);
      json = jsonDecode(await backup.export()) as Map<String, dynamic>;
    });

    void rejects(String name, void Function(Map<String, dynamic>) change) =>
        test(name, () {
          change(json);
          expect(
            () => BackupService.parse(jsonEncode(json)),
            failsWith(BackupError.invalid),
          );
        });

    test('unchanged file is accepted', () {
      expect(BackupService.parse(jsonEncode(json)).itemCount, 1);
    });
    test('newer schema', () {
      json['schemaVersion'] = 99;
      expect(
        () => BackupService.parse(jsonEncode(json)),
        failsWith(BackupError.tooNew),
      );
    });
    test('not JSON', () {
      for (final text in ['', 'hallo', '[]', '{}', 'null']) {
        expect(() => BackupService.parse(text), failsWith(BackupError.invalid));
      }
    });
    rejects('foreign app', (j) => j['app'] = 'other');
    rejects('missing table', (j) => j.remove('items'));
    rejects('negative size', (j) => (j['items'] as List)[0]['packSize'] = -1);
    rejects('zero packs', (j) => (j['items'] as List)[0]['packCount'] = 0);
    rejects('unknown group', (j) => (j['items'] as List)[0]['groupId'] = 'x');
    rejects('bad date', (j) => (j['items'] as List)[0]['date'] = '1.5.2027');
    rejects('days', (j) => (j['households'] as List)[0]['days'] = 100);
    rejects('nobody home', (j) => j['persons'] = <Object>[]);
  });
}
