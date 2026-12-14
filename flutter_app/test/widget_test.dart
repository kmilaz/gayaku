import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_app/screens/home_screen.dart';
import 'package:flutter_app/screens/favorites_screen.dart';
import 'package:flutter_app/screens/wardrobe_screen.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/state/outfit_store.dart';
import 'package:flutter_app/state/wardrobe_store.dart';
import 'package:flutter_app/widgets/greeting_header.dart';

import 'fixtures.dart';

void main() {
  testWidgets('HomeScreen renders all sections at 420px', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
    await tester.pumpAndSettle();

    final greeting = GreetingHeader.greetingFor(DateTime.now());
    expect(find.textContaining(greeting.split(',').first), findsOneWidget);
    // No demo name and no stock garments: the header and the strips follow the
    // signed-in account.
    expect(find.text('Isabella'), findsNothing);
    expect(find.text("Today's Look"), findsOneWidget);
    expect(find.text('Belum ada rencana untuk hari ini.'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is TextField &&
            (w.decoration?.hintText ?? '').startsWith('Search by occasion'),
      ),
      findsNothing,
    );
    expect(find.text('Aksi Cepat'), findsOneWidget);
    expect(find.text('Recently Added'), findsNothing);
  });

  testWidgets('Your Favorite opens Wardrobe favorites', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
    await tester.ensureVisible(find.text('Favoritmu'));
    await tester.tap(find.text('Favoritmu'));
    await tester.pumpAndSettle();

    expect(find.byType(WardrobeScreen), findsOneWidget);
    expect(find.text('Kombinasi'), findsOneWidget);
    expect(find.text('Favorit'), findsOneWidget);
    expect(find.text('Belum ada favorit tersimpan.'), findsOneWidget);
    expect(
      tester.widget<Icon>(find.byIcon(Icons.checkroom_outlined)).color,
      AppPalette.light.ink,
    );
    expect(
      (tester.widget<Text>(find.text('Favorit')).style?.color),
      AppPalette.light.onAction,
    );
  });

  testWidgets('Outfit detail shows look components and actions', (
    WidgetTester tester,
  ) async {
    // The favorites screen lists saved combinations only, so the test saves
    // one from the fixture catalog.
    wardrobeItems.value = wardrobeFixture;
    savedOutfits.value = [
      SavedOutfit(
        id: 'look-1',
        name: 'Beige Trench & Denim',
        itemIds: wardrobeFixture.take(3).map((i) => i.id).toList(),
        threshold: 0.94,
        favorite: true,
      ),
    ];
    addTearDown(() {
      savedOutfits.value = [];
      wardrobeItems.value = [];
    });

    await tester.pumpWidget(const MaterialApp(home: FavoritesScreen()));
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Beige Trench & Denim'));
    await tester.pumpAndSettle();

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -520));
    await tester.pumpAndSettle();
    expect(find.text('Items in this Look'), findsOneWidget);
    expect(find.text('Color Harmony'), findsOneWidget);
    expect(find.text('94% Match'), findsOneWidget);
    expect(find.text('Swap Item'), findsOneWidget);
    expect(find.text('Saved Look'), findsOneWidget);
  });

  testWidgets('Favorites sorting modal changes the active sort option', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: FavoritesScreen()));

    expect(find.text('Newest'), findsOneWidget);
    await tester.tap(find.byTooltip('Sort favorites'));
    await tester.pumpAndSettle();

    expect(find.text('Sort Favorite Looks'), findsOneWidget);
    expect(find.text('Newest first'), findsOneWidget);
    expect(find.text('Oldest first'), findsOneWidget);
    expect(find.text('A-Z'), findsOneWidget);
    expect(find.text('Z-A'), findsOneWidget);

    await tester.tap(find.text('A-Z'));
    await tester.pumpAndSettle();

    expect(find.text('A-Z'), findsOneWidget);
    expect(find.text('Sort Favorite Looks'), findsNothing);
  });

  test(
    'Default theme mode is ThemeMode.light and persists manual toggle',
    () async {
      SharedPreferences.setMockInitialValues({});
      globalThemeMode.value = ThemeMode.light;

      await initGlobalThemeMode();
      expect(globalThemeMode.value, ThemeMode.light);

      await setGlobalThemeMode(ThemeMode.dark);
      expect(globalThemeMode.value, ThemeMode.dark);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(appThemeModePrefsKey), 'dark');

      globalThemeMode.value = ThemeMode.light;
      await initGlobalThemeMode();
      expect(globalThemeMode.value, ThemeMode.dark);

      // Reset back to default light for subsequent tests.
      await setGlobalThemeMode(ThemeMode.light);
    },
  );

  test(
    'Default theme mode is ThemeMode.light and persists manual toggle',
    () async {
      SharedPreferences.setMockInitialValues({});
      globalThemeMode.value = ThemeMode.light;

      await initGlobalThemeMode();
      expect(globalThemeMode.value, ThemeMode.light);

      await setGlobalThemeMode(ThemeMode.dark);
      expect(globalThemeMode.value, ThemeMode.dark);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(appThemeModePrefsKey), 'dark');

      globalThemeMode.value = ThemeMode.light;
      await initGlobalThemeMode();
      expect(globalThemeMode.value, ThemeMode.dark);

      // Reset back to default light for subsequent tests.
      await setGlobalThemeMode(ThemeMode.light);
    },
  );
}
