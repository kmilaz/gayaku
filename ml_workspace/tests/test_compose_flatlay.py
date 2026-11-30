from __future__ import annotations

import sys
import tempfile
import unittest
from pathlib import Path

from PIL import Image, ImageDraw

REPO_ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPO_ROOT / "ml_workspace" / "scripts"))

import compose_flatlay as compose  # noqa: E402


def write_alpha_cutout(path: Path) -> None:
    image = Image.new("RGBA", (100, 140), (0, 0, 0, 0))
    ImageDraw.Draw(image).ellipse((15, 10, 85, 130), fill=(180, 30, 60, 255))
    path.parent.mkdir(parents=True, exist_ok=True)
    image.save(path, "PNG")


class ComposeFlatlayTests(unittest.TestCase):
    def test_contract_mapping_groups_folders_and_skips_unmapped_ones(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            source = Path(temporary)
            for folder in ("T-shirt", "Jeans", "Top"):
                write_alpha_cutout(source / folder / "item.png")

            photos = compose.source_photos(
                source, compose.DEFAULT_CONTRACT, "second_hand"
            )

            self.assertEqual(["Celana_Panjang", "Kaos"], sorted(photos))
            self.assertEqual(1, len(photos["Kaos"]))
            self.assertEqual(1, len(photos["Celana_Panjang"]))
            self.assertNotIn("Top", photos)

    def test_source_limit_applies_to_each_folder_before_mapping(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            source = Path(temporary)
            for folder in ("T-shirt", "Tank Top"):
                for index in range(3):
                    write_alpha_cutout(source / folder / f"item_{index}.png")

            photos = compose.source_photos(
                source, compose.DEFAULT_CONTRACT, "second_hand", max_sources=1
            )

            self.assertEqual(2, len(photos["Kaos"]))
            self.assertEqual(
                {"T-shirt", "Tank Top"}, {path.parent.name for path in photos["Kaos"]}
            )

    def test_alpha_cutout_is_used_without_a_matte_model(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            source = root / "source.png"
            write_alpha_cutout(source)

            cut = compose.cut_out(
                source, None, root / "cache", "Kaos", require_alpha=True
            )

            self.assertIsNotNone(cut)
            assert cut is not None
            self.assertLess(cut.width, 100)
            self.assertLess(cut.height, 140)
            self.assertEqual(0, cut.getpixel((0, 0))[3])

    def test_opaque_photograph_is_refused_when_alpha_is_required(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            source = root / "opaque.jpg"
            Image.new("RGB", (100, 140), (230, 230, 230)).save(source)

            cut = compose.cut_out(
                source, None, root / "cache", "Kaos", require_alpha=True
            )

            self.assertIsNone(cut)
            self.assertFalse((root / "cache" / "Kaos").exists())
