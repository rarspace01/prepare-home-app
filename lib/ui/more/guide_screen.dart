import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../providers.dart';
import '../common.dart';

class GuideScreen extends ConsumerWidget {
  const GuideScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: Text(context.l.guide)),
    body: PageBody(
      children: [
        InfoBox(context.l.disclaimer),
        for (final topic in ref.watch(contentProvider).guide)
          Card(
            clipBehavior: Clip.antiAlias,
            child: ExpansionTile(
              title: Text(topic.title.of(context.languageCode)),
              initiallyExpanded: topic.id == 'emergency',
              children: [
                for (final (i, step)
                    in topic.steps(context.languageCode).indexed)
                  ListTile(
                    leading: CircleAvatar(radius: 14, child: Text('${i + 1}')),
                    title: Text(step, style: context.text.bodyMedium),
                  ),
              ],
            ),
          ),
      ],
    ),
  );
}
