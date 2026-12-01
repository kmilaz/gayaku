from __future__ import annotations

import json
import sys
import tempfile
import types
import unittest
from pathlib import Path

from PIL import Image

REPO_ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPO_ROOT / "ml_workspace" / "scripts"))

import export_second_hand as exporter  # noqa: E402


class FakeRows(list):
    def select(self, indices):
        return FakeRows(self[index] for index in indices)


def row(label: str, color: tuple[int, int, int]) -> dict:
    return {"type": label, "image": Image.new("RGBA", (8, 8), color)}


class ExportSecondHandTests(unittest.TestCase):
    def test_limit_per_label_keeps_every_mapped_label(self) -> None:
        dataset = {
            "train": FakeRows(
                [
                    row("T-shirt", (10, 20, 30)),
                    row("T-shirt", (20, 30, 40)),
                    row("Jeans", (30, 40, 50)),
                    row("Jeans", (40, 50, 60)),
                    row("Top", (50, 60, 70)),
                ]
            ),
            "test": FakeRows(
                [
                    row("T-shirt", (60, 70, 80)),
                    row("T-shirt", (70, 80, 90)),
                    row("Jeans", (80, 90, 100)),
                ]
            ),
        }
        fake = types.ModuleType("datasets")
        fake.load_dataset = lambda *_args, **_kwargs: dataset
        previous = sys.modules.get("datasets")
        sys.modules["datasets"] = fake
        try:
            with tempfile.TemporaryDirectory() as temporary:
                out = Path(temporary) / "out"
                code = exporter.main(
                    ["--out", str(out), "--limit-per-label", "1", "--force"]
                )
                self.assertEqual(0, code)
                self.assertEqual(
                    {"T-shirt": 1, "Jeans": 1},
                    json.loads((out / "manifest.json").read_text())["counts"]["train"],
                )
                self.assertEqual(2, len(list((out / "train").rglob("*.png"))))
                self.assertEqual(2, len(list((out / "test").rglob("*.png"))))
        finally:
            if previous is None:
                sys.modules.pop("datasets", None)
            else:
                sys.modules["datasets"] = previous
