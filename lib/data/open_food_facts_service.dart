import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/i18n.dart';
import 'food_models.dart';

class OpenFoodFactsService {
  static const _fields =
      'code,product_name,product_name_tr,product_name_en,brands,nutriments,product_quantity_unit';
  static const _cacheKey = 'off.results.v1';
  static final _barcode = RegExp(r'^(?:\d{8}|\d{12,14})$');

  static Future<http.Response> _get(Uri url) async {
    for (var attempt = 0;; attempt++) {
      try {
        final res = await http.get(url, headers: {
          'User-Agent':
              'CaloraApp/1.0 (Android; github.com/mitturkeyhack/Calora_dev)',
        }).timeout(const Duration(seconds: 6));
        if (attempt > 0 || ![502, 503, 504].contains(res.statusCode)) {
          return res;
        }
      } on TimeoutException {
        if (attempt > 0) rethrow;
      } on http.ClientException {
        if (attempt > 0) rethrow;
      }
      await Future<void>.delayed(const Duration(milliseconds: 550));
    }
  }

  static Future<List<FoodItem>> searchOnline(
      String query, AppRegion region) async {
    final trimmed = query.trim();
    if (trimmed.length < 2) return [];
    final tr = CaloraI18n.isTR(region);
    final barcode = _barcode.hasMatch(trimmed);
    final uri = barcode
        ? Uri.https('world.openfoodfacts.org', '/api/v2/product/$trimmed.json',
            {'fields': _fields})
        : Uri.https('search.openfoodfacts.org', '/search', {
            'q': trimmed,
            'langs': [if (tr) 'tr', 'en'],
            'page_size': '12',
            'fields': _fields,
          });
    final res = await _get(uri);
    if (barcode && res.statusCode == 404) return [];
    if (res.statusCode != 200) {
      throw http.ClientException('Open Food Facts HTTP ${res.statusCode}');
    }
    final decoded = jsonDecode(utf8.decode(res.bodyBytes));
    if (decoded is! Map || decoded['timed_out'] == true) {
      throw const FormatException('Invalid Open Food Facts response');
    }
    if (barcode && decoded['status'] == 0) return [];
    final rows = barcode ? [decoded['product']] : decoded['hits'];
    if (rows is! List || (barcode && rows.first is! Map)) {
      throw const FormatException('Missing Open Food Facts products');
    }
    if (barcode && rows.first['code']?.toString() != trimmed) return [];
    return _parse(rows, tr);
  }

  // Only the screen persists results. Cache failures cannot hide a successful lookup.
  static Future<({List<FoodItem> items, DateTime? saved})> lookup(
      String query, AppRegion region,
      {String? accountId}) async {
    final cache =
        accountId == null ? _cacheKey : 'account.$accountId.$_cacheKey';
    final key = '${region.name}:${query.trim().toLowerCase()}';
    final now = DateTime.now();
    final entries = <Map<String, dynamic>>[];
    SharedPreferences? prefs;
    try {
      prefs = await SharedPreferences.getInstance();
      for (final line in prefs.getStringList(cache) ?? <String>[]) {
        final row = jsonDecode(line);
        if (row is! Map<String, dynamic> ||
            row['date'] is! int ||
            row['items'] is! List) {
          continue;
        }
        final age =
            now.difference(DateTime.fromMillisecondsSinceEpoch(row['date']));
        if (!age.isNegative && age.inDays < 7) entries.add(row);
      }
    } on Exception {
      prefs = null;
    }
    final List<FoodItem> result;
    try {
      result = await searchOnline(query, region);
    } on Exception {
      for (final entry in entries) {
        if (entry['key'] != key) continue;
        final cached = _parse(entry['items'], CaloraI18n.isTR(region));
        if (cached.isNotEmpty) {
          return (
            items: cached,
            saved: DateTime.fromMillisecondsSinceEpoch(entry['date'])
          );
        }
      }
      rethrow;
    }
    entries.removeWhere((entry) => entry['key'] == key);
    if (result.isNotEmpty) {
      entries.insert(0, {
        'key': key,
        'date': now.millisecondsSinceEpoch,
        'items': result
            .map((item) => {
                  'code': item.id.substring(4),
                  'product_name': item.nameTR,
                  'product_quantity_unit': item.measure,
                  'nutriments': {
                    'energy-kcal_100g': item.kcal,
                    'proteins_100g': item.protein,
                    'carbohydrates_100g': item.carbs,
                    'fat_100g': item.fat,
                    'incomplete': !item.hasMacros,
                  }
                })
            .toList()
      });
    }
    try {
      await prefs?.setStringList(
          cache, entries.take(15).map(jsonEncode).toList());
    } on Exception {
      // Storage may be unavailable.
    }
    return (items: result, saved: null);
  }

  static List<FoodItem> _parse(List rows, bool tr) {
    final seen = <String>{};
    final results = <FoodItem>[];
    for (final raw in rows) {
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
      if (name.toLowerCase() == brand.toLowerCase() &&
          (raw['product_name'] ?? '').toString().trim().isEmpty) {
        continue;
      }
      final fullName =
          brand.isNotEmpty && !name.toLowerCase().contains(brand.toLowerCase())
              ? '$name ($brand)'
              : name;
      final code = raw['code']?.toString().trim() ?? '';
      final id = code.isEmpty ? 'row_${results.length}' : code;
      if (!seen.add(id)) continue;
      final p = _value(nutr['proteins_100g']);
      final c = _value(nutr['carbohydrates_100g']);
      final f = _value(nutr['fat_100g']);
      final unit = raw['product_quantity_unit']?.toString().toLowerCase();
      results.add(FoodItem(
        id: 'off_$id',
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
        protein: p ?? 0,
        carbs: c ?? 0,
        fat: f ?? 0,
        hasMacros:
            nutr['incomplete'] != true && p != null && c != null && f != null,
        measure: ['ml', 'cl', 'l'].contains(unit) ? 'ml' : 'g',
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
