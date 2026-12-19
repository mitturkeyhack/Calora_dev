import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/i18n.dart';
import 'food_models.dart';

class OpenFoodFactsService {
  static Future<List<FoodItem>> searchOnline(
      String query, AppRegion region) async {
    final trimmed = query.trim();
    if (trimmed.length < 2) return [];
    final tr = CaloraI18n.isTR(region);
    final uri = Uri.https('search.openfoodfacts.org', '/search', {
      'q': trimmed,
      'langs': [if (tr) 'tr', 'en'],
      'page_size': '12',
      'fields':
          'code,product_name,product_name_tr,product_name_en,brands,nutriments',
    });
    final res = await http.get(
      uri,
      headers: {'User-Agent': 'CaloraApp/1.0 (Android; support@calora.app)'},
    ).timeout(const Duration(seconds: 8));
    if (res.statusCode != 200) {
      throw http.ClientException('Open Food Facts HTTP ${res.statusCode}');
    }
    final decoded = jsonDecode(utf8.decode(res.bodyBytes));
    if (decoded is! Map || decoded['hits'] is! List) {
      throw const FormatException('Missing Open Food Facts hits');
    }
    final results = <FoodItem>[];
    for (final raw in decoded['hits'] as List) {
      if (raw is! Map) continue;
      final nutr = raw['nutriments'];
      if (nutr is! Map) continue;
      final kj = _value(nutr['energy-kj_100g'] ?? nutr['energy_100g']);
      final kcal =
          _value(nutr['energy-kcal_100g']) ?? (kj == null ? null : kj / 4.184);
      if (kcal == null || kcal > 900) continue;
      final name = [
        if (tr) raw['product_name_tr'],
        raw['product_name'],
        raw['product_name_en'],
      ]
          .whereType<String>()
          .map((n) => n.trim())
          .firstWhere((n) => n.isNotEmpty, orElse: () => '');
      if (name.isEmpty) continue;
      final brands = raw['brands'];
      final brand = (brands is List ? brands.firstOrNull : brands)
              ?.toString()
              .split(',')
              .first
              .replaceFirst(RegExp(r'^[a-z]{2}:'), '')
              .trim() ??
          '';
      final fullName =
          brand.isNotEmpty && !name.toLowerCase().contains(brand.toLowerCase())
              ? '$name ($brand)'
              : name;
      results.add(FoodItem(
        id: 'off_${raw['code'] ?? results.length}',
        category: FoodCategory.meal,
        culture: FoodCulture.global,
        icon: '🌐',
        nameTR: fullName,
        nameEN: fullName,
        aliases: brand,
        unitTR: 'Porsiyon',
        unitEN: 'Serving',
        servingGrams: 100,
        kcal: kcal,
        protein: _value(nutr['proteins_100g']) ?? 0,
        carbs: _value(nutr['carbohydrates_100g']) ?? 0,
        fat: _value(nutr['fat_100g']) ?? 0,
        isOnlineResult: true,
      ));
    }
    return results;
  }

  static double? _value(Object? raw) {
    final value = double.tryParse(raw.toString());
    return value != null && value.isFinite && value >= 0 ? value : null;
  }
}
