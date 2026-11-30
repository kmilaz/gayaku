from __future__ import annotations

import json
import sys
import tempfile
import unittest
from pathlib import Path

from PIL import Image

REPO_ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPO_ROOT / "ml_workspace" / "scripts"))

import fashion1k_eval as fashion  # noqa: E402
import prepare_scanner_v2 as prepare  # noqa: E402


class Fashion1KEvalTests(unittest.TestCase):
    def setUp(self) -> None:
        contract = prepare.load_contract(prepare.DEFAULT_CONTRACT)
        self.classes = sorted(contract["classes"])
        self.categories = [
            {"id": index + 1, "name": label, "supercategory": "WardrobeItem"}
            for index, label in enumerate(self.classes)
        ]

    def test_selection_is_deterministic_and_disjoint(self) -> None:
        first = fashion.select_indices(1000, 100, 20261130, 0.5)
        second = fashion.select_indices(1000, 100, 20261130, 0.5)
        self.assertEqual(first, second)
        self.assertEqual(100, len(first))
        self.assertEqual(50, sum(split == "val" for split in first.values()))
        self.assertEqual(50, sum(split == "test" for split in first.values()))

        with self.assertRaises(fashion.Fashion1KError):
            fashion.select_indices(10, 1, 20261130, 0.5)

    def test_export_writes_images_and_empty_coco(self) -> None:
        dataset = [
            {"image": Image.new("RGB", (20, 30), (index, 0, 0))} for index in range(8)
        ]
        with tempfile.TemporaryDirectory() as temporary:
            out = Path(temporary) / "source"
            out.mkdir()
            summary = fashion.export_selection(
                dataset, self.classes, out, count=4, seed=42, val_frac=0.5
            )
            self.assertEqual(
                {"selected": 4, "val": 2, "test": 2, "annotations": 0}, summary
            )
            document = json.loads(
                (out / "annotations.json").read_text(encoding="utf-8")
            )
            self.assertEqual([], document["annotations"])
            self.assertEqual(4, len(document["images"]))
            self.assertEqual(15, len(document["categories"]))
            for image in document["images"]:
                self.assertTrue((out / "images" / image["file_name"]).is_file())

    def test_build_validates_boxes_and_writes_class_agnostic_yolo(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            images_root = root / "images"
            for split in ("val", "test"):
                path = images_root / split / f"{split}.png"
                path.parent.mkdir(parents=True, exist_ok=True)
                Image.new("RGB", (100, 100)).save(path)

            document = {
                "images": [
                    {
                        "id": 1,
                        "file_name": "val/val.png",
                        "width": 100,
                        "height": 100,
                        "split": "val",
                    },
                    {
                        "id": 2,
                        "file_name": "test/test.png",
                        "width": 100,
                        "height": 100,
                        "split": "test",
                    },
                ],
                "annotations": [
                    {
                        "id": 1,
                        "image_id": 1,
                        "category_id": 1,
                        "bbox": [10, 20, 40, 50],
                    },
                    {
                        "id": 2,
                        "image_id": 1,
                        "category_id": 2,
                        "bbox": [50, 50, 20, 20],
                    },
                    {
                        "id": 3,
                        "image_id": 2,
                        "category_id": 3,
                        "bbox": [0, 0, 100, 100],
                    },
                ],
                "categories": self.categories,
            }
            annotations = root / "annotations.json"
            annotations.write_text(json.dumps(document), encoding="utf-8")
            out = root / "eval"
            summary = fashion.build_evaluation_set(
                annotations, images_root, out, self.classes, "copy", force=True
            )

            self.assertEqual(
                {"images": 2, "boxes": 3, "multi_item_images": 1}, summary["totals"]
            )
            lines = (
                (out / "labels" / "val" / "val.txt")
                .read_text(encoding="utf-8")
                .splitlines()
            )
            self.assertEqual(2, len(lines))
            self.assertEqual("0 0.30000000 0.45000000 0.40000000 0.50000000", lines[0])
            self.assertTrue(all(line.startswith("0 ") for line in lines))
            self.assertIn(
                "train: images/val", (out / "data.yaml").read_text(encoding="utf-8")
            )

    def test_build_rejects_unannotated_images(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            document = {
                "images": [
                    {
                        "id": 1,
                        "file_name": "val/val.png",
                        "width": 100,
                        "height": 100,
                        "split": "val",
                    }
                ],
                "annotations": [],
                "categories": self.categories,
            }
            annotations = root / "annotations.json"
            annotations.write_text(json.dumps(document), encoding="utf-8")
            with self.assertRaisesRegex(fashion.Fashion1KError, "no item boxes"):
                fashion.build_evaluation_set(
                    annotations,
                    root / "images",
                    root / "eval",
                    self.classes,
                    "copy",
                    force=True,
                )


if __name__ == "__main__":
    unittest.main()
