#!/usr/bin/env python3
"""Measure the shipped detector on the single-item flat-lay test split.

The test set has a Category label per photograph but no ground-truth boxes, so
this reports presence, primary-box Category, and extra boxes. It cannot report
mAP or IoU. Preprocessing, thresholding, same-Category NMS, six-box cap, and
largest-box selection mirror `flutter_app/lib/logic/scan_pipeline.dart`.

    ml_workspace/yolo/.venv-convert312/Scripts/python.exe \
        ml_workspace/scripts/evaluate_detector.py \
        --report-json ml_workspace/artifacts/scanner_v2/baseline_detector.json \
        --report-md ml_workspace/artifacts/scanner_v2/baseline_detector.md
"""

from __future__ import annotations

import argparse
import hashlib
import json
import sys
from collections import Counter, defaultdict
from pathlib import Path

import numpy as np
from PIL import Image

import evaluate_classifier as labels

REPO_ROOT = Path(__file__).resolve().parents[2]
DEFAULT_MODEL = (
    REPO_ROOT / "flutter_app" / "assets" / "models" / "garment_detector.tflite"
)
DEFAULT_CONTRACT = REPO_ROOT / "ml_workspace" / "scanner_v2" / "labels.json"
DEFAULT_DATA = REPO_ROOT / "ml_workspace" / "data" / "merged"
CATEGORIES = ("Tops", "Bottoms", "Outerwear", "Shoes", "Accessories")
INPUT_SIZE = 640
MAX_ITEMS = 6
DEFAULT_DUPLICATE_IOU = 0.70


class DetectorEvaluationError(Exception):
    """A condition that would make the detector score misleading."""


def letterbox(image: Image.Image, size: int = INPUT_SIZE) -> dict:
    image = image.convert("RGB")
    scale = size / max(image.width, image.height)
    content_width = max(1, min(size, round(image.width * scale)))
    content_height = max(1, min(size, round(image.height * scale)))
    left = (size - content_width) // 2
    top = (size - content_height) // 2
    canvas = np.full((size, size, 3), 114, dtype=np.uint8)
    content = np.asarray(
        image.resize((content_width, content_height), Image.Resampling.NEAREST)
    )
    canvas[top : top + content_height, left : left + content_width] = content
    return {
        "input": canvas.astype(np.float32).transpose(2, 0, 1)[None, ...] / 255.0,
        "content_left": left,
        "content_top": top,
        "content_width": content_width,
        "content_height": content_height,
    }


def box_iou(left: dict, right: dict) -> float:
    x0 = max(left["left"], right["left"])
    y0 = max(left["top"], right["top"])
    x1 = min(left["right"], right["right"])
    y1 = min(left["bottom"], right["bottom"])
    if x1 <= x0 or y1 <= y0:
        return 0.0
    intersection = (x1 - x0) * (y1 - y0)
    left_area = (left["right"] - left["left"]) * (left["bottom"] - left["top"])
    right_area = (right["right"] - right["left"]) * (right["bottom"] - right["top"])
    union = left_area + right_area - intersection
    return 0.0 if union <= 0 else intersection / union


def decode_output(
    raw: np.ndarray,
    score_threshold: float,
    duplicate_iou: float = DEFAULT_DUPLICATE_IOU,
    max_items: int = MAX_ITEMS,
) -> list[dict]:
    values = np.asarray(raw, dtype=np.float32).reshape(9, 8400)
    scores = values[4:, :]
    classes = scores.argmax(axis=0)
    best_scores = scores.max(axis=0)
    keep = best_scores >= score_threshold
    centers_x = values[0, keep]
    centers_y = values[1, keep]
    widths = values[2, keep]
    heights = values[3, keep]
    selected_classes = classes[keep]
    selected_scores = best_scores[keep]
    valid = (widths > 0) & (heights > 0)
    candidates = []
    for cx, cy, width, height, category, score in zip(
        centers_x[valid],
        centers_y[valid],
        widths[valid],
        heights[valid],
        selected_classes[valid],
        selected_scores[valid],
    ):
        left = float(np.clip(cx - width / 2, 0.0, 1.0))
        top = float(np.clip(cy - height / 2, 0.0, 1.0))
        right = float(np.clip(cx + width / 2, 0.0, 1.0))
        bottom = float(np.clip(cy + height / 2, 0.0, 1.0))
        if right <= left or bottom <= top:
            continue
        candidates.append(
            {
                "left": left,
                "top": top,
                "right": right,
                "bottom": bottom,
                "category_index": int(category),
                "category": CATEGORIES[int(category)],
                "score": float(score),
            }
        )
    candidates.sort(key=lambda box: box["score"], reverse=True)
    kept: list[dict] = []
    for candidate in candidates:
        duplicate = any(
            box["category_index"] == candidate["category_index"]
            and box_iou(box, candidate) > duplicate_iou
            for box in kept
        )
        if not duplicate:
            kept.append(candidate)
    kept.sort(
        key=lambda box: (box["right"] - box["left"]) * (box["bottom"] - box["top"]),
        reverse=True,
    )
    return kept[:max_items]


