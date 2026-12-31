import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vorratswacht/domain/content.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('content is complete in both languages', () async {
    final content = await AppContent.load(rootBundle);
    expect(content.checklists.map((l) => l.id), [
      'pharmacy',
      'hygiene',
      'power',
      'documents',
      'luggage',
      'safety',
    ]);
    final entries = [for (final l in content.checklists) ...l.entries];
    expect(entries.length, inInclusiveRange(65, 80));
    // Keys are database ids: they must be unique and carry their list.
    expect({for (final e in entries) e.key}, hasLength(entries.length));
    for (final l in content.checklists) {
      for (final e in l.entries) {
        expect(e.key, startsWith('${l.id}.'));
        expect(e.title.of('de'), isNot(e.title.of('en')));
      }
    }
    expect(entries.any((e) => e.onlyForHouse), isTrue);
    for (final t in content.guide) {
      expect(t.steps('de'), isNotEmpty);
      expect(t.steps('de').length, t.steps('en').length);
    }
  });
}
