#!/usr/bin/env python3
"""Export mapped second-hand records as an ImageFolder for scanner v2.

The export keeps PNG alpha from the BiRefNet cutouts. Run with an interpreter that
has `datasets` and Pillow installed. The download is about 2.84 GB.

    ml_workspace/yolo/.venv-convert312/Scripts/python.exe \
        ml_workspace/scripts/export_second_hand.py
"""

from __future__ import annotations

import argparse
import json
import shutil
import sys
from collections import Counter
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
DEFAULT_CONTRACT = REPO_ROOT / "ml_workspace" / "scanner_v2" / "labels.json"
DEFAULT_OUT = REPO_ROOT / "ml_workspace" / "data" / "second_hand"
DATASET = "fnauman/fashion-second-hand-front-only-rgb"


class ExportError(Exception):
    """A condition that would make the export incomplete or misleading."""


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--contract", type=Path, default=DEFAULT_CONTRACT)
    parser.add_argument("--out", type=Path, default=DEFAULT_OUT)
    parser.add_argument("--cache-dir", type=Path, default=None)
    parser.add_argument(
        "--limit", type=int, default=0, help="records per source split; 0 means all"
    )
    parser.add_argument(
        "--limit-per-label",
        type=int,
        default=0,
        help="mapped records per source label; 0 means all",
    )
    parser.add_argument(
        "--force", action="store_true", help="replace the output directory"
    )
    args = parser.parse_args(argv)
    if args.limit < 0 or args.limit_per_label < 0:
        parser.error("--limit and --limit-per-label must be zero or greater")

    try:
        contract = json.loads(args.contract.read_text(encoding="utf-8"))
        mapping = contract["sources"]["second_hand"]["mapping"]
        if args.force and args.out.exists():
            shutil.rmtree(args.out)
        if args.out.exists() and any(args.out.iterdir()):
            raise ExportError(f"{args.out} is not empty; rerun with --force")

        try:
            from datasets import load_dataset
        except ImportError as exc:
            raise ExportError(
                "`datasets` is not installed in this interpreter"
            ) from exc

        kwargs = {} if args.cache_dir is None else {"cache_dir": str(args.cache_dir)}
        dataset = load_dataset(DATASET, **kwargs)
        counts: dict[str, Counter] = {}
        discarded: Counter = Counter()
        for split in ("train", "test"):
            rows = dataset[split]
            if args.limit:
                rows = rows.select(range(min(args.limit, len(rows))))
            counts[split] = Counter()
            for index, row in enumerate(rows):
                label = row["type"]
                if label not in mapping:
                    discarded[label] += 1
                    continue
                if (
                    args.limit_per_label
                    and counts[split][label] >= args.limit_per_label
                ):
                    continue
                target = args.out / split / label / f"{split}_{index:06d}.png"
                target.parent.mkdir(parents=True, exist_ok=True)
                row["image"].save(target, "PNG")
                counts[split][label] += 1

        manifest = {
            "version": 1,
            "source": DATASET,
            "licence": "CC BY 4.0",
            "note": "Front images with publisher-applied BiRefNet background removal.",
            "options": {
                "limit_per_split": args.limit,
                "limit_per_label": args.limit_per_label,
            },
            "counts": {
                split: dict(sorted(counter.items()))
                for split, counter in counts.items()
            },
            "discarded": dict(discarded.most_common()),
            "item_id": "source split and row index in the filename",
        }
        args.out.mkdir(parents=True, exist_ok=True)
        (args.out / "manifest.json").write_text(
            json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8"
        )
        for split, counter in counts.items():
            print(f"{split}: {sum(counter.values())} mapped records")
        print(f"written: {args.out / 'manifest.json'}")
        return 0
    except (ExportError, FileNotFoundError, json.JSONDecodeError) as exc:
        print(f"export_second_hand: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
