import 'package:core_calc/core_calc.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../domain/stock_rules.dart';
import '../../providers.dart';
import '../common.dart';
import 'barcode_flow.dart';
import 'item_form_screen.dart';

enum StockSort { date, group, name }

class StockScreen extends ConsumerStatefulWidget {
  const StockScreen({super.key});

  @override
  ConsumerState<StockScreen> createState() => _StockScreenState();
}

class _StockScreenState extends ConsumerState<StockScreen> {
  FoodGroup? _group;
  StockSort _sort = StockSort.date;

  static int _byDate(Item a, Item b) => a.date == null
      ? (b.date == null ? 0 : 1)
      : b.date == null
      ? -1
      : a.date!.compareTo(b.date!);

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final all = ref.watch(itemsProvider).value;
    final diet =
        ref.watch(householdProvider).value?.profile.diet ?? DietType.standard;
    final items = [
      for (final i in all ?? const <Item>[])
        if (_group == null || i.groupId == _group) i,
    ];
    // Items arrive sorted by name, which stays the tie-breaker.
    final order = {for (final (n, i) in items.indexed) i.id: n};
    items.sort((a, b) {
      final c = switch (_sort) {
        StockSort.name => 0,
        StockSort.date => _byDate(a, b),
        StockSort.group => a.groupId.index - b.groupId.index,
      };
      return c != 0 ? c : order[a.id]! - order[b.id]!;
    });

    return Scaffold(
      appBar: AppBar(
        title: Text(l.tabStock),
        actions: [
          IconButton(
            tooltip: l.scanBarcode,
            onPressed: () => startBarcodeFlow(context, ref),
            icon: const Icon(Icons.qr_code_scanner),
          ),
          PopupMenuButton<StockSort>(
            tooltip: l.sort,
            icon: const Icon(Icons.sort),
            initialValue: _sort,
            onSelected: (v) => setState(() => _sort = v),
            itemBuilder: (_) => [
              PopupMenuItem(value: StockSort.date, child: Text(l.sortDate)),
              PopupMenuItem(value: StockSort.group, child: Text(l.sortGroup)),
              PopupMenuItem(value: StockSort.name, child: Text(l.sortName)),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'add-item',
        onPressed: () =>
            context.push('/item/new', extra: ItemDraft(group: _group)),
        icon: const Icon(Icons.add),
        label: Text(l.addItem),
      ),
      body: all == null
          ? const Center(child: CircularProgressIndicator())
          : all.isEmpty
          ? PageBody(
              children: [
                EmptyHint(
                  icon: Icons.inventory_2_outlined,
                  message: l.stockEmpty,
                ),
              ],
            )
          : PageBody(
              bottom: 96,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final g in FoodGroup.values)
                      if (g == _group || all.any((i) => i.groupId == g))
                        FilterChip(
                          label: Text(l.group(g, diet)),
                          selected: _group == g,
                          onSelected: (v) =>
                              setState(() => _group = v ? g : null),
                        ),
                  ],
                ),
                const SizedBox(height: 8),
                for (final item in items)
                  ItemTile(item, key: ValueKey(item.id)),
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(l.swipeHint, style: context.text.bodySmall),
                ),
              ],
            ),
    );
  }
}

Future<void> consumeWithUndo(
  BuildContext context,
  WidgetRef ref,
  Item item,
  int packs,
) async {
  final l = context.l;
  final repo = ref.read(repositoryProvider);
  final messenger = ScaffoldMessenger.of(context);
  final shoppingId = await repo.consume(
    item,
    packs,
    addToShopping: ref.read(appSettingsProvider).autoShopping,
  );
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        persist: false,
        behavior: SnackBarBehavior.floating,
        content: Text(l.consumed(packs, item.name)),
        action: SnackBarAction(
          label: l.undo,
          onPressed: () async {
            await repo.saveItem(item);
            if (shoppingId != null) await repo.deleteShopping(shoppingId);
          },
        ),
      ),
    );
}

enum _Action { one, some, all, edit, delete }

class ItemTile extends ConsumerWidget {
  const ItemTile(this.item, {super.key});

  final Item item;

