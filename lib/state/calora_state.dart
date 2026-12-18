import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/i18n.dart';
import '../core/science_engine.dart';
import '../data/food_models.dart';

class GpsTrackPoint {
  final double lat;
  final double lon;
  final double alt;
  final DateTime time;
  final bool startsSegment;

  const GpsTrackPoint({
    required this.lat,
    required this.lon,
    required this.alt,
    required this.time,
    this.startsSegment = false,
  });
}

class CaloraState extends ChangeNotifier {
  // Navigation & App Preferences
  bool onboardingDone = false;
  ThemeMode themeMode = ThemeMode.light;
  AppRegion region = CaloraI18n.detectSystemRegion();
  bool imperialUnits = false;
  bool notifWater = true;
  bool notifFasting = true;
  bool healthSync = true;
  int currentTabIndex =
      0; // 0: Home, 1: Run, 2: Photo, 3: Fasting, 4: Analytics

  // User Profile & Scientific Targets
  String userName = 'Kerem';
  double currentWeightKg = 76.4;
  double targetWeightKg = 70.0;
  double heightCm = 178.0;
  GoalType goalType = GoalType.lose;
  late DailyTargets targets;

  // Daily Nutrition & Water Logs
  final DateTime Function() _now;
  late DateTime _today;
  late final Future<void> ready;
  bool loaded = false;
  bool _disposed = false;
  final _water = <String, int>{};
  final _burned = <String, int>{};
  List<LoggedMeal> _meals = [];

  String _dayKey(DateTime day) => day.toIso8601String().split('T').first;
  List<DateTime> recentDays(int count) => List.generate(count,
      (i) => DateTime(_today.year, _today.month, _today.day + 1 - count + i));
  List<DateTime> get week => recentDays(7);
  List<bool> get mealDays {
    final logged =
        _meals.map((meal) => DateUtils.dateOnly(meal.timestamp)).toSet();
    return recentDays(14).map(logged.contains).toList();
  }

  int waterOn(DateTime day) => _water[_dayKey(day)] ?? 0;
  int get waterMl => waterOn(_today);
  int get caloriesBurned => _burned[_dayKey(_today)] ?? 0;
  Iterable<LoggedMeal> _mealsOn(DateTime day) =>
      _meals.where((m) => DateUtils.isSameDay(m.timestamp, day));
  List<LoggedMeal> get meals => _mealsOn(_today).toList();
  int caloriesOn(DateTime day) =>
      _mealsOn(day).fold(0, (sum, meal) => sum + meal.kcal);

  // Fasting Timer
  String fastingPlan = '16:8';
  DateTime? _fastingStart;
  int _pausedSeconds = 0;
  bool get fastingActive => _fastingStart != null;
  int get fastingSeconds => _fastingStart == null
      ? _pausedSeconds
      : math.max(0, _now().difference(_fastingStart!).inSeconds);

  // Pro GPS Cardio Session (2024 Compendium + ACSM Engine)
  CardioActivity runActivity = CardioActivity.run;
  bool runActive = false;
  bool gpsSignalLive = false;
  int gpsAccuracyM = 0;
  int runSeconds = 0;
  double runDistanceKm = 0.0;
  double runElevationM = 0.0;
  double runActiveKcal = 0.0;
  double runTotalKcal = 0.0;
  double runInstPaceSec = 0.0;
  double runAvgPaceSec = 0.0;
  double runCurrentSpeedKmh = 0.0;
  double runCurrentMet = 0;
  int runZoneIndex = 0;
  String runZoneLabelTR = '—';
  String runZoneLabelEN = '—';
  final gpsPoints = <GpsTrackPoint>[];
  final paceHistory = <double>[];
  final elevHistory = <double>[];
  int _gpsSession = 0;
  GpsTrackPoint? _previousFix;
  int _lastSplit = 0;
  final Future<Stream<Position>?> Function() _positions;

