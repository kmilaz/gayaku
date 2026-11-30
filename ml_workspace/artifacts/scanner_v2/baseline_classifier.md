# Baseline classifier on real flat-lay test photographs

| | |
| --- | --- |
| model | `flutter_app\assets\models\garment_classifier.tflite` |
| sha256 | `dbc61f21563f90e32b0a896a79a711ac6ee461e235a0cd27fe6135170c9fb81e` |
| input | `[1, 3, 224, 224]` float32 NCHW |
| output | `[1, 12]` float32 |
| dataset | `ml_workspace\data\merged` split `test` |
| mapping | `existing` to the 15-class contract |

## Measured

| metric | value |
| --- | ---: |
| top-1 | 0.4778 |
| macro-F1 | 0.4159 |
| correct | 474 / 992 |
| out-of-contract predictions | 10 |

## Per class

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
