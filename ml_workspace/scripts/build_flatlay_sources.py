#!/usr/bin/env python3
"""Build one flat-lay source tree from second-hand cut-outs and Fashion Product.

`compose_flatlay.py` accepts one source tree with one mapping. This script links both sources into
final class folders, so the composer can use folder names directly:

    python ml_workspace/scripts/build_flatlay_sources.py \
        --second-hand ml_workspace/data/second_hand \
        --fashion-product /kaggle/input/fashion-product-images-dataset \
        --out /kaggle/temp/flatlay-source --limit 100

Second-hand images keep their alpha and bypass the matte. Fashion Product images are opaque and
are matted by `compose_flatlay.py`; inspect the resulting contact sheet before training.

The limit applies per original folder, not per final class. This keeps `T-shirt`, `Tank Top`, and
`Training Top` represented inside `Kaos` instead of letting one sub-label fill the cap.
"""

from __future__ import annotations

import argparse
import csv
import json
import re
import shutil
import sys
from collections import Counter
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
DEFAULT_CONTRACT = REPO_ROOT / "ml_workspace" / "scanner_v2" / "labels.json"
IMAGE_SUFFIXES = {".jpg", ".jpeg", ".png", ".webp"}


class BuildError(Exception):
    """A condition that would make an incomplete or misleading source tree."""


def load_contract(path: Path) -> dict:
    try:
        contract = json.loads(path.read_text(encoding="utf-8"))
    except FileNotFoundError as exc:
        raise BuildError(f"{path} does not exist") from exc
    except json.JSONDecodeError as exc:
        raise BuildError(f"{path} is not valid JSON: {exc}") from exc
    if not contract.get("classes"):
        raise BuildError(f"{path} has no classes")
    return contract


def slug(text: str) -> str:
    return re.sub(r"[^A-Za-z0-9._-]+", "_", text).strip("_") or "item"


def link(source: Path, target: Path, mode: str) -> None:
    target.parent.mkdir(parents=True, exist_ok=True)
    if target.exists() or target.is_symlink():
        raise BuildError(f"duplicate output name {target}")
    if mode == "copy":
        shutil.copy2(source, target)
    else:
        target.symlink_to(source.resolve())


def image_files(folder: Path) -> list[Path]:
    return sorted(
        path
        for path in folder.rglob("*")
        if path.is_file() and path.suffix.lower() in IMAGE_SUFFIXES
    )


def spread(items: list, limit: int) -> list:
    """Take an even spread through a sorted list, so a cap does not keep only the first styles."""
    if not limit or len(items) <= limit:
        return items
    return [items[int(index * len(items) / limit)] for index in range(limit)]


def product_image(images: Path, item_id: str) -> Path | None:
    for suffix in (".jpg", ".jpeg", ".png", ".webp"):
        path = images / f"{item_id}{suffix}"
        if path.is_file():
            return path
    return None


def build(
    second_hand: Path | None,
    second_hand_split: str,
    fashion_product: Path | None,
    contract_path: Path,
    out: Path,
    limit: int,
    mode: str,
    force: bool,
) -> dict:
    contract = load_contract(contract_path)
    mapping_sh = contract["sources"]["second_hand"]["mapping"]
    mapping_fp = contract["sources"]["fashion_product"]["mapping"]
    if out.exists() and any(out.iterdir()):
        if not force:
            raise BuildError(f"{out} is not empty; rerun with --force")
        shutil.rmtree(out)
    out.mkdir(parents=True, exist_ok=True)

    counts: Counter[str] = Counter()
    by_source: Counter[str] = Counter()
    skipped: Counter[str] = Counter()
    missing_files = 0

    if second_hand is not None:
        split_dir = second_hand / second_hand_split
        if not split_dir.is_dir():
            raise BuildError(f"{split_dir} does not exist")
        for folder in sorted(path for path in split_dir.iterdir() if path.is_dir()):
            target_class = mapping_sh.get(folder.name)
            if target_class is None:
                skipped[f"second_hand:{folder.name}"] += sum(
                    1 for _ in image_files(folder)
                )
                continue
            files = image_files(folder)
            for path in spread(files, limit):
                name = f"sh_{slug(folder.name)}_{slug(path.stem)}{path.suffix.lower()}"
                link(path, out / target_class / name, mode)
                counts[target_class] += 1
                by_source["second_hand"] += 1

    if fashion_product is not None:
        styles = fashion_product / "styles.csv"
        images = fashion_product / "images"
        if not styles.is_file():
            raise BuildError(f"{styles} does not exist")
        groups: dict[str, list[str]] = {}
        seen_ids: set[str] = set()
        with styles.open(encoding="utf-8-sig", newline="") as handle:
            for row in csv.DictReader(handle):
                item_id = (row.get("id") or "").strip()
                article = (row.get("articleType") or "").strip()
                if not item_id or item_id in seen_ids:
                    continue
                seen_ids.add(item_id)
                target_class = mapping_fp.get(article)
                if target_class is None:
                    skipped[f"fashion_product:{article or 'blank'}"] += 1
                    continue
                groups.setdefault(article, []).append(item_id)
        for article in sorted(groups):
            target_class = mapping_fp[article]
            for item_id in spread(groups[article], limit):
                path = product_image(images, item_id)
                if path is None:
                    missing_files += 1
                    continue
                link(
                    path,
                    out / target_class / f"fp_{item_id}{path.suffix.lower()}",
                    mode,
                )
                counts[target_class] += 1
                by_source["fashion_product"] += 1

    if not counts:
        raise BuildError("no source images were linked")

    classes = sorted(contract["classes"])
    missing = [label for label in classes if counts[label] == 0]
    manifest = {
        "version": 1,
        "sources": {
            "second_hand": str(second_hand) if second_hand else None,
            "second_hand_split": second_hand_split,
            "fashion_product": str(fashion_product) if fashion_product else None,
        },
        "options": {"limit_per_source_folder": limit, "link": mode},
        "classes": classes,
        "counts": {label: counts[label] for label in classes},
        "by_source": dict(sorted(by_source.items())),
        "missing_classes": missing,
        "missing_fashion_product_files": missing_files,
        "skipped": dict(sorted(skipped.items())),
    }
    (out / "manifest.json").write_text(
        json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8"
    )
    return manifest


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--second-hand", type=Path, default=None)
    parser.add_argument("--second-hand-split", default="train")
    parser.add_argument("--fashion-product", type=Path, default=None)
    parser.add_argument("--contract", type=Path, default=DEFAULT_CONTRACT)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument(
        "--limit", type=int, default=0, help="images per original folder; 0 means all"
    )
    parser.add_argument("--link", choices=("symlink", "copy"), default="symlink")
    parser.add_argument("--force", action="store_true", help="replace the output tree")
    args = parser.parse_args(argv)

    if args.second_hand is None and args.fashion_product is None:
        parser.error("give --second-hand, --fashion-product, or both")
    if args.limit < 0:
        parser.error("--limit must be zero or greater")

    try:
        manifest = build(
            args.second_hand,
            args.second_hand_split,
            args.fashion_product,
            args.contract,
            args.out,
            args.limit,
            args.link,
            args.force,
        )
    except (BuildError, OSError) as exc:
        print(f"build_flatlay_sources: {exc}", file=sys.stderr)
        return 1

    for label in manifest["classes"]:
        print(f"  {label:18s} {manifest['counts'][label]:5d}")
    if manifest["missing_classes"]:
        print(f"missing classes: {', '.join(manifest['missing_classes'])}")
    print(f"written: {args.out / 'manifest.json'}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
