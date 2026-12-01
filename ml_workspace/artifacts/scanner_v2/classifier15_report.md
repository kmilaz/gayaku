# 15-class classifier from real flat-lay crops

## What was trained

`yolov8n-cls` fine-tuned from the shipped 18-class checkpoint
(`ml_workspace/yolo/runs/yolov8n-cls-merged-224`) into the 15-class scanner
contract, 12 epochs, batch 32, 224 px, seed 42, patience 4. Best epoch was 8.

Training data is real photographs in both halves, with no synthetic scenes:

| Source | Images | Role |
| --- | --- | --- |
| `ml_workspace/data/merged` | 7,779 train | Single-item flat-lay photographs, the domain the app ships to |
| Fashion Product (capped 600 per class) | 1,873 train | `Alas_Kaki`, `Tas`, `Jam_Tangan`, `Kacamata`, `Topi` |

The cap matters. An earlier build used the first 20 rows per `articleType`, which
left `Jam_Tangan` with 11 training images and `Kacamata` with 12; that build
plateaued at 0.826 validation top-1. The archive holds 2,542 watches, 1,073
sunglasses, 3,015 bags and 9,234 pairs of shoes, and
`ml_workspace/scripts/extract_fashion_product.py` reads them out of the zip.

Dataset totals: 9,652 train, 1,487 val, 1,275 test. Every class has at least 332
train images and the lowest test support is `Topi` at 41.

## Training curve

| Epoch | Val top-1 | Val loss |
| --- | ---: | ---: |
| 1 | 0.8581 | 0.453 |
| 4 | 0.8837 | 0.376 |
| 8 | **0.8971** | 0.362 |
| 12 | 0.8924 | 0.396 |

Validation top-1 stopped improving after epoch 8 while training loss kept
falling, which is ordinary late-epoch overfitting; `best.pt` holds epoch 8.

## Real flat-lay test: 992 shipped-domain photographs

The split that matters is the one the previous decisions were made on:
`ml_workspace/data/merged/test`, 992 single-item photographs with no
ground-truth boxes. It contains no `Tas`, `Jam_Tangan` or `Kacamata`, so it can
only compare the 12 classes both models know.

| Model | Top-1 | Category accuracy |
| --- | ---: | ---: |
| Shipped 18-class, mapped to the contract | **0.86492** | **0.93347** |
| New 15-class | 0.85383 | 0.92944 |

Paired over the same photographs: 817 both correct, 30 new-only, 41
baseline-only, 104 neither. McNemar on the 71 discordant pairs gives
\(p = 0.235\), so the two are statistically indistinguishable on these 12
classes; the ordering is sampling noise, not a regression to design around.

| Class | n | New | Shipped |
| --- | ---: | ---: | ---: |
| Alas_Kaki | 73 | 0.986 | 0.986 |
| Celana_Panjang | 136 | 0.963 | 0.971 |
| Celana_Pendek | 61 | 0.918 | 0.836 |
| Gaun | 59 | 0.881 | 0.932 |
| Hoodie | 50 | 0.820 | 0.880 |
| Jaket | 234 | 0.825 | 0.846 |
| Kaos | 144 | 0.826 | 0.819 |
| Kemeja | 65 | 0.831 | 0.846 |
| Mantel | 49 | 0.673 | 0.755 |
| Rok | 59 | 0.797 | 0.780 |
| Sweter | 50 | 0.780 | 0.800 |
| Topi | 12 | 0.833 | 0.833 |

The drift is not uniform: `Celana_Pendek` (+8.2 points) and `Rok` (+1.7) improved
while `Mantel` (−8.2), `Hoodie` (−6.0) and `Gaun` (−5.1) lost. `Mantel` at 0.673
remains the weakest class and is the one to watch.

## Accessories: Fashion Product test, 283 photographs

| Class | n | Top-1 |
| --- | ---: | ---: |
| Alas_Kaki | 61 | 1.000 |
| Jam_Tangan | 81 | 1.000 |
| Kacamata | 51 | 1.000 |
| Tas | 61 | 1.000 |
| Topi | 29 | 1.000 |

Every accessory class separates perfectly here, and none of it is evidence about
a user's table. These photographs are white-background e-commerce shots from the
same catalogue that supplied the training images, so the result shows the classes
are learnable from that source, not that they transfer to a flat-lay photograph.

## Decision

Keep the shipped 12-class asset. Export the 15-class model only after it has
evidence on the classes it adds.

What is missing, in order of cost:

1. **Real flat-lay photographs of bags, watches and glasses.** A few hundred
   would be enough to measure and to correct the three new classes. Nothing in
   the repository contains them today.
2. **A `Mantel` decision.** 0.673 top-1 on 49 photographs, 1,600 Fashionpedia
   worn crops available as training-only data, and no clean flat-lay source of
   the size the other classes have.
3. **The app-side swap**, which is not free: `gen_dart_labels.py` regenerates
   `garment_labels.dart` from the class list, the TFLite export must be rebuilt,
   and the detector contract changes with it.

The wider margin the val split shows (0.897) is not the number to quote: 36% of
that split is Fashion Product photographs, against 22% of the test split, so
neither matches the real-domain split above.

## Reproduce

```bash
python ml_workspace/scripts/extract_fashion_product.py          # 5,859 images from the archive
python ml_workspace/scripts/prepare_scanner_v2.py               # contract tree
ml_workspace/yolo/.venv-train/Scripts/python.exe ml_workspace/yolo/train_local.py \
  --data <tree> --weights ml_workspace/yolo/runs/yolov8n-cls-merged-224/weights/best.pt \
  --epochs 12 --batch 32 --patience 4 --no-export
```

The per-class split of the run used here is in the `classification_report_test.txt`
of its run directory; the shipped-domain numbers above come from evaluating the
checkpoint on `ml_workspace/data/merged/test` directly.
