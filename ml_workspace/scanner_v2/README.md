# Scanner v2: 15-class flat-lay dataset

This directory is the label contract for the scanner approved in the GAYAKU ML plan. It does not replace the model currently shipped in the app. The first output is an auditable dataset, not a model swap.

## Classes and sources

`labels.json` defines 15 Subcategories and every source-label mapping. Unlisted source labels are discarded. Important choices include:

- `Polo` and `Kaos_Lengan_Panjang` become `Kaos`.
- `Jeans` becomes `Celana_Panjang`.
- `Blazer`, `Jaket_Denim`, and `Jaket_Olahraga` become `Jaket`.
- All footwear variants, including `Sandals`, `Flip Flops`, and `Sports Sandals`, become `Alas_Kaki`.
- Second-hand `Top` and `Outerwear` stay discarded because they are ambiguous.
- Fashionpedia contributes only `Mantel` and `Topi` crops from its existing training tree. Those photographs are training-only and never enter validation or test.

## Prepare the inputs

1. Export the second-hand source. This downloads about 2.84 GB and requires `datasets` plus Pillow:

   ```bash
   ml_workspace/yolo/.venv-convert312/Scripts/python.exe ml_workspace/scripts/export_second_hand.py
   ```

   Add `--limit 100 --out .amp/in/second-hand-smoke` for a small export. The output keeps PNG transparency.

2. Make Fashion Product Images available with this layout:

   ```text
   ml_workspace/data/fashion_product/
   ├── images/<product-id>.jpg
   └── styles.csv
   ```

   Use `paramaggarwal/fashion-product-images-dataset`, the high-resolution source. On Kaggle, point `--fashion-product-dir` at its input directory instead of copying the approximately 24.8 GB dataset to a laptop. The small mirror has very small images and is only suitable for metadata smoke tests.

3. Keep the existing deduplicated merge and the Fashionpedia crop tree at their default paths:

   ```text
   ml_workspace/data/merged/manifest.csv
   ml_workspace/data/crops/train/Mantel/
   ml_workspace/data/crops/train/Topi/
   ```

## Build and verify the dataset

Run from the repository root:

```bash
python ml_workspace/scripts/prepare_scanner_v2.py
```

For a small end-to-end check with generated artifacts outside Git:

```bash
python ml_workspace/scripts/prepare_scanner_v2.py \
  --limit-per-source-class 5 \
  --out .amp/in/scanner-v2-smoke \
  --link copy \
  --force
```

The full run writes:

- `ml_workspace/data/scanner_v2/{train,val,test}/<Class>/...` (git-ignored);
- `ml_workspace/data/scanner_v2/manifest.csv` and `conflicts.csv` (git-ignored);
- `ml_workspace/artifacts/scanner_v2/dataset.json` (committed evidence after a real run);
- `ml_workspace/artifacts/scanner_v2/classes.json` (the model output order after a real run).

A smoke run redirects both artifact files into its output directory so it cannot overwrite real evidence.

## Split and duplicate rules

| Source | Split rule |
| --- | --- |
| Existing CC0 + `Clothes_Dataset` | Preserve the split in the deduplicated merged manifest |
| Second-hand | Preserve official `test`; hash each official `train` item into `train` or `val` |
| Fashion Product | Hash each product ID into 80% train, 10% val, and 10% test |
| Fashionpedia | Use only existing `crops/train/Mantel` and `crops/train/Topi`, all assigned to train |

Every photograph is fingerprinted again across all sources. The final tree uses these rules:

- A duplicate group with different final labels is dropped as ambiguous.
- A duplicate group with one final label keeps one photograph.
- When splits disagree, test wins over val and val wins over train. A photograph held out by any source cannot enter training through another source.
- Remaining ties use source priority, larger file size, and path order so a rerun is deterministic.
- The run fails if a SHA-256, basename, or similar dHash reaches two splits without evidence that the photographs differ.

The manifest records source, item ID, original and final labels, hashes, split, and the reason for every keep or drop decision.

Fashion-1K is not an input to this tree. It stays reserved for real multi-item validation and test after a subset receives bounding boxes and labels.

## Fashion-1K evaluation subset

Export the initial 100-image subset. The same seed always selects the same images and assigns 50 to validation and 50 to test. This downloads about 164 MB and requires `datasets` plus Pillow:

```bash
python ml_workspace/scripts/fashion1k_eval.py export --count 100
```

The export writes selected images under `ml_workspace/data/fashion1k_source/images/` and an empty COCO file at `ml_workspace/data/fashion1k_source/annotations.json`. Annotate every visible wardrobe item in all 100 images with a bounding box and one of the 15 Subcategories. A multi-item image needs one annotation per item. Do not use an image until every item has been annotated.

After completing the COCO annotations, build the evaluation tree:

```bash
python ml_workspace/scripts/fashion1k_eval.py build --force
```

