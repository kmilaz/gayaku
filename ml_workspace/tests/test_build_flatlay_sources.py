from __future__ import annotations

import csv
import sys
import tempfile
import unittest
from pathlib import Path

from PIL import Image

REPO_ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPO_ROOT / "ml_workspace" / "scripts"))

import build_flatlay_sources as sources  # noqa: E402


def write_image(path: Path, color: tuple[int, int, int]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    Image.new("RGB", (24, 24), color).save(path, "PNG")


class BuildFlatlaySourcesTests(unittest.TestCase):
    def test_spread_keeps_items_from_the_whole_folder(self) -> None:
        self.assertEqual([1, 3], sources.spread([1, 2, 3, 4], 2))
        self.assertEqual([1, 2], sources.spread([1, 2], 4))

    def test_combines_sources_with_per_folder_limits(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            second_hand = root / "second_hand"
            write_image(second_hand / "train" / "T-shirt" / "a.png", (10, 20, 30))
            write_image(second_hand / "train" / "T-shirt" / "b.png", (20, 30, 40))
            write_image(second_hand / "train" / "Tank Top" / "c.png", (30, 40, 50))
            write_image(second_hand / "train" / "Top" / "d.png", (40, 50, 60))

            product = root / "fashion_product"
            write_image(product / "images" / "1.jpg", (50, 60, 70))
            write_image(product / "images" / "2.jpg", (60, 70, 80))
            write_image(product / "images" / "3.jpg", (70, 80, 90))
            write_image(product / "images" / "4.jpg", (80, 90, 100))
            write_image(product / "images" / "5.jpg", (90, 100, 110))
            with (product / "styles.csv").open(
                "w", newline="", encoding="utf-8"
            ) as handle:
                writer = csv.writer(handle)
                writer.writerow(["id", "articleType"])
                writer.writerows(
                    [
                        ["1", "Handbags"],
                        ["2", "Watches"],
                        ["3", "Wallets"],
                        ["4", "Caps"],
                        ["5", "Handbags"],
                    ]
                )

            out = root / "out"
            manifest = sources.build(
                second_hand,
                "train",
                product,
                sources.DEFAULT_CONTRACT,
                out,
                1,
                "copy",
                False,
            )

            self.assertEqual(2, manifest["counts"]["Kaos"])
            self.assertEqual(1, manifest["counts"]["Tas"])
            self.assertEqual(1, manifest["counts"]["Jam_Tangan"])
            self.assertEqual(1, manifest["counts"]["Topi"])
            self.assertEqual(0, manifest["counts"]["Mantel"])
            self.assertIn("Mantel", manifest["missing_classes"])
            self.assertIn("second_hand:Top", manifest["skipped"])
            self.assertIn("fashion_product:Wallets", manifest["skipped"])
            self.assertTrue((out / "Kaos" / "sh_T-shirt_a.png").is_file())
            self.assertTrue((out / "Kaos" / "sh_Tank_Top_c.png").is_file())
            self.assertTrue((out / "Tas" / "fp_1.jpg").is_file())
            self.assertFalse((out / "Top").exists())

    def test_refuses_to_overwrite_without_force(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            second_hand = root / "second_hand"
            write_image(second_hand / "train" / "T-shirt" / "a.png", (10, 20, 30))
            out = root / "out"
            out.mkdir()
            (out / "sentinel").write_text("keep", encoding="utf-8")

            with self.assertRaises(sources.BuildError):
                sources.build(
                    second_hand,
                    "train",
                    None,
                    sources.DEFAULT_CONTRACT,
                    out,
                    0,
                    "copy",
                    False,
                )
            self.assertEqual("keep", (out / "sentinel").read_text(encoding="utf-8"))
