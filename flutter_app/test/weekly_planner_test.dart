import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/navigation.dart';
import 'package:flutter_app/screens/weekly_planner.dart';
import 'package:flutter_app/services/outfit_service.dart';
import 'package:flutter_app/state/outfit_store.dart';
import 'package:flutter_app/state/planner_store.dart';
import 'package:flutter_app/state/wardrobe_store.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/placeholder_image.dart';

import 'fixtures.dart';

void main() {
  setUp(() {
    globalLanguage.value = 'id';
    wardrobeItems.value = wardrobeFixture;
    savedOutfits.value = [];
    plannerEntries.value = {};
    useOutfitService(DemoOutfitService());
    usePlannerService(DemoPlannerService());
  });

  tearDown(() {
    wardrobeItems.value = [];
    savedOutfits.value = [];
    plannerEntries.value = {};
  });

  Future<void> seedToday(WidgetTester tester) async {
    final today = dayKey(DateTime.now());
    final outfit = SavedOutfit(
      id: 'planner-test-look',
      name: 'Weekend Layers',
      itemIds: const [
        'seed-silk-blouse',
        'seed-straight-leg-jeans',
        'seed-classic-sneakers',
      ],
      threshold: 0.8,
    );
    await outfitService.save(outfit);
    final entry = PlannerEntry(
      day: today,
      outfitId: outfit.id,
      occasion: 'Kasual',
    );
    await plannerService.save(entry);
    savedOutfits.value = [outfit];
    plannerEntries.value = {today: entry};
  }

  testWidgets(
    'Planner shows the outfit hero and switches to a plan action on a date',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(420, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await seedToday(tester);
      await tester.pumpWidget(const MaterialApp(home: WeeklyPlanner()));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Kalender Outfit'), findsOneWidget);
      expect(find.text('Atur outfit'), findsOneWidget);
      expect(find.text('Kasual'), findsOneWidget);
      expect(find.byType(PlaceholderImage), findsNWidgets(3));
      expect(find.text('Hari ini'), findsOneWidget);

      final today = DateTime.now();
      final other = today.weekday == DateTime.sunday
          ? today.subtract(const Duration(days: 1))
          : today.add(const Duration(days: 1));
      await tester.tap(find.text('${other.day}'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Belum ada rencana'), findsOneWidget);
      expect(find.text('Rencanakan outfit'), findsOneWidget);

      await tester.tap(find.text('${today.day}'));
      await tester.pumpAndSettle();

      expect(find.text('Atur outfit'), findsOneWidget);
      expect(find.text('Kasual'), findsOneWidget);
    },
  );

  testWidgets('Planner renders its populated hero inside the shell', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await seedToday(tester);
    await tester.pumpWidget(const MaterialApp(home: NavShell(initialIndex: 3)));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Kalender Outfit'), findsOneWidget);
    expect(find.text('Atur outfit'), findsOneWidget);
  });
}
