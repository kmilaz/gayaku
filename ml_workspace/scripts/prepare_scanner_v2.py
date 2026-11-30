#!/usr/bin/env python3
"""Build the 15-class scanner v2 ImageFolder and its audit manifests.

The existing deduplicated merge supplies real flat-lay photographs. Second-hand
adds cutout garment examples, Fashion Product adds high-resolution accessories,
and the existing Fashionpedia crop tree supplements Mantel and Topi for training
only. See ml_workspace/scanner_v2/README.md for input layouts and commands.
"""

from __future__ import annotations

import argparse
import csv
import hashlib
import json
import sys
from collections import Counter
from pathlib import Path

import merge_datasets as merge

REPO_ROOT = Path(__file__).resolve().parents[2]
DEFAULT_CONTRACT = REPO_ROOT / "ml_workspace" / "scanner_v2" / "labels.json"
DEFAULT_EXISTING = REPO_ROOT / "ml_workspace" / "data" / "merged" / "manifest.csv"
DEFAULT_SECOND_HAND = REPO_ROOT / "ml_workspace" / "data" / "second_hand"
DEFAULT_FASHION_PRODUCT = REPO_ROOT / "ml_workspace" / "data" / "fashion_product"
DEFAULT_FASHIONPEDIA = REPO_ROOT / "ml_workspace" / "data" / "crops"
DEFAULT_OUT = REPO_ROOT / "ml_workspace" / "data" / "scanner_v2"
DEFAULT_SUMMARY = (
    REPO_ROOT / "ml_workspace" / "artifacts" / "scanner_v2" / "dataset.json"
)
DEFAULT_CLASSES = (
    REPO_ROOT / "ml_workspace" / "artifacts" / "scanner_v2" / "classes.json"
)

SOURCE_PRIORITY = {
    "existing_cc0": 0,
    "existing_clothes": 1,
    "second_hand": 2,
    "fashion_product": 3,
    "fashionpedia": 4,
}
SPLIT_PRIORITY = {"train": 0, "val": 1, "test": 2}
MANIFEST_COLUMNS = (
    "source",
    "source_item_id",
    "source_folder",
    "source_path",
    "class_before",
    "class_after",
    "sha256",
    "phash",
    "kept",
    "reason",
    "split",
    "link",
)


class PrepareError(Exception):
    """A condition that makes the scanner v2 tree untrustworthy."""


def load_contract(path: Path) -> dict:
    try:
        contract = json.loads(path.read_text(encoding="utf-8"))
    except FileNotFoundError as exc:
        raise PrepareError(f"{path} does not exist") from exc
    except json.JSONDecodeError as exc:
        raise PrepareError(f"{path} is not valid JSON: {exc}") from exc

    classes = contract.get("classes")
    if not isinstance(classes, dict) or len(classes) != 15:
        raise PrepareError(f"{path}: expected exactly 15 classes")
    for label, entry in classes.items():
        if entry.get("category") not in {
            "Tops",
            "Bottoms",
            "Outerwear",
            "Shoes",
            "Accessories",
        }:
            raise PrepareError(f"{path}: {label} has an invalid Category")
        if not entry.get("name"):
            raise PrepareError(f"{path}: {label} has no display name")
    for source, entry in contract.get("sources", {}).items():
        mapping = entry.get("mapping")
        if not isinstance(mapping, dict) or not mapping:
            raise PrepareError(f"{path}: source {source} has no label mapping")
        unknown = sorted(set(mapping.values()) - set(classes))
        if unknown:
            raise PrepareError(
                f"{path}: source {source} maps to unknown classes: {unknown}"
            )
    return contract


def mapping_for(contract: dict, source: str) -> dict[str, str]:
    return contract["sources"][source]["mapping"]


def limited(paths: list[Path], limit: int) -> list[Path]:
    return paths[:limit] if limit else paths


