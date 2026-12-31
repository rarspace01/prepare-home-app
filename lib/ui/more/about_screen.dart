import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../providers.dart';
import '../common.dart';

class AboutScreen extends ConsumerWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l;
    final table = ref.watch(needTableProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l.about)),
      body: PageBody(
        children: [
          InfoBox(l.disclaimer),
          SectionTitle(l.privacy),
          Text(l.privacyText),
          SectionTitle(l.sources),
          SelectableText('${table.source}\n${table.sourceUrl}'),
          const SizedBox(height: 8),
          Text(l.sourcesText),
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: () =>
                showLicensePage(context: context, applicationName: l.appTitle),
            child: Text(l.licenses),
          ),
        ],
      ),
    );
  }
}