  Timer? _ticker;
  StreamSubscription<Position>? _gpsSub;

  CaloraState({
    DateTime Function()? now,
    Future<Stream<Position>?> Function()? positions,
  })  : _now = now ?? DateTime.now,
        _positions = positions ?? _devicePositions {
    _today = DateUtils.dateOnly(_now());
    _recalcTargets();
    ready = _loadFromPrefs();
    _startTicker();
  }

  int get caloriesIn => caloriesOn(_today);
  int get proteinIn => meals.fold<double>(0, (s, m) => s + m.protein).round();
  int get carbsIn => meals.fold<double>(0, (s, m) => s + m.carbs).round();
  int get fatIn => meals.fold<double>(0, (s, m) => s + m.fat).round();
  int get caloriesRemaining =>
      math.max(0, targets.calories - caloriesIn + caloriesBurned);

  int get runSteps => ScienceEngine.estimateSteps(
        distanceKm: runDistanceKm,
        heightCm: heightCm,
        activity: runActivity,
      );

  int get runCadence =>
      runSeconds > 0 ? (runSteps * 60 / runSeconds).round() : 0;

  Future<void> _loadFromPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      onboardingDone = prefs.getBool('onboardingDone') ?? false;
      userName = prefs.getString('userName') ?? userName;
      currentWeightKg = prefs.getDouble('currentWeightKg') ?? currentWeightKg;
      targetWeightKg = prefs.getDouble('targetWeightKg') ?? targetWeightKg;
      heightCm = prefs.getDouble('heightCm') ?? heightCm;
      final goalStr = prefs.getString('goalType');
      if (goalStr != null) {
        goalType = GoalType.values
            .firstWhere((e) => e.name == goalStr, orElse: () => GoalType.lose);
      }
      final regStr = prefs.getString('region');
      if (regStr != null) {
        region = AppRegion.values
            .firstWhere((e) => e.name == regStr, orElse: () => region);
      }
      final dark = prefs.getBool('darkMode');
      if (dark != null) themeMode = dark ? ThemeMode.dark : ThemeMode.light;
      imperialUnits = prefs.getBool('imperialUnits') ?? false;
      notifWater = prefs.getBool('notifWater') ?? notifWater;
      notifFasting = prefs.getBool('notifFasting') ?? notifFasting;
      healthSync = prefs.getBool('healthSync') ?? healthSync;
      _pausedSeconds = prefs.getInt('pausedSeconds') ?? 0;
      final start = prefs.getInt('fastingStart');
      if (start != null) {
        _fastingStart = DateTime.fromMillisecondsSinceEpoch(start);
      }
      // The previous version stored undated totals. Import them once.
      for (final (key, log) in [
        ('waterMl', _water),
        ('caloriesBurned', _burned)
      ]) {
        final raw = prefs.getString('${key}ByDay');
        if (raw != null) {
          log.addAll(Map<String, int>.from(jsonDecode(raw) as Map));
        } else if (prefs.containsKey(key)) {
          log[_dayKey(_today)] = prefs.getInt(key)!;
          await prefs.setString('${key}ByDay', jsonEncode(log));
        }
      }
      fastingPlan = prefs.getString('fastingPlan') ?? fastingPlan;
      final mealsRaw = prefs.getString('mealsJson');
      if (mealsRaw != null) {
        final decoded = jsonDecode(mealsRaw) as List;
        _meals = decoded
            .map((e) => LoggedMeal.fromJson(e as Map<String, dynamic>))
            .where((meal) => !meal.id.startsWith('seed_'))
            .toList();
      }
    } catch (error) {
      debugPrint("Unable to load Calora settings: ${error.runtimeType}");
    } finally {
      _recalcTargets();
      loaded = true;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> _saveToPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('onboardingDone', onboardingDone);
      await prefs.setString('userName', userName);
      await prefs.setDouble('currentWeightKg', currentWeightKg);
      await prefs.setDouble('targetWeightKg', targetWeightKg);
      await prefs.setDouble('heightCm', heightCm);
      await prefs.setString('goalType', goalType.name);
      await prefs.setString('region', region.name);
      await prefs.setBool('darkMode', themeMode == ThemeMode.dark);
      await prefs.setBool('imperialUnits', imperialUnits);
      await prefs.setBool('notifWater', notifWater);
      await prefs.setBool('notifFasting', notifFasting);
      await prefs.setBool('healthSync', healthSync);
      await prefs.setString('waterMlByDay', jsonEncode(_water));
      await prefs.setString('caloriesBurnedByDay', jsonEncode(_burned));
      await prefs.setInt('pausedSeconds', _pausedSeconds);
      final start = _fastingStart;
      if (start == null) {
        await prefs.remove('fastingStart');
      } else {
        await prefs.setInt('fastingStart', start.millisecondsSinceEpoch);
      }
      await prefs.setString('fastingPlan', fastingPlan);
      await prefs.setString(
          'mealsJson', jsonEncode(_meals.map((e) => e.toJson()).toList()));
    } catch (error) {
      debugPrint("Unable to save Calora settings: ${error.runtimeType}");
    }
  }

  void _recalcTargets() {
    targets = ScienceEngine.computeDailyTargets(
      currentWeightKg: currentWeightKg,
      targetWeightKg: targetWeightKg,
      heightCm: heightCm,
      goalType: goalType,
    );
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      final now = _now();
      bool changed = fastingActive;
      if (!DateUtils.isSameDay(_today, now)) {
        _today = DateUtils.dateOnly(now);
        changed = true;
      }
      if (runActive) {
        runSeconds += 1;
        final last = _previousFix;
        if (last != null && now.difference(last.time).inSeconds > 15) {
          _clearSignal();
        }
        if (runDistanceKm > 0.03) {
          runAvgPaceSec = runSeconds / runDistanceKm;
        }
        changed = true;
      }
      if (changed) notifyListeners();
    });
  }

  // ---------- USER ACTIONS ----------

  void setTab(int idx) {
    HapticFeedback.selectionClick();
    currentTabIndex = idx;
    notifyListeners();
  }

  void completeOnboarding({
    required String name,
    required double currentW,
    required double targetW,
    required double height,
    required GoalType goal,
  }) {
    HapticFeedback.mediumImpact();
    userName = name.trim().isEmpty ? 'Kerem' : name.trim();
    currentWeightKg = currentW;
    targetWeightKg = targetW;
    heightCm = height;
    goalType = goal;
    onboardingDone = true;
    _recalcTargets();
    _saveToPrefs();
    notifyListeners();
  }

  void updateProfile({
    String? name,
    double? currentW,
    double? targetW,
    double? height,
    GoalType? goal,
  }) {
    if (name != null && name.trim().isNotEmpty) userName = name.trim();
    if (currentW != null) currentWeightKg = currentW;
    if (targetW != null) targetWeightKg = targetW;
    if (height != null) heightCm = height;
    if (goal != null) {
      goalType = goal;
    } else if (targetWeightKg < currentWeightKg - 0.5) {
      goalType = GoalType.lose;
    } else if (targetWeightKg > currentWeightKg + 0.5) {
      goalType = GoalType.gain;
    } else {
      goalType = GoalType.maintain;
    }
    _recalcTargets();
    _saveToPrefs();
    notifyListeners();
  }

  void setRegion(AppRegion r) {
    HapticFeedback.selectionClick();
    region = r;
    _saveToPrefs();
    notifyListeners();
  }

  void toggleTheme() {
    HapticFeedback.selectionClick();
    themeMode = themeMode == ThemeMode.light ? ThemeMode.dark : ThemeMode.light;
    _saveToPrefs();
    notifyListeners();
  }

  void toggleUnits() {
    HapticFeedback.lightImpact();
    imperialUnits = !imperialUnits;
    _saveToPrefs();
    notifyListeners();
  }

  void toggleBoolSetting(String key) {
    HapticFeedback.lightImpact();
    if (key == 'notifWater') notifWater = !notifWater;
    if (key == 'notifFasting') notifFasting = !notifFasting;
    if (key == 'healthSync') healthSync = !healthSync;
    _saveToPrefs();
    notifyListeners();
  }

  /// Silent haptic water addition — zero noisy top toast!
  void addWater(int ml) {
    HapticFeedback.lightImpact();
    _today = DateUtils.dateOnly(_now());
    _water[_dayKey(_today)] = (waterMl + ml).clamp(0, 6000);
    _saveToPrefs();
    notifyListeners();
  }

  LoggedMeal addFoodMeal({
    required FoodItem food,
    required MealSlot slot,
    required bool byGram,
    required double qty,
    required double customGrams,
  }) {
    _today = DateUtils.dateOnly(_now());
    final m =
        food.computeMacros(byGram: byGram, qty: qty, customGrams: customGrams);
    final amountText = byGram
        ? '${customGrams.round()}g'
        : '${qty == qty.roundToDouble() ? qty.round() : qty} ${food.displayUnit(region)}';
    final entry = LoggedMeal(
      id: 'm_${DateTime.now().microsecondsSinceEpoch}',
      icon: food.icon,
      name: '${food.displayName(region)} ($amountText)',
      slot: slot,
      kcal: m.kcal,
      protein: m.p,
      carbs: m.c,
      fat: m.f,
      timestamp: _now(),
    );
    _meals.insert(0, entry);
    HapticFeedback.mediumImpact();
    _saveToPrefs();
    notifyListeners();
    return entry;
  }

  LoggedMeal? removeMeal(String id) {
    final idx = _meals.indexWhere((m) => m.id == id);
    if (idx == -1) return null;
    final removed = _meals.removeAt(idx);
    HapticFeedback.lightImpact();
    _saveToPrefs();
    notifyListeners();
    return removed;
  }

  void restoreMeal(LoggedMeal meal) {
    _meals.insert(0, meal);
    HapticFeedback.selectionClick();
    _saveToPrefs();
    notifyListeners();
  }

  void setFastingPlan(String plan) {
    HapticFeedback.lightImpact();
    fastingPlan = plan;
    _saveToPrefs();
    notifyListeners();
  }

  void resetFasting() {
    _fastingStart = null;
    _pausedSeconds = 0;
    _saveToPrefs();
    notifyListeners();
  }

  void toggleFasting() {
    HapticFeedback.mediumImpact();
    if (fastingActive) {
      _pausedSeconds = fastingSeconds;
      _fastingStart = null;
    } else {
      _fastingStart = _now().subtract(Duration(seconds: _pausedSeconds));
    }
    _saveToPrefs();
    notifyListeners();
  }

  // ---------- PRO GPS CARDIO ENGINE ----------

  void setRunActivity(CardioActivity act) {
    HapticFeedback.lightImpact();
    runActivity = act;
    notifyListeners();
  }

  Future<void> toggleRun() async {
    HapticFeedback.mediumImpact();
    runActive = !runActive;
    final change = runActive ? _startRealGps() : _stopRealGps();
    notifyListeners();
    await change;
  }

  Future<void> ensureRunActive() async {
    if (!runActive) await toggleRun();
  }

  static Future<Stream<Position>?> _devicePositions() async {
    if (!await Geolocator.isLocationServiceEnabled()) return null;
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission != LocationPermission.always &&
        permission != LocationPermission.whileInUse) {
      return null;
    }
    return Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 4,
      ),
    );
  }

  Future<void> _startRealGps() async {
    final session = ++_gpsSession;
    void lostSignal() {
      if (_disposed || session != _gpsSession) return;
      _clearSignal();
      notifyListeners();
    }

    try {
      final stream = await _positions();
      if (_disposed || session != _gpsSession || stream == null) return;
      _gpsSub = stream.listen((pos) {
        if (session != _gpsSession || _disposed || !runActive) return;
        _recordPosition(pos);
        notifyListeners();
      }, onError: (Object _) => lostSignal(), onDone: lostSignal);
    } catch (_) {
      lostSignal();
    }
  }

  void _clearSignal() {
    _previousFix = null;
    gpsSignalLive = false;
    gpsAccuracyM = 0;
    runInstPaceSec = runCurrentSpeedKmh = runCurrentMet = 0;
    runZoneIndex = 0;
    runZoneLabelTR = runZoneLabelEN = '—';
  }

  void _recordPosition(Position pos) {
    if (!pos.accuracy.isFinite || pos.accuracy > 50 || pos.accuracy < 0) return;
    final current = GpsTrackPoint(
      lat: pos.latitude,
      lon: pos.longitude,
      alt: pos.altitude,
      time: pos.timestamp,
      startsSegment: _previousFix == null,
    );
    final prev = _previousFix;
    if (prev != null && !current.time.isAfter(prev.time)) return;
    gpsSignalLive = true;
    gpsAccuracyM = pos.accuracy.ceil();
    _previousFix = current;
    if (prev == null) {
      gpsPoints.add(current);
      return;
    }

    // Integrate only observed segments, never extrapolate from the last speed.
    final seconds = current.time.difference(prev.time).inMilliseconds / 1000;
    final km =
        ScienceEngine.haversineKm(prev.lat, prev.lon, current.lat, current.lon);
    final speed = km * 3600 / seconds;
    if (seconds > 15 || km >= 0.35 || speed > 100) {
      _clearSignal();
      return;
    }
    if (km <= 0.003) return;
    gpsPoints.add(current);
    final rise = current.alt - prev.alt;
    final gain = rise > 0.4 && rise < 25 ? rise : 0.0;
    runDistanceKm += km;
    runElevationM += gain;
    runCurrentSpeedKmh = speed;
    runInstPaceSec = seconds / km;
    final burn = ScienceEngine.computeInstantBurn(
      activity: runActivity,
      speedKmh: speed,
      gradeDecimal: gain / (km * 1000),
      weightKg: currentWeightKg,
      durationSeconds: seconds,
    );
    runActiveKcal += burn.activeKcal;
    runTotalKcal += burn.totalKcal;
    runCurrentMet = burn.met;
    runZoneIndex = burn.zoneIndex;
    runZoneLabelTR = burn.intensityZoneTR;
    runZoneLabelEN = burn.intensityZoneEN;
    if (runDistanceKm.floor() > paceHistory.length) {
      paceHistory.add((runSeconds - _lastSplit).toDouble());
      elevHistory.add(runElevationM);
      _lastSplit = runSeconds;
    }
  }

  Future<void> _stopRealGps() async {
    _gpsSession++;
    _clearSignal();
    final sub = _gpsSub;
    _gpsSub = null;
    await sub?.cancel();
  }

  Future<int> finishRunAndSync() async {
    runActive = false;
    final stopping = _stopRealGps();
    final burned = runActiveKcal.round();
    runAvgPaceSec = 0;
    _lastSplit = 0;
    paceHistory.clear();
    elevHistory.clear();
    if (burned > 0) {
      _today = DateUtils.dateOnly(_now());
      _burned[_dayKey(_today)] = caloriesBurned + burned;
    }
    runSeconds = 0;
    runDistanceKm = 0;
    runElevationM = 0;
    runActiveKcal = 0;
    runTotalKcal = 0;
    gpsPoints.clear();
    HapticFeedback.mediumImpact();
    _saveToPrefs();
    notifyListeners();
    await stopping;
    return burned;
  }

  @override
  void dispose() {
    _disposed = true;
    _ticker?.cancel();
    _gpsSub?.cancel();
    super.dispose();
  }
}
