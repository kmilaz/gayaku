#!/usr/bin/env python3
"""Extract the photographs that are not garments, for the reject classes.

The classifier answers with one of its classes no matter what it is shown: a
basketball came back `Topi` at 99.9% and a perfume bottle `Jam_Tangan` at 99.9%.
A softmax has to put its mass somewhere, and the model had never seen anything
that is not clothing. These photographs teach it to say so.

Two classes, because the answer differs for the user:

- `Bukan_Pakaian`: cosmetics, jewellery, sports gear, screenshots of the app
  itself — nothing a wardrobe can hold.
- `Belum_Didukung`: clothing the contract does not cover yet (belts, socks,
  ties, scarves, ethnic wear). Telling someone their belt is not clothing is
  false; it is clothing this app cannot store.

    python ml_workspace/scripts/extract_negative_photos.py --dry-run
    python ml_workspace/scripts/extract_negative_photos.py --cap 1200
"""

from __future__ import annotations

import argparse
import json
import shutil
import sys
import zipfile
from collections import Counter
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from extract_fashion_product import priority, read_styles  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parents[2]
DEFAULT_ZIP = REPO_ROOT / "ml_workspace" / "data" / "download" / "fashion-product.zip"
DEFAULT_CONTRACT = REPO_ROOT / "ml_workspace" / "scanner_v2" / "labels.json"
DEFAULT_OUT = REPO_ROOT / "ml_workspace" / "data" / "negatives"
DEFAULT_SCREENSHOTS = REPO_ROOT / "screenshots"
SCREENSHOT_SUFFIXES = {".png", ".jpg", ".jpeg", ".webp"}


class ExtractError(Exception):
    """Anything that makes the extracted tree untrustworthy."""


def load_negatives(contract_path: Path) -> tuple[dict[str, dict], dict[str, str]]:
    try:
        contract = json.loads(contract_path.read_text(encoding="utf-8"))
    except FileNotFoundError as exc:
        raise ExtractError(f"{contract_path} does not exist") from exc
    except json.JSONDecodeError as exc:
        raise ExtractError(f"{contract_path} is not valid JSON: {exc}") from exc
    try:
        rejects = dict(contract["rejects"])
        mapping = dict(contract["sources"]["fashion_product"]["negatives"])
    except KeyError as exc:
        raise ExtractError(f"{contract_path} has no rejects or negatives mapping") from exc
    unknown = sorted({target for target in mapping.values()} - set(rejects))
    if unknown:
        raise ExtractError(f"negatives map to undeclared reject classes: {unknown}")
    return rejects, mapping


def select(rows: list[dict], mapping: dict[str, str], cap: int) -> list[dict]:
    by_class: dict[str, list[dict]] = {}
    for row in rows:
        article = (row.get("articleType") or "").strip()
        target = mapping.get(article)
        if target is None or not (row.get("id") or "").strip():
            continue
        by_class.setdefault(target, []).append(row)
    picked: list[dict] = []
    for target in sorted(by_class):
        group = sorted(by_class[target], key=lambda row: priority(row["id"].strip()))
        picked.extend(group[:cap] if cap > 0 else group)
    picked.sort(key=lambda row: row["id"].strip())
    return picked


def extract(archive: zipfile.ZipFile, prefix: str, rows: list[dict], mapping, out: Path) -> Counter:
    written: Counter = Counter()
    for row in rows:
        style_id = row["id"].strip()
        target = mapping[row["articleType"].strip()]
        try:
            data = archive.read(f"{prefix}{style_id}.jpg")
        except KeyError:
            continue
        folder = out / target
        folder.mkdir(parents=True, exist_ok=True)
        (folder / f"p_{style_id}.jpg").write_bytes(data)
        written[target] += 1
    return written


def copy_screenshots(source: Path, target: str, out: Path, cap: int) -> int:
    if not source.is_dir():
        return 0
    files = sorted(
        (path for path in source.iterdir() if path.suffix.lower() in SCREENSHOT_SUFFIXES),
        key=lambda path: path.name,
    )
    folder = out / target
    folder.mkdir(parents=True, exist_ok=True)
    copied = 0
    for path in files[:cap] if cap > 0 else files:
        shutil.copy2(path, folder / f"s_{path.name}")
        copied += 1
    return copied


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--zip", type=Path, default=DEFAULT_ZIP)
    parser.add_argument("--contract", type=Path, default=DEFAULT_CONTRACT)
    parser.add_argument("--out", type=Path, default=DEFAULT_OUT)
    parser.add_argument("--cap", type=int, default=1200, help="most photographs per class")
    parser.add_argument("--screenshots", type=Path, default=DEFAULT_SCREENSHOTS)
    parser.add_argument("--screenshot-cap", type=int, default=60)
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args(argv)

    try:
        rejects, mapping = load_negatives(args.contract)
        with zipfile.ZipFile(args.zip) as archive:
            _, prefix, rows = read_styles(archive)
            picked = select(rows, mapping, args.cap)
            per_class = Counter(mapping[row["articleType"].strip()] for row in picked)
            for target in sorted(rejects):
                print(f"  {target:16s} {per_class.get(target, 0):5d} from the catalogue")
            if args.dry_run:
                return 0
            written = extract(archive, prefix, picked, mapping, args.out)
        screenshots = copy_screenshots(
            args.screenshots, "Bukan_Pakaian", args.out, args.screenshot_cap
        )
    except (ExtractError, FileNotFoundError, zipfile.BadZipFile) as exc:
        print(f"extract_negative_photos: {exc}", file=sys.stderr)
        return 1

    print(f"extract_negative_photos: wrote {sum(written.values())} catalogue photographs")
    print(f"extract_negative_photos: copied {screenshots} app screenshots")
    print(f"extract_negative_photos: tree at {args.out}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
