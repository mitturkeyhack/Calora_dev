import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import '../data/food_models.dart';
import 'account_service.dart';

class AnalysisFailure implements Exception {
  final int status;
  const AnalysisFailure(this.status);
}

class MealAnalysis {
  static Future<List<FoodItem>> analyze(Uint8List image,
      {required bool tr}) async {
    final user = Accounts.user;
    if (user == null) throw const AnalysisFailure(401);
    if (!user.emailVerified) throw const AnalysisFailure(403);
    final token = await user.getIdToken();
    if (token == null) throw const AnalysisFailure(401);
    final response = await http
        .post(
          Uri.https('europe-west1-${Accounts.project}.cloudfunctions.net',
              '/analyzeMeal'),
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json'
          },
          body: jsonEncode(
              {'image': base64Encode(image), 'lang': tr ? 'tr' : 'en'}),
        )
        .timeout(const Duration(seconds: 60));
    if (response.statusCode != 200) throw AnalysisFailure(response.statusCode);
    return parse(jsonDecode(utf8.decode(response.bodyBytes)));
  }

  static List<FoodItem> parse(Object? result) {
    if (result is! Map || result['items'] is! List) {
      throw const FormatException();
    }
    final rows = result['items'] as List;
    if (rows.length > 12) throw const FormatException();
    final parsed = <FoodItem>[];
    for (final row in rows) {
      if (row is! Map || row['name'] is! String) throw const FormatException();
      final name = (row['name'] as String).trim();
      double value(String key) {
        final v = row[key];
        if (v is! num || !v.isFinite || v < 0) throw const FormatException();
        return v.toDouble();
      }

      final grams = value('grams'),
          kcal = value('kcal'),
          p = value('protein'),
          c = value('carbs'),
          f = value('fat');
      if (name.isEmpty ||
          name.length > 100 ||
          grams < 1 ||
          grams > 5000 ||
          kcal > grams * 9.1 ||
          p + c + f > grams * 1.05) {
        throw const FormatException();
      }
      parsed.add(FoodItem(
          id: 'ai_${parsed.length}',
          category: FoodCategory.meal,
          culture: FoodCulture.global,
          icon: '🍽️',
          nameTR: name,
          nameEN: name,
          unitTR: 'Porsiyon',
          unitEN: 'Serving',
          servingGrams: grams,
          kcal: kcal,
          protein: p,
          carbs: c,
          fat: f));
    }
    return parsed;
  }

  static FoodItem total(Map<FoodItem, double> portions) {
    if (portions.isEmpty) throw ArgumentError('Empty meal');
    double sum(double Function(FoodItem) nutrient) => portions.entries.fold(0.0,
        (value, e) => value + nutrient(e.key) * e.value / e.key.servingGrams);
    final names = portions.keys.map((food) => food.nameTR).join(', ');
    return FoodItem(
        id: 'ai_estimate',
        category: FoodCategory.meal,
        culture: FoodCulture.global,
        icon: '🍽️',
        nameTR: 'AI tahmini • $names',
        nameEN: 'AI estimate • $names',
        unitTR: 'Porsiyon',
        unitEN: 'Serving',
        servingGrams: sum((f) => f.servingGrams),
        kcal: sum((f) => f.kcal),
        protein: sum((f) => f.protein),
        carbs: sum((f) => f.carbs),
        fat: sum((f) => f.fat));
  }
}
