import 'package:core_calc/core_calc.dart';

import '../data/database.dart';

extension ItemRules on Item {
  /// Amount per package in kg or l.
  double get packBase => packSize * unit.toBase;
  double get totalBase => packBase * packCount;

  int? daysLeft(DateTime today) =>
      date == null ? null : daysUntil(date!, today);

  /// The printed day itself is still fine.
  bool isExpired(DateTime today) => (daysLeft(today) ?? 0) < 0;

  /// Past its best-before date food is usually still edible and keeps counting;
  /// past its use-by date it does not.
  bool isUsable(DateTime today) =>
      dateType == DateType.bestBefore || !isExpired(today);
}

Map<FoodGroup, double> usableStock(Iterable<Item> items, DateTime today) {
  final stock = <FoodGroup, double>{};
  for (final item in items) {
    if (!item.isUsable(today)) continue;
    stock.update(
      item.groupId,
      (v) => v + item.totalBase,
      ifAbsent: () => item.totalBase,
    );
  }
  return stock;
}

enum DueLevel { expired, today, soon }

/// Something with an expiry date: a stock item or a checklist entry.
class DueEntry {
  const DueEntry({
    required this.id,
    required this.title,
    required this.date,
    required this.isUseBy,
    this.checklistId,
  });

  final String id;
  final String title;
  final DateTime date;
  final bool isUseBy;

  /// Set if this is a checklist entry.
  final String? checklistId;

  DueLevel? level(DateTime today, int maxLead) {
    final left = daysUntil(date, today);
    if (left < 0) return DueLevel.expired;
    if (left == 0) return DueLevel.today;
    return left <= maxLead ? DueLevel.soon : null;
  }
}
