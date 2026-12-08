from __future__ import annotations

import json
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPO_ROOT / "ml_workspace" / "scripts"))

import extract_negative_photos as negatives  # noqa: E402

ROWS = [
    ("20001", "Perfume and Body Mist"),
    ("20002", "Lipstick"),
    ("20003", "Basketballs"),
    ("20004", "Belts"),
    ("20005", "Ties"),
    ("20006", "Watches"),
]


def build_archive(root: Path, rows: list[tuple[str, str]] = ROWS) -> Path:
    archive_path = root / "fashion-product.zip"
    body = "id,articleType\n" + "".join(f"{style},{article}\n" for style, article in rows)
    contract = {
        "rejects": {
            "Bukan_Pakaian": {"name": "Bukan Pakaian", "message": "Bukan pakaian."},
            "Belum_Didukung": {"name": "Belum Didukung", "message": "Belum didukung."},
        },
        "sources": {
            "fashion_product": {
                "negatives": {
                    "Perfume and Body Mist": "Bukan_Pakaian",
                    "Lipstick": "Bukan_Pakaian",
                    "Basketballs": "Bukan_Pakaian",
                    "Belts": "Belum_Didukung",
                    "Ties": "Belum_Didukung",
                }
            }
        },
    }
    contract_path = root / "labels.json"
    contract_path.write_text(json.dumps(contract), encoding="utf-8")
    with zipfile.ZipFile(archive_path, "w") as archive:
        archive.writestr("fashion-dataset/styles.csv", body)
        for style, _ in rows:
            archive.writestr(f"fashion-dataset/images/{style}.jpg", b"jpeg-" + style.encode())
    return archive_path


class ExtractNegativePhotosTests(unittest.TestCase):
    def test_select_caps_per_class_and_ignores_mapped_garments(self) -> None:
        rows = [
            {"id": "1", "articleType": "Perfume and Body Mist"},
            {"id": "2", "articleType": "Lipstick"},
            {"id": "3", "articleType": "Basketballs"},
            {"id": "4", "articleType": "Belts"},
            {"id": "5", "articleType": "Watches"},
        ]
        mapping = {
            "Perfume and Body Mist": "Bukan_Pakaian",
            "Lipstick": "Bukan_Pakaian",
            "Basketballs": "Bukan_Pakaian",
            "Belts": "Belum_Didukung",
        }
        picked = negatives.select(rows, mapping, cap=2)
        self.assertEqual(3, len(picked))
        self.assertEqual(
            {"Bukan_Pakaian", "Belum_Didukung"},
            {mapping[row["articleType"]] for row in picked},
        )
        # Watches is a garment class and must never appear among the negatives.
        self.assertNotIn("Watches", {row["articleType"] for row in picked})

    def test_an_undeclared_reject_class_is_refused(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            contract_path = root / "labels.json"
            contract_path.write_text(
                json.dumps(
                    {
                        "rejects": {"Bukan_Pakaian": {}},
                        "sources": {
                            "fashion_product": {"negatives": {"Ties": "Belum_Didukung"}}
                        },
                    }
                ),
                encoding="utf-8",
            )
            with self.assertRaises(negatives.ExtractError):
                negatives.load_negatives(contract_path)

    def test_writes_class_folders_and_copies_screenshots(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            archive_path = build_archive(root)
            screenshots = root / "screenshots"
            screenshots.mkdir()
            (screenshots / "home.png").write_bytes(b"png")
            out = root / "negatives"

            code = negatives.main(
                [
                    "--zip",
                    str(archive_path),
                    "--contract",
                    str(root / "labels.json"),
                    "--out",
                    str(out),
                    "--screenshots",
                    str(screenshots),
                    "--cap",
                    "0",
                ]
            )
            self.assertEqual(0, code)

            written = sorted(path.name for path in (out / "Bukan_Pakaian").iterdir())
            self.assertIn("p_20001.jpg", written)
            self.assertIn("s_home.png", written)
            self.assertEqual(
                ["p_20004.jpg", "p_20005.jpg"],
                sorted(path.name for path in (out / "Belum_Didukung").iterdir()),
            )
            # A garment articleType never lands in the negative tree.
            self.assertFalse((out / "Bukan_Pakaian" / "p_20006.jpg").exists())


if __name__ == "__main__":
    unittest.main()
