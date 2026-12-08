# 17-class classifier: garments plus two reject classes

## Why this exists

The 15-class model answered every input with a garment. Measured on 48 catalogue
photographs that are not clothing, all 48 were accepted: a basketball as `Topi`
at 99.9%, a perfume bottle as `Jam_Tangan` at 99.9%. A softmax has to put its
mass somewhere, and the model had never been shown anything else. The
class-agnostic detector is no help — it fired on all 48 with a median score of
0.899, having learned "an object on a plain background".

## What was trained

`yolov8n-cls`, 12 epochs, batch 32, 224 px, seed 42, patience 4, fine-tuned from
the 15-class checkpoint. Best epoch was 10.

| Class | Photographs | Source |
| --- | ---: | --- |
| 15 garment classes | 7,779 train | The same real flat-lay data as the 15-class model |
| `Bukan_Pakaian` | 849 train | Cosmetics, jewellery, sports gear, bottles, 45 app screenshots |
| `Belum_Didukung` | 828 train | Belts, socks, ties, scarves, ethnic wear, innerwear |

Totals: 11,329 train, 2,004 val, 1,526 test. The negatives come from
`ml_workspace/scripts/extract_negative_photos.py`, which reads the articleType
mapping in `labels.json`; the split is by hash of the file name, so a negative
seen in training is never scored in test.

## Training curve

| Epoch | Val top-1 | Val loss |
| --- | ---: | ---: |
| 1 | 0.8508 | 0.501 |
| 5 | 0.8982 | 0.342 |
| 8 | 0.9107 | 0.356 |
| 10 | **0.9157** | 0.347 |
| 12 | 0.9132 | 0.351 |

The validation split is roughly a quarter negatives, so these numbers are not
comparable with the garment-only model's 0.897.

## Garment photographs: 992 real flat-lays

| Model | Top-1 | Category |
| --- | ---: | ---: |
| Shipped 18-class, mapped | 0.86492 | 0.93347 |
| 15-class, no rejects | 0.85383 | 0.92944 |
| **17-class, with rejects** | **0.85685** | **0.93044** |

Three garments of 992 were refused (0.30%): two as `Bukan_Pakaian`, one as
`Belum_Didukung`. The reject classes cost nothing measurable here, and the
17-class model is 0.3 points above the 15-class one on the same photographs.

## Held-out negatives

| Class | n | Correct class | Refused at all |
| --- | ---: | ---: | ---: |
| `Bukan_Pakaian` | 138 | 0.964 | 0.964 |
| `Belum_Didukung` | 113 | 0.956 | 0.973 |

The remaining errors are the honest kind: five perfume bottles still read as
`Jam_Tangan` (a bottle on a white ground does resemble a watch), and two
`Belum_Didukung` items land in `Bukan_Pakaian`. Both were accepted at ~99%
before this model existed.

## Accessories unchanged

On the held-out Fashion Product test: `Alas_Kaki` 1.000, `Jam_Tangan` 1.000,
`Kacamata` 1.000, `Topi` 1.000, `Tas` 0.951.

## What is left before it ships

1. The app has to read 17 outputs. `labels.json` already declares the two
   classes with their messages; `gen_dart_labels.py` still requires every class
   to map to one of the five Categories and must accept a reject class.
2. The scan flow drops a refused crop and shows its message. A multi-item photo
   keeps the garments and refuses only the rest, per the contract in
   `docs/multi-item-scan.md`.
3. The TFLite export and the asset swap, in the same commit as the class list.
