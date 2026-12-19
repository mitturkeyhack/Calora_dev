import 'package:calora/core/i18n.dart';
import 'package:calora/data/open_food_facts_service.dart';
import 'package:flutter_test/flutter_test.dart';

// Opt-in. Uses Open Food Facts, so run separately from the offline unit suite.
void main() {
  test('Open Food Facts product lookup agrees with branded search', () async {
    final products =
        await OpenFoodFactsService.searchOnline('Ülker', AppRegion.tr);
    final byCode =
        await OpenFoodFactsService.searchOnline('8690504142959', AppRegion.tr);
    final product = byCode.single;
    expect(product.id, 'off_8690504142959');
    final fromSearch = products.firstWhere((item) => item.id == product.id);
    expect(fromSearch.kcal, closeTo(product.kcal, 1));
    final half = product.computeMacros(byGram: true, qty: 1, customGrams: 50);
    expect(half.kcal, (product.kcal / 2).round());
    // ignore: avoid_print
    print('${product.nameTR} ${product.kcal} kcal/100g, ${half.kcal} kcal/50g');
  }, timeout: const Timeout(Duration(seconds: 45)));
}
