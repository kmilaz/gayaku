#!/usr/bin/env python3
"""Extract the Fashion Product photographs the scanner contract needs.

The Kaggle archive ships one 23 GB zip holding `styles.csv` and one JPEG per
style. `prepare_scanner_v2.py` wants a flat `styles.csv` plus `images/<id>.jpg`,
and it needs the mapped `articleType` values, not the whole catalogue: cosmetics,
jewellery and ethnic wear are outside the 15-class contract.

Selection is a hash of the style id rather than the first N rows, so a smaller
`--cap` yields a different-looking subset of the same population instead of the
alphabetically first ids, and two runs pick the same photographs.

    python ml_workspace/scripts/extract_fashion_product.py --dry-run
    python ml_workspace/scripts/extract_fashion_product.py --cap 1500
"""

from __future__ import annotations

import argparse
import csv
import hashlib
import io
import json
import sys
import zipfile
from collections import Counter
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
DEFAULT_ZIP = REPO_ROOT / "ml_workspace" / "data" / "download" / "fashion-product.zip"
DEFAULT_CONTRACT = REPO_ROOT / "ml_workspace" / "scanner_v2" / "labels.json"
DEFAULT_OUT = REPO_ROOT / "ml_workspace" / "data" / "fashion_product"
STYLE_COLUMNS = ("id", "articleType")


class ExtractError(Exception):
    """Anything that makes the extracted tree untrustworthy."""


def load_mapping(contract_path: Path) -> dict[str, str]:
    try:
        contract = json.loads(contract_path.read_text(encoding="utf-8"))
    except FileNotFoundError as exc:
        raise ExtractError(f"{contract_path} does not exist") from exc
    except json.JSONDecodeError as exc:
        raise ExtractError(f"{contract_path} is not valid JSON: {exc}") from exc
    try:
        return dict(contract["sources"]["fashion_product"]["mapping"])
    except KeyError as exc:
        raise ExtractError(f"{contract_path} has no fashion_product mapping") from exc


def read_styles(archive: zipfile.ZipFile) -> tuple[str, dict, list[dict]]:
    """The styles member, its image prefix, and its rows."""
    members = [name for name in archive.namelist() if name.endswith("styles.csv")]
    if not members:
        raise ExtractError("the archive holds no styles.csv")
    member = sorted(members, key=len)[0]
    text = archive.read(member).decode("utf-8-sig", errors="replace")
    reader = csv.DictReader(io.StringIO(text))
    rows = list(reader)
    fieldnames = reader.fieldnames or []
    if not rows or not all(column in fieldnames for column in STYLE_COLUMNS):
        raise ExtractError(f"{member} must contain {', '.join(STYLE_COLUMNS)} columns")
    prefix = member[: -len("styles.csv")]
    if not any(name.startswith(prefix + "images/") for name in archive.namelist()):
        raise ExtractError(f"the archive holds no {prefix}images/ folder")
    return member, prefix + "images/", rows


def priority(style_id: str) -> str:
    """Stable pseudo-random order, so a cap picks a spread of ids, not the first."""
    return hashlib.sha256(style_id.encode("utf-8")).hexdigest()


def select(
    rows: list[dict], mapping: dict[str, str], cap: int
) -> tuple[list[dict], dict[str, int]]:
    """Rows whose articleType is mapped, at most [cap] per contract class."""
    available: Counter = Counter()
    chosen: dict[str, list[dict]] = {}
    for row in rows:
        article = (row.get("articleType") or "").strip()
        target = mapping.get(article)
        if target is None or not (row.get("id") or "").strip():
            continue
        available[target] += 1
        chosen.setdefault(target, []).append(row)

    picked: list[dict] = []
    for target in sorted(chosen):
        group = sorted(chosen[target], key=lambda row: priority(row["id"].strip()))
        picked.extend(group[:cap] if cap > 0 else group)
    picked.sort(key=lambda row: row["id"].strip())
    return picked, dict(available)


def extract(
    archive: zipfile.ZipFile, prefix: str, rows: list[dict], out: Path
) -> Counter:
    images = out / "images"
    images.mkdir(parents=True, exist_ok=True)
    written = Counter()
    missing = Counter()
    for row in rows:
        style_id = row["id"].strip()
        member = f"{prefix}{style_id}.jpg"
        try:
            data = archive.read(member)
        except KeyError:
            missing[row["articleType"].strip()] += 1
            continue
        (images / f"{style_id}.jpg").write_bytes(data)
        written[row["articleType"].strip()] += 1
    for article, count in missing.items():
        print(
            f"extract_fashion_product: {count} {article} styles have no image",
            file=sys.stderr,
        )
    return written


def write_styles(rows: list[dict], fieldnames: list[str], out: Path) -> None:
    out.mkdir(parents=True, exist_ok=True)
    keep = [column for column in STYLE_COLUMNS] + [
        column for column in fieldnames if column not in STYLE_COLUMNS
    ]
    with (out / "styles.csv").open("w", encoding="utf-8", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=keep, extrasaction="ignore")
        writer.writeheader()
        writer.writerows(rows)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--zip", type=Path, default=DEFAULT_ZIP)
    parser.add_argument("--contract", type=Path, default=DEFAULT_CONTRACT)
    parser.add_argument("--out", type=Path, default=DEFAULT_OUT)
    parser.add_argument(
        "--cap",
        type=int,
        default=1500,
        help="most rows per contract class (0 = no cap)",
    )
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args(argv)

    try:
        mapping = load_mapping(args.contract)
        with zipfile.ZipFile(args.zip) as archive:
            member, prefix, rows = read_styles(archive)
            picked, available = select(rows, mapping, args.cap)
            print(f"extract_fashion_product: {member} holds {len(rows)} styles")
            for target in sorted(available):
                count = sum(
                    1 for row in picked if mapping[row["articleType"].strip()] == target
                )
                print(f"  {target:16s} {count:5d} of {available[target]:5d}")
            if args.dry_run:
                return 0
            written = extract(archive, prefix, picked, args.out)
        write_styles(picked, list(rows[0]), args.out)
    except (ExtractError, FileNotFoundError, zipfile.BadZipFile) as exc:
        print(f"extract_fashion_product: {exc}", file=sys.stderr)
        return 1

    print(
        f"extract_fashion_product: wrote {sum(written.values())} images to {args.out}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
