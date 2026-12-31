import 'calendar.dart';

class ParsedDate {
  const ParsedDate(
    this.date, {
    required this.dayKnown,
    required this.isUseBy,
    required this.score,
  });

  /// UTC midnight. Without a printed day this is the last day of the month.
  final DateTime date;
  final bool dayKnown;

  /// The text next to the date says "zu verbrauchen bis" / "use by".
  final bool isUseBy;
  final int score;
}

const _months = {
  'jan': 1, 'januar': 1, 'january': 1, 'jän': 1, 'jänner': 1, //
  'feb': 2, 'februar': 2, 'february': 2,
  'mar': 3, 'mär': 3, 'mrz': 3, 'märz': 3, 'maerz': 3, 'march': 3,
  'apr': 4, 'april': 4,
  'mai': 5, 'may': 5,
  'jun': 6, 'juni': 6, 'june': 6,
  'jul': 7, 'juli': 7, 'july': 7,
  'aug': 8, 'august': 8,
  'sep': 9, 'sept': 9, 'september': 9,
  'okt': 10, 'oct': 10, 'oktober': 10, 'october': 10,
  'nov': 11, 'november': 11,
  'dez': 12, 'dec': 12, 'dezember': 12, 'december': 12,
};

final _monthNames = (_months.keys.toList()..sort((a, b) => b.length - a.length))
    .join('|');

final _bestBefore = RegExp(
  r'\b(mhd|bbe|bb|best\s*before|best\s*by|mindestens\s+haltbar|haltbar\s+bis|'
  r'exp|expiry|expires)\b',
);
final _useBy = RegExp(
  r'\b(zu\s+verbrauchen|verbrauchen\s+bis|verbrauchsdatum|use\s*by)\b',
);
final _produced = RegExp(
  r'\b(hergestellt|herstellung|herstellungsdatum|produktionsdatum|produziert|'
  r'prod|produced|production|packed|verpackt|abgepackt|abgefüllt|mfg|mfd|'
  r'manufactured|eingefroren)\b',
);

typedef _Hit = ({int start, int end, int? day, int month, int year});

