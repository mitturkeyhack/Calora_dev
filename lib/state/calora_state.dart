import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, TargetPlatform, kIsWeb;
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
  // No Health Connect provider is linked in this build.
  bool get healthSync => false;
  int currentTabIndex =
      0; // 0: Home, 1: Run, 2: AI Scan, 3: Fasting, 4: Analytics

  static const _alerts = MethodChannel('calora/notifications');
  bool get supportsAlerts =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  bool? alertsAllowed;
  bool waterAllowed = false, fastAllowed = false, workoutAllowed = false;
  bool lockDetails = true;
  int waterInterval = 2;
  bool get showingWorkout => _foreground;
  bool _asking = false;
  int _syncGeneration = 0;

  Future<void> refreshAlerts() async {
    if (!supportsAlerts || !ready || _disposed) return;
    _checkDay();
    final generation = ++_syncGeneration;
    try {
      final status = await _alerts.invokeMapMethod<String, bool>('sync', {
        'tr': _tr,
        'water': onboardingDone && notifWater,
        'hydrated': waterMl >= targets.waterMl,
        'interval': waterInterval,
        'fasting': onboardingDone && notifFasting,
        'start': _fastStarted == null
            ? 0
            : _fastStarted!.millisecondsSinceEpoch - _pausedSeconds * 1000,
        'goalHours': int.tryParse(fastingPlan.split(':').first) ?? 16,
      });
      if (_disposed || generation != _syncGeneration || status == null) return;
      alertsAllowed = status['allowed'] == true;
      waterAllowed = status['water'] == true;
      fastAllowed = status['fasting'] == true;
      workoutAllowed = status['workout'] == true;
    } on MissingPluginException {
      return;
    } on PlatformException {
      if (_disposed || generation != _syncGeneration) return;
      alertsAllowed = null;
      waterAllowed = fastAllowed = workoutAllowed = false;
    }
    notifyListeners();
  }

  Future<bool> requestAlerts() async {
    if (!supportsAlerts || _asking || _disposed) return false;
    _asking = true;
    try {
      await _alerts.invokeMethod<bool>('request');
      await refreshAlerts();
      return alertsAllowed == true;
    } on Exception {
      return false;
    } finally {
      _asking = false;
    }
  }

  Future<bool> notificationAction(String action) async {
    if (!supportsAlerts) return false;
    try {
      if (action == 'settings') {
        await _alerts.invokeMethod<void>('settings');
        return true;
      }
      if (action == 'test' &&
          (alertsAllowed == true || await requestAlerts())) {
        return await _alerts.invokeMethod<bool>('test', {'tr': _tr}) ?? false;
      }
    } on Exception {
      return false;
    }
    return false;
  }

  Future<void> _connectAlerts() async {
    if (!supportsAlerts) return;
    _alerts.setMethodCallHandler((call) async {
      if (!_disposed && call.method == 'openTab') setTab(call.arguments as int);
    });
    try {
      final tab = await _alerts.invokeMethod<int>('initialTab');
      if (tab != null && !_disposed && onboardingDone) setTab(tab);
    } on Exception {
      // An Android channel is not present in Flutter-only tests.
    }
    await refreshAlerts();
  }

  void setWaterInterval(int hours) {
    if (hours < 1 || hours > 4) return;
    waterInterval = hours;
    _saveToPrefs();
    unawaited(refreshAlerts());
    notifyListeners();
  }

  // User Profile & Scientific Targets
  String userName = '';
  int? ageYears;
  EnergyFormula formula = EnergyFormula.unspecified;
  DailyActivity activity = DailyActivity.light;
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
    if (!supportsAlerts) return;
    final stats = workoutStats;
    final title = 'Calora • $activityName';
    final signature = '$title|$stats|$lockDetails';
    if (method == 'update' && (!_foreground || _lastStats == signature)) {
      return;
    }
    if (method == 'stop' && !_foreground) return;
    final session = _gpsSession;
    _foreground = method != 'stop';
    _lastStats = method == 'update' ? signature : null;
    try {
      final active = await _workout.invokeMethod<bool>(method, {
        'details': lockDetails,
        'channel': _tr ? 'Antrenman' : 'Workout',
        'title': title,
        'stats': stats,
        'elapsed': _durationMs,
      });
      if (_gpsSession != session || _disposed) return;
      if (method == 'update' && active == false && _foreground) {
        _foreground = false;
        if (!_disposed) notifyListeners();
      }
    } on PlatformException catch (e) {
      if (_gpsSession != session || _disposed) return;
      if (method == 'start') _foreground = false;
      _lastStats = null;
      debugPrint('Workout notification: ${e.code}');
    } on MissingPluginException {
      if (session == _gpsSession) _foreground = false;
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

  CaloraState({this.accountId, DateTime Function()? now})
      : _now = now ?? DateTime.now {
    _day = DateUtils.dateOnly(_now());
    targets = ScienceEngine.computeDailyTargets(
      currentWeightKg: currentWeightKg,
      targetWeightKg: targetWeightKg,
      heightCm: heightCm,
      goalType: goalType,
      ageYears: ageYears ?? 29,
      formula: formula, activity: activity,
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
  int get dailyBudget => targets.calories + caloriesBurned;
  int get caloriesRemaining => math.max(0, dailyBudget - caloriesIn);
  int get caloriesOver => math.max(0, caloriesIn - dailyBudget);
  final String? accountId;
  String storageKey(String key) =>
      accountId == null ? key : 'account.${accountId!}.$key';

  int get runSteps => ScienceEngine.estimateSteps(
        distanceKm: runDistanceKm,
        heightCm: heightCm,
        activity: runActivity,
      );

  Future<void> _loadFromPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      onboardingDone = prefs.getBool(storageKey('onboardingDone')) ?? false;
      ageYears = prefs.getInt(storageKey('ageYears'));
      formula = EnergyFormula.values.asNameMap()[prefs.getString(storageKey('formula'))] ?? formula;
      activity = DailyActivity.values.asNameMap()[prefs.getString(storageKey('dailyActivity'))] ?? activity;
      userName = prefs.getString(storageKey('userName')) ?? userName;
      currentWeightKg =
          prefs.getDouble(storageKey('currentWeightKg')) ?? currentWeightKg;
      targetWeightKg =
          prefs.getDouble(storageKey('targetWeightKg')) ?? targetWeightKg;
      heightCm = prefs.getDouble(storageKey('heightCm')) ?? heightCm;
      final goalStr = prefs.getString(storageKey('goalType'));
      if (goalStr != null) {
        goalType = GoalType.values
            .firstWhere((e) => e.name == goalStr, orElse: () => GoalType.lose);
      }
      final regStr = prefs.getString(storageKey('region'));
      automaticRegion =
          prefs.getBool(storageKey('autoRegion')) ?? (regStr == null);
      if (regStr != null && !automaticRegion) {
        region = AppRegion.values
            .firstWhere((e) => e.name == regStr, orElse: () => region);
      }
      final dark = prefs.getBool(storageKey('darkMode'));
      if (dark != null) themeMode = dark ? ThemeMode.dark : ThemeMode.light;
      imperialUnits = prefs.getBool(storageKey('imperialUnits')) ?? false;
      lockDetails = prefs.getBool(storageKey('lockDetails')) ?? true;
      waterInterval =
          (prefs.getInt(storageKey('waterInterval')) ?? 2).clamp(1, 4);
      notifWater = prefs.getBool(storageKey('notifWater')) ?? notifWater;
      notifFasting = prefs.getBool(storageKey('notifFasting')) ?? notifFasting;

      _pausedSeconds = prefs.getInt(storageKey('pausedSeconds')) ?? 0;
      _fastStarted =
          DateTime.tryParse(prefs.getString(storageKey('fastStarted')) ?? '');
      // Keep undated counters from older installations on the upgrade day.
      final savedDay = prefs.getString(storageKey('counterDay'));
      final waterJson = prefs.getString(storageKey('waterHistory'));
      if (waterJson != null) {
        _waterHistory
            .addAll(Map<String, int>.from(jsonDecode(waterJson) as Map));
      } else {
        _waterHistory[savedDay ?? _day.toIso8601String()] =
            prefs.getInt(storageKey('waterMl')) ?? 0;
        await prefs.setString(
            storageKey('waterHistory'), jsonEncode(_waterHistory));
      }
      if (savedDay == null || savedDay == _day.toIso8601String()) {
        caloriesBurned =
            prefs.getInt(storageKey('caloriesBurned')) ?? caloriesBurned;
        if (savedDay == null) {
          await prefs.setString(
              storageKey('counterDay'), _day.toIso8601String());
        }
      }
      fastingPlan = prefs.getString(storageKey('fastingPlan')) ?? fastingPlan;
      final mealsRaw = prefs.getString(storageKey('mealsJson'));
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
        unawaited(_connectAlerts());
        notifyListeners();
      }
    }
  }

  Future<void> _saveToPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(storageKey('onboardingDone'), onboardingDone);
      await prefs.setString(storageKey('formula'),formula.name);
      await prefs.setString(storageKey('dailyActivity'),activity.name);
      await prefs.setString(storageKey('userName'), userName);
      if (ageYears != null) {
        await prefs.setInt(storageKey('ageYears'), ageYears!);
      } else {
        await prefs.remove(storageKey('ageYears'));
      }
      await prefs.setDouble(storageKey('currentWeightKg'), currentWeightKg);
      await prefs.setDouble(storageKey('targetWeightKg'), targetWeightKg);
      await prefs.setDouble(storageKey('heightCm'), heightCm);
      await prefs.setString(storageKey('goalType'), goalType.name);
      await prefs.setString(storageKey('region'), region.name);
      await prefs.setBool(storageKey('autoRegion'), automaticRegion);
      await prefs.setBool(storageKey('darkMode'), themeMode == ThemeMode.dark);
      await prefs.setBool(storageKey('imperialUnits'), imperialUnits);
      await prefs.setBool(storageKey('lockDetails'), lockDetails);
      await prefs.setInt(storageKey('waterInterval'), waterInterval);
      await prefs.setBool(storageKey('notifWater'), notifWater);
      await prefs.setBool(storageKey('notifFasting'), notifFasting);

      await prefs.setInt(storageKey('pausedSeconds'), _pausedSeconds);
      await prefs.setString(storageKey('fastStarted'),
          _fastStarted?.toUtc().toIso8601String() ?? '');
      await prefs.setString(storageKey('counterDay'), _day.toIso8601String());
      await prefs.setString(
          storageKey('waterHistory'), jsonEncode(_waterHistory));
      await prefs.setInt(storageKey('caloriesBurned'), caloriesBurned);
      await prefs.setString(storageKey('fastingPlan'), fastingPlan);
      await prefs.setString(storageKey('mealsJson'),
          jsonEncode(_history.map((e) => e.toJson()).toList()));
    } catch (_) {}
  }

  void _recalcTargets() {
    targets = ScienceEngine.computeDailyTargets(
      currentWeightKg: currentWeightKg,
      targetWeightKg: targetWeightKg,
      heightCm: heightCm,
      goalType: goalType,
      ageYears: ageYears ?? 29,
      formula: formula, activity: activity,
    );
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      final previousDay = _day;
      _checkDay();
      if (previousDay != _day) unawaited(refreshAlerts());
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
    EnergyFormula? energyFormula,
    DailyActivity? dailyActivity,
    required double currentW,
    required double targetW,
    required double height,
    required GoalType goal,
  }) {
    HapticFeedback.mediumImpact();
    userName = name.trim();
    ageYears = age;
    formula = energyFormula ?? formula;
    activity = dailyActivity ?? activity;
    currentWeightKg = currentW;
    targetWeightKg = targetW;
    heightCm = height;
    goalType = goal;
    onboardingDone = true;
    _recalcTargets();
    _saveToPrefs();
    unawaited(refreshAlerts());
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
    unawaited(refreshAlerts());
    notifyListeners();
  }

  bool automaticRegion = true;

  void followDeviceLocale() {
    if (automaticRegion && ready && CaloraI18n.detectSystemRegion() != region) {
      setRegion(CaloraI18n.detectSystemRegion(), automatic: true);
    }
  }

  void setRegion(AppRegion r, {bool automatic = false}) {
    automaticRegion = automatic;
    HapticFeedback.selectionClick();
    region = r;
    _saveToPrefs();
    unawaited(refreshAlerts());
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
    if (key != 'notifWater' && key != 'notifFasting' && key != 'lockDetails') {
      return;
    }
    if (key == 'notifWater') notifWater = !notifWater;
    if (key == 'notifFasting') notifFasting = !notifFasting;
    if (key == 'lockDetails') {
      lockDetails = !lockDetails;
      if (_foreground) unawaited(_notification('update'));
    }

    _saveToPrefs();
    unawaited(refreshAlerts());
    notifyListeners();
  }

  /// Silent haptic water addition — zero noisy top toast!
  void addWater(int ml) {
    HapticFeedback.lightImpact();
    _checkDay();
    _waterHistory[_day.toIso8601String()] = (waterMl + ml).clamp(0, 6000);
    _saveToPrefs();
    unawaited(refreshAlerts());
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
    final amount =
        m.grams.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
    final amountText = byGram ||
            food.isOnlineResult ||
            qty * 2 != (qty * 2).round()
        ? '$amount${food.measure}'
        : '${qty == qty.roundToDouble() ? qty.round() : qty} ${food.displayUnit(region)}';
    final entry = LoggedMeal(
      id: 'm_${DateTime.now().microsecondsSinceEpoch}',
      icon: food.icon,
      name: '${food.displayName(region)} ($amountText)',
      slot: slot,
      kcal: m.kcal,
      hasMacros: food.hasMacros,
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
    unawaited(refreshAlerts());
    notifyListeners();
  }

  void toggleFasting() {
    HapticFeedback.mediumImpact();
    if (fastingActive) {
      _pausedSeconds = fastingSeconds;
      _fastStarted = null;
    } else {
      _fastStarted = _now();
      if (notifFasting && alertsAllowed == false) unawaited(requestAlerts());
    }
    _saveToPrefs();
    unawaited(refreshAlerts());
    notifyListeners();
  }

  void resetFast() {
    _fastStarted = null;
    _pausedSeconds = 0;
    _saveToPrefs();
    unawaited(refreshAlerts());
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
      if (supportsAlerts && alertsAllowed == false) await requestAlerts();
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
    if (supportsAlerts && ready) _alerts.setMethodCallHandler(null);
    _gpsSession++;
    unawaited(_notification('stop'));
    _ticker?.cancel();
    _gpsSub?.cancel();
    super.dispose();
  }
}
