from __future__ import annotations

import sys
import unittest
from pathlib import Path

import numpy as np

REPO_ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPO_ROOT / "ml_workspace" / "scripts"))

import evaluate_end_to_end as end_to_end  # noqa: E402


class EndToEndTests(unittest.TestCase):
    def test_stratified_sample_is_deterministic_and_capped_per_class(self) -> None:
        samples = [
            (Path(f"{label}_{index}.jpg"), label)
            for label in ("Kaos", "Sepatu")
            for index in range(6)
        ]
        first = end_to_end.stratified_samples(samples, 2, 42)
        second = end_to_end.stratified_samples(list(reversed(samples)), 2, 42)
        self.assertEqual(first, second)
        self.assertEqual(2, sum(label == "Kaos" for _, label in first))
        self.assertEqual(2, sum(label == "Sepatu" for _, label in first))
        self.assertEqual(4, len(first))

    def test_photo_box_removes_letterbox_padding(self) -> None:
        prepared = {
            "content_left": 0,
            "content_top": 160,
            "content_width": 640,
            "content_height": 320,
        }
        box = {"left": 0.1, "top": 0.25, "right": 0.5, "bottom": 0.75}
        mapped = end_to_end.photo_box(box, prepared)
        self.assertAlmostEqual(0.1, mapped["left"])
        self.assertAlmostEqual(0.0, mapped["top"])
        self.assertAlmostEqual(1.0, mapped["bottom"])

    def test_garment_mask_falls_back_only_below_coverage_floor(self) -> None:
        empty = np.zeros((2, 2), dtype=np.float32)
        fallback = end_to_end.garment_mask(empty)
        self.assertTrue(np.allclose(fallback, 1.0))

        partial = np.zeros((10, 10), dtype=np.float32)
        partial[0, 0] = 1.0
        kept = end_to_end.garment_mask(partial)
        self.assertAlmostEqual(1.0, float(kept[0, 0]))
        self.assertAlmostEqual(0.0, float(kept[-1, -1]))

    def test_premultiplied_rgb_uses_mask_mapping(self) -> None:
        crop = np.zeros((2, 2, 4), dtype=np.uint8)
        crop[:, :, :3] = 200
        mask = np.zeros((320, 320), dtype=np.float32)
        mask[:160, :] = 1.0
        result = end_to_end.premultiplied_rgb(crop, mask)
        self.assertEqual((2, 2, 3), result.shape)
        self.assertTrue(np.all(result[0, 0] == 200))
        self.assertTrue(np.all(result[1, 0] == 0))

    def test_score_records_separates_label_and_final_category(self) -> None:
        records = [
            {
                "truth_class": "Kaos",
                "detected": True,
                "label": "Kaos",
                "label_correct": True,
                "classifier_category_correct": True,
                "final_category_correct": False,
                "both_correct": False,
                "matte_fallback": False,
            },
            {
                "truth_class": "Sepatu",
                "detected": False,
                "label": None,
                "label_correct": False,
                "classifier_category_correct": False,
                "final_category_correct": False,
                "both_correct": False,
                "matte_fallback": False,
            },
        ]
        metrics = end_to_end.score_records(records)
        self.assertEqual(0.5, metrics["detection_recall"])
        self.assertEqual(0.5, metrics["end_to_end_label_accuracy"])
        self.assertEqual(0.0, metrics["final_category_accuracy"])
        self.assertEqual(1, metrics["processed"])
        self.assertEqual(1, metrics["per_class"]["Kaos"]["support"])


if __name__ == "__main__":
    unittest.main()
