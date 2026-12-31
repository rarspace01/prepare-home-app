import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/repository.dart';
import '../providers.dart';
import 'common.dart';
import 'more/household_screen.dart';

class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key});

  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<WelcomeScreen> {
  HouseholdData _data = HouseholdData.initial;

  Future<void> _finish() async {
    final repo = ref.read(repositoryProvider);
    await repo.saveHousehold(_data);
    await repo.updateSettings((s) => s.copyWith(onboarded: true));
    if (!mounted) return;
    final container = ProviderScope.containerOf(context, listen: false);
    context.go('/');
    await askForNotifications(container);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    return Scaffold(
      body: SafeArea(
        child: PageBody(
          children: [
            const SizedBox(height: 24),
            Icon(Icons.shield, size: 56, color: context.colors.primary),
            const SizedBox(height: 12),
            Text(
              l.welcomeTitle,
              textAlign: TextAlign.center,
              style: context.text.headlineSmall,
            ),
            const SizedBox(height: 8),
            Text(l.welcomeText, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            InfoBox(l.disclaimer),
            HouseholdForm(
              data: _data,
              onChanged: (d) => setState(() => _data = d),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _data.profile.persons.isEmpty ? null : _finish,
              child: Text(l.start),
            ),
            TextButton(
              onPressed: () => context.push('/backup'),
              child: Text(l.restoreInstead),
            ),
          ],
        ),
      ),
    );
  }
}
