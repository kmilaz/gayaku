# yolov8n-cls — local run

| | |
| --- | --- |
| command | `python ml_workspace/yolo/train_local.py --epochs 12 --batch 32 --name yolov8n-cls-17-real` |
| dataset | `D:\repo\github\kmilaz\gayaku\.amp\in\classifier17` |
| weights | `.amp\in\cls15b-runs\yolov8n-cls-15b-real\weights\best.pt` |
| training | imgsz 224, 12 epochs, batch 32, seed 42, patience 4 |
| classes | 17 |

## Measured

| split | top-1 | top-5 | accuracy | macro-F1 | photographs |
| --- | --- | --- | --- | --- | --- |
| val (epoch selection) | 0.9162 | 0.9960 | 0.9162 | 0.8854 | 2004 |
| **test (reported)** | **0.8984** | 0.9948 | 0.8984 | **0.8879** | 1526 |

## Per class, split `test`

| class | precision | recall | f1-score | support |
| --- | --- | --- | --- | --- |
| Alas_Kaki | 0.9924 | 0.9776 | 0.9850 | 134 |
| Belum_Didukung | 0.9730 | 0.9558 | 0.9643 | 113 |
| Bukan_Pakaian | 0.9638 | 0.9638 | 0.9638 | 138 |
| Celana_Panjang | 0.9565 | 0.9706 | 0.9635 | 136 |
| Celana_Pendek | 0.9167 | 0.9016 | 0.9091 | 61 |
| Gaun | 0.7778 | 0.8305 | 0.8033 | 59 |
| Hoodie | 0.8367 | 0.8200 | 0.8283 | 50 |
| Jaket | 0.8528 | 0.8419 | 0.8473 | 234 |
| Jam_Tangan | 0.9419 | 1.0000 | 0.9701 | 81 |
| Kacamata | 1.0000 | 1.0000 | 1.0000 | 51 |
| Kaos | 0.8955 | 0.8333 | 0.8633 | 144 |
| Kemeja | 0.7606 | 0.8308 | 0.7941 | 65 |
| Mantel | 0.6481 | 0.7143 | 0.6796 | 49 |
| Rok | 0.8824 | 0.7627 | 0.8182 | 59 |
| Sweter | 0.7414 | 0.8600 | 0.7963 | 50 |
| Tas | 0.9667 | 0.9508 | 0.9587 | 61 |
| Topi | 0.9744 | 0.9268 | 0.9500 | 41 |

## Per class, split `val`

| class | precision | recall | f1-score | support |
| --- | --- | --- | --- | --- |
| Alas_Kaki | 0.9871 | 1.0000 | 0.9935 | 153 |
| Belum_Didukung | 0.9696 | 0.9846 | 0.9770 | 259 |
| Bukan_Pakaian | 0.9803 | 0.9651 | 0.9727 | 258 |
| Celana_Panjang | 0.8947 | 0.9444 | 0.9189 | 144 |
| Celana_Pendek | 0.9107 | 0.8361 | 0.8718 | 61 |
| Gaun | 0.8070 | 0.6970 | 0.7480 | 66 |
| Hoodie | 0.8571 | 0.8400 | 0.8485 | 50 |
| Jaket | 0.8333 | 0.8409 | 0.8371 | 220 |
| Jam_Tangan | 0.9573 | 0.9912 | 0.9739 | 113 |
| Kacamata | 1.0000 | 1.0000 | 1.0000 | 110 |
| Kaos | 0.8924 | 0.9216 | 0.9068 | 153 |
| Kemeja | 0.8197 | 0.7692 | 0.7937 | 65 |
| Mantel | 0.7111 | 0.6531 | 0.6809 | 49 |
| Rok | 0.7419 | 0.7797 | 0.7603 | 59 |
| Sweter | 0.7895 | 0.9000 | 0.8411 | 50 |
| Tas | 0.9841 | 0.9394 | 0.9612 | 132 |
| Topi | 0.9833 | 0.9516 | 0.9672 | 62 |

## Confusion matrix, split `test` (rows true, columns predicted)

