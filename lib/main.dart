import 'dart:convert';

import 'package:core_calc/core_calc.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'data/database.dart';
import 'data/repository.dart';
import 'domain/content.dart';
import 'providers.dart';
import 'services/notifications.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final repository = Repository(AppDatabase());
  final needTable = await loadNeedTable();
  final content = await AppContent.load(rootBundle);
  final settings = await repository.readSettings();
  final scheduler = ReminderScheduler();
  final router = createRouter(onboarded: settings.onboarded);
  runApp(
    ProviderScope(
      overrides: [
        repositoryProvider.overrideWithValue(repository),
        needTableProvider.overrideWithValue(needTable),
        contentProvider.overrideWithValue(content),
        schedulerProvider.overrideWithValue(scheduler),
      ],
      child: VorratswachtApp(router: router),
    ),
  );
}

Future<NeedTable> loadNeedTable() async => NeedTable.fromJson(
  jsonDecode(
    await rootBundle.loadString('packages/core_calc/assets/need_table_v1.json'),
  ) as Map<String, dynamic>,
);
