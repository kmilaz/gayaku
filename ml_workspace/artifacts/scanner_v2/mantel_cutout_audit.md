# Mantel cutout audit

## Scope

The merged set holds 494 kept flat-lay `Mantel` photographs: 396 train, 49 validation, and 49 test. All 494 come from `Clothes_Dataset`; none has an alpha channel.

This audit covers those flat-lay photographs only. The tree separately holds 1,600 Fashionpedia `Mantel` crops for training, but they show worn garments. They can train the classifier and cannot supply detector boxes or flat-lay test evidence.

The audit runs the app's U-2-Net matte (`u2netp_320.tflite`) through `compose_flatlay.cut_out`. A cutout is accepted only when it passes the existing size, coverage, and bounding-box fill checks. Those checks do not detect a hanger, a mannequin, bedding inside a coat, or a logo.

## Method and limit

The first pass processed 121 accepted cutouts across all splits and reviewed 36 of them on a checkerboard contact sheet. It found 21 defective and 15 clean.

A second pass processed all 396 train photographs. The matte accepted 378 and rejected 18 automatically. The first 108 accepted train cutouts were reviewed on pages 1-3 of the 11-page contact sheet. The remaining pages were not reviewed because the observed clean yield was already too low to build a usable training class.

The two reviews use slightly different strictness: the first asked whether a cutout was usable, the second rejected any hanger, skin, second item, visible tag, background remnant, or severe clipping. Both agree that defective cutouts dominate. The exact clean rate therefore has review error; it is not a precise ground-truth percentage.

## Result

First pass, 36 reviewed cutouts across all splits:

| Result | Count | Share |
| --- | ---: | ---: |
| Clean | 15 | 41.7% |
| Defective | 21 | 58.3% |

Second pass, first 108 accepted train cutouts:

| Result | Count | Share |
| --- | ---: | ---: |
| Clean | 19 | 17.6% |
| Defective | 89 | 82.4% |

Defect types in the first-pass sample:

| Defect | Count | Share of 36 |
| --- | ---: | ---: |
| Hanger or hook | 10 | 27.8% |
| Mannequin parts, full mannequin, or another garment | 8 | 22.2% |
| Background remnant, unrelated object, or severe clipping | 5 | 13.9% |

Some cutouts have more than one defect, so the defect-type counts do not add up to 21.

## Current detector on the real Mantel test split

The shipped detector was run on the 49 real `Mantel` test photographs at the app threshold 0.25. It found a box in all 49. The primary box was `Outerwear` in 41, so primary Category accuracy was 83.7%. It produced 13 extra boxes.

This is a baseline for the model currently in the app, not the planned class-agnostic model. It shows that the current detector already treats coats as items; the open problem is fine classification and the future model's per-class recall.

## Decision

Do not use raw `Mantel` photographs with the app's matte as bulk synthetic training data. The matte confidently treats hangers and mannequins as part of the coat, so the generated boxes would teach the detector to find those objects.

The first pass suggested about 200 clean cutouts were possible. The larger train-only review contradicts that: at 17.6%, 396 train photographs yield about 68 clean cutouts. A generous correction for review error still leaves too few for useful synthetic detector scenes. Manual curation is no longer the recommended path for that purpose.

This does not make the classifier class empty: Fashionpedia supplies 1,600 worn `Mantel` crops for training. The risk is domain gap and detector recall, not zero training data. The 49 flat-lay `Mantel` test photographs remain valid test evidence and must not be discarded.

## Next options

1. Find a public coat source that already has a clean alpha, then compose it with `--require-alpha`. This is the best option for giving the detector synthetic coat boxes.
2. Continue without synthetic `Mantel` scenes. Train the classifier with the 1,600 Fashionpedia crops, then report `Mantel` detector recall separately on the real flat-lay test split. This is the lowest-cost fallback.
3. Accept a very small `Mantel` class from manual curation and report its recall separately. The train-only review makes this a weak option, not a recommended one.
4. Merge `Mantel` into `Jaket` only through an explicit product decision. The current contract keeps them separate, so this change must not happen silently.
