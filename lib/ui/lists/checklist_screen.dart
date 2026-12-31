import 'package:core_calc/core_calc.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../providers.dart';
import '../common.dart';

class ChecklistScreen extends ConsumerWidget {
  const ChecklistScreen({super.key, required this.listId});

  final String listId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l;
    final repo = ref.read(repositoryProvider);
    final today = ref.watch(todayProvider);
    final list = ref
        .watch(checklistsProvider)
        .where((c) => c.id == listId)
        .firstOrNull;
    if (list == null) return Scaffold(appBar: AppBar());

    return Scaffold(
      appBar: AppBar(title: Text(list.title)),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'add-check',
        onPressed: () async {
          final title = await showDialog<String>(
            context: context,
            builder: (_) => const _TitleDialog(),
          );
          if (title != null) await repo.addCustomChecklist(listId, title);
        },
        icon: const Icon(Icons.add),
        label: Text(l.addEntry),
      ),
      body: PageBody(
        bottom: 96,
        children: [
          Padding(
            padding: const EdgeInsets.all(4),
            child: Text(l.doneOf(list.done, list.items.length)),
          ),
          for (final item in list.items)
            CheckboxListTile(
              key: ValueKey(item.state.id),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: item.state.done,
              onChanged: (v) =>
                  repo.saveChecklist(item.state.copyWith(done: v)),
              title: Text(item.title),
              subtitle: _subtitle(context, item, today),
              secondary: IconButton(
                tooltip: l.editNamed(item.title),
                icon: Icon(
                  item.expires && item.state.expiryDate == null
                      ? Icons.edit_calendar_outlined
                      : Icons.edit_outlined,
                ),
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  showDragHandle: true,
                  builder: (_) => _EntrySheet(item),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget? _subtitle(BuildContext context, ChecklistItem item, DateTime today) {
    final expiry = item.state.expiryDate;
    if (expiry == null && item.state.note.isEmpty) return null;
    final left = expiry == null ? null : daysUntil(expiry, today);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (expiry != null)
          Text(
            '${context.l.expiry} ${context.date(expiry)} · '
            '${context.l.daysLeftText(left!)}',
            style: left <= 0 ? TextStyle(color: context.colors.error) : null,
          ),
        if (item.state.note.isNotEmpty) Text(item.state.note),
      ],
    );
  }
}

class _TitleDialog extends StatefulWidget {
  const _TitleDialog();

  @override
  State<_TitleDialog> createState() => _TitleDialogState();
}

class _TitleDialogState extends State<_TitleDialog> {
  String _title = '';

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(context.l.addEntry),
    content: TextField(
      autofocus: true,
      textCapitalization: TextCapitalization.sentences,
      decoration: InputDecoration(labelText: context.l.name),
      onChanged: (v) => setState(() => _title = v.trim()),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.l.cancel),
      ),
      FilledButton(
        onPressed: _title.isEmpty ? null : () => Navigator.pop(context, _title),
        child: Text(context.l.add),
      ),
    ],
  );
}

class _EntrySheet extends ConsumerStatefulWidget {
  const _EntrySheet(this.item);

  final ChecklistItem item;

  @override
  ConsumerState<_EntrySheet> createState() => _EntrySheetState();
}

class _EntrySheetState extends ConsumerState<_EntrySheet> {
  late final _note = TextEditingController(text: widget.item.state.note);
  late DateTime? _expiry = widget.item.state.expiryDate;

  ChecklistState get _state => widget.item.state;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final repo = ref.read(repositoryProvider);
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(widget.item.title, style: context.text.titleMedium),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OutlinedButton.icon(
                  onPressed: () async {
                    final d = await pickDay(context, _expiry);
                    if (d != null && mounted) setState(() => _expiry = d);
                  },
                  icon: const Icon(Icons.calendar_today),
                  label: Text(
                    _expiry == null
                        ? l.setExpiry
                        : '${l.expiry} ${context.date(_expiry!)}',
                  ),
                ),
                if (_expiry != null)
                  TextButton(
                    onPressed: () => setState(() => _expiry = null),
                    child: Text(l.removeDate),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _note,
              minLines: 1,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: l.noteOptional),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (_state.isCustom)
                  TextButton(
                    onPressed: () async {
                      await repo.deleteChecklist(_state);
                      if (context.mounted) Navigator.pop(context);
                    },
                    child: Text(l.delete),
                  ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: () async {
                    await repo.saveChecklist(
                      _state.copyWith(
                        note: _note.text.trim(),
                        expiryDate: Value(_expiry),
                      ),
                    );
                    if (context.mounted) Navigator.pop(context);
                  },
                  child: Text(l.save),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
