import 'dart:async';

import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'domain/reminder_plan.dart';
import 'l10n/app_localizations.dart';
import 'providers.dart';
import 'services/notifications.dart';
import 'ui/lists/checklist_screen.dart';
import 'ui/lists/lists_screen.dart';
import 'ui/more/about_screen.dart';
import 'ui/more/backup_screen.dart';
import 'ui/more/check_screen.dart';
import 'ui/more/guide_screen.dart';
import 'ui/more/household_screen.dart';
import 'ui/more/more_screen.dart';
import 'ui/more/settings_screen.dart';
import 'ui/overview/overview_screen.dart';
import 'ui/shell.dart';
import 'ui/stock/item_form_screen.dart';
import 'ui/stock/scanner_screen.dart';
import 'ui/stock/stock_screen.dart';
import 'ui/welcome_screen.dart';

GoRouter createRouter({required bool onboarded}) {
  final root = GlobalKey<NavigatorState>();
  GoRoute page(String path, Widget Function(GoRouterState) build) => GoRoute(
    path: path,
    parentNavigatorKey: root,
    builder: (_, state) => build(state),
  );
  StatefulShellBranch tab(String path, Widget child) => StatefulShellBranch(
    routes: [GoRoute(path: path, builder: (_, _) => child)],
  );
  return GoRouter(
    navigatorKey: root,
    initialLocation: onboarded ? '/' : '/welcome',
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => AppShell(shell: shell),
        branches: [
          tab('/', const OverviewScreen()),
          tab('/stock', const StockScreen()),
          tab('/lists', const ListsScreen()),
          tab('/more', const MoreScreen()),
        ],
      ),
      page('/welcome', (_) => const WelcomeScreen()),
      page(
        '/item/new',
        (s) =>
            ItemFormScreen(draft: s.extra as ItemDraft? ?? const ItemDraft()),
      ),
      page('/item/:id', (s) => ItemFormScreen(itemId: s.pathParameters['id'])),
      page('/scan', (_) => const ScannerScreen()),
      page(
        '/checklist/:id',
        (s) => ChecklistScreen(listId: s.pathParameters['id']!),
      ),
      page('/household', (_) => const HouseholdScreen()),
      page('/check', (_) => const CheckScreen()),
      page('/guide', (_) => const GuideScreen()),
      page('/settings', (_) => const SettingsScreen()),
      page('/backup', (_) => const BackupScreen()),
      page('/about', (_) => const AboutScreen()),
    ],
  );
}

class VorratswachtApp extends ConsumerStatefulWidget {
  const VorratswachtApp({super.key, required this.router});

  final GoRouter router;

  @override
  ConsumerState<VorratswachtApp> createState() => _VorratswachtAppState();
}

class _VorratswachtAppState extends ConsumerState<VorratswachtApp>
    with WidgetsBindingObserver {
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_startScheduler());
  }

  Future<void> _startScheduler() async {
    final scheduler = ref.read(schedulerProvider);
    if (scheduler == null) return;
    await scheduler.init(onOpen: () => widget.router.go('/'));
    if (!mounted) return;
    ref
      ..listenManual(itemsProvider, (_, _) => _replan())
      ..listenManual(checklistsProvider, (_, _) => _replan())
      ..listenManual(appSettingsProvider, (_, _) => _replan())
      ..listenManual(languageProvider, (_, _) => _replan())
      ..listenManual(todayProvider, (_, _) => _replan())
      ..listenManual(notificationsAllowedProvider, (_, _) => _replan());
    _replan();
  }

  /// Collects bursts of changes into a single rescheduling.
  void _replan() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 600), () {
      if (!mounted || !ref.read(itemsProvider).hasValue) return;
      final entries = ref.read(dueEntriesProvider);
      final settings = ref.read(appSettingsProvider);
      final today = ref.read(todayProvider);
      if (!settings.onboarded) return;
      unawaited(
        ref
            .read(schedulerProvider)!
            .apply(
              planReminders(
                entries: entries,
                settings: settings,
                now: DateTime.now(),
                maxCount: ReminderScheduler.maxPending,
              ),
              lookupL10n(Locale(ref.read(languageProvider))),
              badgeNow: entries.where((e) => e.level(today, 0) != null).length,
            ),
      );
    });
  }

  @override
  void didChangeLocales(List<Locale>? locales) =>
      ref.invalidate(languageProvider);

  @override
  void dispose() {
    _debounce?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  ThemeData _theme(Brightness brightness) => ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xFF1F6F5C),
      brightness: brightness,
    ),
    cardTheme: const CardThemeData(margin: EdgeInsets.symmetric(vertical: 6)),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
    ),
  );

  @override
  Widget build(BuildContext context) => MaterialApp.router(
    routerConfig: widget.router,
    onGenerateTitle: (context) => L10n.of(context).appTitle,
    debugShowCheckedModeBanner: false,
    theme: _theme(Brightness.light),
    darkTheme: _theme(Brightness.dark),
    locale: Locale(ref.watch(languageProvider)),
    supportedLocales: L10n.supportedLocales,
    localizationsDelegates: const [
      L10n.delegate,
      ...GlobalMaterialLocalizations.delegates,
      GlobalWidgetsLocalizations.delegate,
    ],
  );
}