| true \ predicted | Alas_Kaki | Belum_Didukung | Bukan_Pakaian | Celana_Panjang | Celana_Pendek | Gaun | Hoodie | Jaket | Jam_Tangan | Kacamata | Kaos | Kemeja | Mantel | Rok | Sweter | Tas | Topi |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| **Alas_Kaki** | 131 | 0 | 2 | 0 | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| **Belum_Didukung** | 0 | 108 | 2 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 2 | 1 |
| **Bukan_Pakaian** | 0 | 0 | 133 | 0 | 0 | 0 | 0 | 0 | 5 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| **Celana_Panjang** | 0 | 0 | 0 | 132 | 2 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 0 | 1 | 0 | 0 | 0 |
| **Celana_Pendek** | 0 | 0 | 0 | 4 | 55 | 0 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 0 | 0 | 0 |
| **Gaun** | 0 | 1 | 0 | 0 | 0 | 49 | 0 | 1 | 0 | 0 | 2 | 1 | 3 | 1 | 1 | 0 | 0 |
| **Hoodie** | 0 | 0 | 0 | 0 | 0 | 0 | 41 | 8 | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 0 | 0 |
| **Jaket** | 0 | 0 | 0 | 1 | 0 | 4 | 4 | 197 | 0 | 0 | 3 | 5 | 16 | 1 | 3 | 0 | 0 |
| **Jam_Tangan** | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 81 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| **Kacamata** | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 51 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| **Kaos** | 0 | 0 | 0 | 0 | 0 | 3 | 1 | 4 | 0 | 0 | 120 | 6 | 0 | 0 | 10 | 0 | 0 |
| **Kemeja** | 0 | 0 | 0 | 0 | 0 | 1 | 0 | 5 | 0 | 0 | 4 | 54 | 0 | 0 | 1 | 0 | 0 |
| **Mantel** | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 9 | 0 | 0 | 1 | 2 | 35 | 1 | 0 | 0 | 0 |
| **Rok** | 0 | 0 | 0 | 1 | 3 | 4 | 1 | 3 | 0 | 0 | 2 | 0 | 0 | 45 | 0 | 0 | 0 |
| **Sweter** | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 3 | 0 | 0 | 2 | 1 | 0 | 1 | 43 | 0 | 0 |
| **Tas** | 0 | 2 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 58 | 0 |
| **Topi** | 1 | 0 | 0 | 0 | 0 | 2 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 38 |

## Photographs per class in the tree

| class | train | val | test |
| --- | --- | --- | --- |
| Alas_Kaki | 610 | 153 | 134 |
| Belum_Didukung | 828 | 259 | 113 |
| Bukan_Pakaian | 849 | 258 | 138 |
| Celana_Panjang | 1182 | 144 | 136 |
| Celana_Pendek | 473 | 61 | 61 |
| Gaun | 529 | 66 | 59 |
| Hoodie | 399 | 50 | 50 |
| Jaket | 1754 | 220 | 234 |
| Jam_Tangan | 406 | 113 | 81 |
| Kacamata | 439 | 110 | 51 |
| Kaos | 1291 | 153 | 144 |
| Kemeja | 565 | 65 | 65 |
| Mantel | 396 | 49 | 49 |
| Rok | 470 | 59 | 59 |
| Sweter | 399 | 50 | 50 |
| Tas | 407 | 132 | 61 |
| Topi | 332 | 62 | 41 |

## Known data problems

* None recorded for this tree.

## Exported model

The trained checkpoint was exported to `flutter_app/assets/models/garment_classifier.tflite`:

- 5,857,852 bytes, sha256 `e978258897fe67fe54715c9fb5156ab07dd5603fe6e3d84af3922975f6cfb8fe`
- input `[1, 224, 224, 3]` float32 NHWC, output `[1, 17]` float32, scores sum 1.000000
- class order (and `garment_labels.dart` order): Alas_Kaki, Belum_Didukung, Bukan_Pakaian, Celana_Panjang, Celana_Pendek, Gaun, Hoodie, Jaket, Jam_Tangan, Kacamata, Kaos, Kemeja, Mantel, Rok, Sweter, Tas, Topi

## Licence

Trained with Ultralytics YOLOv8. Ultralytics states that models trained with their code are AGPL-3.0 by
default, and this `.tflite` derives from the `.amp\in\cls15b-runs\yolov8n-cls-15b-real\weights\best.pt` checkpoint: distributing a build that
contains it triggers AGPL-3.0's source obligation, and this repository has no LICENSE file
(`docs/adr/0006`). The source photographs are not ours to redistribute (`docs/adr/0007`).
