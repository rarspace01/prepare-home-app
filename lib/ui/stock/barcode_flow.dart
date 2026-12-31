import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../providers.dart';
import '../../services/open_food_facts.dart';
import '../common.dart';
import 'item_form_screen.dart';

/// Scan, then cache, then (with consent) Open Food Facts, then the form.
/// Every failure still ends in the form, so manual entry always works.
Future<void> startBarcodeFlow(BuildContext context, WidgetRef ref) async {
  final code = await context.push<String>('/scan');
  if (code == null || !context.mounted) return;
  final facts = ref.read(foodFactsProvider);
  final repo = ref.read(repositoryProvider);
  final l = context.l;

  var product = await facts.cached(code);
  String? message;
  if (product == null) {
    var consent = (await repo.readSettings()).offConsent;
    if (consent == null && context.mounted) {
      consent = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(l.offTitle),
          content: SingleChildScrollView(child: Text(l.offQuestion)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l.offDecline),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(l.offAccept),
            ),
          ],
        ),
      );
      if (consent != null) {
        final answer = consent;
        await repo.updateSettings((s) => s.copyWith(offConsent: () => answer));
      }
    }
    if (consent == true) {
      try {
        product = await facts.fetch(code);
      } on LookupException catch (e) {
        message = e.reason == LookupFailure.offline
            ? l.offOffline
            : l.offUnknown;
      }
    } else {
      message = l.offDisabled;
    }
  }
  if (!context.mounted) return;
  if (message != null) context.snack(message);
  await context.push(
    '/item/new',
    extra: ItemDraft(
      name: product?.name ?? '',
      packSize: product?.packSize,
      unit: product?.unit,
      ean: code,
      source: ItemSource.scan,
    ),
  );
}
