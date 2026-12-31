import 'package:core_calc/core_calc.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:vorratswacht/app.dart';
import 'package:vorratswacht/data/database.dart';
import 'package:vorratswacht/data/repository.dart';

/// In-memory repository whose clock advances with every call, so that
/// "last writer wins" is deterministic.
Repository testRepository({DateTime? start}) {
  // Every test database has its own in-memory executor.
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  var now = start ?? DateTime.utc(2026, 12, 1);
  return Repository(
    AppDatabase(NativeDatabase.memory()),
    clock: () => now = now.add(const Duration(seconds: 1)),
  );
}

Item testItem({
  String id = 'i1',
  String name = 'Nudeln',
  FoodGroup group = FoodGroup.cereals,
  double size = 500,
  PackUnit unit = PackUnit.g,
  int count = 1,
  DateTime? date,
  DateType dateType = DateType.bestBefore,
}) => Item(
  id: id,
  updatedAt: DateTime.utc(2026),
  createdAt: DateTime.utc(2026),
  name: name,
  groupId: group,
  packSize: size,
  unit: unit,
  packCount: count,
  date: date,
  dateType: dateType,
  note: '',
  source: ItemSource.manual,
).copyWith(deletedAt: const Value(null));

/// One-shot reads; `watch().first` would never finish in fake async.
Future<List<Item>> liveItems(Repository r) async => [
  for (final i in await r.db.select(r.db.items).get())
    if (i.deletedAt == null) i,
];

Future<List<ShoppingEntry>> liveShopping(Repository r) async => [
  for (final e in await r.db.select(r.db.shoppingEntries).get())
    if (e.deletedAt == null) e,
];

GoRouter createRouterOf(WidgetTester tester) =>
    tester.widget<VorratswachtApp>(find.byType(VorratswachtApp)).router;
