import 'package:calora/main.dart';
import 'package:calora/screens/home_screen.dart';
import 'package:calora/screens/run_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> openApp(WidgetTester tester, double width,
    {double scale = 1}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 840);
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    tester.platformDispatcher.clearTextScaleFactorTestValue();
  });
  SharedPreferences.setMockInitialValues(
      {'onboardingDone': true, 'region': 'tr'});
  await tester.pumpWidget(const CaloraApp());
  await tester.pump();
  await tester.pump();
}

void main() {
  for (final width in [320.0, 393.0, 768.0]) {
    testWidgets('Summary branding and separated workout stats at $width',
        (tester) async {
      await openApp(tester, width, scale: width == 320 ? 1.2 : 1);
      final logo =
          find.image(const AssetImage('assets/images/calora_icon.png'));
      expect(logo, findsOneWidget);
      expect(tester.getTopLeft(logo).dx, lessThan(24));
      await tester.tap(find.text('Koşu'));
      await tester.pump();
      final state = tester.widget<RunScreen>(find.byType(RunScreen)).state;
      state.runActiveKcal = 1234;
      state.runTotalKcal = 1525;
      state.setTab(1);
      await tester.pump();
      final time = tester.getRect(find.text('00:00:00'));
      final label = tester.getRect(find.textContaining('Aktif / Toplam'));
      final calories = tester.getRect(find.text('1234 / 1525 kcal'));
      final chart = tester.getRect(find.text('Tempo & Rakım Profili'));
      final key = tester.getRect(find.text('Tempo'));
      expect(time.right + 16 <= label.left || time.bottom + 8 <= label.top,
          isTrue);
      expect(
          time.right + 16 <= calories.left || time.bottom + 8 <= calories.top,
          isTrue);
      expect(
          chart.right + 16 <= key.left || chart.bottom + 6 <= key.top, isTrue);
    });
  }
  testWidgets('A serving keeps its calories in grams and updates the summary',
      (tester) async {
    await openApp(tester, 360);
    final state = tester.widget<HomeScreen>(find.byType(HomeScreen)).state;
    await tester.tap(find.text('AI Tara'));
    await tester.pump();
    await tester.tap(find.text('Besin ve porsiyon seç'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.enterText(find.byType(TextField), 'tam buğday ekmeği');
    await tester.pump();
    expect(find.textContaining('(+74 kcal)'), findsOneWidget);
    await tester.tap(find.text('Gram (g)'));
    await tester.pump();
    expect(find.text('30 g'), findsOneWidget);
    expect(find.textContaining('(+74 kcal)'), findsOneWidget);
    await tester.tap(find.text('30 g'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 430));
    await tester.enterText(find.byType(TextFormField), '60,5');
    await tester.tap(find.text('Uygula'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 430));
    expect(find.text('60.5 g'), findsOneWidget);
    expect(find.textContaining('(+149 kcal)'), findsOneWidget);
    await tester.tap(find.text('Dilim'));
    await tester.pump();
    expect(find.textContaining('(+149 kcal)'), findsOneWidget);
    await tester.tap(find.text('Gram (g)'));
    await tester.pump();
    await tester.tap(find.text('60.5 g'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 430));
    await tester.enterText(find.byType(TextFormField), '30');
    await tester.tap(find.text('Uygula'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 430));
    await tester.tap(find.byIcon(Icons.add_rounded));
    await tester.pump();
    expect(find.text('55 g'), findsOneWidget);
    await tester.tap(find.textContaining('(+136 kcal)'));
    await tester.pump();
    expect(state.caloriesIn, 136);
    expect(state.meals.single.kcal, 136);
    await tester.pump(const Duration(seconds: 5));
  });
}
