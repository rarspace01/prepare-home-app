import 'package:core_calc/core_calc.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../data/repository.dart';
import '../../providers.dart';
import '../common.dart';

class HouseholdScreen extends ConsumerWidget {
  const HouseholdScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(householdProvider).value;
    return Scaffold(
      appBar: AppBar(title: Text(context.l.household)),
      body: data == null
          ? const Center(child: CircularProgressIndicator())
          : _Editor(data),
    );
  }
}

/// Keeps edits locally so that quick taps never race with the database.
class _Editor extends ConsumerStatefulWidget {
  const _Editor(this.initial);

  final HouseholdData initial;

  @override
  ConsumerState<_Editor> createState() => _EditorState();
}

class _EditorState extends ConsumerState<_Editor> {
  late HouseholdData _data = widget.initial;

  @override
  Widget build(BuildContext context) => PageBody(
    children: [
      HouseholdForm(
        data: _data,
        onChanged: (d) {
          setState(() => _data = d);
          if (d.profile.persons.isNotEmpty) {
            ref.read(repositoryProvider).saveHousehold(d);
          }
        },
      ),
    ],
  );
}

class HouseholdForm extends StatelessWidget {
  const HouseholdForm({super.key, required this.data, required this.onChanged});

  final HouseholdData data;
  final ValueChanged<HouseholdData> onChanged;

  void _update({
    List<PersonProfile>? persons,
    List<PetProfile>? pets,
    DietType? diet,
    int? days,
    DwellingType? dwelling,
  }) {
    final p = data.profile;
    onChanged(
      HouseholdData(
        dwelling: dwelling ?? data.dwelling,
        profile: HouseholdProfile(
          persons: persons ?? p.persons,
          pets: pets ?? p.pets,
          diet: diet ?? p.diet,
          days: days ?? p.days,
        ),
      ),
    );
  }

  void _setAgeCount(AgeGroup age, int count) {
    final persons = [...data.profile.persons];
    final current = persons.where((p) => p.ageGroup == age).length;
    if (count > current) {
      persons.add(PersonProfile(age));
    } else {
      persons.removeAt(persons.lastIndexWhere((p) => p.ageGroup == age));
    }
    _update(persons: persons);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final p = data.profile;
    final expecting = [
      for (final (i, person) in p.persons.indexed)
        if (person.ageGroup.canBePregnant) (i, person),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(l.persons),
        if (p.persons.isEmpty)
          Text(l.needOnePerson, style: TextStyle(color: context.colors.error)),
        for (final age in [
          AgeGroup.adult,
          AgeGroup.senior,
          AgeGroup.teen,
          AgeGroup.preteen,
          AgeGroup.child,
          AgeGroup.preschool,
          AgeGroup.toddler,
          AgeGroup.infant,
        ])
          CountStepper(
            label: l.age(age),
            value: p.persons.where((x) => x.ageGroup == age).length,
            max: 20,
            onChanged: (v) => _setAgeCount(age, v),
          ),
        if (p.persons.any((x) => x.ageGroup == AgeGroup.infant))
          InfoBox(l.infantHint),
        if (expecting.isNotEmpty)
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text(l.pregnancyTitle),
            children: [
              for (final (n, (i, person)) in expecting.indexed)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('${l.age(person.ageGroup)} · ${n + 1}'),
                  subtitle: Wrap(
                    spacing: 8,
                    children: [
                      FilterChip(
                        label: Text(l.pregnant),
                        selected: person.isPregnant,
                        onSelected: (v) => _update(
                          persons: [...p.persons]
                            ..[i] = PersonProfile(
                              person.ageGroup,
                              isPregnant: v,
                              isBreastfeeding: person.isBreastfeeding,
                            ),
                        ),
                      ),
                      FilterChip(
                        label: Text(l.breastfeeding),
                        selected: person.isBreastfeeding,
                        onSelected: (v) => _update(
                          persons: [...p.persons]
                            ..[i] = PersonProfile(
                              person.ageGroup,
                              isPregnant: person.isPregnant,
                              isBreastfeeding: v,
                            ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        SectionTitle(l.pets),
        for (final type in PetType.values)
          CountStepper(
            label: l.pet(type),
            value: p.pets
                .where((x) => x.type == type)
                .fold(0, (s, x) => s + x.count),
            max: 50,
            onChanged: (v) => _update(
              pets: [
                ...p.pets.where((x) => x.type != type),
                if (v > 0) PetProfile(type, v),
              ],
            ),
          ),
        SectionTitle(l.dietTitle),
        Wrap(
          spacing: 8,
          children: [
            for (final diet in DietType.values)
              ChoiceChip(
                label: Text(l.diet(diet)),
                selected: p.diet == diet,
                onSelected: (_) => _update(diet: diet),
              ),
          ],
        ),
        if (p.diet == DietType.vegan) InfoBox(l.veganHint),
        SectionTitle(l.dwellingTitle),
        Wrap(
          spacing: 8,
          children: [
            for (final d in DwellingType.values)
              ChoiceChip(
                label: Text(
                  d == DwellingType.house ? l.dwellingHouse : l.dwellingFlat,
                ),
                selected: data.dwelling == d,
                onSelected: (_) => _update(dwelling: d),
              ),
          ],
        ),
        SectionTitle(l.periodTitle(p.days)),
        Slider(
          value: p.days.toDouble(),
          min: HouseholdProfile.minDays.toDouble(),
          max: HouseholdProfile.maxDays.toDouble(),
          divisions: HouseholdProfile.maxDays - HouseholdProfile.minDays,
          label: l.daysCount(p.days),
          semanticFormatterCallback: (v) => l.daysCount(v.round()),
          onChanged: (v) => _update(days: v.round()),
        ),
        Text(l.periodHint, style: context.text.bodySmall),
      ],
    );
  }
}