def score_records(records: list[dict], threshold: float) -> dict:
    total = len(records)
    found = [record for record in records if record["boxes"]]
    correct = 0
    any_category_correct = 0
    extra_boxes = 0
    photo_confusion: Counter = Counter()
    per_truth: dict[str, Counter] = defaultdict(Counter)
    for record in records:
        boxes = record["boxes"]
        truth = record["truth_category"]
        extra_boxes += max(0, len(boxes) - 1)
        if not boxes:
            photo_confusion[("none", truth)] += 1
            per_truth[truth]["photographs"] += 1
            continue
        primary = boxes[0]
        photo_confusion[(primary["category"], truth)] += 1
        per_truth[truth]["photographs"] += 1
        per_truth[truth]["found"] += 1
        if primary["category"] == truth:
            correct += 1
            per_truth[truth]["correct"] += 1
        if any(box["category"] == truth for box in boxes):
            any_category_correct += 1
    per_category = {}
    for category in CATEGORIES:
        row = per_truth[category]
        support = row["photographs"]
        per_category[category] = {
            "support": support,
            "found": row["found"],
            "detection_recall": row["found"] / support if support else 0.0,
            "primary_category_correct": row["correct"],
            "primary_category_accuracy_on_found": (
                row["correct"] / row["found"] if row["found"] else 0.0
            ),
        }
    return {
        "threshold": threshold,
        "photographs": total,
        "detected": len(found),
        "detection_recall": len(found) / total if total else 0.0,
        "primary_category_correct": correct,
        "primary_category_accuracy_on_found": correct / len(found) if found else 0.0,
        "primary_category_accuracy_all": correct / total if total else 0.0,
        "any_box_category_correct": any_category_correct,
        "extra_boxes": extra_boxes,
        "photographs_with_extra_boxes": len(found)
        - sum(1 for record in found if len(record["boxes"]) == 1),
        "average_boxes_on_found": sum(len(record["boxes"]) for record in found)
        / len(found)
        if found
        else 0.0,
        "per_category": per_category,
        "confusion": [
            {"predicted": predicted, "truth": truth, "count": count}
            for (predicted, truth), count in sorted(photo_confusion.items())
        ],
    }


def markdown_report(document: dict) -> str:
    lines = [
        "# Baseline detector on real flat-lay test photographs",
        "",
        "| | |",
        "| --- | --- |",
        f"| model | `{document['model']['path']}` |",
        f"| sha256 | `{document['model']['sha256']}` |",
        f"| input | `{document['model']['input_shape']}` {document['model']['input_dtype']} |",
        f"| output | `{document['model']['output_shape']}` {document['model']['output_dtype']} |",
        f"| dataset | `{document['dataset']['data']}` split `{document['dataset']['split']}` |",
        f"| photographs | {document['dataset']['photographs']} |",
        "",
        "Each test photograph contains one garment and has a Category label but no ground-truth bounding box. This measures detection presence and Category, not mAP or localization.",
        "",
        "## Threshold sweep",
        "",
        "| threshold | recall | primary Category on found | primary Category all photos | extra boxes |",
        "| ---: | ---: | ---: | ---: | ---: |",
    ]
    for result in document["results"]:
        lines.append(
            f"| {result['threshold']:.2f} | {result['detection_recall']:.4f} | "
            f"{result['primary_category_accuracy_on_found']:.4f} | "
            f"{result['primary_category_accuracy_all']:.4f} | {result['extra_boxes']} |"
        )
    app = next((row for row in document["results"] if row["threshold"] == 0.25), None)
    if app:
        lines.extend(
            [
                "",
                "## App threshold 0.25 by Category",
                "",
                "| Category | support | detected | recall | primary Category correct | accuracy on found |",
                "| --- | ---: | ---: | ---: | ---: | ---: |",
            ]
        )
        for category in CATEGORIES:
            row = app["per_category"][category]
            lines.append(
                f"| {category} | {row['support']} | {row['found']} | "
                f"{row['detection_recall']:.4f} | {row['primary_category_correct']} | "
                f"{row['primary_category_accuracy_on_found']:.4f} |"
            )
    return "\n".join(lines) + "\n"


