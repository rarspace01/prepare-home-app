import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../common.dart';

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    return Scaffold(
      appBar: AppBar(title: Text(l.tabMore)),
      body: PageBody(
        children: [
          for (final (icon, title, path) in [
            (Icons.family_restroom, l.household, '/household'),
            (Icons.fact_check_outlined, l.checkTitle, '/check'),
            (Icons.menu_book_outlined, l.guide, '/guide'),
            (Icons.settings_outlined, l.settings, '/settings'),
            (Icons.save_outlined, l.backup, '/backup'),
            (Icons.info_outline, l.about, '/about'),
          ])
            Card(
              child: ListTile(
                leading: Icon(icon),
                title: Text(title),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push(path),
              ),
            ),
        ],
      ),
    );
  }
}
