#!/usr/bin/env python3
"""Evaluate the shipped single-item scan path: detect, crop, matte, classify.

Colour is computed by the app but has no ground-truth label in this test set, so
this report does not score colour accuracy. It counts detector misses, matte
fallbacks, classifier labels, and the final Category the app would store.

    ml_workspace/yolo/.venv-convert312/Scripts/python.exe \
        ml_workspace/scripts/evaluate_end_to_end.py \
        --classes ml_workspace/yolo/artifacts/crops/classes.json \
        --report-json ml_workspace/artifacts/scanner_v2/baseline_end_to_end.json \
        --report-md ml_workspace/artifacts/scanner_v2/baseline_end_to_end.md
"""

from __future__ import annotations

import argparse
import hashlib
import json
import random
import sys
from collections import Counter, defaultdict
from pathlib import Path

import numpy as np
from PIL import Image

import evaluate_classifier as labels
import evaluate_detector as detection

REPO_ROOT = Path(__file__).resolve().parents[2]
DEFAULT_DETECTOR = (
    REPO_ROOT / "flutter_app" / "assets" / "models" / "garment_detector.tflite"
)
DEFAULT_MATTE = REPO_ROOT / "flutter_app" / "assets" / "models" / "u2netp_320.tflite"
DEFAULT_CLASSIFIER = (
    REPO_ROOT / "flutter_app" / "assets" / "models" / "garment_classifier.tflite"
)
DEFAULT_CONTRACT = REPO_ROOT / "ml_workspace" / "scanner_v2" / "labels.json"
DEFAULT_DATA = REPO_ROOT / "ml_workspace" / "data" / "merged"
MATTE_SIZE = 320
CLASSIFIER_SIZE = 224
MAX_EDGE = 1600


class EndToEndError(Exception):
    """A condition that would make the end-to-end score misleading."""


def decode_photo(image: Image.Image) -> Image.Image:
    image = image.convert("RGB")
    longest = max(image.size)
    if longest <= MAX_EDGE:
        return image
    scale = MAX_EDGE / longest
    return image.resize(
        (max(1, round(image.width * scale)), max(1, round(image.height * scale))),
        Image.Resampling.BILINEAR,
    )


def stratified_samples(
    samples: list[tuple[Path, str]], per_class: int, seed: int
) -> list[tuple[Path, str]]:
    if per_class <= 0:
        return samples
    grouped: dict[str, list[tuple[Path, str]]] = {}
    for sample in samples:
        grouped.setdefault(sample[1], []).append(sample)
    selected = []
    for label, rows in sorted(grouped.items()):
        rows = sorted(rows, key=lambda row: str(row[0]))
        random.Random(f"{seed}:{label}").shuffle(rows)
        selected.extend(rows[:per_class])
    return sorted(selected, key=lambda row: (row[1], str(row[0])))


def photo_box(box: dict, prepared: dict, size: int = detection.INPUT_SIZE) -> dict:
    def map_value(value: float, offset: int, content: int) -> float:
        return float(np.clip((value * size - offset) / content, 0.0, 1.0))

    return {
        "left": map_value(
            box["left"], prepared["content_left"], prepared["content_width"]
        ),
        "top": map_value(
            box["top"], prepared["content_top"], prepared["content_height"]
        ),
        "right": map_value(
            box["right"], prepared["content_left"], prepared["content_width"]
        ),
        "bottom": map_value(
            box["bottom"], prepared["content_top"], prepared["content_height"]
        ),
    }


def crop_rgba(image: Image.Image, box: dict) -> np.ndarray:
    width, height = image.size
    x0 = max(0, min(width - 1, round(box["left"] * width)))
    y0 = max(0, min(height - 1, round(box["top"] * height)))
    x1 = max(x0 + 1, min(width, round(box["right"] * width)))
    y1 = max(y0 + 1, min(height, round(box["bottom"] * height)))
    return np.asarray(image.crop((x0, y0, x1, y1)).convert("RGBA"))


def garment_mask(mask: np.ndarray, coverage_floor: float = 0.01) -> np.ndarray:
    if mask.size == 0:
        return mask
    covered = float((mask >= 0.5).mean())
    if covered >= coverage_floor:
        return mask
    return np.ones_like(mask, dtype=np.float32)


