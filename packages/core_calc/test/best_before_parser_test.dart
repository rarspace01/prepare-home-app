import 'package:core_calc/core_calc.dart';
import 'package:test/test.dart';

void main() {
  final today = DateTime(2026, 12, 31);
  DateTime? best(String text) {
    final r = parseBestBefore(text, today: today);
    return r.isEmpty ? null : r.first.date;
  }

  final fixtures = <String, DateTime?>{
    // Formats from the specification.
    '31.12.2027': DateTime.utc(2027, 12, 31),
    '01.02.2027-2': DateTime.utc(2027, 2, 1),
    'Dec 2027': DateTime.utc(2027, 12, 31),
    '31 December 2027': DateTime.utc(2027, 12, 31),
    '09 2027': DateTime.utc(2027, 9, 30),
    'BB 04.27': DateTime.utc(2027, 4, 30),
    'MHD 04.27': DateTime.utc(2027, 4, 30),
    'MHD: 04/27': DateTime.utc(2027, 4, 30),
    '04.27': null,
    // Package texts.
    'Mindestens haltbar bis:\n15.08.2027\nL 12345': DateTime.utc(2027, 8, 15),
    'MINDESTENS HALTBAR BIS ENDE 11.2028 L7203': DateTime.utc(2028, 11, 30),
    'Mindestens haltbar bis Ende: siehe Deckel\n02 2028': DateTime.utc(
      2028,
      2,
      29,
    ),
    'BBE 03 MAR 2028 14:22': DateTime.utc(2028, 3, 3),
    'best before: 07-JUN-27': DateTime.utc(2027, 6, 7),
    'MHD 5.3.2027': DateTime.utc(2027, 3, 5),
    'MHD 05.03.27': DateTime.utc(2027, 3, 5),
    'EXP 2027-10-01': DateTime.utc(2027, 10, 1),
    'Haltbar bis März 2027': DateTime.utc(2027, 3, 31),
    '12. Okt. 2027': DateTime.utc(2027, 10, 12),
    'BB SEP 27': DateTime.utc(2027, 9, 30),
    '31.12.2027 MHD': DateTime.utc(2027, 12, 31),
    // Production dates.
    'Prod. 01.11.2026 MHD 01.11.2028': DateTime.utc(2028, 11, 1),
    'MHD 01.11.2028\nHergestellt: 01.11.2026': DateTime.utc(2028, 11, 1),
    'Hergestellt am 01.11.2026': null,
    '01.11.2026\n01.11.2028': DateTime.utc(2028, 11, 1),
    // Things that are not dates.
    'Nettogewicht 500 g, 12.50 €': null,
    'Fett 04.27 g': null,
    'Tel. 0800 1234567': null,
    'MHD 31.02.2027': null,
    'MHD 45.13.2027': null,
    '': null,
  };
  fixtures.forEach((text, expected) {
    test(text.replaceAll('\n', ' | '), () => expect(best(text), expected));
  });

  test('month without day is flagged and set to the last day', () {
    final r = parseBestBefore('MHD 02.2028', today: today).first;
    expect(r.dayKnown, isFalse);
    expect(r.date.day, 29);
  });

  test('use-by label is recognised', () {
    final r = parseBestBefore('Zu verbrauchen bis: 05.01.2027', today: today);
    expect(r.first.isUseBy, isTrue);
    expect(
      parseBestBefore('MHD 05.01.2027', today: today).first.isUseBy,
      isFalse,
    );
  });

  test('an expired but labelled date beats an unlabelled future one', () {
    expect(
      best('MHD 01.06.2025\nAktion bis 01.02.2027'),
      DateTime.utc(2025, 6),
    );
  });
}
