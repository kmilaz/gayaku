#!/usr/bin/env python3
"""Evaluate a TFLite classifier on an ImageFolder split and write audit evidence.

The shipped model predicts its own source vocabulary. This script maps both the
model predictions and the ground-truth folders into the 15-class scanner v2
contract, so a source label such as `Sepatu` is scored as `Alas_Kaki`. A
prediction with no mapping, such as the retired `Rompi`, is counted as
out-of-contract and cannot count as correct.

    ml_workspace/yolo/.venv-convert312/Scripts/python.exe \
        ml_workspace/scripts/evaluate_classifier.py \
        --classes ml_workspace/yolo/artifacts/crops/classes.json \
        --report-json ml_workspace/artifacts/scanner_v2/baseline_classifier.json \
        --report-md ml_workspace/artifacts/scanner_v2/baseline_classifier.md
"""

from __future__ import annotations

import argparse
import hashlib
import json
import sys
from collections import Counter
from pathlib import Path

import numpy as np
from PIL import Image

REPO_ROOT = Path(__file__).resolve().parents[2]
DEFAULT_MODEL = (
    REPO_ROOT / "flutter_app" / "assets" / "models" / "garment_classifier.tflite"
)
DEFAULT_CONTRACT = REPO_ROOT / "ml_workspace" / "scanner_v2" / "labels.json"
DEFAULT_DATA = REPO_ROOT / "ml_workspace" / "data" / "merged"
IMAGE_SUFFIXES = {".jpg", ".jpeg", ".png"}
INVALID = "__out_of_contract__"


class EvaluationError(Exception):
    """A condition that would produce a misleading score."""


def read_json(path: Path) -> dict:
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except FileNotFoundError as exc:
        raise EvaluationError(f"{path} does not exist") from exc
    except json.JSONDecodeError as exc:
        raise EvaluationError(f"{path} is not valid JSON: {exc}") from exc


def resolve_target(
    label: str, classes: set[str], mapping: dict[str, str]
) -> str | None:
    if label in classes:
        return label
    return mapping.get(label)


def collect_samples(
    data: Path, split: str, classes: set[str], mapping: dict[str, str]
) -> tuple[list[tuple[Path, str]], Counter]:
    root = data / split
    if not root.is_dir():
        raise EvaluationError(f"{root} does not exist")
    samples: list[tuple[Path, str]] = []
    skipped: Counter = Counter()
    for folder in sorted(path for path in root.iterdir() if path.is_dir()):
        target = resolve_target(folder.name, classes, mapping)
        files = sorted(
            path for path in folder.iterdir() if path.suffix.lower() in IMAGE_SUFFIXES
        )
        if target is None:
            skipped[folder.name] += len(files)
            continue
        samples.extend((path, target) for path in files)
    if not samples:
        raise EvaluationError(f"{root} has no photographs mapped to the contract")
    return samples, skipped


def pack_input(image: Image.Image, shape: list[int], dtype) -> np.ndarray:
    if len(shape) != 4 or shape[0] != 1:
        raise EvaluationError(f"expected a four-dimensional batch input, got {shape}")
    if np.dtype(dtype) != np.float32:
        raise EvaluationError(
            f"only float32 input is supported, got {np.dtype(dtype).name}"
        )
    if shape[1] == 3:
        height, width, layout = int(shape[2]), int(shape[3]), "NCHW"
    elif shape[3] == 3:
        height, width, layout = int(shape[1]), int(shape[2]), "NHWC"
    else:
        raise EvaluationError(f"input shape {shape} has no three-channel axis")
    pixels = (
        np.asarray(
            image.convert("RGB").resize((width, height), Image.BILINEAR),
            dtype=np.float32,
        )
        / 255.0
    )
    if layout == "NCHW":
        return pixels.transpose(2, 0, 1)[None, ...]
    return pixels[None, ...]


def compute_metrics(records: list[tuple[str, str, float]], classes: set[str]) -> dict:
    labels = sorted({truth for truth, _, _ in records})
    confusion: dict[str, Counter] = {label: Counter() for label in labels}
    correct = 0
    invalid = 0
    for truth, predicted, _ in records:
        key = predicted if predicted in classes else INVALID
        confusion[truth][key] += 1
        if key == truth:
            correct += 1
        if key == INVALID:
            invalid += 1

    per_class = {}
    for label in labels:
        support = sum(confusion[label].values())
        true_positive = confusion[label][label]
        predicted_positive = sum(confusion[truth][label] for truth in labels)
        precision = true_positive / predicted_positive if predicted_positive else 0.0
        recall = true_positive / support if support else 0.0
        f1 = (
            2 * precision * recall / (precision + recall) if precision + recall else 0.0
        )
        per_class[label] = {
            "precision": precision,
            "recall": recall,
            "f1": f1,
            "support": support,
        }
    macro_f1 = sum(row["f1"] for row in per_class.values()) / len(per_class)
    total = len(records)
    return {
        "top1": correct / total if total else 0.0,
        "macro_f1": macro_f1,
        "correct": correct,
        "invalid_predictions": invalid,
        "photographs": total,
        "per_class": per_class,
        "confusion": {
            truth: dict(sorted(counter.items())) for truth, counter in confusion.items()
        },
    }


