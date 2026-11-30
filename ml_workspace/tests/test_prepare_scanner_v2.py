from __future__ import annotations

import csv
import json
import random
import sys
import tempfile
import unittest
from pathlib import Path

from PIL import Image

REPO_ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPO_ROOT / "ml_workspace" / "scripts"))

import merge_datasets as merge  # noqa: E402
import prepare_scanner_v2 as prepare  # noqa: E402


def write_image(path: Path, seed: int, size: tuple[int, int] = (16, 16)) -> None:
    rng = random.Random(seed)
    pixels = bytes(rng.randrange(256) for _ in range(size[0] * size[1] * 3))
    path.parent.mkdir(parents=True, exist_ok=True)
    Image.frombytes("RGB", size, pixels).save(path, "PNG")


class ScannerV2Tests(unittest.TestCase):
    def test_contract_has_15_classes_and_complete_mappings(self) -> None:
        contract = prepare.load_contract(prepare.DEFAULT_CONTRACT)
        self.assertEqual(15, len(contract["classes"]))
        self.assertIn("Alas_Kaki", contract["classes"])
        self.assertNotIn("Sepatu", contract["classes"])

        footwear = contract["sources"]["fashion_product"]["mapping"]
        for label in ("Sandals", "Flip Flops", "Sports Sandals", "Casual Shoes"):
            self.assertEqual("Alas_Kaki", footwear[label])

        second_hand = contract["sources"]["second_hand"]
        for label in second_hand["notable_discards"]:
            self.assertNotIn(label, second_hand["mapping"])
        for source in contract["sources"].values():
            for target in source["mapping"].values():
                self.assertIn(target, contract["classes"])

    def test_duplicate_resolution_preserves_held_out_and_drops_conflicts(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            first = root / "first.png"
            second = root / "second.png"
            write_image(first, 10)
            second.write_bytes(first.read_bytes())

            train = merge.make_photo("existing_cc0", "Kaos", first, "Kaos", "train")
            test = merge.make_photo("second_hand", "T-shirt", second, "Kaos", "test")
            groups = merge.group_photographs([train, test])
            prepare.resolve_groups(groups)
            self.assertFalse(train.kept)
            self.assertTrue(test.kept)
            self.assertEqual("test", test.split)

            conflict_a = merge.make_photo(
                "existing_cc0", "Kaos", first, "Kaos", "train"
            )
            conflict_b = merge.make_photo(
                "second_hand", "Kemeja", second, "Kemeja", "train"
            )
            groups = merge.group_photographs([conflict_a, conflict_b])
            prepare.resolve_groups(groups)
            self.assertFalse(conflict_a.kept)
            self.assertFalse(conflict_b.kept)
            self.assertEqual("dropped_label_conflict", conflict_a.reason)

    def test_builds_a_complete_miniature_dataset(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            contract = prepare.load_contract(prepare.DEFAULT_CONTRACT)
            image_seed = 1000

            # One existing photograph per split and mapped class.
            existing_manifest = root / "merged" / "manifest.csv"
            existing_manifest.parent.mkdir(parents=True)
            with existing_manifest.open("w", encoding="utf-8", newline="") as handle:
                writer = csv.writer(handle)
                writer.writerow(merge.MANIFEST_COLUMNS)
                for label in sorted(contract["sources"]["existing"]["mapping"]):
                    for split in ("train", "val", "test"):
                        image_seed += 1
                        image = root / "source" / split / f"{label}.png"
                        write_image(image, image_seed)
                        writer.writerow(
                            [
                                "cc0",
                                label,
                                str(image),
                                label,
                                label,
                                "",
                                "",
                                "1",
                                "kept_unique",
                                split,
                                str(image),
                            ]
                        )

            # Include every accepted second-hand label in both source splits.
            second_hand = root / "second-hand"
            for split in ("train", "test"):
                for label in contract["sources"]["second_hand"]["mapping"]:
                    image_seed += 1
                    write_image(
                        second_hand / split / label / f"{split}_{label}.png", image_seed
                    )

            # Enough products per label to exercise deterministic train/val/test assignment.
            fashion_product = root / "fashion-product"
            fashion_product.mkdir(parents=True, exist_ok=True)
            with (fashion_product / "styles.csv").open(
                "w", encoding="utf-8", newline=""
            ) as handle:
                writer = csv.DictWriter(handle, fieldnames=["id", "articleType"])
                writer.writeheader()
                product_id = 10000
                for label in contract["sources"]["fashion_product"]["mapping"]:
                    for _ in range(18):
                        product_id += 1
                        image_seed += 1
                        write_image(
                            fashion_product / "images" / f"{product_id}.jpg", image_seed
                        )
                        writer.writerow({"id": product_id, "articleType": label})

            fashionpedia = root / "fashionpedia"
            for label in contract["sources"]["fashionpedia"]["mapping"]:
                image_seed += 1
                write_image(fashionpedia / "train" / label / f"{label}.png", image_seed)

            out = root / "out"
            result = prepare.main(
                [
                    "--existing-manifest",
                    str(existing_manifest),
                    "--second-hand-dir",
                    str(second_hand),
                    "--fashion-product-dir",
                    str(fashion_product),
                    "--fashionpedia-crops",
                    str(fashionpedia),
                    "--out",
                    str(out),
                    "--summary",
                    str(out / "dataset.json"),
                    "--classes-out",
                    str(out / "classes.json"),
                    "--link",
                    "copy",
                    "--force",
                ]
            )
            self.assertEqual(0, result)

            summary = json.loads((out / "dataset.json").read_text(encoding="utf-8"))
            self.assertEqual(15, len(summary["per_class"]))
            for label, row in summary["per_class"].items():
                with self.subTest(label=label):
                    self.assertGreater(row["train"], 0)
                    self.assertGreater(row["val"], 0)
                    self.assertGreater(row["test"], 0)
            self.assertEqual(
                "passed", summary["assertions"]["every_class_on_every_split"]
            )

            classes = json.loads((out / "classes.json").read_text(encoding="utf-8"))
            self.assertEqual(sorted(contract["classes"]), classes["labels"])

            with (out / "manifest.csv").open(encoding="utf-8", newline="") as handle:
                rows = list(csv.DictReader(handle))
            self.assertTrue(rows)
            self.assertIn("source_item_id", rows[0])
            fashionpedia_rows = [row for row in rows if row["source"] == "fashionpedia"]
            self.assertTrue(fashionpedia_rows)
            self.assertEqual({"train"}, {row["split"] for row in fashionpedia_rows})


if __name__ == "__main__":
    unittest.main()
