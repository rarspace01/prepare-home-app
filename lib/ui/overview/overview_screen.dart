import 'package:core_calc/core_calc.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/settings.dart';
import '../../domain/stock_rules.dart';
import '../../providers.dart';
import '../common.dart';

/// The half-yearly check stays on the start screen for 30 days or until done.
bool isCheckOpen(AppSettings s, DateTime today) {
  if (!s.checkEnabled) return false;
  final last = previousCheckDate(today);
  final done = s.lastCheckDone;
  return daysUntil(today, last) <= 30 && (done == null || done.isBefore(last));
}

class OverviewScreen extends ConsumerWidget {
  const OverviewScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l;
    final reach = ref.watch(reachProvider);
    final household = ref.watch(householdProvider).value;
    final settings = ref.watch(appSettingsProvider);
    final today = ref.watch(todayProvider);
    final maxLead = settings.leadTimes.fold(0, (a, b) => a > b ? a : b);
    final entries = ref.watch(dueEntriesProvider);
    final due = [
      for (final e in entries)
        if (e.level(today, 0) != null) e,
    ];
    final soon = [
      for (final e in entries)
        if (e.level(today, maxLead) == DueLevel.soon) e,
    ];
    final denied = ref.watch(notificationsAllowedProvider).value == false;

    return Scaffold(
      appBar: AppBar(title: Text(l.appTitle)),
      body: reach == null || household == null
          ? const Center(child: CircularProgressIndicator())
          : PageBody(
              children: [
                _ReachCard(reach, household.profile),
                if (isCheckOpen(settings, today))
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.fact_check_outlined),
                      title: Text(l.checkTitle),
                      subtitle: Text(l.checkDueText),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => context.push('/check'),
                    ),
                  ),
                SectionTitle(l.due),
                if (denied)
                  InfoBox(
                    l.notificationsDenied,
                    icon: Icons.notifications_off_outlined,
                  ),
                if (due.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(4),
                    child: Text(l.nothingDue),
                  )
                else
                  Card(
                    child: Column(children: [for (final e in due) DueTile(e)]),
                  ),
                if (soon.isNotEmpty) ...[
                  SectionTitle(l.soon),
                  Card(
                    child: Column(
                      children: [for (final e in soon.take(8)) DueTile(e)],
                    ),
                  ),
                  if (soon.length > 8)
                    TextButton(
                      onPressed: () => context.go('/stock'),
                      child: Text(l.showAllCount(soon.length)),
                    ),
                ],
                SectionTitle(l.stockByGroup),
                Card(
                  child: Column(
                    children: [
                      for (final g in reach.groups)
                        GroupProgress(g, diet: household.profile.diet),
                    ],
                  ),
                ),
                if (ref
                    .watch(needTableProvider)
                    .hasUnofficialParts(household.profile))
                  InfoBox(l.unofficialHint),
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
                  child: Text(l.disclaimerShort, style: context.text.bodySmall),
                ),
              ],
            ),
    );
  }
}

class _ReachCard extends StatelessWidget {
  const _ReachCard(this.reach, this.profile);

  final Reach reach;
  final HouseholdProfile profile;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final limiting = reach.limiting;
    final onColor = context.colors.onPrimaryContainer;
    final name = limiting == null ? '' : l.group(limiting.group, profile.diet);
    return Card.filled(
      color: context.colors.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: MergeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l.reachTitle,
                style: context.text.titleMedium?.copyWith(color: onColor),
              ),
              Text(
                l.daysCount(reach.days),
                key: const Key('reach-days'),
                style: context.text.displayMedium?.copyWith(
                  color: onColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(l.reachGoal(profile.days), style: TextStyle(color: onColor)),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    reach.isComplete
                        ? Icons.check_circle_outline
                        : Icons.report_outlined,
                    color: onColor,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      reach.isComplete ? l.goalReached : l.limitedBy(name),
                      key: const Key('reach-limit'),
                      style: context.text.bodyLarge?.copyWith(color: onColor),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class GroupProgress extends StatelessWidget {
  const GroupProgress(this.reach, {super.key, required this.diet});

  final GroupReach reach;
  final DietType diet;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final g = reach.group;
    final days = (reach.days + 1e-9).floor();
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        child: Row(
          children: [
            Icon(groupIcon(g), color: context.colors.primary),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l.group(g, diet), style: context.text.titleSmall),
                  const SizedBox(height: 6),
                  ExcludeSemantics(
                    child: LinearProgressIndicator(
                      value: reach.progress,
                      minHeight: 8,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${l.haveOfNeed(context.amount(reach.stock, g), context.amount(reach.target, g))} · ${l.daysCount(days)}',
                    style: context.text.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class DueTile extends ConsumerWidget {
  const DueTile(this.entry, {super.key});

  final DueEntry entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l;
    final today = ref.watch(todayProvider);
    final style = dueStyle(context, entry.level(today, 3650));
    final kind = entry.checklistId != null
        ? l.checklist
        : entry.isUseBy
        ? l.useBy
        : l.bestBefore;
    return ListTile(
      leading: Icon(style.icon, color: style.color),
      title: Text(entry.title),
      subtitle: Text(
        '$kind ${context.date(entry.date)} · '
        '${l.daysLeftText(daysUntil(entry.date, today))}',
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => context.push(
        entry.checklistId != null
            ? '/checklist/${entry.checklistId}'
            : '/item/${entry.id}',
      ),
    );
  }
}
