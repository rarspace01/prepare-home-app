import 'package:core_calc/core_calc.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/database.dart';
import '../../providers.dart';
import '../common.dart';
import '../stock/item_form_screen.dart';

class ListsScreen extends StatelessWidget {
  const ListsScreen({super.key});

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 2,
    child: Scaffold(
      appBar: AppBar(
        title: Text(context.l.tabLists),
        bottom: TabBar(
          tabs: [
            Tab(text: context.l.checklists),
            Tab(text: context.l.shopping),
          ],
        ),
      ),
      body: const TabBarView(children: [_Checklists(), ShoppingView()]),
    ),
  );
}

IconData checklistIcon(String id) => switch (id) {
  'pharmacy' => Icons.medical_services_outlined,
  'hygiene' => Icons.clean_hands_outlined,
  'power' => Icons.flashlight_on_outlined,
  'documents' => Icons.folder_outlined,
  'luggage' => Icons.backpack_outlined,
  'safety' => Icons.home_outlined,
  _ => Icons.checklist,
};

class _Checklists extends ConsumerWidget {
  const _Checklists();

  @override
  Widget build(BuildContext context, WidgetRef ref) => PageBody(
    children: [
      for (final list in ref.watch(checklistsProvider))
        Card(
          child: ListTile(
            leading: Icon(checklistIcon(list.id)),
            title: Text(list.title),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(context.l.doneOf(list.done, list.items.length)),
                const SizedBox(height: 6),
                ExcludeSemantics(
                  child: LinearProgressIndicator(
                    value: list.items.isEmpty
                        ? 0
                        : list.done / list.items.length,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ],
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/checklist/${list.id}'),
          ),
        ),
    ],
  );
}

class ShoppingView extends ConsumerWidget {
  const ShoppingView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l;
    final repo = ref.read(repositoryProvider);
    final entries = ref.watch(shoppingProvider).value ?? const [];
    final reach = ref.watch(reachProvider);
    final diet =
        ref.watch(householdProvider).value?.profile.diet ?? DietType.standard;
    final gaps = [
      for (final g in reach?.groups ?? const <GroupReach>[])
        if (g.gap > 0) g,
    ];
    final open = entries.where((e) => !e.done).toList();

    String line(ShoppingEntry e) =>
        e.qty.isEmpty ? e.name : '${e.name} (${e.qty})';

