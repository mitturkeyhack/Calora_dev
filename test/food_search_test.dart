import 'dart:convert';

import 'package:calora/core/i18n.dart';
import 'package:calora/data/open_food_facts_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test(
      'Open Food Facts uses per-100g energy, handles Turkish labels and skips incomplete rows',
      () async {
    final items = await http.runWithClient(
      () => OpenFoodFactsService.searchOnline(' Ülker ', AppRegion.tr),
      () => MockClient((request) async {
        expect(request.url.host, 'search.openfoodfacts.org');
        expect(request.url.queryParameters['q'], 'Ülker');
        expect(request.url.queryParametersAll['langs'], ['tr', 'en']);
        return http.Response.bytes(
            utf8.encode(jsonEncode({
              'hits': [
                {
                  'product_name': 'Missing energy',
                  'nutriments': {'proteins_100g': 2}
                },
                {'product_name': 'Unknown', 'nutriments': 'missing'},
                {
                  'code': '8690504142959',
                  'product_name_tr': 'Ülker Bol Sütlü Kare Çikolata',
                  'brands': ['xx:Ülker'],
                  'nutriments': {
                    'energy-kcal_100g': 537,
                    'energy-kj_100g': 2238,
                    'fat_100g': 30
                  },
                },
                {
                  'product_name': 'Kakao',
                  'brands': ['xx:Ülker'],
                  'nutriments': {'energy-kj_100g': '418.4'}
                },
                {
                  'product_name': 'Su',
                  'nutriments': {'energy-kcal_100g': 0}
                },
              ],
            })),
            200);
      }),
    );
    expect(items.length, 3);
    expect(items.first.nameTR, 'Ülker Bol Sütlü Kare Çikolata');
    final portion =
        items.first.computeMacros(byGram: true, qty: 1, customGrams: 25);
    expect(portion.kcal, 134);
    expect(portion.f, 7.5);
    expect(items[1].nameTR, 'Kakao (Ülker)');
    expect(items[1].kcal, closeTo(100, 0.001));
    expect(items.last.kcal, 0);
  });

  test('An unavailable search service is distinct from zero results', () async {
    final result = http.runWithClient(
      () => OpenFoodFactsService.searchOnline('coffee', AppRegion.us),
      () => MockClient((_) async => http.Response('Service Unavailable', 503)),
    );
    await expectLater(result, throwsA(isA<http.ClientException>()));
  });
}
