# Flat-lay 14-class training pilot

## What was trained

The Kaggle run used 1,744 second-hand train records, 1,364 second-hand test records, and 10 Fashion Product images per article type. It produced 393 source photographs, 2,000 synthetic scenes, 4,379 train crops, and 593 validation crops over 14 classes. `Mantel` was absent.

The synthetic detector was trained for 40 epochs. The classifier stopped at epoch 15 after reaching its best synthetic validation score at epoch 7.

## Synthetic validation

| Model | Metric | Value |
| --- | --- | ---: |
| Detector | precision | 0.99989 |
| Detector | recall | 1.00000 |
| Detector | mAP50 | 1.00000 |
| Detector | mAP50-95 | 0.93559 |
| Classifier | top-1 | 1.00000 |
| Classifier | top-5 | 1.00000 |

These numbers are not evidence of real-world performance. Train and validation scenes are composed from the same 393 source cut-outs, so the classifier can see the same item in both splits. The classifier validation score is contaminated by source-level reuse.

## Real flat-lay test

The trained weights were evaluated on the existing 992-photo single-item test split. The detector was run at confidence 0.25. Classification was measured on the whole image and on the detector's primary crop.

| Path | Top-1 | Category accuracy |
| --- | ---: | ---: |
| Classifier on whole image | 0.36694 | 0.54435 |
| Classifier on detector crop | 0.34375 | 0.52218 |
| Detector presence | recall 0.99899 | not applicable |

The shipped classifier's cross-domain baseline is 0.4778 top-1. The new classifier is worse on the real flat-lay test. The detector finds almost every item, but the test set has no ground-truth boxes, so its localization is not measured here.

The final contact sheet also showed white product backgrounds on several accessory cut-outs and overlapping boxes. Those artifacts are another reason not to treat the synthetic validation score as a quality result.

## Decision

Do not export this 14-class classifier to TFLite and do not replace the app assets.

The class-agnostic detector remains a candidate for objectness because its real presence recall is high, but it still needs a real multi-item box test. The classifier must be trained on real flat-lay crops, with a source-level split and the real test held out. Synthetic scenes remain training-only data for the detector.

`Mantel` remains outside synthetic scenes. The classifier still has the 1,600 Fashionpedia worn crops as training data, but its recall must be reported on the 49 real flat-lay test photographs.

The raw metrics are in `flatlay_real_eval.json`.
