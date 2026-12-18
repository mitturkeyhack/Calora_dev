import 'dart:io';
import 'package:calora/main.dart';
import 'package:calora/screens/home_screen.dart';
import 'package:calora/screens/profile_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() async {
    // The default test font uses square glyphs. Exercise phone layouts with Roboto.
    final fonts =
        "${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts";
    final loader = FontLoader('Roboto');
    for (final weight in ['Regular', 'Bold', 'Black']) {
      final font = File('$fonts/Roboto-$weight.ttf');
      loader.addFont(font.readAsBytes().then(ByteData.sublistView));
    }
    await loader.load();
  });

  for (final width in [320, 390]) {
    testWidgets('Main tabs, water, food and settings at $width logical pixels',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize =
          Size(width.toDouble(), width == 320 ? 568 : 800);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({
        'onboardingDone': true,
        'region': 'tr',
        'darkMode': width == 390,
      });
      await tester.pumpWidget(const CaloraApp());
      await tester.pump();
      final state = tester.widget<HomeScreen>(find.byType(HomeScreen)).state;
      for (final label in ['Koşu', 'Foto', 'Oruç', 'Analiz', 'Özet']) {
        await tester.tap(find.text(label));
        await tester.pump();
      }
      await tester.ensureVisible(find.text('+250 ml'));
      await tester.pump();
      await tester.tap(find.text('+250 ml'));
      await tester.pump();
      expect(state.waterMl, 250);
      await tester.ensureVisible(find.text('+ Besin Ara'));
      await tester.pump();
      await tester.tap(find.text('+ Besin Ara'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Ayran');
      await tester.pump();
      await tester.tap(find.text('Ayran').last);
      await tester.pumpAndSettle();
      final add = find.textContaining('Kahvaltıya Ekle');
      await tester.ensureVisible(add);
      await tester.pump();
      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(state.meals, hasLength(1));
      await tester.tap(find.text('Geri Al'));
      await tester.pumpAndSettle();
      expect(state.meals, isEmpty);
      await tester.tap(find.byIcon(Icons.arrow_back_rounded));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('K'));
      await tester.pump();
      await tester.tap(find.text('K'));
      await tester.pumpAndSettle();
      expect(find.byType(ProfileScreen), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
