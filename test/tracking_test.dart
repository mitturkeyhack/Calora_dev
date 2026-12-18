import 'dart:convert';

import 'package:calora/state/calora_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late DateTime now;
  setUp(() {
    now = DateTime(2026, 3, 12, 18);
    SharedPreferences.setMockInitialValues({});
  });

  Future<CaloraState> load(WidgetTester tester) async {
    final state = CaloraState(now: () => now);
    await tester.pump();
    expect(state.ready, isTrue);
    return state;
  }

  testWidgets('New diaries have no sample health data', (tester) async {
    final state = await load(tester);
    expect(state.meals, isEmpty);
    expect(state.caloriesBurned, 0);
    expect(state.waterMl, 0);
    expect(state.fastingActive, isFalse);
    expect(state.fastingSeconds, 0);
    state.dispose();
  });

  testWidgets('Midnight resets daily totals and preserves historical meals',
      (tester) async {
    final state = await load(tester);
    state.addWater(250);
    state.caloriesBurned = 50;
    state.logAiScannedMeal();
    await tester.pump();
    expect(state.caloriesIn, 585);
    now = now.add(const Duration(hours: 6));
    await tester.pump(const Duration(seconds: 1));
    expect(state.caloriesIn, 0);
    expect(state.caloriesBurned, 0);
    expect(state.waterMl, 0);
    state.dispose();
    final prefs = await SharedPreferences.getInstance();
    expect(jsonDecode(prefs.getString('mealsJson')!), hasLength(1));
    final restored = await load(tester);
    expect(restored.meals, isEmpty);
    expect(restored.mealDays.where((day) => day), hasLength(1));
    expect(restored.mealDays[12], isTrue);
    expect(restored.lastWeek.map(restored.caloriesOn), [0, 0, 0, 0, 0, 585, 0]);
    expect(restored.lastWeek.map(restored.waterOn), [0, 0, 0, 0, 0, 250, 0]);
    expect(restored.freeScansLeft, 1);
    restored.dispose();
  });

  testWidgets('Undated counters migrate once, then expire overnight',
      (tester) async {
    SharedPreferences.setMockInitialValues(
        {'waterMl': 300, 'caloriesBurned': 80});
    final state = await load(tester);
    expect(state.waterMl, 300);
    expect(state.caloriesBurned, 80);
    state.dispose();
    now = now.add(const Duration(days: 1));
    final tomorrow = await load(tester);
    expect(tomorrow.waterMl, 0);
    expect(tomorrow.caloriesBurned, 0);
    tomorrow.dispose();
  });

  testWidgets('Settings and active or paused fasting survive restart',
      (tester) async {
    var state = await load(tester);
    for (final key in ['notifWater', 'notifFasting', 'healthSync']) {
      state.toggleBoolSetting(key);
    }
    state.toggleFasting();
    await tester.pump();
    state.dispose();
    now = now.add(const Duration(hours: 2));
    state = await load(tester);
    expect(state.notifWater || state.notifFasting || state.healthSync, isFalse);
    expect(state.fastingSeconds, 7200);
    state.toggleFasting();
    await tester.pump();
    state.dispose();
    now = now.add(const Duration(hours: 1));
    state = await load(tester);
    expect(state.fastingActive, isFalse);
    expect(state.fastingSeconds, 7200);
    state.toggleFasting();
    now = now.add(const Duration(seconds: 3));
    expect(state.fastingSeconds, 7203);
    state.dispose();
  });

  Position fix(double lat, {double speed = 3}) => Position(
        longitude: 29,
        latitude: lat,
        timestamp: now,
        accuracy: 4,
        altitude: 30,
        altitudeAccuracy: 2,
        heading: 0,
        headingAccuracy: 1,
        speed: speed,
        hasSpeed: true,
        speedAccuracy: 1,
      );

  testWidgets(
      'No movement credit without GPS, while stationary or after signal loss',
      (tester) async {
    final state = await load(tester);
    state.runActive = true;
    await tester.pump(const Duration(seconds: 30));
    expect(state.runSeconds, 30);
    expect(state.runDistanceKm, 0);
    expect(state.runElevationM, 0);
    expect(state.runActiveKcal, 0);
    state.recordPosition(fix(41));
    now = now.add(const Duration(seconds: 4));
    state.recordPosition(fix(41.00005, speed: 0));
    expect(state.runDistanceKm, 0);
    now = now.add(const Duration(seconds: 4));
    state.recordPosition(fix(41.00015));
    expect(state.runDistanceKm, closeTo(0.0111, 0.0001));
    final kcal = state.runActiveKcal;
    expect(kcal, greaterThan(0));
    now = now.add(const Duration(minutes: 1));
    await tester.pump(const Duration(seconds: 60));
    expect(state.gpsSignalLive, isFalse);
    state.recordPosition(fix(41.001));
    expect(state.runActiveKcal, kcal);
    expect(state.runDistanceKm, closeTo(0.0111, 0.0001));
    await state.finishRunAndSync();
    expect(state.caloriesBurned, kcal.round());
    expect(state.runAvgPaceSec, 0);
    expect(state.gpsPoints, isEmpty);
    state.dispose();
  });
}
