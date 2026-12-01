#!/usr/bin/env python3
"""Run a trained classifier checkpoint over photographs you already have.

This is the fastest way to see what a checkpoint does before it is exported to
`.tflite` and wired into the app: no TensorFlow, no export step, no asset swap.
It reads the same class list the app uses (`ml_workspace/scanner_v2/labels.json`),
so the output carries the Category and the Indonesian name the scanner shows.

    # one photo
    python ml_workspace/scripts/predict_classifier.py --weights <best.pt> foto.jpg

    # a folder of your own photos, top-3 each
    python ml_workspace/scripts/predict_classifier.py --weights <best.pt> ~/Pictures/wardrobe --top 3

    # and a labelled contact sheet to look at
    python ml_workspace/scripts/predict_classifier.py --weights <best.pt> folder --sheet out.jpg

Needs `ultralytics` and `Pillow` (use `ml_workspace/yolo/.venv-train`).

Read the confidence, not just the label. A checkpoint trained without a class
will still answer with the closest one it knows; nothing here refuses an input
the way the app's review screen is supposed to.
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path

from PIL import Image, ImageDraw
from ultralytics import YOLO

REPO = Path(__file__).resolve().parents[2]
DEFAULT_CONTRACT = REPO / "ml_workspace" / "scanner_v2" / "labels.json"
IMAGE_SUFFIXES = {".jpg", ".jpeg", ".png", ".webp", ".bmp"}
THUMB = 200


def load_contract(path: Path) -> dict[str, dict]:
    try:
        return json.loads(path.read_text(encoding="utf-8"))["classes"]
    except (FileNotFoundError, KeyError, json.JSONDecodeError) as exc:
        raise SystemExit(
            f"predict_classifier: cannot read the class list from {path}: {exc}"
        )


def collect(paths: list[Path]) -> list[Path]:
    images: list[Path] = []
    for path in paths:
        if path.is_dir():
            images.extend(
                sorted(p for p in path.iterdir() if p.suffix.lower() in IMAGE_SUFFIXES)
            )
        elif path.is_file():
            images.append(path)
        else:
            raise SystemExit(f"predict_classifier: {path} does not exist")
    if not images:
        raise SystemExit("predict_classifier: no photographs found")
    return images


def describe(name: str, classes: dict[str, dict]) -> str:
    entry = classes.get(name)
    if entry is None:
        return name
    return f"{name} ({entry['category']} / {entry['name']})"


def contact_sheet(
    rows: list[tuple[Path, list[tuple[str, float]]]], classes: dict, out: Path
) -> None:
    columns = 4
    rows_count = (len(rows) + columns - 1) // columns
    label_height = 46
    sheet = Image.new(
        "RGB", (columns * THUMB, rows_count * (THUMB + label_height)), "white"
    )
    draw = ImageDraw.Draw(sheet)
    for index, (path, top) in enumerate(rows):
        left = (index % columns) * THUMB
        top_px = (index // columns) * (THUMB + label_height)
        with Image.open(path) as source:
            thumb = source.convert("RGB")
            thumb.thumbnail((THUMB, THUMB))
            sheet.paste(thumb, (left + (THUMB - thumb.width) // 2, top_px))
        name, score = top[0]
        draw.text(
            (left + 4, top_px + THUMB + 4),
            f"{describe(name, classes)}"[:34],
            fill="black",
        )
        draw.text(
            (left + 4, top_px + THUMB + 22),
            f"{score:.1%}  {path.name}"[:34],
            fill="gray",
        )
    out.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(out, quality=90)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--weights", type=Path, required=True)
    parser.add_argument(
        "paths", type=Path, nargs="+", help="photographs or a folder of them"
    )
    parser.add_argument("--top", type=int, default=3)
    parser.add_argument("--contract", type=Path, default=DEFAULT_CONTRACT)
    parser.add_argument(
        "--sheet", type=Path, help="write a labelled contact sheet here"
    )
    args = parser.parse_args(argv)

    classes = load_contract(args.contract)
    model = YOLO(str(args.weights))
    images = collect(args.paths)
    print(
        f"weights {args.weights}  classes {len(model.names)}  photographs {len(images)}"
    )

    rows: list[tuple[Path, list[tuple[str, float]]]] = []
    for path in images:
        with Image.open(path) as source:
            image = source.convert("RGB")
        result = model.predict(image, imgsz=224, verbose=False)[0]
        top = [
            (result.names[int(index)], float(score))
            for score, index in zip(result.probs.top5conf.tolist(), result.probs.top5)
        ][: args.top]
        rows.append((path, top))
        best, score = top[0]
        print(f"{path.name}: {describe(best, classes)} {score:.1%}")

    if args.sheet:
        contact_sheet(rows, classes, args.sheet)
        print(f"sheet {args.sheet}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
