import 'package:calora/core/i18n.dart';
import 'package:calora/core/science_engine.dart';
import 'package:calora/data/food_catalog.dart';
import 'package:calora/data/food_models.dart';
import 'package:calora/data/regional_produce.dart';
import 'package:calora/main.dart';
import 'package:calora/screens/fasting_screen.dart';
import 'package:calora/services/meal_analysis.dart';
import 'package:calora/state/calora_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test('Catalog sources, regions, exact matches and category boundaries', () {
    expect(kFoodCatalog.length, 350);
    expect(kFoodCatalog.map((f) => f.id).toSet().length, kFoodCatalog.length);
    for (final f in regionalProduce) {
      expect(f.servingGrams, 100);
      expect(f.id, startsWith('fdc_'));
      expect(f.kcal, inInclusiveRange(1, 900));
    }
    expect(CaloraI18n.forLocale(const Locale('tr', 'DE')), AppRegion.tr);
    expect(CaloraI18n.forLocale(const Locale('el', 'GR')), AppRegion.eu);
    for (final r in AppRegion.values) {
      for (final c in FoodCategory.values) {
        final items = searchCatalog('', r, c);
        expect(items, isNotEmpty);
        expect(
            items.every((item) => c == FoodCategory.all || item.category == c),
            isTrue);
      }
      expect(searchCatalog('bulgur', r, FoodCategory.bread), isEmpty);
      expect(
          searchCatalog('ŞEKERSİZ GRANOLA', r, FoodCategory.breakfast).first.id,
          'granola');
      expect(searchCatalog('BULGUR PİLAVI', r, FoodCategory.meal).first.id,
          'bulgur');
      expect(
          searchCatalog('tereyagi', r, FoodCategory.oil).first.id, 'tereyagi');
      expect(searchCatalog('vişne', r, FoodCategory.fruit).first.kcal, 50);
      expect(searchCatalog('Kohlrabi', r, FoodCategory.veg).first.nameTR,
          'Alabaş');
      expect(searchCatalog('elma', r, FoodCategory.all).first.id, 'elma');
      expect(searchCatalog('yer elması', r, FoodCategory.veg).first.id,
          'fdc_169236');
    }
  });

  test('Raw vegetables use their own nutrient record and preparation', () {
    final raw =
        searchCatalog('çiğ brokoli', AppRegion.tr, FoodCategory.veg).single;
    final cooked =
        searchCatalog('haşlanmış brokoli', AppRegion.tr, FoodCategory.veg)
            .single;
    expect(raw.id, 'fdc_170379');
    expect(cooked.id, 'brokoli');
    expect(raw.computeMacros(byGram: true, qty: 1, customGrams: 150).kcal, 51);
    expect(
        searchCatalog('aubergine raw', AppRegion.eu, FoodCategory.veg)
            .single
            .id,
        'fdc_169228');
  });

  testWidgets('Guest and authenticated local diaries remain separate',
      (tester) async {
    final guest = CaloraState();
    await tester.pump();
    guest.addWater(100);
    await tester.pump();
    guest.dispose();
    final a = CaloraState(accountId: 'one');
    await tester.pump();
    expect(a.waterMl, 0);
    a.completeOnboarding(
        name: 'Bir',
        age: 34,
        currentW: 70,
        targetW: 70,
        height: 165,
        goal: GoalType.maintain,
        energyFormula: EnergyFormula.female,
        dailyActivity: DailyActivity.active);
    a.addWater(350);
    a.toggleFasting();
    await tester.pump();
    a.dispose();
    final b = CaloraState(accountId: 'two');
    await tester.pump();
    expect(b.onboardingDone, false);
    expect(b.waterMl, 0);
    expect(b.fastingActive, false);
    b.dispose();
    final restored = CaloraState(accountId: 'one');
    await tester.pump();
    expect(restored.userName, 'Bir');
    expect(restored.waterMl, 350);
    expect(restored.fastingActive, true);
    expect(restored.formula, EnergyFormula.female);
    expect(restored.activity, DailyActivity.active);
    restored.dispose();
    final guestAgain = CaloraState();
    await tester.pump();
    expect(guestAgain.waterMl, 100);
    guestAgain.dispose();
  });

  testWidgets(
      'Calorie target reacts to measurements, overshoot, exercise and midnight',
      (tester) async {
    var now = DateTime(2026, 5, 12, 23, 59);
    final state = CaloraState(now: () => now);
    await tester.pump();
    state.completeOnboarding(
        name: 'Test',
        age: 30,
        currentW: 70,
        targetW: 70,
        height: 170,
        goal: GoalType.maintain,
        energyFormula: EnergyFormula.male,
        dailyActivity: DailyActivity.sedentary);
    expect(state.targets.calories, 1941);
    state.updateProfile(currentW: 72, targetW: 72);
    expect(state.targets.calories, 1965);
    state.addFoodMeal(
        food: kFoodCatalog.firstWhere((f) => f.id == 'elma'),
        slot: MealSlot.lunch,
        byGram: false,
        qty: 26,
        customGrams: 0);
    expect(state.caloriesOver, 63);
    expect(state.caloriesRemaining, 0);
    state.caloriesBurned = 100;
    expect(state.caloriesRemaining, 37);
    now = now.add(const Duration(minutes: 2));
    await tester.pump(const Duration(seconds: 1));
    expect(state.caloriesIn, 0);
    expect(state.caloriesRemaining, 1965);
    state.dispose();
  });

  test('Photo estimates scale by weight and malformed results cannot be logged',
      () {
    final item = {
      'name': 'Apple',
      'grams': 150,
      'kcal': 78,
      'protein': 0.4,
      'carbs': 20.7,
      'fat': 0.3
    };
    final parsed = MealAnalysis.parse({
      'items': [item]
    });
    expect(MealAnalysis.total({parsed.single: 75}).kcal, 39);
    expect(
        () => MealAnalysis.parse({
              'items': [
                {...item, 'grams': 0}
              ]
            }),
        throwsFormatException);
    expect(
        () => MealAnalysis.parse({
              'items': [
                {...item, 'kcal': double.nan}
              ]
            }),
        throwsFormatException);
    expect(MealAnalysis.parse({'items': []}), isEmpty);
  });

  testWidgets('User confirms or cancels reset of a running fast',
      (tester) async {
    SharedPreferences.setMockInitialValues(
        {'onboardingDone': true, 'region': 'tr'});
    await tester.pumpWidget(const CaloraApp());
    await tester.pump();
    await tester.pump();
    await tester.tap(find.text('Oruç'));
    await tester.pump();
    final s = tester.widget<FastingScreen>(find.byType(FastingScreen)).state;
    s.toggleFasting();
    await tester.pump();
    for (final button in ['Vazgeç', 'Bitir']) {
      await tester.tap(find.text('Bitir ve sıfırla'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.tap(find.text(button));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(s.fastingActive, button == 'Vazgeç');
    }
    expect(s.fastingSeconds, 0);
  });

  testWidgets('Guest can open email registration without a Firebase project',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({'region': 'tr'});
    await tester.pumpWidget(const CaloraApp());
    await tester.pumpAndSettle();
    expect(find.text('Google ile devam et'), findsOneWidget);
    await tester.tap(find.text('E-posta ile devam et'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Kayıt ol'));
    await tester.tap(find.text('Kayıt ol'));
    await tester.pump();
    expect(find.text('Hesap oluştur'), findsOneWidget);
  });
}
