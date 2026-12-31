import 'package:core_calc/core_calc.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../domain/stock_rules.dart';
import '../l10n/app_localizations.dart';

export '../l10n/app_localizations.dart';

extension ContextX on BuildContext {
  L10n get l => L10n.of(this);
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get text => Theme.of(this).textTheme;
  String get languageCode => Localizations.localeOf(this).languageCode;

  String date(DateTime d) => DateFormat.yMMMd(languageCode).format(d);

  String number(num v, {int digits = 1}) => (NumberFormat.decimalPattern(
    languageCode,
  )..maximumFractionDigits = digits).format(v);

  /// kg or l, two decimals below ten.
  String amount(double v, FoodGroup g) =>
      '${number(v, digits: v < 10 ? 2 : 1)} ${g.isLiquid ? 'l' : 'kg'}';

  /// Missing amounts are rounded up so that buying them closes the gap.
  String gapAmount(double v, FoodGroup g) =>
      amount((v * 100 - 1e-6).ceil() / 100, g);

  void snack(String message, {SnackBarAction? action}) {
    ScaffoldMessenger.of(this)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          action: action,
          persist: false,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }
}

extension Labels on L10n {
  String group(FoodGroup g, [DietType diet = DietType.standard]) => switch (g) {
    FoodGroup.water => groupWater,
    FoodGroup.cereals => groupCereals,
    FoodGroup.vegetables => groupVegetables,
    FoodGroup.fruit => groupFruit,
    FoodGroup.dairy => diet == DietType.vegan ? groupDairyVegan : groupDairy,
    FoodGroup.protein => switch (diet) {
      DietType.standard => groupProtein,
      DietType.vegetarian => groupProteinVegetarian,
      DietType.vegan => groupProteinVegan,
    },
    FoodGroup.fats => groupFats,
    FoodGroup.petFood => groupPetFood,
  };

  String age(AgeGroup a) => switch (a) {
    AgeGroup.infant => ageInfant,
    AgeGroup.toddler => ageToddler,
    AgeGroup.preschool => agePreschool,
    AgeGroup.child => ageChild,
    AgeGroup.preteen => agePreteen,
    AgeGroup.teen => ageTeen,
    AgeGroup.adult => ageAdult,
    AgeGroup.senior => ageSenior,
  };

  String diet(DietType d) => switch (d) {
    DietType.standard => dietStandard,
    DietType.vegetarian => dietVegetarian,
    DietType.vegan => dietVegan,
  };

  String pet(PetType p) => switch (p) {
    PetType.dog => petDog,
    PetType.cat => petCat,
    PetType.smallMammal => petSmall,
    PetType.bird => petBird,
  };

  String dateTypeLabel(DateType d) => d == DateType.useBy ? useBy : bestBefore;

  /// "expired 3 days ago", "today", "in 5 days".
  String daysLeftText(int days) => days < 0
      ? expiredSince(-days)
      : days == 0
      ? expiresToday
      : expiresIn(days);
}

IconData groupIcon(FoodGroup g) => switch (g) {
  FoodGroup.water => Icons.water_drop_outlined,
  FoodGroup.cereals => Icons.bakery_dining_outlined,
  FoodGroup.vegetables => Icons.eco_outlined,
  FoodGroup.fruit => Icons.local_florist_outlined,
  FoodGroup.dairy => Icons.local_drink_outlined,
  FoodGroup.protein => Icons.egg_outlined,
  FoodGroup.fats => Icons.opacity_outlined,
  FoodGroup.petFood => Icons.pets_outlined,
};

/// Icon and colour for a due level; never colour alone.
({IconData icon, Color color}) dueStyle(
  BuildContext context,
  DueLevel? level,
) => switch (level) {
  DueLevel.expired => (icon: Icons.error_outline, color: context.colors.error),
  DueLevel.today => (icon: Icons.today, color: context.colors.error),
  DueLevel.soon => (icon: Icons.schedule, color: context.colors.tertiary),
  null => (icon: Icons.event_outlined, color: context.colors.onSurfaceVariant),
};

/// Scrollable page body with a readable maximum width.
class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.children, this.bottom = 24});

  final List<Widget> children;
  final double bottom;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final side = ((constraints.maxWidth - 720) / 2).clamp(16.0, 4000.0);
      return ListView(
        padding: EdgeInsets.fromLTRB(side, 8, side, bottom),
        children: children,
      );
    },
  );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 4, 6),
      child: Text(text, style: context.text.titleMedium),
    ),
  );
}

class InfoBox extends StatelessWidget {
  const InfoBox(
    this.message, {
    super.key,
    this.icon = Icons.info_outline,
    this.action,
  });

  final String message;
  final IconData icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Card.filled(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: context.colors.onSurfaceVariant),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [Text(message), ?action],
            ),
          ),
        ],
      ),
    ),
  );
}

class EmptyHint extends StatelessWidget {
  const EmptyHint({super.key, required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
    child: Column(
      children: [
        Icon(icon, size: 48, color: context.colors.outline),
        const SizedBox(height: 12),
        Text(message, textAlign: TextAlign.center),
      ],
    ),
  );
}

/// Minus / value / plus with labels for screen readers.
class CountStepper extends StatelessWidget {
  const CountStepper({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max = 999,
  });

  final String label;
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: Text(label, style: context.text.bodyLarge)),
      IconButton.filledTonal(
        tooltip: context.l.lessOf(label),
        onPressed: value > min ? () => onChanged(value - 1) : null,
        icon: const Icon(Icons.remove),
      ),
      ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 44),
        child: Text(
          '$value',
          textAlign: TextAlign.center,
          style: context.text.titleMedium,
          semanticsLabel: '$label: $value',
        ),
      ),
      IconButton.filledTonal(
        tooltip: context.l.moreOf(label),
        onPressed: value < max ? () => onChanged(value + 1) : null,
        icon: const Icon(Icons.add),
      ),
    ],
  );
}

/// Date picker working on UTC calendar days.
Future<DateTime?> pickDay(BuildContext context, DateTime? initial) async {
  final now = dayOf(DateTime.now());
  final first = DateTime(now.year - 20);
  final start = initial ?? now.add(const Duration(days: 180));
  final picked = await showDatePicker(
    context: context,
    initialDate: start.isBefore(first) ? first : start,
    firstDate: first,
    lastDate: DateTime(now.year + 73),
  );
  return picked == null ? null : dayOf(picked);
}

Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(child: Text(message)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;
