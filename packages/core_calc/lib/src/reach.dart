import 'dart:math' as math;

import 'models.dart';

class GroupReach {
  const GroupReach({
    required this.group,
    required this.stock,
    required this.dailyNeed,
    required this.targetDays,
  });

  final FoodGroup group;

  /// Usable stock in kg or l.
  final double stock;
  final double dailyNeed;
  final int targetDays;

  double get target => dailyNeed * targetDays;
  double get days => stock / dailyNeed;
  double get progress => math.min(1, stock / target);

  /// Missing amount up to the target; differences below 1 g / 1 ml are noise.
  double get gap {
    final missing = target - stock;
    return missing < 0.001 ? 0 : missing;
  }
}

class Reach {
  const Reach(this.groups);

  /// All groups the household actually needs, in enum order.
  final List<GroupReach> groups;

  GroupReach? get limiting =>
      groups.isEmpty ? null : groups.reduce((a, b) => b.days < a.days ? b : a);

  /// Full days covered. The epsilon keeps 20 l / 2 l from becoming 9 days.
  int get days => limiting == null ? 0 : (limiting!.days + 1e-9).floor();

  bool get isComplete => groups.isNotEmpty && groups.every((g) => g.gap == 0);
}

Reach computeReach({
  required Map<FoodGroup, double> dailyNeed,
  required Map<FoodGroup, double> stock,
  required int targetDays,
}) => Reach([
  for (final group in FoodGroup.values)
    if ((dailyNeed[group] ?? 0) > 0)
      GroupReach(
        group: group,
        stock: stock[group] ?? 0,
        dailyNeed: dailyNeed[group]!,
        targetDays: targetDays,
      ),
]);