def read_csv_rows(path: Path) -> list[dict[str, str]]:
    with path.open(encoding="utf-8", newline="") as handle:
        return list(csv.DictReader(handle))


def scan_existing(manifest: Path, contract: dict, limit: int) -> list[merge.Photo]:
    mapping = mapping_for(contract, "existing")
    try:
        rows = read_csv_rows(manifest)
    except FileNotFoundError as exc:
        raise PrepareError(
            f"{manifest} does not exist; run merge_datasets.py first"
        ) from exc
    photos: list[merge.Photo] = []
    counts: Counter = Counter()
    for row in sorted(
        rows,
        key=lambda item: (item["class_after"], item["source"], item["source_path"]),
    ):
        if row["kept"] != "1" or row["class_after"] not in mapping:
            continue
        cls = mapping[row["class_after"]]
        if limit and counts[cls] >= limit:
            continue
        path = Path(row["link"] or row["source_path"])
        if not path.is_file():
            raise PrepareError(f"existing photograph does not exist: {path}")
        source = f"existing_{row['source']}"
        photos.append(
            merge.make_photo(source, row["class_after"], path, cls, row["split"])
        )
        counts[cls] += 1
    if not photos:
        raise PrepareError(f"{manifest} has no kept photographs for scanner v2")
    return photos


def split_of(
    seed: int, source: str, item_id: str, val_frac: float, test_frac: float
) -> str:
    digest = hashlib.sha256(f"{seed}:{source}:{item_id}".encode("utf-8")).hexdigest()
    bucket = int(digest[:8], 16) / 0xFFFFFFFF
    train_share = 1.0 - val_frac - test_frac
    if bucket < train_share:
        return "train"
    if bucket < train_share + val_frac:
        return "val"
    return "test"


def scan_second_hand(
    root: Path, contract: dict, seed: int, val_frac: float, limit: int
) -> list[merge.Photo]:
    mapping = mapping_for(contract, "second_hand")
    if not root.is_dir():
        raise PrepareError(f"{root} does not exist; run export_second_hand.py first")
    photos: list[merge.Photo] = []
    for source_split in ("train", "test"):
        for folder, cls in sorted(mapping.items()):
            directory = root / source_split / folder
            if not directory.is_dir():
                continue
            for path in limited(merge.image_files(directory), limit):
                split = (
                    "test"
                    if source_split == "test"
                    else split_of(seed, "second_hand", path.stem, val_frac, 0.0)
                )
                photos.append(merge.make_photo("second_hand", folder, path, cls, split))
    if not photos:
        raise PrepareError(f"{root} has no photographs for the second-hand mapping")
    return photos


def scan_fashion_product(
    root: Path,
    contract: dict,
    seed: int,
    val_frac: float,
    test_frac: float,
    limit: int,
) -> list[merge.Photo]:
    mapping = mapping_for(contract, "fashion_product")
    styles = root / "styles.csv"
    try:
        rows = read_csv_rows(styles)
    except FileNotFoundError as exc:
        raise PrepareError(
            f"{styles} does not exist; prepare Fashion Product Images first"
        ) from exc
    if not rows or "id" not in rows[0] or "articleType" not in rows[0]:
        raise PrepareError(f"{styles} must contain id and articleType columns")

    photos: list[merge.Photo] = []
    counts: Counter = Counter()
    for row in sorted(rows, key=lambda item: item["id"]):
        folder = row["articleType"]
        if folder not in mapping:
            continue
        cls = mapping[folder]
        if limit and counts[cls] >= limit:
            continue
        path = root / "images" / f"{row['id']}.jpg"
        if not path.is_file():
            raise PrepareError(f"Fashion Product image does not exist: {path}")
        split = split_of(seed, "fashion_product", row["id"], val_frac, test_frac)
        photos.append(merge.make_photo("fashion_product", folder, path, cls, split))
        counts[cls] += 1
    if not photos:
        raise PrepareError(
            f"{styles} has no photographs for the Fashion Product mapping"
        )
    return photos


