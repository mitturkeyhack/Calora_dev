import 'dart:convert';

import 'package:calora/core/i18n.dart';
import 'package:calora/data/open_food_facts_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

  test('Barcode lookup retries once and labels cached results after failure',
      () async {
    SharedPreferences.setMockInitialValues({});
    var calls = 0;
    await http.runWithClient(() async {
      final live =
          await OpenFoodFactsService.lookup('3017620422003', AppRegion.tr);
      expect(calls, 2);
      expect(live.saved, isNull);
      expect(live.items.single.kcal, 539);
      expect(live.items.single.hasMacros, false);
      final cached =
          await OpenFoodFactsService.lookup('3017620422003', AppRegion.tr);
      expect(cached.saved, isNotNull);
      expect(cached.items.single.nameTR, 'Nutella');
      expect(cached.items.single.fat, 30.9);
      expect(cached.items.single.hasMacros, false);
      await expectLater(
          OpenFoodFactsService.lookup('3017620422011', AppRegion.tr),
          throwsA(isA<http.ClientException>()));
    },
        () => MockClient((r) async {
              calls++;
              expect(r.url.host, 'world.openfoodfacts.org');
              if (calls == 1) return http.Response('temporary error', 503);
              if (calls > 2) return http.Response('slow down', 429);
              expect(r.url.path, '/api/v2/product/3017620422003.json');
              return http.Response(
                  jsonEncode({
                    'product': {
                      'code': '3017620422003',
                      'product_name': 'Nutella',
                      'nutriments': {'energy-kcal_100g': 539, 'fat_100g': 30.9}
                    }
                  }),
                  200);
            }));
  });
  test('Unknown barcode cannot return a different product', () async {
    final result = await http.runWithClient(
        () => OpenFoodFactsService.searchOnline('3017620422003', AppRegion.tr),
        () => MockClient((_) async => http.Response(
            jsonEncode({
              'product': {
                'code': '00000000',
                'product_name': 'Another',
                'nutriments': {'energy-kcal_100g': 99}
              }
            }),
            200)));
    expect(result, isEmpty);
  });
}