  Future<void> _run(BuildContext context, WidgetRef ref, _Action action) async {
    switch (action) {
      case _Action.one:
        await consumeWithUndo(context, ref, item, 1);
      case _Action.all:
        await consumeWithUndo(context, ref, item, item.packCount);
      case _Action.some:
        final n = await showDialog<int>(
          context: context,
          builder: (_) => _CountDialog(item),
        );
        if (n != null && context.mounted) {
          await consumeWithUndo(context, ref, item, n);
        }
      case _Action.edit:
        await context.push('/item/${item.id}');
      case _Action.delete:
        final repo = ref.read(repositoryProvider);
        await repo.deleteItem(item);
        if (context.mounted) {
          context.snack(
            context.l.deletedName(item.name),
            action: SnackBarAction(
              label: context.l.undo,
              onPressed: () => repo.saveItem(item),
            ),
          );
        }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l;
    final today = ref.watch(todayProvider);
    final leads = ref.watch(appSettingsProvider).leadTimes;
    final maxLead = leads.fold(0, (a, b) => a > b ? a : b);
    final left = item.daysLeft(today);
    final several = item.packCount > 1;
    final level = item.date == null
        ? null
        : DueEntry(
            id: item.id,
            title: item.name,
            date: item.date!,
            isUseBy: item.dateType == DateType.useBy,
          ).level(today, maxLead);
    final style = dueStyle(context, level);

    List<PopupMenuEntry<_Action>> menu(BuildContext _) => [
      PopupMenuItem(value: _Action.one, child: Text(l.consumeOne)),
      if (several) ...[
        PopupMenuItem(value: _Action.some, child: Text(l.consumeSome)),
        PopupMenuItem(value: _Action.all, child: Text(l.consumeAll)),
      ],
      PopupMenuItem(value: _Action.edit, child: Text(l.edit)),
      PopupMenuItem(value: _Action.delete, child: Text(l.delete)),
    ];

    Widget swipe(Alignment alignment, String text) => Container(
      alignment: alignment,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      color: context.colors.secondaryContainer,
      child: Text(
        text,
        style: TextStyle(color: context.colors.onSecondaryContainer),
      ),
    );

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Dismissible(
        key: ValueKey('swipe-${item.id}'),
        direction: several
            ? DismissDirection.horizontal
            : DismissDirection.endToStart,
        background: swipe(Alignment.centerLeft, l.consumeAll),
        secondaryBackground: swipe(Alignment.centerRight, l.consumeOne),
        // The list follows the database, so the tile itself never dismisses.
        confirmDismiss: (direction) async {
          await _run(
            context,
            ref,
            direction == DismissDirection.startToEnd
                ? _Action.all
                : _Action.one,
          );
          return false;
        },
        child: GestureDetector(
          onLongPressStart: (d) async {
            final size = MediaQuery.sizeOf(context);
            final p = d.globalPosition;
            final action = await showMenu<_Action>(
              context: context,
              position: RelativeRect.fromLTRB(
                p.dx,
                p.dy,
                size.width - p.dx,
                size.height - p.dy,
              ),
              items: menu(context),
            );
            if (action != null && context.mounted) {
              await _run(context, ref, action);
            }
          },
          child: ListTile(
            leading: Icon(groupIcon(item.groupId)),
            title: Text(item.name),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${item.packCount} × '
                  '${context.number(item.packSize, digits: 3)} '
                  '${item.unit.name}',
                ),
                Text.rich(
                  TextSpan(
                    children: [
                      WidgetSpan(
                        alignment: PlaceholderAlignment.middle,
                        child: Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: Icon(
                            item.dateType == DateType.useBy && level == null
                                ? Icons.priority_high
                                : style.icon,
                            size: 16,
                            color: style.color,
                          ),
                        ),
                      ),
                      TextSpan(
                        text: item.date == null
                            ? l.noDate
                            : '${l.dateTypeLabel(item.dateType)} '
                                  '${context.date(item.date!)} · '
                                  '${l.daysLeftText(left!)}',
                        style: TextStyle(color: style.color),
                      ),
                    ],
                  ),
                ),
                if (item.isExpired(today))
                  Text(
                    item.isUsable(today) ? l.expiredBestBefore : l.expiredUseBy,
                    style: context.text.bodySmall?.copyWith(
                      fontWeight: item.isUsable(today) ? null : FontWeight.bold,
                    ),
                  ),
                if (item.note.isNotEmpty)
                  Text(item.note, style: context.text.bodySmall),
              ],
            ),
            trailing: PopupMenuButton<_Action>(
              tooltip: l.actionsFor(item.name),
              itemBuilder: menu,
              onSelected: (a) => _run(context, ref, a),
            ),
            onTap: () => _run(context, ref, _Action.edit),
          ),
        ),
      ),
    );
  }
}

class _CountDialog extends StatefulWidget {
  const _CountDialog(this.item);

  final Item item;

  @override
  State<_CountDialog> createState() => _CountDialogState();
}

class _CountDialogState extends State<_CountDialog> {
  int _count = 2;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(context.l.consumeSome),
    content: CountStepper(
      label: context.l.packs,
      value: _count,
      min: 1,
      max: widget.item.packCount,
      onChanged: (v) => setState(() => _count = v),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.l.cancel),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, _count),
        child: Text(context.l.consumeAction),
      ),
    ],
  );
}
