#!/usr/bin/env python3
"""Export a Fashion-1K subset for annotation and build a validated eval tree.

`export` downloads the 164 MB dataset with `datasets`, selects a deterministic
subset, and writes an empty COCO file. After annotating every item in that file,
`build` validates the boxes and writes class-agnostic YOLO validation/test trees.

    python ml_workspace/scripts/fashion1k_eval.py export --count 100
    python ml_workspace/scripts/fashion1k_eval.py build --force

No image may enter the evaluation tree without at least one reviewed item box.
The detector uses one `item` class; Subcategory labels remain in the COCO file
and the generated manifest for per-class analysis.
"""

from __future__ import annotations

import argparse
import json
import random
import shutil
import sys
from collections import Counter
from pathlib import Path

import merge_datasets as merge

REPO_ROOT = Path(__file__).resolve().parents[2]
DEFAULT_CONTRACT = REPO_ROOT / "ml_workspace" / "scanner_v2" / "labels.json"
DEFAULT_SOURCE = REPO_ROOT / "ml_workspace" / "data" / "fashion1k_source"
DEFAULT_OUT = REPO_ROOT / "ml_workspace" / "data" / "fashion1k_eval"
DATASET = "Humanbased-AI/Fashion-1K"


class Fashion1KError(Exception):
    """An incomplete selection or an invalid annotation file."""


def select_indices(
    total: int, count: int, seed: int, val_frac: float
) -> dict[int, str]:
    if total <= 0:
        raise Fashion1KError("the source dataset is empty")
    if count <= 0 or count > total:
        raise Fashion1KError(f"--count must be between 1 and {total}")
    if not 0 < val_frac < 1:
        raise Fashion1KError("--val-frac must be between 0 and 1")
    indices = list(range(total))
    random.Random(seed).shuffle(indices)
    val_count = max(1, round(count * val_frac))
    if val_count >= count:
        raise Fashion1KError("--count and --val-frac leave no test images")
    return {
        index: "val" if position < val_count else "test"
        for position, index in enumerate(indices[:count])
    }


def prepare_output(out: Path, force: bool) -> None:
    if force and out.exists():
        shutil.rmtree(out)
    if out.exists() and any(out.iterdir()):
        raise Fashion1KError(f"{out} is not empty; rerun with --force")
    out.mkdir(parents=True, exist_ok=True)


def export_selection(
    dataset,
    classes: list[str],
    out: Path,
    count: int,
    seed: int,
    val_frac: float,
) -> dict:
    selection = select_indices(len(dataset), count, seed, val_frac)
    categories = [
        {"id": index + 1, "name": label, "supercategory": "WardrobeItem"}
        for index, label in enumerate(classes)
    ]
    images = []
    for index, split in sorted(selection.items()):
        image = dataset[index]["image"]
        stem = f"fashion1k_{index:06d}"
        target = out / "images" / split / f"{stem}.png"
        target.parent.mkdir(parents=True, exist_ok=True)
        image.save(target, "PNG")
        images.append(
            {
                "id": index + 1,
                "source_row": index,
                "file_name": f"{split}/{stem}.png",
                "width": image.width,
                "height": image.height,
                "split": split,
            }
        )

    document = {
        "info": {
            "description": "Fashion-1K real flat-lay evaluation subset; annotations required",
            "source": DATASET,
            "seed": seed,
            "count": count,
            "val_frac": val_frac,
        },
        "licenses": [{"id": 1, "name": "OpenRAIL", "url": ""}],
        "images": images,
        "annotations": [],
        "categories": categories,
    }
    (out / "annotations.json").write_text(
        json.dumps(document, indent=2, ensure_ascii=False) + "\n", encoding="utf-8"
    )
    return {
        "selected": len(images),
        "val": sum(image["split"] == "val" for image in images),
        "test": sum(image["split"] == "test" for image in images),
        "annotations": 0,
    }


def validate_coco(
    document: dict, classes: list[str]
) -> tuple[dict[int, dict], dict[int, list[dict]]]:
    images = {image["id"]: image for image in document.get("images", [])}
    categories = {
        category["id"]: category["name"] for category in document.get("categories", [])
    }
    if not images:
        raise Fashion1KError("the COCO file has no images")
    if set(categories.values()) != set(classes):
        raise Fashion1KError("the COCO categories differ from the 15-class contract")
    if len(categories) != len(classes):
        raise Fashion1KError("the COCO categories contain duplicates")

    by_image: dict[int, list[dict]] = {image_id: [] for image_id in images}
    for annotation in document.get("annotations", []):
        image_id = annotation.get("image_id")
        if image_id not in images:
            raise Fashion1KError(f"annotation references unknown image {image_id}")
        image = images[image_id]
        category_name = categories.get(annotation.get("category_id"))
        if category_name is None:
            raise Fashion1KError(f"annotation has an unknown category: {annotation}")
        try:
            x, y, width, height = (float(value) for value in annotation["bbox"])
        except (KeyError, TypeError, ValueError) as exc:
            raise Fashion1KError(f"invalid bbox in annotation {annotation}") from exc
        if width <= 0 or height <= 0 or x < 0 or y < 0:
            raise Fashion1KError(
                f"non-positive or negative bbox in annotation {annotation}"
            )
        if x + width > image["width"] or y + height > image["height"]:
            raise Fashion1KError(
                f"bbox exceeds image bounds in annotation {annotation}"
            )
        normalized = dict(annotation)
        normalized["bbox"] = [x, y, width, height]
        normalized["subcategory"] = category_name
        by_image[image_id].append(normalized)

    missing = [
        image_id for image_id, annotations in by_image.items() if not annotations
    ]
    if missing:
        raise Fashion1KError(
            f"{len(missing)} selected images have no item boxes; annotate every image first"
        )
    return images, by_image


