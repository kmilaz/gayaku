# Recommendation scoring rules

The outfit matcher is the recommender. It is rule-based and runs on the device:
`flutter_app/lib/logic/outfit_matcher.dart` scores pairs, and
`flutter_app/lib/logic/garment_defaults.dart` seeds the two attributes the score
reads. This page records what the score means, what it cannot see, and how to
judge whether a suggested combination is good.

## What the score is

Every pair of garments gets a score in `[0, 1]`:

| Component | Weight | How it is measured |
| --- | --- | --- |
| Colour harmony | 50% | Hue distance on the HSV wheel: analog (≤30°) and complementary (150–210°) score 1.0, triadic 0.85, neutral colours 0.90 against anything, everything else 0.30 |
| Formality closeness | 30% | `1 - |a.formality - b.formality| / 4`, both on the 1–5 scale |
| Shared occasion | 20% | Full weight when the two items share at least one occasion tag, zero when they share none |

A combination's score is the mean of its pairs. A pair that must not be worn
together scores 0, so one clash pulls the whole number down instead of being
ignored — that is why two tops in one set read as 0% rather than 60%.

## Which items may pair

- Two garments in the same Category never pair, except `Outerwear` and
  `Accessories`, which stack.
- A one-piece garment (`Gaun`) forms its own slot: it pairs with layers, shoes
  and accessories, never with a top or a bottom. Gaun is filed under `Tops`
  because the five Categories have no slot for a one-piece garment, so this rule
  is keyed on the garment type, not the Category.
- The same item never pairs with itself.

## Where formality and occasions come from

A scan reads pixels; formality and occasion are not visible in pixels
(ADR-0005). A scanned item therefore starts from a row for its garment type and
the user can correct it later. The rows live in `garmentTypeDefaults` and cover
every Subcategory in the scanner contract.

The point of the type table is that the Category is too coarse to score with: a
`Kaos` and a `Kemeja` are both `Tops`, so at Category level they start at the
same formality with the same occasions, and the matcher cannot prefer the shirt
for a formal request. At type level the shirt starts at 4 with `Formal`, the
t-shirt at 2 with `Sport`.

These values are chosen, not measured. Changing a row changes every garment
scanned afterwards; items already saved keep what they were given.

## What the score cannot see

The score is not a judgement of taste, and it should not be presented as one:

- **Fit and body.** Nothing about size, drape or proportion.
- **Weather and season.** A linen shirt and a coat score the same in December
  and July.
- **Pattern and texture.** Two loud prints are invisible to a hue comparison;
  the dominant colour of a checked shirt is one colour.
- **Dress code beyond the four tags.** `Formal`, `Smart-Casual`, `Kasual`,
  `Sport` cover the vocabulary the app ships. A wedding and a job interview are
  both `Formal`.
- **Personal style.** A user who dislikes brown gets brown, because brown
  harmonises.

## How to judge whether a recommendation is good

There is no ground truth for "good outfit" in this repository yet, so the honest
test is human review, run on the real engine rather than on a description of it:

1. Fill a wardrobe with at least 20 items across all five Categories.
2. Generate the top 3 suggestions for two occasions (`Formal`, `Kasual`).
3. Print each combination's items, score and reason chips.
4. Rate each combination 1–5 for "would I wear this", independently of the score.
5. Report two numbers: the share of rated combinations at 3 or above, and the
   rank correlation between the engine's order and the reviewer's order.

A rule change is justified when it moves those numbers on the same review set.
Changing weights until a favourite combination wins is not evidence.

## When a trained model becomes worth it

A ranking model needs preference data, and the app already records two weak
signals: `SavedOutfit.favorite` and the weekly planner. Neither exists in volume
before launch.

The bar for replacing the rules: at least a few hundred outfits that users kept
or removed, enough to learn weights the rules currently guess. Until then a
model would be trained on the same three attributes the rules already use, and
would reproduce them with less explainability.
