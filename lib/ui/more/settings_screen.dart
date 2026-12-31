import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/settings.dart';
import '../../providers.dart';
import '../common.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l;
    final s = ref.watch(appSettingsProvider);
    final allowed = ref.watch(notificationsAllowedProvider).value;
    void update(AppSettings Function(AppSettings) change) =>
        ref.read(repositoryProvider).updateSettings(change);
    final time = TimeOfDay(
      hour: s.notifyMinutes ~/ 60,
      minute: s.notifyMinutes % 60,
    );

    return Scaffold(
      appBar: AppBar(title: Text(l.settings)),
      body: PageBody(
        children: [
          SectionTitle(l.language),
          Wrap(
            spacing: 8,
            children: [
              for (final (code, label) in [
                (null, l.languageSystem),
                ('de', 'Deutsch'),
                ('en', 'English'),
              ])
                ChoiceChip(
                  label: Text(label),
                  selected: s.locale == code,
                  onSelected: (_) =>
                      update((x) => x.copyWith(locale: () => code)),
                ),
            ],
          ),
          SectionTitle(l.reminders),
          if (allowed == false)
            InfoBox(
              l.notificationsDenied,
              icon: Icons.notifications_off_outlined,
              action: TextButton(
                onPressed: () async {
                  final ok = await ref
                      .read(schedulerProvider)!
                      .requestPermission();
                  ref.invalidate(notificationsAllowedProvider);
                  if (!ok && context.mounted) {
                    context.snack(l.notificationsOpenSettings);
                  }
                },
                child: Text(l.allow),
              ),
            ),
          Text(l.leadTimes),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            children: [
              for (final d in {
                ...AppSettings.leadTimeChoices,
                ...s.leadTimes,
              }.toList()..sort())
                FilterChip(
                  label: Text(l.daysCount(d)),
                  selected: s.leadTimes.contains(d),
                  onSelected: (v) => update(
                    (x) => x.copyWith(
                      leadTimes: {
                        ...x.leadTimes.where((e) => e != d),
                        if (v) d,
                      }.toList()..sort((a, b) => b - a),
                    ),
                  ),
                ),
            ],
          ),
          Text(l.leadTimesHint, style: context.text.bodySmall),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l.notifyTime),
            trailing: Text(
              time.format(context),
              style: context.text.titleMedium,
            ),
            onTap: () async {
              final t = await showTimePicker(
                context: context,
                initialTime: time,
              );
              if (t != null) {
                update(
                  (x) => x.copyWith(notifyMinutes: t.hour * 60 + t.minute),
                );
              }
            },
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l.checkTitle),
            subtitle: Text(l.checkSettingHint),
            value: s.checkEnabled,
            onChanged: (v) => update((x) => x.copyWith(checkEnabled: v)),
          ),
          SectionTitle(l.shopping),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l.autoShopping),
            subtitle: Text(l.autoShoppingHint),
            value: s.autoShopping,
            onChanged: (v) => update((x) => x.copyWith(autoShopping: v)),
          ),
          SectionTitle(l.privacy),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l.offTitle),
            subtitle: Text(l.offSettingHint),
            value: s.offConsent ?? false,
            onChanged: (v) => update((x) => x.copyWith(offConsent: () => v)),
          ),
        ],
      ),
    );
  }
}