def scan_fashionpedia(root: Path, contract: dict, limit: int) -> list[merge.Photo]:
    mapping = mapping_for(contract, "fashionpedia")
    photos: list[merge.Photo] = []
    for folder, cls in sorted(mapping.items()):
        directory = root / "train" / folder
        if not directory.is_dir():
            raise PrepareError(
                f"{directory} does not exist; prepare the Fashionpedia crops first"
            )
        for path in limited(merge.image_files(directory), limit):
            photos.append(merge.make_photo("fashionpedia", folder, path, cls, "train"))
    return photos


def resolve_groups(groups: list[merge.Group]) -> None:
    """Drop label conflicts and keep one deterministic survivor per photograph."""
    for group in groups:
        if len(group.members) == 1:
            continue
        if len(group.classes) > 1:
            for member in group.members:
                member.kept = False
                member.reason = "dropped_label_conflict"
            continue

        def survivor_key(photo: merge.Photo) -> tuple:
            return (
                -SPLIT_PRIORITY[str(photo.split)],
                SOURCE_PRIORITY[photo.source],
                -photo.path.stat().st_size,
                str(photo.path),
            )

        survivor = sorted(group.members, key=survivor_key)[0]
        survivor.reason = "kept_duplicate"
        for member in group.members:
            if member is survivor:
                continue
            member.kept = False
            member.reason = (
                "dropped_exact_duplicate"
                if member.sha256 == survivor.sha256
                else "dropped_similar_duplicate"
            )


def write_manifest(out: Path, photos: list[merge.Photo]) -> Path:
    path = out / "manifest.csv"
    with path.open("w", encoding="utf-8", newline="") as handle:
        writer = csv.writer(handle)
        writer.writerow(MANIFEST_COLUMNS)
        for photo in photos:
            writer.writerow(
                [
                    photo.source,
                    photo.basename,
                    photo.source_folder,
                    str(photo.path),
                    photo.class_before,
                    photo.class_after,
                    photo.sha256,
                    f"{photo.phash:016x}",
                    "1" if photo.kept else "0",
                    photo.reason,
                    photo.split if photo.kept else "",
                    str(photo.link) if photo.kept and photo.link else "",
                ]
            )
    return path


def write_classes(path: Path, contract: dict, counts: dict) -> None:
    classes = sorted(contract["classes"])
    path.parent.mkdir(parents=True, exist_ok=True)
    document = {
        "version": 1,
        "dataset": contract["dataset"],
        "labels": classes,
        "classes": {label: contract["classes"][label] for label in classes},
        "counts": {label: counts[label]["unique"] for label in classes},
    }
    path.write_text(
        json.dumps(document, indent=2, ensure_ascii=False) + "\n", encoding="utf-8"
    )