The build refuses missing boxes, unknown classes, and boxes outside image bounds. It writes real photos to `ml_workspace/data/fashion1k_eval/images/{val,test}/`, one-class YOLO labels to `labels/{val,test}/`, and per-class counts to `dataset.json`. Every detector label is class `0`, named `item`; the original Subcategory remains available for analysis. In `data.yaml`, `train: images/val` and `val: images/test` are evaluation aliases so Ultralytics evaluates on the held-out test images; this tree is never used for training.

Use `--count`, `--seed`, and `--val-frac` on `export` only before annotation starts. Changing them creates a different evaluation subset. Use `--annotations` and `--images-root` on `build` when the annotation tool exports COCO to another directory.

## Synthetic detector scenes

The detector needs boxes, and the public garment sources do not have them. `scripts/compose_flatlay.py` makes scenes by pasting isolated garments onto a synthetic floor, so every pasted garment carries an exact box. These scenes are training-only; real multi-item Fashion-1K photographs remain the only detector test evidence.

A raw-photo pilot on 2026-11-30 was rejected. It produced 20 scenes from 140 cut-outs and covered all 18 old merged labels, but the app's U-2-Net matte kept hangers and hooks, patterned bedding between jeans legs, a mannequin head, and one isolated graphic patch. Items also overlapped with hard cuts. Training on those boxes would teach the detector to find hangers, bedding, and logos.

For a nine-class alpha-only pilot, use the second-hand export. Its publisher already removed the background, so its alpha becomes the garment mask and the matte is not applied again:

```bash
python ml_workspace/scripts/compose_flatlay.py \
  --source ml_workspace/data/second_hand/train \
  --contract ml_workspace/scanner_v2/labels.json --mapping-source second_hand \
  --require-alpha \
  --out ml_workspace/data/flatlay_second_hand \
  --count 2000 --val 200 --min-items 1 --max-items 4 --size 640 --seed 42
```

For the 14-class set, add the five classes that only Fashion Product supplies: Alas_Kaki, Topi, Tas, Jam_Tangan, and Kacamata. `scripts/build_flatlay_sources.py` links both sources into final class folders. The cap applies per original folder, so `T-shirt`, `Tank Top`, and `Training Top` all remain represented inside `Kaos`:

```bash
python ml_workspace/scripts/build_flatlay_sources.py \
  --second-hand ml_workspace/data/second_hand \
  --fashion-product /kaggle/input/fashion-product-images-dataset \
  --out ml_workspace/data/flatlay_sources --limit 20

python ml_workspace/scripts/compose_flatlay.py \
  --source ml_workspace/data/flatlay_sources \
  --out ml_workspace/data/flatlay_14 \
  --count 2000 --val 200 --min-items 1 --max-items 4 --size 640 --seed 42
```

Second-hand images use their alpha. Fashion Product images are opaque product photographs and intentionally use the matte fallback, so this combined command does not pass `--require-alpha`. The second-hand source is `train` only; the official second-hand `test` split must not feed synthetic training data.

Before training, inspect a contact sheet from every composition run. The script checks alpha coverage, minimum size, and masks that fill their bounding box, but it cannot decide whether a cut-out is semantically clean. A run with hangers, background inside the garment, or an isolated logo is rejected even when the script exits zero. This review matters most for the Fashion Product cut-outs because they use the matte.

`Mantel` has no flat-lay alpha source. An audit of its existing photographs found 21 of 36 cutouts defective in the first sample and only 19 clean in the first 108 accepted train cutouts, mostly because of hangers and mannequins. Do not matte that class in bulk, and do not rely on manual curation for synthetic detector scenes. The 1,600 Fashionpedia `Mantel` crops stay classifier training data only. The shipped detector already found all 49 real `Mantel` test photographs and chose `Outerwear` for 41, so the planned class-agnostic detector can proceed without synthetic `Mantel` scenes; its recall must still be reported on the real split. See `../artifacts/scanner_v2/mantel_cutout_audit.md` for the samples, their limits, and the remaining options.

The first 14-class training pilot is recorded in `../artifacts/scanner_v2/flatlay_training_pilot.md`. Its synthetic validation reached mAP50 1.0 and classifier top-1 1.0, but the same 393 cut-outs are reused across train and validation scenes. On the 992 real test photographs, the classifier reached only 0.3669 top-1, below the shipped classifier's 0.4778 baseline. Do not export that classifier. Train the classifier on real flat-lay crops; keep synthetic scenes for detector training.

## Current classifier baseline

The shipped 12-class classifier was measured on the 992-photo local test split after mapping its labels into this 15-class contract. It reached top-1 **0.4778**, macro-F1 **0.4159**, with **10** predictions outside the contract (the retired `Rompi` label). This is a cross-domain baseline: the model was trained on Fashionpedia worn-garment crops, while this test split contains real flat-lay photographs.

