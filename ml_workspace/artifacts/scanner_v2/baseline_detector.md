# Baseline detector on real flat-lay test photographs

| | |
| --- | --- |
| model | `flutter_app\assets\models\garment_detector.tflite` |
| sha256 | `72d2ba68cc390ecae3755c13f026a12acc5743f3a84818c6781455e55dd866cb` |
| input | `[1, 3, 640, 640]` float32 |
| output | `[1, 9, 8400]` float32 |
| dataset | `ml_workspace\data\merged` split `test` |
| photographs | 992 |

Each test photograph contains one garment and has a Category label but no ground-truth bounding box. This measures detection presence and Category, not mAP or localization.

## Threshold sweep

| threshold | recall | primary Category on found | primary Category all photos | extra boxes |
| ---: | ---: | ---: | ---: | ---: |
| 0.25 | 0.9617 | 0.6803 | 0.6542 | 321 |
| 0.35 | 0.9456 | 0.7004 | 0.6623 | 206 |
| 0.50 | 0.8982 | 0.7239 | 0.6502 | 74 |

## App threshold 0.25 by Category

| Category | support | detected | recall | primary Category correct | accuracy on found |
| --- | ---: | ---: | ---: | ---: | ---: |
| Tops | 268 | 264 | 0.9851 | 180 | 0.6818 |
| Bottoms | 256 | 250 | 0.9766 | 188 | 0.7520 |
| Outerwear | 383 | 377 | 0.9843 | 281 | 0.7454 |
| Shoes | 73 | 52 | 0.7123 | 0 | 0.0000 |
| Accessories | 12 | 11 | 0.9167 | 0 | 0.0000 |
