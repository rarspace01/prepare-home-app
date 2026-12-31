import 'package:core_calc/core_calc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:vorratswacht/services/open_food_facts.dart';

import 'helpers.dart';

void main() {
  test('quantities', () {
    const q = OpenFoodFacts.parseQuantity;
    expect(q('500 g'), (500, PackUnit.g));
    expect(q('1,5 l'), (1.5, PackUnit.l));
    expect(q('6 x 1.5 L'), (9, PackUnit.l));
    expect(q('75cl'), (750, PackUnit.ml));
    expect(q('0 g'), isNull);
    expect(q('10 Stück'), isNull);
    expect(q(''), isNull);
  });

  test('sends only the barcode and caches the answer', () async {
    final repo = testRepository();
    addTearDown(repo.db.close);
    final requests = <http.Request>[];
    final facts = OpenFoodFacts(
      repo,
      client: MockClient((r) async {
        requests.add(r);
        return http.Response(
          '{"status":1,"product":{"product_name":"Spaghetti",'
          '"product_name_de":"","brands":"Muster,X","quantity":"500 g"}}',
          200,
        );
      }),
    );
    expect(await facts.cached('4001234567890'), isNull);
    final p = await facts.fetch('4001234567890');
    expect(p.name, 'Spaghetti (Muster)');
    expect((p.packSize, p.unit), (500, PackUnit.g));
    expect((await facts.cached('4001234567890'))!.name, 'Spaghetti (Muster)');

    final r = requests.single;
    expect(r.method, 'GET');
    expect(r.body, isEmpty);
    expect(r.url.host, 'world.openfoodfacts.org');
    expect(r.url.path, '/api/v2/product/4001234567890.json');
    expect(r.url.queryParameters.keys, ['fields']);
  });

  Future<LookupFailure> failure(http.Client client) async {
    final repo = testRepository();
    addTearDown(repo.db.close);
    try {
      await OpenFoodFacts(repo, client: client).fetch('40012345');
      fail('expected a failure');
    } on LookupException catch (e) {
      return e.reason;
    }
  }

  test('failures', () async {
    http.Client answer(String body, int code) =>
        MockClient((_) async => http.Response(body, code));
    expect(await failure(answer('', 404)), LookupFailure.notFound);
    expect(await failure(answer('{"status":0}', 200)), LookupFailure.notFound);
    expect(await failure(answer('<html>', 200)), LookupFailure.notFound);
    expect(await failure(answer('', 503)), LookupFailure.offline);
    expect(
      await failure(MockClient((_) => throw http.ClientException('x'))),
      LookupFailure.offline,
    );
  });
}
