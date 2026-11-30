# Baseline end-to-end scan on real flat-lay test photographs

| | |
| --- | --- |
| dataset | `ml_workspace\data\merged` split `test` |
| sampling | up to 10 per class with seed 20261130 |
| photographs | 120 |
| detector threshold | 0.25 |
| detector model | `72d2ba68cc390ecae3755c13f026a12acc5743f3a84818c6781455e55dd866cb` |
| matting model | `558136589a47e97f53944ac3f65ba56f4efb5f6bae8e92b573e7c463d20fdb58` |
| classifier model | `dbc61f21563f90e32b0a896a79a711ac6ee461e235a0cd27fe6135170c9fb81e` |

This is the shipped single-item path: largest detector box, crop, U-2-Net matte, premultiplied cutout, classifier, and detector Category stored by the app. Colour is not scored because this test set has no colour labels.

| metric | value |
| --- | ---: |
| detection recall | 0.9583 |
| items processed | 115 |
| end-to-end label accuracy | 0.4000 |
| classifier Category accuracy | 0.5917 |
| final app Category accuracy | 0.4833 |
| label and final Category correct | 0.2417 |
| matte fallbacks | 5 |
| out-of-contract classifier labels | 1 |

## Per class

| class | support | detected | label correct | label recall | final Category correct |
| --- | ---: | ---: | ---: | ---: | ---: |
| Alas_Kaki | 10 | 7 | 1 | 0.1000 | 0 |
| Celana_Panjang | 10 | 10 | 6 | 0.6000 | 6 |
| Celana_Pendek | 10 | 10 | 7 | 0.7000 | 7 |
| Gaun | 10 | 9 | 3 | 0.3000 | 4 |
| Hoodie | 10 | 10 | 0 | 0.0000 | 5 |
| Jaket | 10 | 10 | 8 | 0.8000 | 8 |
| Kaos | 10 | 10 | 5 | 0.5000 | 5 |
| Kemeja | 10 | 10 | 6 | 0.6000 | 5 |
| Mantel | 10 | 10 | 1 | 0.1000 | 7 |
| Rok | 10 | 10 | 7 | 0.7000 | 7 |
| Sweter | 10 | 10 | 1 | 0.1000 | 4 |
| Topi | 10 | 9 | 3 | 0.3000 | 0 |
