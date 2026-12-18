import 'package:calora/widgets/pocket_unlock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final thumb = find.byKey(const ValueKey('pocket-unlock-thumb'));
  late int opens;
  Future<void> mount(WidgetTester tester, {double width = 340}) async {
    opens = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: width,
              child: PocketUnlock(tr: true, onUnlocked: () => opens++),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('Taps and drags outside the handle never open the lock',
      (tester) async {
    await mount(tester);
    final start = tester.getCenter(thumb);
    await tester.tap(thumb);
    await tester.tapAt(start + const Offset(270, 0));
    await tester.dragFrom(start + const Offset(60, 0), const Offset(210, 0));
    await tester.pumpAndSettle();
    expect(opens, 0);
    expect(tester.getCenter(thumb), start);
  });

  testWidgets('Short drags glide back and the next full swipe opens once',
      (tester) async {
    await mount(tester, width: 280);
    final start = tester.getCenter(thumb);
    await tester.drag(thumb, const Offset(135, 0));
    await tester.pump();
    expect(tester.getCenter(thumb).dx, greaterThan(start.dx));
    await tester.pumpAndSettle();
    expect(tester.getCenter(thumb), start);
    expect(opens, 0);
    final gesture = await tester.startGesture(start);
    await gesture.moveBy(const Offset(192, 0));
    await tester.pump();
    expect(opens, 0);
    expect(find.text('Açmak için bırak'), findsOneWidget);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(opens, 1);
  });

  testWidgets('Dragging back after the threshold keeps the lock closed',
      (tester) async {
    await mount(tester);
    final start = tester.getCenter(thumb);
    final gesture = await tester.startGesture(start);
    await gesture.moveBy(const Offset(266, 0));
    await tester.pump();
    expect(find.byIcon(Icons.lock_open_rounded), findsOneWidget);
    await gesture.moveBy(const Offset(-150, 0));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(tester.getCenter(thumb), start);
    expect(opens, 0);
  });

  testWidgets('A cancelled gesture cannot unlock even past the threshold',
      (tester) async {
    await mount(tester);
    final start = tester.getCenter(thumb);
    final gesture = await tester.startGesture(start);
    await gesture.moveBy(const Offset(266, 0));
    await tester.pump();
    await gesture.cancel();
    await tester.pumpAndSettle();
    expect(opens, 0);
    expect(tester.getCenter(thumb), start);
  });
}
