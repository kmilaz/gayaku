/// What a freshly scanned garment inherits from its garment type.
///
/// A Scan reads pixels, and formality plus occasion are not visible in pixels,
/// so the scanner cannot honestly detect them (see docs/adr/0005-classify-the-cutout.md).
/// Scanned items therefore start from a default and the user corrects them
/// before saving; the recommender keeps working in the meantime because every
/// WardrobeItem still carries both fields.
///
/// The default comes from the garment type the classifier predicted, not from
/// the five Categories. A `Kemeja` starts at 4 and a `Kaos` at 2, which is the
/// difference the recommender needs before it can prefer the shirt for a formal
/// request: at Category level both are `Tops` and scored as equals.
library;

/// Formality and the occasions a garment type starts with.
typedef GarmentDefaults = ({int formality, List<String> occasions});

/// One row per Subcategory in the scanner contract (`ml_workspace/scanner_v2/labels.json`).
/// `Rompi` and `Sepatu` are kept for items saved by earlier classifier versions; the
/// shipped 17-class model no longer predicts them.
///
/// These are starting values chosen so that the pairs the recommender offers
/// read sensibly out of the box; they are not measured. Editing them changes
/// every item scanned from now on, because a scan copies the row into the item.
const garmentTypeDefaults = <String, GarmentDefaults>{
  'Alas_Kaki': (formality: 3, occasions: ['Kasual', 'Smart-Casual']),
  'Celana_Panjang': (formality: 3, occasions: ['Kasual', 'Smart-Casual']),
  'Celana_Pendek': (formality: 1, occasions: ['Kasual', 'Sport']),
  'Gaun': (formality: 4, occasions: ['Formal', 'Smart-Casual']),
  'Hoodie': (formality: 2, occasions: ['Kasual']),
  'Jaket': (formality: 3, occasions: ['Kasual', 'Smart-Casual']),
  'Jam_Tangan': (formality: 3, occasions: ['Formal', 'Kasual']),
  'Kacamata': (formality: 2, occasions: ['Kasual']),
  'Kaos': (formality: 2, occasions: ['Kasual', 'Sport']),
  'Kemeja': (formality: 4, occasions: ['Formal', 'Smart-Casual']),
  'Mantel': (formality: 4, occasions: ['Formal', 'Smart-Casual']),
  'Rok': (formality: 3, occasions: ['Kasual', 'Smart-Casual']),
  'Rompi': (formality: 3, occasions: ['Kasual', 'Smart-Casual']),
  'Sepatu': (formality: 3, occasions: ['Kasual', 'Smart-Casual']),
  'Sweter': (formality: 3, occasions: ['Kasual', 'Smart-Casual']),
  'Tas': (formality: 3, occasions: ['Kasual', 'Smart-Casual']),
  'Topi': (formality: 2, occasions: ['Kasual']),
};

/// Category rows, for any label without its own row.
const _categoryDefaults = <String, GarmentDefaults>{
  'Tops': (formality: 3, occasions: ['Kasual', 'Smart-Casual']),
  'Bottoms': (formality: 3, occasions: ['Kasual', 'Smart-Casual']),
  'Outerwear': (formality: 4, occasions: ['Formal', 'Smart-Casual']),
  'Shoes': (formality: 3, occasions: ['Kasual', 'Smart-Casual']),
  'Accessories': (formality: 3, occasions: ['Kasual', 'Smart-Casual']),
};

/// 1 = santai, 5 = formal — the scale `WardrobeItem.formality` already uses.
///
/// [subcategory] is the classifier label (`Kaos`, `Kemeja`, ...). When it is
/// null or outside the contract the Category row decides, and an unknown
/// Category lands on the middle of the scale.
int defaultFormality(String category, {String? subcategory}) =>
    garmentTypeDefaults[subcategory]?.formality ??
    _categoryDefaults[category]?.formality ??
    3;

/// Occasion tags the recommender matches on: `Formal`, `Kasual`,
/// `Smart-Casual`, `Sport`. The middle ground is the safe default.
///
/// Rows scanned before the type table existed keep the occasions stored with
/// them; the SQL backfill in `20261108120000_wardrobe_align_model.sql` only
/// ever filled empty rows, so a re-derive would overwrite choices the user made.
List<String> defaultOccasions(String category, {String? subcategory}) =>
    garmentTypeDefaults[subcategory]?.occasions ??
    _categoryDefaults[category]?.occasions ??
    const ['Kasual'];
