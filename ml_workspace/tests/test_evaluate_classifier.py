from __future__ import annotations

import sys
import unittest
from pathlib import Path

from PIL import Image

REPO_ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPO_ROOT / "ml_workspace" / "scripts"))

import evaluate_classifier as evaluate  # noqa: E402


class EvaluateClassifierTests(unittest.TestCase):
    def test_source_labels_map_to_contract_and_retired_labels_do_not(self) -> None:
        classes = {"Kaos", "Jaket", "Alas_Kaki"}
        mapping = {"Sepatu": "Alas_Kaki", "Blazer": "Jaket"}
        self.assertEqual("Kaos", evaluate.resolve_target("Kaos", classes, mapping))
        self.assertEqual(
            "Alas_Kaki", evaluate.resolve_target("Sepatu", classes, mapping)
        )
        self.assertEqual("Jaket", evaluate.resolve_target("Blazer", classes, mapping))
        self.assertIsNone(evaluate.resolve_target("Rompi", classes, mapping))

    def test_metrics_count_retired_prediction_as_wrong(self) -> None:
        records = [
            ("Jaket", "Jaket", 0.9),
            ("Kaos", "Kemeja", 0.8),
            ("Kaos", "Rompi", 0.7),
            ("Alas_Kaki", "Alas_Kaki", 0.95),
        ]
        metrics = evaluate.compute_metrics(
            records, {"Jaket", "Kaos", "Kemeja", "Alas_Kaki"}
        )
        self.assertEqual(0.5, metrics["top1"])
        self.assertEqual(1, metrics["invalid_predictions"])
        self.assertEqual(2, metrics["per_class"]["Kaos"]["support"])
        self.assertEqual(0.0, metrics["per_class"]["Kaos"]["recall"])
        self.assertEqual(
            {"Kemeja": 1, evaluate.INVALID: 1}, metrics["confusion"]["Kaos"]
        )

    def test_pack_input_reads_nchw_and_nhwc(self) -> None:
        image = Image.new("RGB", (8, 4), (255, 0, 0))
        nchw = evaluate.pack_input(image, [1, 3, 4, 8], "float32")
        nhwc = evaluate.pack_input(image, [1, 4, 8, 3], "float32")
        self.assertEqual((1, 3, 4, 8), nchw.shape)
        self.assertEqual((1, 4, 8, 3), nhwc.shape)
        self.assertAlmostEqual(1.0, float(nchw[0, 0, 0, 0]))
        self.assertAlmostEqual(1.0, float(nhwc[0, 0, 0, 0]))
        self.assertAlmostEqual(0.0, float(nhwc[0, 0, 0, 1]))


if __name__ == "__main__":
    unittest.main()
