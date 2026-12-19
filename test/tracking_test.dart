import 'dart:async';
import 'package:calora/core/science_engine.dart';
import 'package:calora/core/i18n.dart';
import 'package:calora/screens/run_lock_screen.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:calora/data/food_catalog.dart';
import 'package:calora/data/food_models.dart';
import 'dart:convert';

import 'package:calora/state/calora_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late DateTime now;
  setUp(() {
    final original = GeolocatorPlatform.instance;
    GeolocatorPlatform.instance = _NoGps();
    addTearDown(() => GeolocatorPlatform.instance = original);
    now = DateTime(2026, 3, 12, 18);
    SharedPreferences.setMockInitialValues({});
  });

  Future<CaloraState> load(WidgetTester tester) async {
    final state = CaloraState(now: () => now);
    await tester.pump();
    expect(state.ready, isTrue);
    return state;
  }

  testWidgets('Profile targets use the saved age and measurements',
      (tester) async {
    final state = await load(tester);
    state.completeOnboarding(
        name: 'Ada',
        age: 46,
        currentW: 68,
        targetW: 68,
        height: 171,
        goal: GoalType.maintain);
    await tester.pump();
    state.dispose();
    final restored = await load(tester);
    expect(restored.ageYears, 46);
    expect(
        restored.targets.calories,
        ScienceEngine.computeDailyTargets(
                currentWeightKg: 68,
                targetWeightKg: 68,
                heightCm: 171,
                ageYears: 46,
                goalType: GoalType.maintain)
            .calories);
    restored.dispose();
  });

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
    state.addFoodMeal(
        food: kFoodCatalog.firstWhere((f) => f.id == 'tam_bugday'),
        slot: MealSlot.breakfast,
        byGram: false,
        qty: 2,
        customGrams: 100);
    await tester.pump();
    expect(state.caloriesIn, 148);
    expect(state.mealStreak, 1);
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
    expect(restored.mealStreak, 0);
    expect(restored.mealDays.where((day) => day), hasLength(1));
    expect(restored.mealDays[12], isTrue);
    expect(restored.lastWeek.map(restored.caloriesOn), [0, 0, 0, 0, 0, 148, 0]);
    expect(restored.lastWeek.map(restored.waterOn), [0, 0, 0, 0, 0, 250, 0]);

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
    await state.ensureRunActive();
    now = now.add(const Duration(seconds: 30));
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
    await tester.runAsync(state.finishRunAndSync);
    expect(state.caloriesBurned, kcal.round());
    expect(state.runAvgPaceSec, 0);
    expect(state.gpsPoints, isEmpty);
    state.dispose();
  });
  testWidgets('Android workout card follows GPS and excludes paused time',
      (tester) async {
    final old = GeolocatorPlatform.instance;
    final gps = _Gps();
    GeolocatorPlatform.instance = gps;
    const channel = MethodChannel('calora/workout');
    final calls = <MethodCall>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return true;
    });
    addTearDown(() {
      GeolocatorPlatform.instance = old;
      messenger.setMockMethodCallHandler(channel, null);
      gps.points.close();
    });
    final state = await load(tester);
    state.setRunActivity(CardioActivity.walk);
    await state.ensureRunActive();
    expect(calls.single.method, 'start');
    expect(calls.single.arguments['title'], contains(state.activityName));
    gps.points.add(fix(41));
    now = now.add(const Duration(seconds: 6));
    gps.points.add(fix(41.0001));
    await tester.pump(const Duration(seconds: 1));
    expect(calls.last.method, 'update');
    expect(calls.last.arguments['stats'], contains('0.01 km'));
    expect(calls.last.arguments['stats'], isNot(contains('41.0001')));
    expect(calls.last.arguments['details'], isTrue);
    state.toggleBoolSetting('lockDetails');
    await tester.pump();
    expect(calls.last.arguments['details'], isFalse);
    expect(state.runSeconds, 6);
    await tester.runAsync(state.toggleRun);
    expect(calls.last.method, 'stop');
    now = now.add(const Duration(minutes: 2));
    expect(state.runSeconds, 6);
    await tester.runAsync(state.toggleRun);
    expect(calls.last.arguments['elapsed'], 6000);
    now = now.add(const Duration(seconds: 2));
    expect(state.runSeconds, 8);
    await tester.runAsync(state.finishRunAndSync);
    expect(calls.last.method, 'stop');
    expect(state.runSeconds, 0);
    state.dispose();
  });

  testWidgets('Pocket lock and live card render on a small phone',
      (tester) async {
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final state = await load(tester);
    state.region = AppRegion.tr;
    await state.ensureRunActive();
    state.recordPosition(fix(41));
    now = now.add(const Duration(seconds: 4));
    state.recordPosition(fix(41.0001));
    await tester.pumpWidget(MaterialApp(home: RunLockScreen(state: state)));
    now = now.add(const Duration(seconds: 10));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(ScienceEngine.formatDuration(14)), findsOneWidget);
    expect(find.text('0.01 km'), findsOneWidget);
    await tester.tap(find.text('Canlı Kart'));
    await tester.pump();
    expect(find.text('Calora • Koşu'), findsOneWidget);
    await tester.tap(find.text('⏸ Duraklat'));
    await tester.pump();
    expect(state.runActive, isFalse);
    state.dispose();
  });
}

class _Gps extends GeolocatorPlatform {
  final points = StreamController<Position>.broadcast(sync: true);
  @override
  Future<bool> isLocationServiceEnabled() async => true;
  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.whileInUse;
  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) =>
      points.stream;
}

class _NoGps extends GeolocatorPlatform {
  @override
  Future<bool> isLocationServiceEnabled() async => false;
}