/// Finds best-before / use-by dates in recognised package text.
///
/// Returns candidates, best first. Dates labelled as production date are
/// dropped; short forms such as `04.27` are only accepted next to a label.
List<ParsedDate> parseBestBefore(String text, {required DateTime today}) {
  final lower = text.toLowerCase();
  final hits = <({_Hit hit, bool short})>[];

  bool free(int start, int end) =>
      hits.every((h) => end <= h.hit.start || start >= h.hit.end);

  void scan(RegExp pattern, _Hit? Function(RegExpMatch) map, bool short) {
    for (final m in pattern.allMatches(lower)) {
      if (!free(m.start, m.end)) continue;
      final hit = map(m);
      if (hit != null) hits.add((hit: hit, short: short));
    }
  }

  int year(String s) => s.length == 2 ? 2000 + int.parse(s) : int.parse(s);
  _Hit? make(RegExpMatch m, String? d, int? month, String y) {
    final yy = year(y);
    final dd = d == null ? null : int.parse(d);
    if (month == null || month < 1 || month > 12) return null;
    if (yy < 2000 || yy > 2099) return null;
    if (dd != null && (dd < 1 || dd > DateTime.utc(yy, month + 1, 0).day)) {
      return null;
    }
    return (start: m.start, end: m.end, day: dd, month: month, year: yy);
  }

  // Longest forms first, so that parts of a full date are never read again.
  scan(
    RegExp(r'(?<!\d)(20\d\d)-(\d\d)-(\d\d)(?!\d)'),
    (m) => make(m, m[3], int.parse(m[2]!), m[1]!),
    false,
  );
  scan(
    RegExp(
      r'(?<![\d.,/])(\d{1,2})\s?[./\- ]\s?(\d{1,2})\s?[./\- ]\s?(20\d\d)(?!\d)',
    ),
    (m) => make(m, m[1], int.parse(m[2]!), m[3]!),
    false,
  );
  scan(
    RegExp(r'(?<![\d.,/])(\d{2})\s?[./]\s?(\d{2})\s?[./]\s?(\d{2})(?![\d.,/])'),
    (m) => make(m, m[1], int.parse(m[2]!), m[3]!),
    false,
  );
  scan(
    RegExp(
      '(?<!\\d)(\\d{1,2})[. \\-/]{0,2}($_monthNames)[. \\-/]{0,2}'
      '(20\\d\\d|\\d\\d)(?!\\d)',
    ),
    (m) => make(m, m[1], _months[m[2]], m[3]!),
    false,
  );
  scan(
    RegExp('(?<![a-zäöü])($_monthNames)[. \\-/]{0,2}(20\\d\\d)(?!\\d)'),
    (m) => make(m, null, _months[m[1]], m[2]!),
    false,
  );
  scan(
    RegExp(r'(?<![\d.,/])(\d{1,2})\s?[./\- ]\s?(20\d\d)(?!\d)'),
    (m) => make(m, null, int.parse(m[1]!), m[2]!),
    false,
  );
  scan(
    RegExp(
      r'(?<![\d.,/])(\d{2})\s?[./]\s?(\d{2})(?![\d.,/%]|\s?(?:g|kg|ml|l|€)\b)',
    ),
    (m) => make(m, null, int.parse(m[1]!), m[2]!),
    true,
  );
  scan(
    RegExp('(?<![a-zäöü])($_monthNames)[. \\-/]{0,2}(\\d\\d)(?!\\d)'),
    (m) => make(m, null, _months[m[1]], m[2]!),
    true,
  );

  hits.sort((a, b) => a.hit.start - b.hit.start);
  final labels = <({int start, int end, String kind})>[
    for (final (pattern, kind) in [
      (_bestBefore, 'bb'),
      (_useBy, 'use'),
      (_produced, 'prod'),
    ])
      for (final m in pattern.allMatches(lower))
        (start: m.start, end: m.end, kind: kind),
  ];

  /// Label belonging to a date: the closest one before it with no other date
  /// in between, otherwise one directly behind it on the same line.
  String? labelFor(int index) {
    final hit = hits[index].hit;
    final previousEnd = index == 0 ? 0 : hits[index - 1].hit.end;
    final before =
        labels
            .where((l) => l.start >= previousEnd && l.end <= hit.start)
            .where((l) => hit.start - l.end <= 60)
            .toList()
          ..sort((a, b) => b.end - a.end);
    if (before.isNotEmpty) return before.first.kind;
    final lineEnd = lower.indexOf('\n', hit.end);
    final limit = lineEnd < 0 ? lower.length : lineEnd;
    for (final l in labels) {
      if (l.start >= hit.end && l.end <= limit && l.start - hit.end <= 3) {
        return l.kind;
      }
    }
    return null;
  }

  final now = dayOf(today);
  final results = <ParsedDate>[];
  for (var i = 0; i < hits.length; i++) {
    final (:hit, :short) = hits[i];
    final label = labelFor(i);
    if (label == 'prod' || (short && label == null)) continue;
    final date = hit.day == null
        ? DateTime.utc(hit.year, hit.month + 1, 0)
        : DateTime.utc(hit.year, hit.month, hit.day!);
    var score = 0;
    if (label != null) score += 100;
    if (!date.isBefore(now)) score += 20;
    if (hit.day != null) score += 5;
    if (hit.year > now.year + 15) score -= 60;
    if (results.any((r) => r.date == date)) continue;
    results.add(
      ParsedDate(
        date,
        dayKnown: hit.day != null,
        isUseBy: label == 'use',
        score: score,
      ),
    );
  }
  // Equal score: the later date wins, production dates are always earlier.
  results.sort(
    (a, b) => a.score != b.score ? b.score - a.score : b.date.compareTo(a.date),
  );
  return results;
}
