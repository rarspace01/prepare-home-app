import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/backup.dart';
import '../../providers.dart';
import '../common.dart';

class BackupScreen extends ConsumerStatefulWidget {
  const BackupScreen({super.key});

  @override
  ConsumerState<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends ConsumerState<BackupScreen> {
  bool _busy = false;

  Future<void> _guard(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      debugPrint('Backup action failed: $e');
      if (mounted) {
        context.snack(
          e is BackupException && e.error == BackupError.tooNew
              ? context.l.backupTooNew
              : e is BackupException
              ? context.l.backupInvalid
              : context.l.backupFailed,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String get _fileName {
    final now = DateTime.now().toIso8601String().substring(0, 10);
    return 'vorratswacht-$now.json';
  }

  Future<Uint8List> _bytes() async =>
      utf8.encode(await ref.read(backupProvider).export());

  Future<void> _share(BuildContext button) async {
    final box = button.findRenderObject()! as RenderBox;
    final origin = box.localToGlobal(Offset.zero) & box.size;
    final name = _fileName;
    final bytes = await _bytes();
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(bytes, mimeType: 'application/json')],
        fileNameOverrides: [name],
        sharePositionOrigin: origin,
      ),
    );
  }

  Future<void> _save() async {
    final uri = await FilePicker.saveFile(
      fileName: _fileName,
      bytes: await _bytes(),
    );
    if (uri != null && mounted) context.snack(context.l.backupSaved);
  }

  Future<void> _import() async {
    final file = await FilePicker.pickFile();
    if (file == null) return;
    final content = BackupService.parse(utf8.decode(await file.readAsBytes()));
    if (!mounted) return;
    final l = context.l;
    final mode = await showDialog<ImportMode>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.importTitle),
        content: SingleChildScrollView(
          child: Text(
            l.importQuestion(
              context.date(content.exportedAt.toLocal()),
              content.itemCount,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, ImportMode.overwrite),
            child: Text(l.importOverwrite),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, ImportMode.merge),
            child: Text(l.importMerge),
          ),
        ],
      ),
    );
    if (mode == null) return;
    final repo = ref.read(repositoryProvider);
    final wasOnboarded = (await repo.readSettings()).onboarded;
    await ref.read(backupProvider).restore(content, mode);
    final onboarded = (await repo.readSettings()).onboarded;
    if (!mounted) return;
    context.snack(l.importDone);
    if (!wasOnboarded && onboarded) {
      final container = ProviderScope.containerOf(context, listen: false);
      context.go('/');
      await askForNotifications(container);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    return Scaffold(
      appBar: AppBar(title: Text(l.backup)),
      body: PageBody(
        children: [
          Text(l.backupIntro),
          const SizedBox(height: 16),
          Builder(
            builder: (button) => FilledButton.icon(
              onPressed: _busy ? null : () => _guard(() => _share(button)),
              icon: const Icon(Icons.share_outlined),
              label: Text(l.backupShare),
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _busy ? null : () => _guard(_save),
            icon: const Icon(Icons.save_alt),
            label: Text(l.backupSave),
          ),
          SectionTitle(l.restore),
          OutlinedButton.icon(
            onPressed: _busy ? null : () => _guard(_import),
            icon: const Icon(Icons.upload_file),
            label: Text(l.chooseFile),
          ),
          const SizedBox(height: 16),
          InfoBox(l.backupPlain),
        ],
      ),
    );
  }
}
