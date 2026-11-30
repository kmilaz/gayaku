from __future__ import annotations

import sys
import unittest
from pathlib import Path

import numpy as np
from PIL import Image

REPO_ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPO_ROOT / "ml_workspace" / "scripts"))

import evaluate_detector as detect  # noqa: E402


def empty_output() -> np.ndarray:
    return np.zeros((1, 9, 8400), dtype=np.float32)


class DetectorEvaluationTests(unittest.TestCase):
    def test_letterbox_preserves_aspect_and_centres(self) -> None:
        prepared = detect.letterbox(Image.new("RGB", (800, 400), (255, 0, 0)))
        self.assertEqual([1, 3, 640, 640], list(prepared["input"].shape))
        self.assertEqual(
            (640, 320), (prepared["content_width"], prepared["content_height"])
        )
        self.assertEqual((0, 160), (prepared["content_left"], prepared["content_top"]))
        self.assertAlmostEqual(
            114 / 255, float(prepared["input"][0, 0, 0, 0]), places=5
        )
        self.assertAlmostEqual(1.0, float(prepared["input"][0, 0, 320, 320]), places=5)

    def test_decode_keeps_best_class_and_applies_same_class_nms(self) -> None:
        raw = empty_output()
        # Anchor 0: Tops at 0.90, box 0.1..0.5
        raw[0, 0, 0] = 0.30
        raw[0, 1, 0] = 0.30
        raw[0, 2, 0] = 0.20
        raw[0, 3, 0] = 0.20
        raw[0, 4, 0] = 0.90
        # Anchor 1: duplicate Tops at 0.80, nearly the same box
        raw[0, 0, 1] = 0.31
        raw[0, 1, 1] = 0.31
        raw[0, 2, 1] = 0.20
        raw[0, 3, 1] = 0.20
        raw[0, 4, 1] = 0.80
        # Anchor 2: a smaller Bottoms box, must survive different-class NMS
        raw[0, 0, 2] = 0.50
        raw[0, 1, 2] = 0.50
        raw[0, 2, 2] = 0.10
        raw[0, 3, 2] = 0.10
        raw[0, 5, 2] = 0.70
        boxes = detect.decode_output(raw, 0.25)
        self.assertEqual(2, len(boxes))
        self.assertEqual({"Tops", "Bottoms"}, {box["category"] for box in boxes})
        self.assertEqual("Tops", boxes[0]["category"])
        self.assertAlmostEqual(0.90, boxes[0]["score"], places=5)

    def test_score_records_counts_missing_and_extra_boxes(self) -> None:
        records = [
            {
                "truth_category": "Tops",
                "boxes": [{"category": "Tops"}, {"category": "Bottoms"}],
            },
            {"truth_category": "Shoes", "boxes": []},
            {"truth_category": "Bottoms", "boxes": [{"category": "Tops"}]},
        ]
        result = detect.score_records(records, 0.25)
        self.assertAlmostEqual(2 / 3, result["detection_recall"])
        self.assertEqual(1, result["primary_category_correct"])
        self.assertEqual(1, result["extra_boxes"])
        self.assertEqual(1, result["photographs_with_extra_boxes"])
        self.assertAlmostEqual(0.5, result["primary_category_accuracy_on_found"])


if __name__ == "__main__":
    unittest.main()
