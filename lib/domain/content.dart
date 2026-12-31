import 'dart:convert';

import 'package:flutter/services.dart';

class LocalizedText {
  const LocalizedText(this._values);

  factory LocalizedText.fromJson(Object? json) =>
      LocalizedText((json! as Map).cast<String, String>());

  final Map<String, String> _values;

  String of(String languageCode) => _values[languageCode] ?? _values['en']!;
}

class CatalogEntry {
  const CatalogEntry({
    required this.key,
    required this.title,
    required this.expires,
    required this.onlyForHouse,
  });

  /// Stable across app versions, also used as database id.
  final String key;
  final LocalizedText title;
  final bool expires;
  final bool onlyForHouse;
}

class CatalogList {
  const CatalogList(this.id, this.title, this.entries);

  final String id;
  final LocalizedText title;
  final List<CatalogEntry> entries;
}

class GuideTopic {
  const GuideTopic(this.id, this.title, this._steps);

  final String id;
  final LocalizedText title;
  final Map<String, List<String>> _steps;

  List<String> steps(String languageCode) =>
      _steps[languageCode] ?? _steps['en']!;
}

/// Static texts shipped with the app.
class AppContent {
  const AppContent(this.checklists, this.guide);

  final List<CatalogList> checklists;
  final List<GuideTopic> guide;

  static Future<AppContent> load(AssetBundle bundle) async {
    Future<Map<String, dynamic>> read(String name) async =>
        jsonDecode(await bundle.loadString('assets/content/$name.json'))
            as Map<String, dynamic>;
    final lists = (await read('checklists'))['lists'] as List;
    final topics = (await read('guide'))['topics'] as List;
    return AppContent(
      [
        for (final l in lists.cast<Map<String, dynamic>>())
          CatalogList(l['id'] as String, LocalizedText.fromJson(l['title']), [
            for (final e in (l['entries'] as List).cast<Map<String, dynamic>>())
              CatalogEntry(
                key: e['key'] as String,
                title: LocalizedText.fromJson(e['title']),
                expires: e['expires'] == true,
                onlyForHouse: e['onlyForHouse'] == true,
              ),
          ]),
      ],
      [
        for (final t in topics.cast<Map<String, dynamic>>())
          GuideTopic(t['id'] as String, LocalizedText.fromJson(t['title']), {
            for (final s in (t['steps'] as Map).entries)
              s.key as String: (s.value as List).cast<String>(),
          }),
      ],
    );
  }
}
