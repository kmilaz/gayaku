import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/home_bottom_nav.dart';

Future<void> pumpNav(WidgetTester tester, int index) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: HomeBottomNav(currentIndex: index, onTap: (_) {}),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Items carrying the tinted pill the theme reserves for the open page.
int tintedPills(WidgetTester tester) => tester
    .widgetList<AnimatedContainer>(find.byType(AnimatedContainer))
    .where((pill) {
      final decoration = pill.decoration;
      return decoration is BoxDecoration &&
          decoration.color == AppPalette.light.accentTint;
    })
    .length;

void main() {
  testWidgets('the scan action is a camera, not a QR code', (tester) async {
    await pumpNav(tester, 2);

    expect(find.byIcon(Icons.photo_camera_outlined), findsOneWidget);
    expect(find.byIcon(Icons.qr_code_scanner), findsNothing);
  });

  testWidgets('the open page is marked on the scan tab and elsewhere', (
    tester,
  ) async {
    await pumpNav(tester, 2);
    // The scan action is always a red circle, so its ring is the only mark.
    expect(
      tester
          .widget<IconButton>(
            find.widgetWithIcon(IconButton, Icons.photo_camera_outlined),
          )
          .isSelected,
      isTrue,
    );
    expect(tintedPills(tester), 0);

    await pumpNav(tester, 0);
    expect(
      tester
          .widget<IconButton>(
            find.widgetWithIcon(IconButton, Icons.photo_camera_outlined),
          )
          .isSelected,
      isFalse,
    );
    expect(tintedPills(tester), 1);
  });
}
