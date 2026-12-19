import 'package:calora/state/calora_state.dart';
import 'package:calora/widgets/notification_settings.dart';
import 'package:calora/core/i18n.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const channel = MethodChannel('calora/notifications');
  late List<MethodCall> calls;
  late DateTime now;
  late bool allowed;

  Future<CaloraState> load(WidgetTester tester) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'initialTab') return 3;
      if (call.method == 'request') allowed = true;
      if (call.method == 'sync') {
        return {
          'allowed': allowed,
          'water': allowed,
          'workout': allowed,
          'fasting': false
        };
      }
      return allowed;
    });
    final state = CaloraState(now: () => now);
    await tester.pump();
    addTearDown(() {
      state.dispose();
      messenger.setMockMethodCallHandler(channel, null);
    });
    return state;
  }

  Map lastSync() => calls.lastWhere((call) => call.method == 'sync').arguments;
  setUp(() {
    now = DateTime(2026, 4, 20, 10);
    calls = [];
    allowed = false;
    SharedPreferences.setMockInitialValues(
        {'onboardingDone': true, 'region': 'tr'});
  });

  testWidgets(
      'Reminders respect the permission, channel, water goal, midnight and saved interval',
      (tester) async {
    final state = await load(tester);
    expect(state.currentTabIndex, 3);
    expect(state.alertsAllowed, false);
    expect(calls.any((c) => c.method == 'request'), isFalse);
    expect(await state.requestAlerts(), true);
    expect(state.waterAllowed, true);
    expect(state.fastAllowed, false);
    expect(await state.notificationAction('test'), true);
    state.setWaterInterval(3);
    state.addWater(5000);
    await tester.pump();
    expect(lastSync()['interval'], 3);
    expect(lastSync()['hydrated'], true);
    expect((await SharedPreferences.getInstance()).getInt('waterInterval'), 3);
    now = now.add(const Duration(days: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(lastSync()['hydrated'], false);
    state.toggleBoolSetting('notifWater');
    await tester.pump();
    expect(lastSync()['water'], false);
    allowed = false;
    await state.refreshAlerts();
    expect(state.workoutAllowed, false);
  });

  testWidgets(
      'Fasting alarm excludes pauses, follows plan and cancels on reset',
      (tester) async {
    allowed = true;
    final state = await load(tester);
    final original = now;
    state.toggleFasting();
    await tester.pump();
    expect(lastSync()['start'], original.millisecondsSinceEpoch);
    now = now.add(const Duration(hours: 3));
    state.toggleFasting();
    await tester.pump();
    expect(lastSync()['start'], 0);
    now = now.add(const Duration(hours: 1));
    state.toggleFasting();
    state.setFastingPlan('14:10');
    await tester.pump();
    expect(lastSync()['start'],
        original.add(const Duration(hours: 1)).millisecondsSinceEpoch);
    expect(lastSync()['goalHours'], 14);
    state.resetFast();
    await tester.pump();
    expect(lastSync()['start'], 0);
    expect(state.fastingSeconds, 0);
    expect(state.fastingActive, false);
    state.toggleFasting();
    state.toggleBoolSetting('notifFasting');
    await tester.pump();
    expect(lastSync()['fasting'], false);
  });

  testWidgets(
      'Profile offers permission and a real test notification on a small phone',
      (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final state = await load(tester);
    state.region = AppRegion.tr;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: AnimatedBuilder(
                    animation: state,
                    builder: (_, __) => NotificationSettings(state: state))))));
    await tester.tap(find.text('İzin ver'));
    await tester.pumpAndSettle();
    expect(find.text('Android ayarlarında kapalı'), findsOneWidget);
    await tester.tap(find.text('Bildirim dene'));
    await tester.pumpAndSettle();
    expect(calls.last.method, 'test');
  });
}