def write_summary(
    path: Path,
    contract: dict,
    photos: list[merge.Photo],
    groups: list[merge.Group],
    options: dict,
    assertions: dict,
    collisions: list[dict],
) -> dict:
    classes = sorted(contract["classes"])
    document = {
        "version": 1,
        "dataset": contract["dataset"],
        "mapping": contract["sources"],
        "options": options,
        "totals": {
            "scanned": len(photos),
            "kept": sum(1 for photo in photos if photo.kept),
            "groups": len(groups),
            "by_reason": dict(
                sorted(Counter(photo.reason for photo in photos).items())
            ),
            "by_source_scanned": dict(
                sorted(Counter(photo.source for photo in photos).items())
            ),
            "by_source_kept": dict(
                sorted(Counter(photo.source for photo in photos if photo.kept).items())
            ),
        },
        "per_class": merge.per_class_summary(photos, classes),
        "assertions": assertions,
        "phash_collisions": collisions,
    }
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(
        json.dumps(document, indent=2, ensure_ascii=False) + "\n", encoding="utf-8"
    )
    return document


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--contract", type=Path, default=DEFAULT_CONTRACT)
    parser.add_argument("--existing-manifest", type=Path, default=DEFAULT_EXISTING)
    parser.add_argument("--second-hand-dir", type=Path, default=DEFAULT_SECOND_HAND)
    parser.add_argument(
        "--fashion-product-dir", type=Path, default=DEFAULT_FASHION_PRODUCT
    )
    parser.add_argument("--fashionpedia-crops", type=Path, default=DEFAULT_FASHIONPEDIA)
    parser.add_argument("--out", type=Path, default=DEFAULT_OUT)
    parser.add_argument("--summary", type=Path, default=DEFAULT_SUMMARY)
    parser.add_argument("--classes-out", type=Path, default=DEFAULT_CLASSES)
    parser.add_argument("--seed", type=int, default=20261130)
    parser.add_argument("--val-frac", type=float, default=0.1)
    parser.add_argument("--test-frac", type=float, default=0.1)
    parser.add_argument("--limit-per-source-class", type=int, default=0)
    parser.add_argument(
        "--link", choices=("auto", "symlink", "hardlink", "copy"), default="auto"
    )
    parser.add_argument("--force", action="store_true", help="replace the output tree")
    args = parser.parse_args(argv)

    try:
        if (
            args.val_frac <= 0
            or args.test_frac < 0
            or args.val_frac + args.test_frac >= 1
        ):
            raise PrepareError(
                "--val-frac must be > 0, --test-frac >= 0, and their sum < 1"
            )
        smoke = args.limit_per_source_class > 0
        if smoke and args.summary == DEFAULT_SUMMARY:
            args.summary = args.out / "dataset.json"
            args.classes_out = args.out / "classes.json"

        contract = load_contract(args.contract)
        photos = []
        photos.extend(
            scan_existing(args.existing_manifest, contract, args.limit_per_source_class)
        )
        photos.extend(
            scan_second_hand(
                args.second_hand_dir,
                contract,
                args.seed,
                args.val_frac,
                args.limit_per_source_class,
            )
        )
        photos.extend(
            scan_fashion_product(
                args.fashion_product_dir,
                contract,
                args.seed,
                args.val_frac,
                args.test_frac,
                args.limit_per_source_class,
            )
        )
        photos.extend(
            scan_fashionpedia(
                args.fashionpedia_crops, contract, args.limit_per_source_class
            )
        )

        groups = merge.group_photographs(photos)
        resolve_groups(groups)
        assertions, collisions = merge.assert_splits(photos, groups, smoke)
        used = merge.build_tree(args.out, photos, args.link, args.force)
        manifest = write_manifest(args.out, photos)
        conflicts = merge.write_conflicts(args.out, groups)
        options = {
            "seed": args.seed,
            "val_frac": args.val_frac,
            "test_frac": args.test_frac,
            "limit_per_source_class": args.limit_per_source_class,
            "link_mode_requested": args.link,
            "link_mode_used": dict(sorted(used.items())),
            "fashionpedia_split": "train_only",
        }
        summary = write_summary(
            args.summary, contract, photos, groups, options, assertions, collisions
        )
        write_classes(args.classes_out, contract, summary["per_class"])

        print(
            f"prepare_scanner_v2: {summary['totals']['scanned']} scanned, "
            f"{summary['totals']['kept']} unique photographs over 15 classes"
        )
        print(f"manifest: {manifest}")
        print(f"conflicts: {conflicts}")
        print(f"summary: {args.summary}")
        print(f"classes: {args.classes_out}")
        for cls in sorted(contract["classes"]):
            row = summary["per_class"][cls]
            print(
                f"  {cls:18s} {row['unique']:5d}  train {row['train']:5d}  "
                f"val {row['val']:4d}  test {row['test']:4d}  {row['by_source']}"
            )
        return 0
    except (PrepareError, merge.MergeError) as exc:
        print(f"prepare_scanner_v2: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