def build_evaluation_set(
    annotations: Path,
    images_root: Path,
    out: Path,
    classes: list[str],
    link_mode: str,
    force: bool,
) -> dict:
    try:
        document = json.loads(annotations.read_text(encoding="utf-8"))
    except FileNotFoundError as exc:
        raise Fashion1KError(f"{annotations} does not exist") from exc
    except json.JSONDecodeError as exc:
        raise Fashion1KError(f"{annotations} is not valid JSON: {exc}") from exc
    images, by_image = validate_coco(document, classes)
    prepare_output(out, force)

    used: Counter = Counter()
    per_split: dict[str, Counter] = {"val": Counter(), "test": Counter()}
    per_class: Counter = Counter()
    for image_id, image in sorted(images.items()):
        split = image["split"]
        if split not in per_split:
            raise Fashion1KError(f"image {image_id} has invalid split {split!r}")
        source = images_root / image["file_name"]
        if not source.is_file():
            raise Fashion1KError(f"annotated image does not exist: {source}")
        target = out / "images" / split / source.name
        merge.link_photo(source, target, link_mode, used)
        lines = []
        for annotation in by_image[image_id]:
            x, y, width, height = annotation["bbox"]
            cx = (x + width / 2) / image["width"]
            cy = (y + height / 2) / image["height"]
            lines.append(
                f"0 {cx:.8f} {cy:.8f} {width / image['width']:.8f} {height / image['height']:.8f}"
            )
            per_class[annotation["subcategory"]] += 1
        label_path = out / "labels" / split / f"{source.stem}.txt"
        label_path.parent.mkdir(parents=True, exist_ok=True)
        label_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
        per_split[split]["images"] += 1
        per_split[split]["boxes"] += len(lines)

    summary = {
        "version": 1,
        "source": DATASET,
        "detector_class": "item",
        "classes": classes,
        "totals": {
            "images": len(images),
            "boxes": sum(len(items) for items in by_image.values()),
            "multi_item_images": sum(len(items) > 1 for items in by_image.values()),
        },
        "splits": {split: dict(counter) for split, counter in per_split.items()},
        "boxes_per_subcategory": dict(sorted(per_class.items())),
        "link_mode_used": dict(sorted(used.items())),
        "assertions": {
            "every_image_has_a_box": "passed",
            "every_box_is_within_image_bounds": "passed",
            "every_label_matches_the_contract": "passed",
        },
    }
    (out / "dataset.json").write_text(
        json.dumps(summary, indent=2, ensure_ascii=False) + "\n", encoding="utf-8"
    )
    (out / "data.yaml").write_text(
        f"path: {out.resolve().as_posix()}\n"
        "train: images/val\n"
        "val: images/test\n\n"
        "names: ['item']\n",
        encoding="utf-8",
    )
    return summary


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("command", choices=("export", "build"))
    parser.add_argument("--contract", type=Path, default=DEFAULT_CONTRACT)
    parser.add_argument("--source", type=Path, default=DEFAULT_SOURCE)
    parser.add_argument("--annotations", type=Path, default=None)
    parser.add_argument("--images-root", type=Path, default=None)
    parser.add_argument("--out", type=Path, default=DEFAULT_OUT)
    parser.add_argument("--cache-dir", type=Path, default=None)
    parser.add_argument("--count", type=int, default=100)
    parser.add_argument("--seed", type=int, default=20261130)
    parser.add_argument("--val-frac", type=float, default=0.5)
    parser.add_argument(
        "--link", choices=("auto", "symlink", "hardlink", "copy"), default="auto"
    )
    parser.add_argument("--force", action="store_true")
    args = parser.parse_args(argv)

    try:
        contract = json.loads(args.contract.read_text(encoding="utf-8"))
        classes = sorted(contract["classes"])
        if args.command == "export":
            try:
                from datasets import load_dataset
            except ImportError as exc:
                raise Fashion1KError(
                    "`datasets` is not installed in this interpreter"
                ) from exc
            kwargs = (
                {} if args.cache_dir is None else {"cache_dir": str(args.cache_dir)}
            )
            dataset = load_dataset(DATASET, split="train", **kwargs)
            prepare_output(args.source, args.force)
            summary = export_selection(
                dataset, classes, args.source, args.count, args.seed, args.val_frac
            )
            print(json.dumps(summary, indent=2))
            print(f"annotate every item in: {args.source / 'annotations.json'}")
        else:
            annotations = args.annotations or args.source / "annotations.json"
            images_root = args.images_root or args.source / "images"
            summary = build_evaluation_set(
                annotations, images_root, args.out, classes, args.link, args.force
            )
            print(json.dumps(summary["totals"], indent=2))
            print(f"written: {args.out / 'dataset.json'}")
        return 0
    except (
        Fashion1KError,
        merge.MergeError,
        FileNotFoundError,
        json.JSONDecodeError,
    ) as exc:
        print(f"fashion1k_eval: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
