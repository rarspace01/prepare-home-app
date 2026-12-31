import 'package:core_calc/core_calc.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../data/repository.dart';
import '../../providers.dart';
import '../../services/date_scan.dart';
import '../common.dart';

/// Prefilled values for a new item.
class ItemDraft {
  const ItemDraft({
    this.name = '',
    this.group,
    this.packSize,
    this.unit,
    this.ean,
    this.source = ItemSource.manual,
    this.shoppingId,
  });

  final String name;
  final FoodGroup? group;
  final double? packSize;
  final PackUnit? unit;
  final String? ean;
  final ItemSource source;

  /// Shopping entry that is fulfilled by saving this item.
  final String? shoppingId;
}

class ItemFormScreen extends ConsumerStatefulWidget {
  const ItemFormScreen({
    super.key,
    this.itemId,
    this.draft = const ItemDraft(),
  });

  final String? itemId;
  final ItemDraft draft;

  @override
  ConsumerState<ItemFormScreen> createState() => _ItemFormScreenState();
}

class _ItemFormScreenState extends ConsumerState<ItemFormScreen> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.draft.name);
  late final _size = TextEditingController(
    text: _sizeText(widget.draft.packSize),
  );
  final _note = TextEditingController();
  late FoodGroup? _group = widget.draft.group;
  late PackUnit _unit =
      widget.draft.unit ??
      (_group == FoodGroup.water ? PackUnit.l : PackUnit.g);
  int _count = 1;
  DateTime? _date;
  DateType _dateType = DateType.bestBefore;
  Item? _original;
  late bool _loading = widget.itemId != null;
  bool _saving = false;

  static String _sizeText(double? v) => v == null
      ? ''
      : v == v.roundToDouble()
      ? v.toInt().toString()
      : v.toString();

  static double? _parseSize(String? s) {
    final v = double.tryParse((s ?? '').trim().replaceAll(',', '.'));
    return v != null && v.isFinite && v > 0 ? v : null;
  }

  @override
  void initState() {
    super.initState();
    if (_loading) _load();
  }

  Future<void> _load() async {
    final item = await ref.read(repositoryProvider).item(widget.itemId!);
    if (!mounted) return;
    if (item == null) {
      context.pop();
      return;
    }
    setState(() {
      _original = item;
      _name.text = item.name;
      _size.text = _sizeText(item.packSize);
      _note.text = item.note;
      _group = item.groupId;
      _unit = item.unit;
      _count = item.packCount;
      _date = item.date;
      _dateType = item.dateType;
      _loading = false;
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _size.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    _saving = true;
    final repo = ref.read(repositoryProvider);
    final now = repo.now();
    final name = _name.text.trim();
    final size = _parseSize(_size.text)!;
    final original = _original;
    await repo.saveItem(
      original == null
          ? Item(
              id: Repository.newId(),
              updatedAt: now,
              createdAt: now,
              name: name,
              groupId: _group!,
              packSize: size,
              unit: _unit,
              packCount: _count,
              date: _date,
              dateType: _dateType,
              note: _note.text.trim(),
              source: widget.draft.source,
            )
          : original.copyWith(
              name: name,
              groupId: _group,
              packSize: size,
              unit: _unit,
              packCount: _count,
              date: Value(_date),
              dateType: _dateType,
              note: _note.text.trim(),
            ),
    );
    final ean = widget.draft.ean;
    if (ean != null) {
      // Remember corrections, so the next scan works offline.
      await repo.cacheBarcode(
        CachedBarcode(
          ean: ean,
          name: name,
          packSize: size,
          unit: _unit,
          fetchedAt: now,
        ),
      );
    }
    final shoppingId = widget.draft.shoppingId;
    if (shoppingId != null) await repo.deleteShopping(shoppingId);
    if (mounted) context.pop(true);
  }

  Future<void> _scanDate() async {
    final l = context.l;
    List<ParsedDate>? found;
    try {
      found = await DateScan.scan();
    } on PlatformException {
      if (mounted) context.snack(l.cameraError);
      return;
    }
    if (found == null || !mounted) return;
    if (found.isEmpty) {
      context.snack(l.dateNotFound);
      return;
    }
    final candidates = found.take(4).toList();
    final choice = await showDialog<ParsedDate>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(l.dateConfirm),
        children: [
          for (final c in candidates)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, c),
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(context.date(c.date)),
                subtitle: Text(
                  [
                    l.dateTypeLabel(
                      c.isUseBy ? DateType.useBy : DateType.bestBefore,
                    ),
                    if (!c.dayKnown) l.monthOnly,
                  ].join(' · '),
                ),
              ),
            ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context),
            child: Text(l.noneOfThese),
          ),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    setState(() {
      _date = choice.date;
      _dateType = choice.isUseBy ? DateType.useBy : DateType.bestBefore;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final diet =
        ref.watch(householdProvider).value?.profile.diet ?? DietType.standard;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.itemId == null ? l.addItem : l.editItem),
        actions: [
          TextButton(onPressed: _loading ? null : _save, child: Text(l.save)),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Form(
              key: _form,
              child: PageBody(
                children: [
                  const SizedBox(height: 8),
                  TextFormField(
                    key: const Key('item-name'),
                    controller: _name,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(labelText: l.name),
                    validator: (v) =>
                        (v ?? '').trim().isEmpty ? l.fieldRequired : null,
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<FoodGroup>(
                    key: const Key('item-group'),
                    initialValue: _group,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: l.groupLabel),
                    items: [
                      for (final g in FoodGroup.values)
                        DropdownMenuItem(
                          value: g,
                          child: Text(
                            l.group(g, diet),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    validator: (v) => v == null ? l.fieldRequired : null,
                    onChanged: (v) => setState(() {
                      _group = v;
                      if (v == FoodGroup.water && _size.text.isEmpty) {
                        _unit = PackUnit.l;
                      }
                    }),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 3,
                        child: TextFormField(
                          key: const Key('item-size'),
                          controller: _size,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: InputDecoration(labelText: l.packSize),
                          validator: (v) =>
                              _parseSize(v) == null ? l.positiveNumber : null,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: DropdownButtonFormField<PackUnit>(
                          key: ValueKey('item-unit-$_unit'),
                          initialValue: _unit,
                          isExpanded: true,
                          decoration: InputDecoration(labelText: l.unit),
                          items: [
                            for (final u in PackUnit.values)
                              DropdownMenuItem(value: u, child: Text(u.name)),
                          ],
                          onChanged: (v) => setState(() => _unit = v!),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(l.packSizeHint, style: context.text.bodySmall),
                  const SizedBox(height: 16),
                  CountStepper(
                    label: l.packs,
                    value: _count,
                    min: 1,
                    onChanged: (v) => setState(() => _count = v),
                  ),
                  SectionTitle(l.dateTitle),
                  SegmentedButton<DateType>(
                    segments: [
                      ButtonSegment(
                        value: DateType.bestBefore,
                        icon: const Icon(Icons.event_outlined),
                        label: Text(l.bestBefore),
                      ),
                      ButtonSegment(
                        value: DateType.useBy,
                        icon: const Icon(Icons.priority_high),
                        label: Text(l.useBy),
                      ),
                    ],
                    selected: {_dateType},
                    onSelectionChanged: (v) =>
                        setState(() => _dateType = v.first),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _dateType == DateType.useBy
                        ? l.useByHint
                        : l.bestBeforeHint,
                    style: context.text.bodySmall,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () async {
                          final d = await pickDay(context, _date);
                          if (d != null && mounted) setState(() => _date = d);
                        },
                        icon: const Icon(Icons.calendar_today),
                        label: Text(
                          _date == null ? l.chooseDate : context.date(_date!),
                        ),
                      ),
                      if (DateScan.isSupported)
                        OutlinedButton.icon(
                          onPressed: _scanDate,
                          icon: const Icon(Icons.document_scanner_outlined),
                          label: Text(l.scanDate),
                        ),
                      if (_date != null)
                        TextButton(
                          onPressed: () => setState(() => _date = null),
                          child: Text(l.removeDate),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _note,
                    minLines: 1,
                    maxLines: 4,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(labelText: l.noteOptional),
                  ),
                  const SizedBox(height: 24),
                  FilledButton(onPressed: _save, child: Text(l.save)),
                ],
              ),
            ),
    );
  }
}
