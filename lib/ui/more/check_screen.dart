import 'package:core_calc/core_calc.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/stock_rules.dart';
import '../../providers.dart';
import '../common.dart';

class CheckScreen extends ConsumerWidget {
  const CheckScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l;
    final today = ref.watch(todayProvider);
    final settings = ref.watch(appSettingsProvider);
    final profile = ref.watch(householdProvider).value?.profile;
    final reach = ref.watch(reachProvider);
    final items = ref.watch(itemsProvider).value ?? const [];
    if (profile == null || reach == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final maxLead = settings.leadTimes.fold(0, (a, b) => a > b ? a : b);
    final levels = [
      for (final e in ref.watch(dueEntriesProvider)) e.level(today, maxLead),
    ];
    final expired = levels.where((x) => x == DueLevel.expired).length;
    final soon = levels.nonNulls.length - expired;
    final undated = items.where((i) => i.date == null).length;
    final openTasks = ref
        .watch(checklistsProvider)
        .fold(0, (s, c) => s + c.items.length - c.done);
    final pets = profile.pets.fold(0, (s, p) => s + p.count);

    Widget point(
      String title,
      String result,
      bool? ok,
      VoidCallback onTap,
    ) => Card(
      child: ListTile(
        leading: Icon(switch (ok) {
          true => Icons.check_circle_outline,
          false => Icons.error_outline,
          null => Icons.help_outline,
        }, color: ok == false ? context.colors.error : context.colors.primary),
        title: Text(title),
        subtitle: Text(result),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );

    return Scaffold(
      appBar: AppBar(title: Text(l.checkTitle)),
      body: PageBody(
        children: [
          Text(l.checkIntro),
          const SizedBox(height: 8),
          point(
            l.checkHousehold,
            '${l.personsCount(profile.persons.length)} · ${l.petsCount(pets)}',
            null,
            () => context.push('/household'),
          ),
          point(
            l.checkReach,
            '${l.daysCount(reach.days)} · ${l.reachGoal(profile.days)}',
            reach.isComplete,
            () => context.go('/'),
          ),
          point(
            l.checkDue,
            l.checkDueResult(expired, soon),
            expired + soon == 0,
            () => context.go('/'),
          ),
          point(
            l.checkUndated,
            l.itemsWithoutDate(undated),
            undated == 0,
            () => context.go('/stock'),
          ),
          point(
            l.checkTasks,
            l.openTasks(openTasks),
            openTasks == 0,
            () => context.go('/lists'),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () async {
              await ref
                  .read(repositoryProvider)
                  .updateSettings((s) => s.copyWith(lastCheckDone: today));
              if (context.mounted) context.snack(l.checkDone);
            },
            icon: const Icon(Icons.done_all),
            label: Text(l.checkFinish),
          ),
          const SizedBox(height: 12),
          Text(
            [
              if (settings.lastCheckDone != null)
                l.lastCheck(context.date(settings.lastCheckDone!)),
              l.nextCheck(
                context.date(nextCheckDate(today.add(const Duration(days: 1)))),
              ),
            ].join('\n'),
            style: context.text.bodySmall,
          ),
        ],
      ),
    );
  }
}