def matte_image(interpreter, image: Image.Image) -> np.ndarray:
    small = image.resize((MATTE_SIZE, MATTE_SIZE), Image.Resampling.BILINEAR)
    batch = (np.asarray(small, dtype=np.float32) / 255.0)[None, ...]
    input_detail = interpreter.get_input_details()[0]
    output_detail = interpreter.get_output_details()[0]
    interpreter.set_tensor(input_detail["index"], batch)
    interpreter.invoke()
    return interpreter.get_tensor(output_detail["index"])[0, :, :, 0].astype(np.float32)


def premultiplied_rgb(crop: np.ndarray, mask: np.ndarray) -> np.ndarray:
    height, width = crop.shape[:2]
    rows = np.minimum(MATTE_SIZE - 1, np.arange(height) * MATTE_SIZE // height)
    cols = np.minimum(MATTE_SIZE - 1, np.arange(width) * MATTE_SIZE // width)
    alpha = np.clip(mask[np.ix_(rows, cols)], 0.0, 1.0)[..., None]
    return (crop[:, :, :3].astype(np.float32) * alpha).round().astype(np.uint8)


def classify_cutout(
    interpreter, rgb: np.ndarray, input_detail, output_detail
) -> np.ndarray:
    square = Image.fromarray(rgb).resize(
        (CLASSIFIER_SIZE, CLASSIFIER_SIZE), Image.Resampling.BILINEAR
    )
    shape = [int(value) for value in input_detail["shape"]]
    batch = labels.pack_input(square, shape, input_detail["dtype"])
    interpreter.set_tensor(input_detail["index"], batch)
    interpreter.invoke()
    return interpreter.get_tensor(output_detail["index"])[0]


def score_records(records: list[dict]) -> dict:
    total = len(records)
    detected = sum(record["detected"] for record in records)
    processed = sum(record["label"] is not None for record in records)
    label_correct = sum(record["label_correct"] for record in records)
    classifier_category_correct = sum(
        record["classifier_category_correct"] for record in records
    )
    final_category_correct = sum(record["final_category_correct"] for record in records)
    both_correct = sum(record["both_correct"] for record in records)
    per_class: dict[str, Counter] = defaultdict(Counter)
    for record in records:
        per_class[record["truth_class"]]["support"] += 1
        if record["detected"]:
            per_class[record["truth_class"]]["detected"] += 1
        if record["label"] is not None:
            per_class[record["truth_class"]]["processed"] += 1
        if record["label_correct"]:
            per_class[record["truth_class"]]["label_correct"] += 1
        if record["final_category_correct"]:
            per_class[record["truth_class"]]["final_category_correct"] += 1
    return {
        "photographs": total,
        "detected": detected,
        "detection_recall": detected / total if total else 0.0,
        "processed": processed,
        "label_correct": label_correct,
        "end_to_end_label_accuracy": label_correct / total if total else 0.0,
        "classifier_category_correct": classifier_category_correct,
        "classifier_category_accuracy": classifier_category_correct / total
        if total
        else 0.0,
        "final_category_correct": final_category_correct,
        "final_category_accuracy": final_category_correct / total if total else 0.0,
        "label_and_final_category_correct": both_correct,
        "label_and_final_category_accuracy": both_correct / total if total else 0.0,
        "matte_fallbacks": sum(record["matte_fallback"] for record in records),
        "invalid_labels": sum(record["label"] == labels.INVALID for record in records),
        "per_class": {
            label: dict(counter) for label, counter in sorted(per_class.items())
        },
    }


def markdown_report(document: dict) -> str:
    metrics = document["metrics"]
    lines = [
        "# Baseline end-to-end scan on real flat-lay test photographs",
        "",
        "| | |",
        "| --- | --- |",
        f"| dataset | `{document['dataset']['data']}` split `{document['dataset']['split']}` |",
        f"| sampling | {document['dataset']['sampling']} |",
        f"| photographs | {metrics['photographs']} |",
        f"| detector threshold | {document['parameters']['detector_threshold']:.2f} |",
        f"| detector model | `{document['models']['detector']['sha256']}` |",
        f"| matting model | `{document['models']['matte']['sha256']}` |",
        f"| classifier model | `{document['models']['classifier']['sha256']}` |",
        "",
        "This is the shipped single-item path: largest detector box, crop, U-2-Net matte, premultiplied cutout, classifier, and detector Category stored by the app. Colour is not scored because this test set has no colour labels.",
        "",
        "| metric | value |",
        "| --- | ---: |",
        f"| detection recall | {metrics['detection_recall']:.4f} |",
        f"| items processed | {metrics['processed']} |",
        f"| end-to-end label accuracy | {metrics['end_to_end_label_accuracy']:.4f} |",
        f"| classifier Category accuracy | {metrics['classifier_category_accuracy']:.4f} |",
        f"| final app Category accuracy | {metrics['final_category_accuracy']:.4f} |",
        f"| label and final Category correct | {metrics['label_and_final_category_accuracy']:.4f} |",
        f"| matte fallbacks | {metrics['matte_fallbacks']} |",
        f"| out-of-contract classifier labels | {metrics['invalid_labels']} |",
        "",
        "## Per class",
        "",
        "| class | support | detected | label correct | label recall | final Category correct |",
        "| --- | ---: | ---: | ---: | ---: | ---: |",
    ]
    for label, row in metrics["per_class"].items():
        support = row["support"]
        lines.append(
            f"| {label} | {support} | {row.get('detected', 0)} | "
            f"{row.get('label_correct', 0)} | "
            f"{(row.get('label_correct', 0) / support if support else 0):.4f} | "
            f"{row.get('final_category_correct', 0)} |"
        )
    return "\n".join(lines) + "\n"


def build_interpreter(path: Path):
    try:
        from ai_edge_litert.interpreter import Interpreter
    except ImportError as exc:
        raise EndToEndError(
            "ai-edge-litert is not installed; run this with the conversion interpreter"
        ) from exc
    interpreter = Interpreter(model_path=str(path))
    interpreter.allocate_tensors()
    return interpreter


def evaluate(args: argparse.Namespace) -> dict:
    class_doc = labels.read_json(args.classes)
    contract = labels.read_json(args.contract)
    classes = set(contract["classes"])
    mapping = contract["sources"][args.mapping_source]["mapping"]
    model_classes = class_doc.get("labels")
    if not isinstance(model_classes, list) or not model_classes:
        raise EndToEndError(f"{args.classes} has no labels list")
    samples, skipped = labels.collect_samples(args.data, args.split, classes, mapping)
    if args.limit and args.per_class:
        raise EndToEndError("use --limit or --per-class, not both")
    if args.limit:
        samples = samples[: args.limit]
    if args.per_class:
        samples = stratified_samples(samples, args.per_class, args.seed)

    detector = build_interpreter(args.detector)
    matte = build_interpreter(args.matte)
    classifier = build_interpreter(args.classifier)
    detector_input = detector.get_input_details()[0]
    detector_output = detector.get_output_details()[0]
    matte_input = matte.get_input_details()[0]
    classifier_input = classifier.get_input_details()[0]
    classifier_output = classifier.get_output_details()[0]
    if [int(value) for value in detector_input["shape"]] != [1, 3, 640, 640]:
        raise EndToEndError("unexpected detector input")
    if [int(value) for value in matte_input["shape"]] != [1, 320, 320, 3]:
        raise EndToEndError("unexpected matting input")
    if int(classifier_output["shape"][-1]) != len(model_classes):
        raise EndToEndError("classifier output and class list disagree")

    records = []
    for index, (path, truth_class) in enumerate(samples, start=1):
        with Image.open(path) as source:
            image = decode_photo(source)
        prepared = detection.letterbox(image)
        detector.set_tensor(detector_input["index"], prepared["input"])
        detector.invoke()
        boxes = detection.decode_output(
            detector.get_tensor(detector_output["index"]), args.detector_threshold
        )
        truth_category = contract["classes"][truth_class]["category"]
        record = {
            "truth_class": truth_class,
            "truth_category": truth_category,
            "detected": bool(boxes),
            "label": None,
            "label_correct": False,
            "classifier_category_correct": False,
            "final_category_correct": False,
            "both_correct": False,
            "matte_fallback": False,
        }
        if boxes:
            primary = boxes[0]
            box = photo_box(primary, prepared)
            crop = crop_rgba(image, box)
            raw_mask = matte_image(matte, Image.fromarray(crop[:, :, :3]))
            used_mask = garment_mask(raw_mask)
            record["matte_fallback"] = bool(
                (raw_mask >= 0.5).mean() < 0.01 if raw_mask.size else False
            )
            premultiplied = premultiplied_rgb(crop, used_mask)
            scores = classify_cutout(
                classifier, premultiplied, classifier_input, classifier_output
            )
            best = int(scores.argmax())
            label = labels.resolve_target(model_classes[best], classes, mapping)
            if label is None:
                label = labels.INVALID
            record["label"] = label
            record["label_correct"] = label == truth_class
            classifier_category = (
                contract["classes"][label]["category"] if label in classes else None
            )
            record["classifier_category_correct"] = (
                classifier_category == truth_category
            )
            record["final_category_correct"] = primary["category"] == truth_category
            record["both_correct"] = (
                record["label_correct"] and record["final_category_correct"]
            )
        records.append(record)
        if index % 50 == 0:
            print(f"evaluated {index}/{len(samples)}", file=sys.stderr)

    return {
        "version": 1,
        "dataset": {
            "data": str(args.data.relative_to(REPO_ROOT))
            if args.data.is_relative_to(REPO_ROOT)
            else str(args.data),
            "split": args.split,
            "mapping_source": args.mapping_source,
            "photographs": len(records),
            "sampling": (
                f"up to {args.per_class} per class with seed {args.seed}"
                if args.per_class
                else "full split"
            ),
            "skipped": dict(skipped),
        },
        "parameters": {
            "detector_threshold": args.detector_threshold,
            "duplicate_iou": detection.DEFAULT_DUPLICATE_IOU,
            "primary_selection": "largest area",
            "color_evaluated": False,
        },
        "models": {
            "detector": {
                "sha256": hashlib.sha256(args.detector.read_bytes()).hexdigest(),
                "input_shape": [int(value) for value in detector_input["shape"]],
                "output_shape": [int(value) for value in detector_output["shape"]],
            },
            "matte": {
                "sha256": hashlib.sha256(args.matte.read_bytes()).hexdigest(),
                "input_shape": [int(value) for value in matte_input["shape"]],
            },
            "classifier": {
                "sha256": hashlib.sha256(args.classifier.read_bytes()).hexdigest(),
                "input_shape": [int(value) for value in classifier_input["shape"]],
                "output_shape": [int(value) for value in classifier_output["shape"]],
                "classes": model_classes,
            },
        },
        "metrics": score_records(records),
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--detector", type=Path, default=DEFAULT_DETECTOR)
    parser.add_argument("--matte", type=Path, default=DEFAULT_MATTE)
    parser.add_argument("--classifier", type=Path, default=DEFAULT_CLASSIFIER)
    parser.add_argument("--classes", type=Path, required=True)
    parser.add_argument("--contract", type=Path, default=DEFAULT_CONTRACT)
    parser.add_argument("--data", type=Path, default=DEFAULT_DATA)
    parser.add_argument("--split", default="test")
    parser.add_argument("--mapping-source", default="existing")
    parser.add_argument("--detector-threshold", type=float, default=0.25)
    parser.add_argument("--limit", type=int, default=0)
    parser.add_argument(
        "--per-class",
        type=int,
        default=0,
        help="stratified sample size per ground-truth class; 0 means the full split",
    )
    parser.add_argument("--seed", type=int, default=20261130)
    parser.add_argument("--report-json", type=Path, default=None)
    parser.add_argument("--report-md", type=Path, default=None)
    args = parser.parse_args(argv)

    try:
        document = evaluate(args)
        if args.report_json:
            args.report_json.parent.mkdir(parents=True, exist_ok=True)
            args.report_json.write_text(
                json.dumps(document, indent=2, ensure_ascii=False) + "\n",
                encoding="utf-8",
            )
        if args.report_md:
            args.report_md.parent.mkdir(parents=True, exist_ok=True)
            args.report_md.write_text(markdown_report(document), encoding="utf-8")
        metrics = document["metrics"]
        print(
            f"detected {metrics['detected']}/{metrics['photographs']} | "
            f"label {metrics['end_to_end_label_accuracy']:.4f} | "
            f"final Category {metrics['final_category_accuracy']:.4f} | "
            f"matte fallbacks {metrics['matte_fallbacks']}"
        )
        return 0
    except (
        EndToEndError,
        labels.EvaluationError,
        detection.DetectorEvaluationError,
    ) as exc:
        print(f"evaluate_end_to_end: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
