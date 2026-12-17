# Ship the 17-class flat-lay classifier with refusal classes

**Status**: accepted. Supersedes the classifier class list in ADR-0011 and the worn-person
input contract in ADR-0012. ADR-0006 (AGPL-3.0 coursework posture) stands.

## Decision

1. **The shipped classifier is the 17-class flat-lay model.** It is a `yolov8n-cls` checkpoint
   trained on real flat-lay photographs, with 224×224 input and 17 outputs. The old 12-class
   Fashionpedia crop classifier is no longer bundled.
2. **The class list is 15 garment classes plus two refusal classes.** The garment classes are
   `Alas_Kaki`, `Celana_Panjang`, `Celana_Pendek`, `Gaun`, `Hoodie`, `Jaket`, `Jam_Tangan`,
   `Kacamata`, `Kaos`, `Kemeja`, `Mantel`, `Rok`, `Sweter`, `Tas`, `Topi`. The refusal classes
   are `Bukan_Pakaian` and `Belum_Didukung`; neither maps to a Category. The generated Dart file
   carries their messages in `garmentRejectMessages`.
3. **The scan contract returns to flat-lay photographs.** The 17-class checkpoint was trained and
   measured on flat-lay data. Worn-person accuracy is unmeasured for this checkpoint, so the
   worn-person contract of ADR-0012 no longer describes the shipped model. The detector stays in
   the pipeline for multi-item boxes, but it was trained on Fashionpedia worn-photo boxes and its
   coarse Category no longer decides the wardrobe slot.
4. **The classifier wins when the two models disagree on Category.** This matches
   `docs/multi-item-scan.md`. The detector Category remains on `ScanResult` for audit only.
5. **A refused crop is dropped, not saved.** The scan keeps the other garments. If no crop
   survives, the scan fails with the refusal message. The review screen shows a refusal notice
   alongside surviving items.

## Evidence

| Item | Value |
| --- | --- |
| Model | `flutter_app/assets/models/garment_classifier.tflite`, 5,857,852 bytes, sha256 `e978258897fe67fe54715c9fb5156ab07dd5603fe6e3d84af3922975f6cfb8fe` |
| Input / output | `[1, 224, 224, 3]` float32 NHWC / `[1, 17]` float32 softmax |
| Labels | `ml_workspace/scanner_v2/classes.json` and `ml_workspace/scanner_v2/labels.json` |
| Test result | top-1 **0.8984**, top-5 **0.9948**, macro-F1 **0.8879** over 1,526 photographs (`ml_workspace/scanner_v2/classifier17_report.md`) |
| Real flat-lay subset | branch report records 0.85685 top-1 on 992 real flat-lays with 3 false refusals (0.30 %) |
| Generator | `ml_workspace/scripts/gen_dart_labels.py` accepts the scanner-v2 `classes`/`rejects` schema and fails when the shipped asset's output width differs |

The 1,526-photo test split includes 251 refusal negatives: `Bukan_Pakaian` 138 and
`Belum_Didukung` 113. Its accuracy is therefore not directly comparable with garment-only
numbers from earlier models, or with the 12-class Fashionpedia crop model.

## Consequences

- Existing saved items with labels from earlier models (`Rompi`, `Sepatu`, and the old 12-class
  vocabulary) stay readable; `garment_defaults.dart` keeps their defaults. New scans can no longer
  produce them.
- Accessories now have classes of their own (`Tas`, `Jam_Tangan`, `Kacamata`, `Topi`). They are
  still flagged in review because small accessories are easy to confuse and the detector's
  `Accessories` category remains weak (AP50 0.3821).
- The detector's worn-photo training data and the classifier's flat-lay training data differ.
  End-to-end accuracy on flat-lay photographs still needs a measured run; do not quote the
  classifier's test top-1 as end-to-end scan accuracy.
- The YOLOv8 weights remain AGPL-3.0 coursework artifacts, not for redistribution or sale.