def markdown_report(document: dict) -> str:
    metrics = document["metrics"]
    lines = [
        "# Baseline classifier on real flat-lay test photographs",
        "",
        "| | |",
        "| --- | --- |",
        f"| model | `{document['model']['path']}` |",
        f"| sha256 | `{document['model']['sha256']}` |",
        f"| input | `{document['model']['input_shape']}` {document['model']['input_dtype']} {document['model']['input_layout']} |",
        f"| output | `{document['model']['output_shape']}` {document['model']['output_dtype']} |",
        f"| dataset | `{document['dataset']['data']}` split `{document['dataset']['split']}` |",
        f"| mapping | `{document['dataset']['mapping_source']}` to the 15-class contract |",
        "",
        "## Measured",
        "",
        "| metric | value |",
        "| --- | ---: |",
        f"| top-1 | {metrics['top1']:.4f} |",
        f"| macro-F1 | {metrics['macro_f1']:.4f} |",
        f"| correct | {metrics['correct']} / {metrics['photographs']} |",
        f"| out-of-contract predictions | {metrics['invalid_predictions']} |",
        "",
        "## Per class",
        "",
        "| class | precision | recall | F1 | support |",
        "| --- | ---: | ---: | ---: | ---: |",
    ]
    for label, row in metrics["per_class"].items():
        lines.append(
            f"| {label} | {row['precision']:.4f} | {row['recall']:.4f} | "
            f"{row['f1']:.4f} | {row['support']} |"
        )
    skipped = document["dataset"]["skipped"]
    if skipped:
        lines.extend(
            [
                "",
                "## Skipped ground-truth classes",
                "",
                "These folders do not map to an active class in the 15-class contract: "
                + ", ".join(f"`{label}` ({count})" for label, count in skipped.items())
                + ".",
            ]
        )
    return "\n".join(lines) + "\n"


def evaluate(args: argparse.Namespace) -> dict:
    contract = read_json(args.contract)
    classes = set(contract["classes"])
    if args.mapping_source not in contract["sources"]:
        raise EvaluationError(
            f"mapping source {args.mapping_source!r} is not in the contract"
        )
    mapping = contract["sources"][args.mapping_source]["mapping"]
    class_doc = read_json(args.classes)
    model_classes = class_doc.get("labels")
    if not isinstance(model_classes, list) or not model_classes:
        raise EvaluationError(f"{args.classes} has no labels list")

    samples, skipped = collect_samples(args.data, args.split, classes, mapping)
    if args.limit:
        samples = samples[: args.limit]

    try:
        from ai_edge_litert.interpreter import Interpreter
    except ImportError as exc:
        raise EvaluationError(
            "ai-edge-litert is not installed; run this with the conversion interpreter"
        ) from exc
    interpreter = Interpreter(model_path=str(args.model))
    interpreter.allocate_tensors()
    input_detail = interpreter.get_input_details()[0]
    output_detail = interpreter.get_output_details()[0]
    output_width = int(output_detail["shape"][-1])
    if output_width != len(model_classes):
        raise EvaluationError(
            f"model scores {output_width} classes but {args.classes} lists "
            f"{len(model_classes)}"
        )

    shape = [int(value) for value in input_detail["shape"]]
    layout = "NCHW" if shape[1] == 3 else "NHWC"
    records: list[tuple[str, str, float]] = []
    for path, truth in samples:
        with Image.open(path) as image:
            batch = pack_input(image, shape, input_detail["dtype"])
        interpreter.set_tensor(input_detail["index"], batch)
        interpreter.invoke()
        scores = interpreter.get_tensor(output_detail["index"])[0]
        best = int(scores.argmax())
        predicted = resolve_target(model_classes[best], classes, mapping)
        if predicted is None:
            predicted = INVALID
        else:
            predicted = resolve_target(predicted, classes, mapping) or INVALID
        records.append((truth, predicted, float(scores[best])))

    metrics = compute_metrics(records, classes)
    return {
        "version": 1,
        "model": {
            "path": str(args.model.relative_to(REPO_ROOT))
            if args.model.is_relative_to(REPO_ROOT)
            else str(args.model),
            "sha256": hashlib.sha256(args.model.read_bytes()).hexdigest(),
            "classes": model_classes,
            "input_shape": shape,
            "input_dtype": np.dtype(input_detail["dtype"]).name,
            "input_layout": layout,
            "output_shape": [int(value) for value in output_detail["shape"]],
            "output_dtype": np.dtype(output_detail["dtype"]).name,
        },
        "dataset": {
            "data": str(args.data.relative_to(REPO_ROOT))
            if args.data.is_relative_to(REPO_ROOT)
            else str(args.data),
            "split": args.split,
            "mapping_source": args.mapping_source,
            "contract": str(args.contract.relative_to(REPO_ROOT)),
            "skipped": dict(skipped),
        },
        "metrics": metrics,
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--model", type=Path, default=DEFAULT_MODEL)
    parser.add_argument("--classes", type=Path, required=True)
    parser.add_argument("--contract", type=Path, default=DEFAULT_CONTRACT)
    parser.add_argument("--data", type=Path, default=DEFAULT_DATA)
    parser.add_argument("--split", default="test")
    parser.add_argument("--mapping-source", default="existing")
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
        metrics = document["metrics"]
        print(
            f"top-1 {metrics['top1']:.4f} | macro-F1 {metrics['macro_f1']:.4f} | "
            f"{metrics['correct']}/{metrics['photographs']} correct | "
            f"{metrics['invalid_predictions']} out-of-contract"
        )
        for label, row in metrics["per_class"].items():
            print(
                f"  {label:18s} precision {row['precision']:.4f} "
                f"recall {row['recall']:.4f} f1 {row['f1']:.4f} "
                f"support {row['support']}"
            )
        return 0
    except EvaluationError as exc:
        print(f"evaluate_classifier: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