| class | precision | recall | F1 | support |
| --- | ---: | ---: | ---: | ---: |
| Alas_Kaki | 0.8718 | 0.4658 | 0.6071 | 73 |
| Celana_Panjang | 0.9362 | 0.6471 | 0.7652 | 136 |
| Celana_Pendek | 0.3944 | 0.9180 | 0.5517 | 61 |
| Gaun | 0.6444 | 0.4915 | 0.5577 | 59 |
| Hoodie | 0.0000 | 0.0000 | 0.0000 | 50 |
| Jaket | 0.6554 | 0.4145 | 0.5079 | 234 |
| Kaos | 0.4621 | 0.4653 | 0.4637 | 144 |
| Kemeja | 0.3219 | 0.7231 | 0.4455 | 65 |
| Mantel | 0.4848 | 0.3265 | 0.3902 | 49 |
| Rok | 0.3284 | 0.3729 | 0.3492 | 59 |
| Sweter | 0.1613 | 0.3000 | 0.2098 | 50 |
| Topi | 0.1000 | 0.2500 | 0.1429 | 12 |

The full evidence is `artifacts/scanner_v2/baseline_classifier.{json,md}`. Reproduce it with the conversion interpreter:

```bash
ml_workspace/yolo/.venv-convert312/Scripts/python.exe \
  ml_workspace/scripts/evaluate_classifier.py \
  --classes ml_workspace/yolo/artifacts/crops/classes.json \
  --report-json ml_workspace/artifacts/scanner_v2/baseline_classifier.json \
  --report-md ml_workspace/artifacts/scanner_v2/baseline_classifier.md
```

This baseline measures the classifier alone. It does not include detector recall, matting failures, colour accuracy, or end-to-end scan success.

## Current detector baseline

The shipped detector was measured on the same 992 single-item photographs with the app's threshold 0.25, same-Category NMS at IoU 0.70, six-item cap, and largest-box selection. Each photograph has a Category label but no box annotation, so these numbers measure presence and Category, not mAP or localization.

| threshold | detection recall | primary Category correct on found | correct over all photos | extra boxes |
| ---: | ---: | ---: | ---: | ---: |
| 0.25 | 0.9617 | 0.6803 | 0.6542 | 321 |
| 0.35 | 0.9456 | 0.7004 | 0.6623 | 206 |
| 0.50 | 0.8982 | 0.7239 | 0.6502 | 74 |

At the app threshold, the detector finds an item in 954 of 992 photographs, but the primary box names the right Category in only 649. It never assigns `Shoes` or `Accessories` correctly as the primary box on this flat-lay split. Tops recall is 0.9851, Bottoms 0.9766, and Outerwear 0.9843, but their primary Category accuracies are 0.6818, 0.7520, and 0.7454. This is the same worn-photo to flat-lay domain gap described in ADR-0009.

The evidence is `artifacts/scanner_v2/baseline_detector.{json,md}`. Reproduce it with:

```bash
ml_workspace/yolo/.venv-convert312/Scripts/python.exe \
  ml_workspace/scripts/evaluate_detector.py \
  --classes ml_workspace/yolo/artifacts/crops/classes.json \
  --report-json ml_workspace/artifacts/scanner_v2/baseline_detector.json \
  --report-md ml_workspace/artifacts/scanner_v2/baseline_detector.md
```

## Current end-to-end baseline

The single-item path was run on a stratified sample of 10 photographs per ground-truth class: 120 photographs from the same test split. This sample is small enough that per-class recall is descriptive, not a stable benchmark.

| metric | value |
| --- | ---: |
| detector recall | 0.9583 |
| items processed | 115 / 120 |
| end-to-end label accuracy | 0.4000 |
| classifier Category accuracy | 0.5917 |
| final app Category accuracy | 0.4833 |
| label and final Category both correct | 0.2417 |
| matte fallbacks | 5 |
| out-of-contract labels | 1 |

The final app Category follows the detector, while the fine label follows the classifier. This is why the final Category (0.4833) is lower than the classifier's own Category (0.5917): a correct classifier name can still be filed under the wrong wardrobe tab. `Alas_Kaki`, `Mantel`, `Sweter`, and `Topi` are the clearest label failures in this sample.

Colour accuracy is not measured because the test set has no colour labels. Matte fallbacks mean U-2-Net covered less than 1% of the crop and the app used the whole crop as the mask.

Evidence: `artifacts/scanner_v2/baseline_end_to_end.{json,md}`. Reproduce the sample with:

```bash
ml_workspace/yolo/.venv-convert312/Scripts/python.exe \
  ml_workspace/scripts/evaluate_end_to_end.py \
  --classes ml_workspace/yolo/artifacts/crops/classes.json \
  --per-class 10 \
  --report-json ml_workspace/artifacts/scanner_v2/baseline_end_to_end.json \
  --report-md ml_workspace/artifacts/scanner_v2/baseline_end_to_end.md
```

## Tests

```bash
python -m unittest discover -s ml_workspace/tests -p "test_*.py"
```

The tests validate the label contract, duplicate conflict handling, held-out split priority, a complete miniature dataset containing all 15 classes, contract mapping for composition, the alpha-source guard, and combined source-tree building with per-folder limits. They do not download a dataset.
