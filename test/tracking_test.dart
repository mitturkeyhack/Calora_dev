import 'dart:async';
import 'dart:convert';

import 'package:calora/data/food_catalog.dart';
import 'package:calora/data/food_models.dart';
import 'package:calora/state/calora_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late DateTime now;
  setUp(() {
    now = DateTime(2026, 12, 31, 23, 59, 59);
    SharedPreferences.setMockInitialValues({});
  });

  Future<CaloraState> load(
      {Future<Stream<Position>?> Function()? positions}) async {
    final state = CaloraState(now: () => now, positions: positions);
    await state.ready;
    return state;
  }

  LoggedMeal breakfast(CaloraState s) => s.addFoodMeal(
      food: kFoodCatalog.firstWhere((item) => item.id == 'tam_bugday'),
      slot: MealSlot.breakfast,
      byGram: false,
      qty: 2,
      customGrams: 100);

  testWidgets('Today starts empty and rolls over without losing yesterday',
      (tester) async {
    final s = await load();
    expect(s.caloriesIn, 0);
    expect(s.waterMl, 0);
    expect(s.caloriesBurned, 0);
    expect(s.fastingActive, isFalse);
    s.addWater(250);
    final meal = breakfast(s);
    expect(s.caloriesIn, 148);
    expect(s.removeMeal(meal.id), meal);
    expect(s.caloriesIn, 0);
    s.restoreMeal(meal);
    now = now.add(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 2));
    expect(s.meals, isEmpty);
    expect(s.waterMl, 0);
    expect(s.week.last, DateTime(2027));
    expect(s.mealDays.where((logged) => logged), hasLength(1));
    expect(s.mealDays.last, isFalse);
    expect(s.week.map(s.caloriesOn), [0, 0, 0, 0, 0, 148, 0]);
    expect(s.week.map(s.waterOn), [0, 0, 0, 0, 0, 250, 0]);
    s.dispose();
    final again = await load();
    expect(again.week.map(again.caloriesOn), [0, 0, 0, 0, 0, 148, 0]);
    expect(again.week.map(again.waterOn), [0, 0, 0, 0, 0, 250, 0]);
    again.dispose();
  });

  testWidgets('Legacy totals migrate once and sample meals are excluded',
      (tester) async {
    final s = await load();
    final meal = breakfast(s);
    await tester.pump();
    s.dispose();
    SharedPreferences.setMockInitialValues({
      'waterMl': 750,
      'caloriesBurned': 175,
      'mealsJson': jsonEncode([
        meal.toJson(),
        {...meal.toJson(), 'id': 'seed_1'}
      ])
    });
    final migrated = await load();
    expect(migrated.caloriesIn, 148);
    expect(migrated.waterMl, 750);
    expect(migrated.caloriesBurned, 175);
    migrated.dispose();
    now = now.add(const Duration(days: 1));
    final next = await load();
    expect(next.waterMl, 0);
    expect(next.caloriesBurned, 0);
    expect(next.waterOn(next.week[5]), 750);
    next.dispose();
  });

  testWidgets('Fasting continues across restarts, respects pauses and resets',
      (tester) async {
    final s = await load();
    s.toggleBoolSetting('notifWater');
    s.toggleFasting();
    await tester.pump();
    s.dispose();
    now = now.add(const Duration(hours: 3));
    final resumed = await load();
    expect(resumed.notifWater, isFalse);
    expect(resumed.fastingSeconds, 10800);
    resumed.toggleFasting();
    await tester.pump();
    resumed.dispose();
    now = now.add(const Duration(minutes: 5));
    final paused = await load();
    expect(paused.fastingSeconds, 10800);
    expect(paused.fastingActive, isFalse);
    paused.toggleFasting();
    now = now.add(const Duration(seconds: 10));
    expect(paused.fastingSeconds, 10810);
    paused.resetFasting();
    expect(paused.fastingSeconds, 0);
    expect(paused.fastingActive, isFalse);
    await tester.pump();
    paused.dispose();
  });

  testWidgets('No distance, elevation or calories without GPS', (tester) async {
    final state = await load(positions: () async => null);
    await state.toggleRun();
    await tester.pump(const Duration(minutes: 1));
    expect(state.runSeconds, 60);
    expect(state.runDistanceKm, 0);
    expect(state.runElevationM, 0);
    expect(state.runActiveKcal, 0);
    expect(await state.finishRunAndSync(), 0);
    await tester.pump();
    state.dispose();
  });

  test('GPS segments count once and pauses do not bridge positions', () async {
    final stream = StreamController<Position>.broadcast(sync: true);
    final s = await load(positions: () async => stream.stream);
    void fix(double lat) => stream.add(Position(
        latitude: lat,
        longitude: 29,
        timestamp: now,
        accuracy: 5,
        altitude: 20,
        altitudeAccuracy: 2,
        heading: 0,
        headingAccuracy: 0,
        speed: 3,
        speedAccuracy: 1));
    await s.toggleRun();
    fix(41);
    now = now.add(const Duration(seconds: 10));

    fix(41.0003);
    expect(s.runDistanceKm, closeTo(0.033, 0.001));
    final burn = s.runActiveKcal;
    expect(burn, greaterThan(0));
    await s.toggleRun();
    await s.toggleRun();
    now = now.add(const Duration(seconds: 2));
    fix(41.001);
    expect(s.runDistanceKm, closeTo(0.033, 0.001));
    stream.addError(StateError('Signal lost'));
    expect(s.gpsSignalLive, isFalse);

    expect(s.runActiveKcal, burn);
    expect(await s.finishRunAndSync(), burn.round());
    expect(s.caloriesBurned, burn.round());
    expect(s.runAvgPaceSec, 0);
    expect(s.runInstPaceSec, 0);
    expect(s.gpsPoints, isEmpty);
    await stream.close();
    s.dispose();
  });
}
