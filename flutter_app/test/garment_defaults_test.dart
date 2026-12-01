import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/logic/garment_defaults.dart';
import 'package:flutter_app/logic/garment_labels.dart';

void main() {
  test('a shirt starts more formal than a t-shirt', () {
    expect(defaultFormality('Tops', subcategory: 'Kemeja'), 4);
    expect(defaultFormality('Tops', subcategory: 'Kaos'), 2);
    expect(
      defaultOccasions('Tops', subcategory: 'Kemeja'),
      contains('Formal'),
    );
    expect(
      defaultOccasions('Tops', subcategory: 'Kaos'),
      isNot(contains('Formal')),
    );
  });

  test('every label the shipped classifier predicts has a type row', () {
    for (final label in garmentCategories) {
      expect(
        garmentTypeDefaults.containsKey(label),
        isTrue,
        reason: '$label would fall back to its Category',
      );
    }
  });

  test('shorts read casual, trousers read smart-casual', () {
    expect(defaultFormality('Bottoms', subcategory: 'Celana_Pendek'), 1);
    expect(defaultOccasions('Bottoms', subcategory: 'Celana_Pendek'), [
      'Kasual',
      'Sport',
    ]);
    expect(
      defaultFormality('Bottoms', subcategory: 'Celana_Panjang'),
      greaterThan(defaultFormality('Bottoms', subcategory: 'Celana_Pendek')),
    );
  });

  test('an unknown type falls back to its Category, an unknown Category to 3', () {
    expect(defaultFormality('Outerwear', subcategory: 'Tunik'), 4);
    expect(defaultOccasions('Outerwear'), ['Formal', 'Smart-Casual']);
    expect(defaultFormality('Nonsense'), 3);
    expect(defaultOccasions('Nonsense'), ['Kasual']);
  });
}
