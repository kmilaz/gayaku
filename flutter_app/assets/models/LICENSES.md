# Model licences

Every model bundled in the APK must be Apache-2.0, MIT or BSD (see
`docs/adr/0002-permissive-model-licences.md`). This file records what each shipped `.tflite`
is, where it came from, and what it hashes to. Regenerate the numbers with
`python ml_workspace/scripts/tflite_io.py <file>`.

## `u2netp_320.tflite` — matting

| | |
|---|---|
| Model | U²-Net small (`u2netp`), salient-object / background-removal matting, 320×320 |
| Licence | **Apache-2.0** — © the U²-Net authors |
| Upstream project | https://github.com/xuebinqin/U-2-Net (Apache-2.0) |
| Downloaded from | https://huggingface.co/abhimanyu666/u2nettflite/resolve/main/u2netp.tflite (repository declares `license: apache-2.0`; a format conversion of the upstream weights, no architectural change) |
| sha256 | `558136589a47e97f53944ac3f65ba56f4efb5f6bae8e92b573e7c463d20fdb58` |
| Size | 4,575,464 bytes (4.6 MB) |
| Flatbuffer | TFL3, schema v3, producer `MLIR Converted.`, subgraph 0, 274 operators |
| Input | `serving_default_input.1:0` — `[1, 320, 320, 3]` float32, NHWC RGB in `[0, 1]` |
| Outputs | 7 tensors, all `[1, 320, 320, 1]` float32; output 0 `PartitionedCall:1` is the fused saliency mask in `[0, 1]` |

Get it with `python ml_workspace/scripts/fetch_matting_model.py`. A GitHub-only mirror of
the same conversion: https://github.com/PINTO0309/PINTO_model_zoo (061_U-2-Net).

## `garment_classifier.tflite` — garment classifier

Names the garment inside a crop (or the whole photo on the single-item path). **Shipped today is
the 17-class flat-lay model**: 15 garment classes plus two refusal classes, `Bukan_Pakaian` and
`Belum_Didukung`. The 15 garment classes include the accessories `Tas`, `Jam_Tangan`, `Kacamata`,
and `Topi`. It replaces the 12-class Fashionpedia crop classifier; the old measurement report
remains at `ml_workspace/yolo/artifacts/crops/report.md`.

| | |
|---|---|
| Model | Ultralytics YOLOv8n-cls fine-tuned to 17 classes at 224×224 (15 garment classes + 2 refusal classes) |
| Licence | **AGPL-3.0** — Ultralytics weights trained by us (`docs/adr/0006`); coursework artifact, not for redistribution |
| Training data | Real flat-lay dataset from `ml_workspace/scanner_v2/labels.json`: 15 garment classes plus `Bukan_Pakaian` and `Belum_Didukung` negatives. Measured split: 1,526 test photographs (`ml_workspace/scanner_v2/classifier17_report.md`) |
| Measured on `test` | top-1 **0.8984**, top-5 0.9948, macro-F1 0.8879 over 1,526 photographs |
| Class list | `ml_workspace/scanner_v2/classes.json` — Alas_Kaki, Belum_Didukung, Bukan_Pakaian, Celana_Panjang, Celana_Pendek, Gaun, Hoodie, Jaket, Jam_Tangan, Kacamata, Kaos, Kemeja, Mantel, Rok, Sweter, Tas, Topi; the order `flutter_app/lib/logic/garment_labels.dart` mirrors |
| sha256 | `e978258897fe67fe54715c9fb5156ab07dd5603fe6e3d84af3922975f6cfb8fe` |
| Size | 5,857,852 bytes (5.9 MB) |
| Input | `[1, 224, 224, 3]` float32, **NHWC** RGB in `[0, 1]`, normalisation baked into the graph; `rgbaToInputFloats` reads the layout off the tensor, so either NHWC or NCHW export works |
| Output | `[1, 17]` float32 softmax |

Class names are Indonesian because the UI shows them; `garmentLabelCategory` maps each garment
class onto one of the five Categories. The two refusal classes have no Category: their messages
live in `garmentRejectMessages`, and the scan pipeline drops that crop and shows the message to
the user. Swapping this asset and regenerating `garment_labels.dart` must happen in the same
commit — `gen_dart_labels.py` refuses a class list whose length does not match the shipped
asset's output width.

## `garment_detector.tflite` — garment detector

Finds the garments in one photo and gives each a coarse Category, before the classifier names
the crop inside each box (`docs/adr/0009`, `docs/adr/0011`).

| | |
|---|---|
| Model | Ultralytics YOLOv8n detection fine-tuned to 5 Categories at 640×640 |
| Licence | **AGPL-3.0** — Ultralytics weights trained by us (`docs/adr/0006`); coursework artifact, not for redistribution |
| Training data | Fashionpedia — annotations CC BY 4.0, photographs keep the terms of the sites they came from; 4,030 train / 1,158 val / 2,000 test photographs |
| Measured on `test` | mAP50 **0.7081**, mAP50-95 0.5417; per Category 0.78–0.80 except Accessories 0.382 |
| Class list | `['Tops', 'Bottoms', 'Outerwear', 'Shoes', 'Accessories']`, in output order (`detectorCategories` in `lib/logic/scan_pipeline.dart`) |
| sha256 | `72d2ba68cc390ecae3755c13f026a12acc5743f3a84818c6781455e55dd866cb` |
| Size | 12,767,821 bytes (12.8 MB) |
| Input | `serving_default_args_0` — `[1, 3, 640, 640]` float32, **NCHW** RGB in `[0, 1]` |
| Output | `serving_default_output_0_output` — `[1, 9, 8400]` float32: centre x, centre y, width, height, then five Category scores, no objectness |

The `.tflite` is copied from `ml_workspace/yolo/artifacts/detector/`, where `report.md`,
`per_category_ap.csv` and the confusion matrix sit next to it.

