import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_app/models/wardrobe.dart';
import 'package:flutter_app/screens/outfit_builder_screen.dart';
import 'package:flutter_app/screens/wardrobe_item_detail_screen.dart';
import 'package:flutter_app/state/outfit_store.dart';
import 'package:flutter_app/state/wardrobe_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  late Directory temp;

  const item = WardrobeItem(
    id: 'item-1',
    name: 'Kemeja Linen',
    category: 'Tops',
    imagePath: '',
  );

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('wardrobe_detail');
    await initWardrobeStore(
      factory: databaseFactoryFfi,
      path: '${temp.path}/wardrobe.db',
    );
    await addWardrobeItem(item);
    savedOutfits.value = const [];
  });

  tearDown(() async {
    savedOutfits.value = const [];
    await closeWardrobeStore();
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  /// SQLite finishes on the real clock, which fake-async pauses.
  Future<void> settleRealAsync() =>
      Future<void>.delayed(const Duration(milliseconds: 300));

  Future<void> pumpDetail(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: WardrobeItemDetailScreen(item: item, catalog: [item]),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('editing a garment saves the formality and occasions', (
    tester,
  ) async {
    await pumpDetail(tester);
    expect(find.text('Sport'), findsNothing);

    await tester.tap(find.byTooltip('Edit baju'));
    await tester.pumpAndSettle();

    // Dragging past the end of a 1..5 slider snaps to 5.
    await tester.ensureVisible(find.byType(Slider));
    await tester.pump();
    await tester.drag(find.byType(Slider), const Offset(400, 0));
    await tester.pump();

    await tester.ensureVisible(find.text('Sport'));
    await tester.pump();
    await tester.tap(find.text('Sport'));
    await tester.pump();

    // The save writes through SQLite, which needs the real clock.
    await tester.runAsync(() async {
      await tester.tap(find.text('Simpan Perubahan'));
      await tester.pumpAndSettle();
      await settleRealAsync();
    });

    final saved = wardrobeItems.value.single;
    expect(saved.formality, 5);
    expect(saved.occasions, ['Sport']);

    // The page the user lands on shows the occasion it just gained.
    await tester.pumpAndSettle();
    expect(find.text('Sport'), findsWidgets);
  });

  testWidgets('editing a garment saves the new name', (tester) async {
    await pumpDetail(tester);

    await tester.tap(find.byTooltip('Edit baju'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Nama'),
      'Kemeja Baru',
    );
    // The save writes through SQLite, which needs the real clock.
    await tester.runAsync(() async {
      await tester.tap(find.text('Simpan Perubahan'));
      await tester.pumpAndSettle();
      await settleRealAsync();
    });

    expect(wardrobeItems.value.single.name, 'Kemeja Baru');
    await tester.pumpAndSettle();
    expect(find.text('Kemeja Baru'), findsWidgets);
  });

  testWidgets('an unused garment can be deleted', (tester) async {
    await pumpDetail(tester);

    await tester.tap(find.byTooltip('Hapus baju'));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.widgetWithText(TextButton, 'Hapus'));
      await tester.pumpAndSettle();
      await settleRealAsync();
    });

    expect(wardrobeItems.value, isEmpty);
  });

  testWidgets('a garment inside a combination is not deleted', (tester) async {
    savedOutfits.value = [
      SavedOutfit(
        id: newOutfitId(),
        name: 'Setelan Kemeja',
        itemIds: const ['item-1'],
        threshold: 0.8,
        createdAt: DateTime(2026),
      ),
    ];
    await pumpDetail(tester);

    await tester.tap(find.byTooltip('Hapus baju'));
    await tester.pumpAndSettle();

    expect(wardrobeItems.value, hasLength(1));
    expect(find.textContaining('Masih dipakai di 1 kombinasi'), findsOneWidget);
  });

  testWidgets('combining from detail opens a builder with its item locked', (
    tester,
  ) async {
    const bottom = WardrobeItem(
      id: 'item-2',
      name: 'Chino Krem',
      category: 'Bottoms',
      imagePath: '',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: WardrobeItemDetailScreen(
          item: item,
          catalog: const [item, bottom],
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Buat Kombinasi'));
    await tester.pump();
    await tester.tap(find.text('Buat Kombinasi'));
    await tester.pumpAndSettle();

    expect(find.byType(OutfitBuilderScreen), findsOneWidget);
    final topResult = find.byKey(const ValueKey('result-Tops'));
    expect(
      find.descendant(of: topResult, matching: find.text(item.name)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: topResult, matching: find.byIcon(Icons.lock_outline)),
      findsOneWidget,
    );
    expect(find.text('Nama Kombinasi'), findsNothing);
    expect(savedOutfits.value, isEmpty);
  });

  testWidgets('combining a shoe opens the builder without saving', (
    tester,
  ) async {
    const shoes = WardrobeItem(
      id: 'item-3',
      name: 'Sneakers Putih',
      category: 'Shoes',
      imagePath: '',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: WardrobeItemDetailScreen(
          item: shoes,
          catalog: const [item, shoes],
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Buat Kombinasi'));
    await tester.pump();
    await tester.tap(find.text('Buat Kombinasi'));
    await tester.pumpAndSettle();

    expect(find.byType(OutfitBuilderScreen), findsOneWidget);
    final shoeResult = find.byKey(const ValueKey('result-Shoes'));
    expect(
      find.descendant(of: shoeResult, matching: find.text(shoes.name)),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: shoeResult,
        matching: find.byIcon(Icons.lock_outline),
      ),
      findsOneWidget,
    );
    expect(savedOutfits.value, isEmpty);
  });

  testWidgets('the detail page says whether the item is combined', (
    tester,
  ) async {
    await pumpDetail(tester);
    expect(find.text('Belum dikombinasi'), findsOneWidget);

    savedOutfits.value = [
      SavedOutfit(
        id: newOutfitId(),
        name: 'Setelan Kemeja',
        itemIds: const ['item-1'],
        threshold: 0.8,
        createdAt: DateTime(2026),
      ),
    ];
    await pumpDetail(tester);
    expect(find.text('Dipakai di 1 kombinasi'), findsOneWidget);
  });
}
