import 'package:calora/core/i18n.dart';
import 'package:calora/screens/fasting_screen.dart';
import 'package:calora/state/calora_state.dart';
import 'package:calora/widgets/fasting_landscape.dart';
import 'package:calora/widgets/fasting_phases.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<void> buildCard(WidgetTester tester, int elapsed,
      {bool active = true,
      bool reduce = false,
      bool visible = true,
      bool tr = true}) async {
    await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
            data: MediaQueryData(disableAnimations: reduce),
            child: Scaffold(
                body: SingleChildScrollView(
                    child: SizedBox(
                        width: 328,
                        child: FastingPhases(
                            seconds: elapsed,
                            active: active,
                            visible: visible,
                            tr: tr)))))));
    await tester.pump(const Duration(milliseconds: 550));
  }

  Animation<double> motion(WidgetTester tester) => tester
      .widgetList<CustomPaint>(find.byType(CustomPaint))
      .map((w) => w.painter)
      .whereType<FastingLandscape>()
      .single
      .motion;

  test('Each connector fills proportionally to the length of its phase', () {
    for (final (hour, fraction) in [
      (0, 0.0),
      (2, 1 / 6),
      (8, .5),
      (14, 5 / 6),
      (16, 1.0),
      (20, 1.0)
    ]) {
      final phases = FastingPhases(
          seconds: hour * 3600, active: true, visible: true, tr: true);
      expect(phases.timelineProgress, closeTo(fraction, .00001));
    }
  });

  testWidgets('Time boundaries switch the scene without resetting the fast',
      (tester) async {
    for (final (second, index) in [
      (0, 0),
      (14399, 0),
      (14400, 1),
      (43199, 1),
      (43200, 2),
      (57599, 2),
      (57600, 3),
      (90000, 3)
    ]) {
      await buildCard(tester, second);
      expect(find.byKey(ValueKey('phase-scene-$index')), findsOneWidget);
      expect(find.text('Şu an'), findsOneWidget);
    }
  });

  testWidgets(
      'Tap, swipe and return browse estimates without changing the current phase',
      (tester) async {
    await buildCard(tester, 5 * 3600);
    expect(find.text('Glikojen kullanımı'), findsOneWidget);
    await tester.tap(find.text('16+ sa'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Uzayan açlık'), findsOneWidget);
    expect(find.text('Önizleme'), findsOneWidget);
    await tester.fling(find.text('Uzayan açlık'), const Offset(140, 0), 900);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Yağ kullanımı'), findsOneWidget);
    await tester.tap(find.text('Geri dön'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Glikojen kullanımı'), findsOneWidget);
    expect(find.text('Şu an'), findsOneWidget);
  });

  testWidgets('Landscape stops on pause, hidden tab and reduced motion',
      (tester) async {
    await buildCard(tester, 0, active: false);
    expect(find.text('Başlangıç'), findsOneWidget);
    await buildCard(tester, 400);
    final animation = motion(tester);
    final initial = animation.value;
    await tester.pump(const Duration(milliseconds: 300));
    expect(animation.value, isNot(initial));
    for (final (active, hidden, reduced) in [
      (false, false, false),
      (true, true, false),
      (true, false, true)
    ]) {
      await buildCard(tester, 400,
          active: active, visible: !hidden, reduce: reduced);
      final stopped = motion(tester).value;
      await tester.pump(const Duration(seconds: 1));
      expect(motion(tester).value, stopped);
    }
    await buildCard(tester, 57600, reduce: true, tr: false);
    expect(find.text('Extended fast'), findsOneWidget);
    expect(find.text('16+ h'), findsOneWidget);
  });

  testWidgets('Fasting screen keeps its timer on small screens with large text',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 700);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var now = DateTime(2026, 3, 21, 5);
    SharedPreferences.setMockInitialValues({'region': AppRegion.tr.name});
    final state = CaloraState(now: () => now)..currentTabIndex = 3;
    await tester.pump();
    await tester.pumpWidget(MaterialApp(
        theme: ThemeData.dark(),
        home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.35)),
            child: Scaffold(
                body: ListenableBuilder(
                    listenable: state,
                    builder: (_, __) => FastingScreen(state: state))))));
    await tester.tap(find.text('Orucu başlat'));
    await tester.pump();
    now = now.add(const Duration(hours: 13));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Yağ kullanımı'), findsOneWidget);
    await tester.tap(find.text('Duraklat'));
    await tester.pump();
    now = now.add(const Duration(hours: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(state.fastingSeconds, 13 * 3600);
    state.dispose();
  });
}
