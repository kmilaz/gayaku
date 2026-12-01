from __future__ import annotations

import csv
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPO_ROOT / "ml_workspace" / "scripts"))

import extract_fashion_product as extract  # noqa: E402

HEADER = "id,gender,articleType\n"
ROWS = [
    ("10001", "Men", "Watches"),
    ("10002", "Men", "Watches"),
    ("10003", "Women", "Sunglasses"),
    ("10004", "Women", "Handbags"),
    ("10005", "Men", "Ties"),
    ("10006", "Men", "Caps"),
    ("10007", "Women", "Sandals"),
]


def build_archive(path: Path, rows: list[tuple[str, str, str]] = ROWS) -> None:
    body = HEADER + "".join(",".join(row) + "\n" for row in rows)
    mapping = {
        "Watches": "Jam_Tangan",
        "Sunglasses": "Kacamata",
        "Handbags": "Tas",
        "Caps": "Topi",
        "Sandals": "Alas_Kaki",
    }
    contract = {"sources": {"fashion_product": {"mapping": mapping}}}
    with zipfile.ZipFile(path, "w") as archive:
        archive.writestr("fashion-dataset/styles.csv", body)
        for row in rows:
            archive.writestr(
                f"fashion-dataset/images/{row[0]}.jpg", b"jpeg-" + row[0].encode()
            )
    path.with_suffix(".json").write_text(
        __import__("json").dumps(contract), encoding="utf-8"
    )


class ExtractFashionProductTests(unittest.TestCase):
    def test_cap_keeps_a_spread_and_drops_unmapped_types(self) -> None:
        rows = [{"id": f"1{i:03d}", "articleType": "Watches"} for i in range(6)]
        rows.append({"id": "20000", "articleType": "Ties"})
        picked, available = extract.select(rows, {"Watches": "Jam_Tangan"}, cap=2)
        self.assertEqual({"Jam_Tangan": 6}, available)
        self.assertEqual(2, len(picked))
        self.assertTrue(all(row["articleType"] == "Watches" for row in picked))

        # The narrow cap must not always keep the two lowest ids: the hash decides.
        narrow = {row["id"] for row in picked}
        widest, _ = extract.select(rows, {"Watches": "Jam_Tangan"}, cap=0)
        self.assertEqual(6, len(widest))
        self.assertNotEqual({"1000", "1001"}, narrow)

    def test_writes_only_selected_styles_and_images(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            archive_path = root / "fashion-product.zip"
            build_archive(archive_path)
            out = root / "fashion_product"

            code = extract.main(
                [
                    "--zip",
                    str(archive_path),
                    "--contract",
                    str(archive_path.with_suffix(".json")),
                    "--out",
                    str(out),
                    "--cap",
                    "1",
                ]
            )
            self.assertEqual(0, code)

            with (out / "styles.csv").open(encoding="utf-8", newline="") as handle:
                written = list(csv.DictReader(handle))
            # 5 mapped types at cap 1 each; Ties is outside the contract.
            self.assertEqual(5, len(written))
            self.assertNotIn("Ties", {row["articleType"] for row in written})
            self.assertEqual("id", list(written[0])[0])

            images = sorted(path.name for path in (out / "images").iterdir())
            self.assertEqual([f"{row['id']}.jpg" for row in written], images)
            self.assertTrue(
                (out / "images" / images[0]).read_bytes().startswith(b"jpeg-")
            )

    def test_missing_image_is_reported_not_written(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            archive_path = root / "fashion-product.zip"
            build_archive(archive_path, rows=ROWS + [("99999", "Men", "Watches")])
            out = root / "fashion_product"
            code = extract.main(
                [
                    "--zip",
                    str(archive_path),
                    "--contract",
                    str(archive_path.with_suffix(".json")),
                    "--out",
                    str(out),
                    "--cap",
                    "0",
                ]
            )
            self.assertEqual(0, code)
            self.assertEqual(7, len(list((out / "images").iterdir())))


if __name__ == "__main__":
    unittest.main()
