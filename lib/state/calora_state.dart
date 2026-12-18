import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, TargetPlatform;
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

  const GpsTrackPoint({
    required this.lat,
    required this.lon,
    required this.alt,
    required this.time,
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
      0; // 0: Home, 1: Run, 2: AI Scan, 3: Fasting, 4: Analytics

  // User Profile & Scientific Targets
  String userName = '';
  int? ageYears;
  double currentWeightKg = 76.4;
  double targetWeightKg = 70.0;
  double heightCm = 178.0;
  GoalType goalType = GoalType.lose;
  late DailyTargets targets;

  // Daily Nutrition & Water Logs
  int caloriesBurned = 0;
  final Map<String, int> _waterHistory = {};
  int waterOn(DateTime day) => _waterHistory[day.toIso8601String()] ?? 0;
  int get waterMl => waterOn(_day);
  List<DateTime> get lastWeek => List.generate(
        7,
        (i) => DateTime(_day.year, _day.month, _day.day - 6 + i),
      );
  int get mealStreak {
    final days =
        _history.map((m) => DateUtils.dateOnly(m.timestamp.toLocal())).toSet();
    var count = 0;
    while (days.contains(DateTime(_day.year, _day.month, _day.day - count))) {
      count++;
    }
    return count;
  }

  List<bool> get mealDays {
    final dates =
        _history.map((m) => DateUtils.dateOnly(m.timestamp.toLocal())).toSet();
    return List.generate(
        14,
        (i) => dates.contains(
              DateTime(_day.year, _day.month, _day.day - 13 + i),
            ));
  }

  int caloriesOn(DateTime day) => _history
      .where((meal) => DateUtils.isSameDay(meal.timestamp.toLocal(), day))
      .fold(0, (sum, meal) => sum + meal.kcal);
  final List<LoggedMeal> _history = [];
  Iterable<LoggedMeal> get meals => _history.where(
        (meal) => DateUtils.isSameDay(meal.timestamp.toLocal(), _day),
      );
  late DateTime _day;
  final DateTime Function() _now;
  bool ready = false;
  bool _disposed = false;

  // Fasting Timer
  String fastingPlan = '16:8';
  DateTime? _fastStarted;
  int _pausedSeconds = 0;
  bool get fastingActive => _fastStarted != null;
  int get fastingSeconds =>
      _pausedSeconds +
      (_fastStarted == null
          ? 0
          : math.max(0, _now().difference(_fastStarted!).inSeconds));

  // Pro GPS Cardio Session (2024 Compendium + ACSM Engine)
  CardioActivity runActivity = CardioActivity.run;
  DateTime? _runStart;
  int _elapsedMs = 0;
  bool get runActive => _runStart != null;
  int get _durationMs =>
      _elapsedMs +
      (_runStart == null
          ? 0
          : math.max(0, _now().difference(_runStart!).inMilliseconds));
  int get runSeconds => _durationMs ~/ 1000;
  static const _workout = MethodChannel('calora/workout');
  bool _foreground = false;
  String? _lastStats;
  bool get _tr => CaloraI18n.isTR(region);

  String get activityName => switch (runActivity) {
        CardioActivity.run => _tr ? 'Koşu' : 'Run',
        CardioActivity.walk => _tr ? 'Yürüyüş' : 'Walk',
        CardioActivity.cycle => _tr ? 'Bisiklet' : 'Cycling',
      };

  String get workoutStats {
    final distance =
        ScienceEngine.formatDist(runDistanceKm, imperial: imperialUnits);
    final pace = gpsSignalLive && runInstPaceSec > 0
        ? "${ScienceEngine.formatPace(runInstPaceSec, imperial: imperialUnits)}/${imperialUnits ? 'mi' : 'km'}"
        : gpsSignalLive
            ? '—'
            : (_tr ? 'GPS bekleniyor' : 'No GPS fix');
    return '$distance • $pace • ≈${runActiveKcal.round()} kcal';
  }

  Future<void> _notification(String method) async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    final stats = workoutStats;
    final title = 'Calora • $activityName';
    if (method == 'update' && (!_foreground || _lastStats == title + stats)) {
      return;
    }
    if (method == 'stop' && !_foreground) return;
    _foreground = method != 'stop';
    _lastStats = method == 'update' ? title + stats : null;
    try {
      await _workout.invokeMethod<void>(method, {
        'channel': _tr ? 'Antrenman' : 'Workout',
        'title': title,
        'stats': stats,
        'elapsed': _durationMs,
      });
    } on PlatformException catch (e) {
      debugPrint('Workout notification: ${e.code}');
    } on MissingPluginException {
      _foreground = false;
    }
  }

  bool gpsSignalLive = false;
  int gpsAccuracyM = 0;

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
  GpsTrackPoint? _lastFix;
  int _gpsSession = 0;
  List<GpsTrackPoint> gpsPoints = [];
  List<double> paceHistory = [];
  List<double> elevHistory = [];

  Timer? _ticker;
  StreamSubscription<Position>? _gpsSub;

  CaloraState({DateTime Function()? now}) : _now = now ?? DateTime.now {
    _day = DateUtils.dateOnly(_now());
    targets = ScienceEngine.computeDailyTargets(
      currentWeightKg: currentWeightKg,
      targetWeightKg: targetWeightKg,
      heightCm: heightCm,
      goalType: goalType,
      ageYears: ageYears ?? 29,
    );
    _loadFromPrefs();
  }

  void _checkDay() {
    final today = DateUtils.dateOnly(_now());
    if (today == _day) return;
    _day = today;
    caloriesBurned = 0;
    _saveToPrefs();
  }

  int get caloriesIn => meals.fold(0, (sum, m) => sum + m.kcal);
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

  Future<void> _loadFromPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      onboardingDone = prefs.getBool('onboardingDone') ?? false;
      ageYears = prefs.getInt('ageYears');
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
      _fastStarted = DateTime.tryParse(prefs.getString('fastStarted') ?? '');
      // Keep undated counters from older installations on the upgrade day.
      final savedDay = prefs.getString('counterDay');
      final waterJson = prefs.getString('waterHistory');
      if (waterJson != null) {
        _waterHistory
            .addAll(Map<String, int>.from(jsonDecode(waterJson) as Map));
      } else {
        _waterHistory[savedDay ?? _day.toIso8601String()] =
            prefs.getInt('waterMl') ?? 0;
        await prefs.setString('waterHistory', jsonEncode(_waterHistory));
      }
      if (savedDay == null || savedDay == _day.toIso8601String()) {
        caloriesBurned = prefs.getInt('caloriesBurned') ?? caloriesBurned;
        if (savedDay == null) {
          await prefs.setString('counterDay', _day.toIso8601String());
        }
      }
      fastingPlan = prefs.getString('fastingPlan') ?? fastingPlan;
      final mealsRaw = prefs.getString('mealsJson');
      if (mealsRaw != null) {
        final decoded = jsonDecode(mealsRaw) as List;
        for (final item in decoded) {
          try {
            final meal = LoggedMeal.fromJson(item as Map<String, dynamic>);
            if (!meal.id.startsWith('seed_')) _history.add(meal);
          } catch (error) {
            debugPrint('Skipping invalid meal: ${error.runtimeType}');
          }
        }
      }
    } catch (error) {
      debugPrint('Preferences unavailable: ${error.runtimeType}');
    } finally {
      if (!_disposed) {
        _recalcTargets();
        ready = true;
        _startTicker();
        notifyListeners();
      }
    }
  }

  Future<void> _saveToPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('onboardingDone', onboardingDone);
      await prefs.setString('userName', userName);
      if (ageYears != null) {
        await prefs.setInt('ageYears', ageYears!);
      } else {
        await prefs.remove('ageYears');
      }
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
      await prefs.setInt('pausedSeconds', _pausedSeconds);
      await prefs.setString(
          'fastStarted', _fastStarted?.toUtc().toIso8601String() ?? '');
      await prefs.setString('counterDay', _day.toIso8601String());
      await prefs.setString('waterHistory', jsonEncode(_waterHistory));
      await prefs.setInt('caloriesBurned', caloriesBurned);
      await prefs.setString('fastingPlan', fastingPlan);
      await prefs.setString(
          'mealsJson', jsonEncode(_history.map((e) => e.toJson()).toList()));
    } catch (_) {}
  }

  void _recalcTargets() {
    targets = ScienceEngine.computeDailyTargets(
      currentWeightKg: currentWeightKg,
      targetWeightKg: targetWeightKg,
      heightCm: heightCm,
      goalType: goalType,
      ageYears: ageYears ?? 29,
    );
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      final previousDay = _day;
      _checkDay();
      final changed = previousDay != _day || fastingActive || runActive;
      if (runActive) {
        if (_lastFix != null &&
            _now().difference(_lastFix!.time).inSeconds > 15) {
          _clearFix();
        }
        unawaited(_notification('update'));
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
    int? age,
    required double currentW,
    required double targetW,
    required double height,
    required GoalType goal,
  }) {
    HapticFeedback.mediumImpact();
    userName = name.trim();
    ageYears = age;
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
    _checkDay();
    _waterHistory[_day.toIso8601String()] = (waterMl + ml).clamp(0, 6000);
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
    _history.insert(0, entry);
    HapticFeedback.mediumImpact();
    _saveToPrefs();
    notifyListeners();
    return entry;
  }

  LoggedMeal? removeMeal(String id) {
    final idx = _history.indexWhere((m) => m.id == id);
    if (idx == -1) return null;
    final removed = _history.removeAt(idx);
    HapticFeedback.lightImpact();
    _saveToPrefs();
    notifyListeners();
    return removed;
  }

  void restoreMeal(LoggedMeal meal) {
    _history.insert(0, meal);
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

  void toggleFasting() {
    HapticFeedback.mediumImpact();
    if (fastingActive) {
      _pausedSeconds = fastingSeconds;
      _fastStarted = null;
    } else {
      _fastStarted = _now();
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
    if (!runActive) {
      await ensureRunActive();
      return;
    }
    _elapsedMs = _durationMs;
    _runStart = null;
    await _stopRealGps();
    if (!_disposed) notifyListeners();
  }

  Future<void> ensureRunActive() async {
    if (!runActive) {
      _runStart = _now();
      notifyListeners();
      await _startRealGps();
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> _startRealGps() async {
    final session = ++_gpsSession;
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled || session != _gpsSession) return;
      var perm = await Geolocator.checkPermission();
      if (session != _gpsSession) return;
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm != LocationPermission.whileInUse &&
          perm != LocationPermission.always) {
        return;
      }

      if (session != _gpsSession) return;
      unawaited(_notification('start'));
      _gpsSub = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.bestForNavigation,
          distanceFilter: 4,
        ),
      ).listen((pos) {
        if (session != _gpsSession) return;
        recordPosition(pos);
      }, onError: (Object error) {
        if (session != _gpsSession) return;
        _clearFix();
        unawaited(_notification('stop'));
        notifyListeners();
      }, onDone: () {
        if (session != _gpsSession) return;
        _clearFix();
        unawaited(_notification('stop'));
        notifyListeners();
      });
    } catch (_) {
      if (session == _gpsSession) {
        _clearFix();
        unawaited(_notification('stop'));
      }
    }
  }

  void _clearFix() {
    _lastFix = null;
    gpsSignalLive = false;
    runCurrentSpeedKmh = runInstPaceSec = runCurrentMet = 0;
    runZoneIndex = 0;
    runZoneLabelTR = runZoneLabelEN = '—';
  }

  void recordPosition(Position pos) {
    if (!runActive || !pos.accuracy.isFinite || pos.accuracy > 50) return;
    final previous = _lastFix;
    final point = GpsTrackPoint(
      lat: pos.latitude,
      lon: pos.longitude,
      alt: pos.altitude,
      time: pos.timestamp,
    );
    if (_now().difference(point.time).inSeconds.abs() > 15) return;
    if (previous != null && !point.time.isAfter(previous.time)) return;
    _clearFix();
    gpsSignalLive = true;
    gpsAccuracyM = pos.accuracy.round();
    _lastFix = point;
    gpsPoints.add(point);
    if (previous != null) {
      final seconds =
          point.time.difference(previous.time).inMilliseconds / 1000;
      final km = ScienceEngine.haversineKm(
          previous.lat, previous.lon, point.lat, point.lon);
      final speed = km * 3600 / seconds;
      if (seconds <= 15 &&
          km > 0.003 &&
          speed > 0.8 &&
          speed < 100 &&
          (!pos.hasSpeed || pos.speed > 0)) {
        final gain = point.alt - previous.alt;
        final climb = gain > 0.4 && gain < 25 ? gain : 0.0;
        final burn = ScienceEngine.computeInstantBurn(
          activity: runActivity,
          speedKmh: speed,
          gradeDecimal: climb / (km * 1000),
          weightKg: currentWeightKg,
          durationSeconds: seconds,
        );
        final previousKm = runDistanceKm.floor();
        runDistanceKm += km;
        runElevationM += climb;
        runCurrentSpeedKmh = speed;
        runInstPaceSec = 3600 / speed;
        runAvgPaceSec = runSeconds / runDistanceKm;
        runActiveKcal += burn.activeKcal;
        runTotalKcal += burn.totalKcal;
        runCurrentMet = burn.met;
        runZoneIndex = burn.zoneIndex;
        runZoneLabelTR = burn.intensityZoneTR;
        runZoneLabelEN = burn.intensityZoneEN;
        if (runDistanceKm.floor() > previousKm) {
          paceHistory = [...paceHistory, runAvgPaceSec];
          elevHistory = [...elevHistory, runElevationM];
        }
      }
    }
    notifyListeners();
  }

  Future<void> _stopRealGps() async {
    _gpsSession++;
    unawaited(_notification('stop'));
    _clearFix();
    final subscription = _gpsSub;
    _gpsSub = null;
    await subscription?.cancel();
  }

  Future<int> finishRunAndSync() async {
    _elapsedMs = _durationMs;
    _runStart = null;
    await _stopRealGps();
    _checkDay();
    final burned = runActiveKcal.round();
    runAvgPaceSec = 0;
    paceHistory = [];
    elevHistory = [];
    if (burned > 0) {
      caloriesBurned += burned;
    }
    _elapsedMs = 0;
    runDistanceKm = 0;
    runElevationM = 0;
    runActiveKcal = 0;
    runTotalKcal = 0;
    gpsPoints.clear();
    HapticFeedback.mediumImpact();
    _saveToPrefs();
    if (!_disposed) notifyListeners();
    return burned;
  }

  @override
  void dispose() {
    _disposed = true;
    _gpsSession++;
    unawaited(_notification('stop'));
    _ticker?.cancel();
    _gpsSub?.cancel();
    super.dispose();
  }
}