    return PageBody(
      children: [
        Row(
          children: [
            Expanded(child: SectionTitle(l.shopping)),
            Builder(
              builder: (context) => IconButton(
                tooltip: l.shareList,
                onPressed: open.isEmpty
                    ? null
                    : () {
                        final box = context.findRenderObject()! as RenderBox;
                        SharePlus.instance.share(
                          ShareParams(
                            text: open.map((e) => '• ${line(e)}').join('\n'),
                            subject: l.shopping,
                            sharePositionOrigin:
                                box.localToGlobal(Offset.zero) & box.size,
                          ),
                        );
                      },
                icon: const Icon(Icons.share_outlined),
              ),
            ),
            IconButton.filledTonal(
              tooltip: l.addEntry,
              onPressed: () async {
                final r = await showDialog<_NewEntry>(
                  context: context,
                  builder: (_) => _EntryDialog(diet),
                );
                if (r != null) {
                  await repo.addShopping(r.name, group: r.group, qty: r.qty);
                }
              },
              icon: const Icon(Icons.add),
            ),
          ],
        ),
        if (entries.isEmpty)
          EmptyHint(
            icon: Icons.shopping_cart_outlined,
            message: l.shoppingEmpty,
          ),
        for (final e in entries)
          Card(
            clipBehavior: Clip.antiAlias,
            child: Dismissible(
              key: ValueKey('shop-${e.id}'),
              background: _SwipeLabel(
                l.moveToStock,
                Alignment.centerLeft,
                context.colors.primaryContainer,
                context.colors.onPrimaryContainer,
              ),
              secondaryBackground: _SwipeLabel(
                l.delete,
                Alignment.centerRight,
                context.colors.errorContainer,
                context.colors.onErrorContainer,
              ),
              confirmDismiss: (d) async {
                if (d == DismissDirection.startToEnd) {
                  _toStock(context, e);
                } else {
                  await _delete(context, ref, e);
                }
                return false;
              },
              child: CheckboxListTile(
                controlAffinity: ListTileControlAffinity.leading,
                value: e.done,
                onChanged: (v) => repo.saveShopping(e.copyWith(done: v)),
                title: Text(
                  e.name,
                  style: e.done
                      ? const TextStyle(decoration: TextDecoration.lineThrough)
                      : null,
                ),
                subtitle: e.qty.isEmpty && e.groupId == null
                    ? null
                    : Text(
                        [
                          if (e.qty.isNotEmpty) e.qty,
                          if (e.groupId != null) l.group(e.groupId!, diet),
                        ].join(' · '),
                      ),
                secondary: PopupMenuButton<VoidCallback>(
                  tooltip: l.actionsFor(e.name),
                  onSelected: (f) => f(),
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: () => _toStock(context, e),
                      child: Text(l.moveToStock),
                    ),
                    PopupMenuItem(
                      value: () => _delete(context, ref, e),
                      child: Text(l.delete),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (entries.isNotEmpty)
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text(l.shoppingSwipeHint, style: context.text.bodySmall),
          ),
        SectionTitle(l.gapTitle),
        if (reach != null && gaps.isEmpty)
          Text(l.gapNone)
        else
          Card(
            child: Column(
              children: [
                for (final g in gaps)
                  ListTile(
                    leading: Icon(groupIcon(g.group)),
                    title: Text(l.group(g.group, diet)),
                    subtitle: Text(
                      l.missing(context.gapAmount(g.gap, g.group)),
                    ),
                    trailing: IconButton(
                      tooltip: l.addNamed(l.group(g.group, diet)),
                      onPressed: () async {
                        final name = l.group(g.group, diet);
                        final qty = context.gapAmount(g.gap, g.group);
                        // One gap entry per group, refreshed on every tap.
                        final existing = entries
                            .where((e) => !e.done && e.name == name)
                            .firstOrNull;
                        if (existing == null) {
                          await repo.addShopping(
                            name,
                            group: g.group,
                            qty: qty,
                          );
                        } else {
                          await repo.saveShopping(existing.copyWith(qty: qty));
                        }
                        if (context.mounted) context.snack(l.addedName(name));
                      },
                      icon: const Icon(Icons.add_shopping_cart),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  void _toStock(BuildContext context, ShoppingEntry e) => context.push(
    '/item/new',
    extra: ItemDraft(name: e.name, group: e.groupId, shoppingId: e.id),
  );

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    ShoppingEntry e,
  ) async {
    final repo = ref.read(repositoryProvider);
    await repo.deleteShopping(e.id);
    if (context.mounted) {
      context.snack(
        context.l.deletedName(e.name),
        action: SnackBarAction(
          label: context.l.undo,
          onPressed: () => repo.saveShopping(e),
        ),
      );
    }
  }
}

class _SwipeLabel extends StatelessWidget {
  const _SwipeLabel(this.text, this.alignment, this.color, this.onColor);

  final String text;
  final Alignment alignment;
  final Color color;
  final Color onColor;

  @override
  Widget build(BuildContext context) => Container(
    color: color,
    alignment: alignment,
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: Text(text, style: TextStyle(color: onColor)),
  );
}

typedef _NewEntry = ({String name, String qty, FoodGroup? group});

class _EntryDialog extends StatefulWidget {
  const _EntryDialog(this.diet);

  final DietType diet;

  @override
  State<_EntryDialog> createState() => _EntryDialogState();
}

class _EntryDialogState extends State<_EntryDialog> {
  String _name = '';
  String _qty = '';
  FoodGroup? _group;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    return AlertDialog(
      title: Text(l.addEntry),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            TextField(
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: l.name),
              onChanged: (v) => setState(() => _name = v.trim()),
            ),
            const SizedBox(height: 12),
            TextField(
              decoration: InputDecoration(labelText: l.qtyOptional),
              onChanged: (v) => _qty = v.trim(),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<FoodGroup>(
              isExpanded: true,
              decoration: InputDecoration(labelText: l.groupOptional),
              items: [
                for (final g in FoodGroup.values)
                  DropdownMenuItem(
                    value: g,
                    child: Text(
                      l.group(g, widget.diet),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (v) => _group = v,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.cancel),
        ),
        FilledButton(
          onPressed: _name.isEmpty
              ? null
              : () => Navigator.pop<_NewEntry>(context, (
                  name: _name,
                  qty: _qty,
                  group: _group,
                )),
          child: Text(l.add),
        ),
      ],
    );
  }
}