def evaluate(args: argparse.Namespace) -> dict:
    class_doc = labels.read_json(args.classes)
    contract = labels.read_json(args.contract)
    classes = set(contract["classes"])
    mapping = contract["sources"][args.mapping_source]["mapping"]
    model_classes = class_doc.get("labels")
    if not isinstance(model_classes, list) or len(model_classes) != 12:
        raise DetectorEvaluationError(
            "expected the 12-class source list for this baseline"
        )
    samples, skipped = labels.collect_samples(args.data, args.split, classes, mapping)
    if args.limit:
        samples = samples[: args.limit]

    try:
        from ai_edge_litert.interpreter import Interpreter
    except ImportError as exc:
        raise DetectorEvaluationError(
            "ai-edge-litert is not installed; run this with the conversion interpreter"
        ) from exc
    interpreter = Interpreter(model_path=str(args.model))
    interpreter.allocate_tensors()
    input_detail = interpreter.get_input_details()[0]
    output_detail = interpreter.get_output_details()[0]
    input_shape = [int(value) for value in input_detail["shape"]]
    if input_shape != [1, 3, INPUT_SIZE, INPUT_SIZE]:
        raise DetectorEvaluationError(f"unexpected detector input shape {input_shape}")
    output_shape = [int(value) for value in output_detail["shape"]]
    if output_shape != [1, 9, 8400]:
        raise DetectorEvaluationError(
            f"unexpected detector output shape {output_shape}"
        )

    thresholds = [float(value) for value in args.thresholds.split(",")]
    if not thresholds or any(not 0 < value < 1 for value in thresholds):
        raise DetectorEvaluationError(
            "--thresholds must contain values between 0 and 1"
        )
    records = []
    for index, (path, target) in enumerate(samples, start=1):
        with Image.open(path) as image:
            prepared = letterbox(image)
        interpreter.set_tensor(input_detail["index"], prepared["input"])
        interpreter.invoke()
        raw = interpreter.get_tensor(output_detail["index"])
        records.append(
            {
                "path": str(path),
                "truth_class": target,
                "truth_category": contract["classes"][target]["category"],
                "boxes_by_threshold": {
                    threshold: decode_output(raw, threshold) for threshold in thresholds
                },
            }
        )
        if index % 100 == 0:
            print(f"evaluated {index}/{len(samples)}", file=sys.stderr)

    results = []
    for threshold in thresholds:
        rows = [
            {
                "truth_category": record["truth_category"],
                "boxes": record["boxes_by_threshold"][threshold],
            }
            for record in records
        ]
        results.append(score_records(rows, threshold))

    return {
        "version": 1,
        "model": {
            "path": str(args.model.relative_to(REPO_ROOT))
            if args.model.is_relative_to(REPO_ROOT)
            else str(args.model),
            "sha256": hashlib.sha256(args.model.read_bytes()).hexdigest(),
            "classes": model_classes,
            "input_shape": input_shape,
            "input_dtype": np.dtype(input_detail["dtype"]).name,
            "output_shape": output_shape,
            "output_dtype": np.dtype(output_detail["dtype"]).name,
        },
        "dataset": {
            "data": str(args.data.relative_to(REPO_ROOT))
            if args.data.is_relative_to(REPO_ROOT)
            else str(args.data),
            "split": args.split,
            "mapping_source": args.mapping_source,
            "photographs": len(records),
            "single_item_ground_truth": True,
            "box_ground_truth": False,
            "skipped": dict(skipped),
        },
        "app_parameters": {
            "score_threshold": 0.25,
            "duplicate_iou": DEFAULT_DUPLICATE_IOU,
            "max_items": MAX_ITEMS,
            "primary_selection": "largest area",
        },
        "results": results,
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--model", type=Path, default=DEFAULT_MODEL)
    parser.add_argument("--classes", type=Path, required=True)
    parser.add_argument("--contract", type=Path, default=DEFAULT_CONTRACT)
    parser.add_argument("--data", type=Path, default=DEFAULT_DATA)
    parser.add_argument("--split", default="test")
    parser.add_argument("--mapping-source", default="existing")
    parser.add_argument("--thresholds", default="0.25,0.35,0.50")
    parser.add_argument("--limit", type=int, default=0)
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
        for result in document["results"]:
            print(
                f"threshold {result['threshold']:.2f}: recall "
                f"{result['detection_recall']:.4f}, primary Category on found "
                f"{result['primary_category_accuracy_on_found']:.4f}, "
                f"extra boxes {result['extra_boxes']}"
            )
        return 0
    except (DetectorEvaluationError, labels.EvaluationError) as exc:
        print(f"evaluate_detector: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
