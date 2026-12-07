"""Pure-Python tests of the material and catalog reading of render_fish_preview.py (#179 T4).

``render_fish_preview`` imports ``bpy`` only inside ``run()``, so these tests run without Blender,
from the repository root:

    python -m unittest discover -s tools/blender -p "test_render_fish_preview.py"

Not run in CI (ci.yml discovers tools/scripts only). Contract tested (technical plan of #179,
section 2.3): the preview colours and the fin opacity come from
``game/assets/fish/materials/<id>.tres`` instead of hard-coded tables; for the three #34 species
they equal the values the script hard-coded before (so their previews do not change); every
species material of ``fish_species.SPECIES_IDS`` is readable; ``--variant <n>`` reads
``colour_variants[n]`` of a catalog file, variant 0 is untinted, and an index outside the list, a
missing material or a missing catalog file raises ``PreviewError`` naming the path.
"""

from __future__ import annotations

import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
BLENDER_DIR = ROOT / "tools" / "blender"
sys.path.insert(0, str(BLENDER_DIR))

import fish_species  # noqa: E402 (needs the path above)
import render_fish_preview as preview  # noqa: E402 (needs the path above)

# The PREVIEW_COLOURS and SPECIES_FIN_OPACITY tables the script hard-coded before #179 (4 decimals).
EARLIER = {
    "neon_tetra": {
        "r": (0.0153, 0.3931, 0.6038),
        "g": (0.6739, 0.0153, 0.0174),
        "pupil": (0.0039, 0.0039, 0.0049),
        "iris": (0.0039, 0.0039, 0.0049),
        "dot": (0.794, 0.794, 0.739),
        "fin_opacity": 0.4,
    },
    "angelfish": {
        "r": (0.022, 0.022, 0.0272),
        "g": (0.6383, 0.6383, 0.6038),
        "pupil": (0.0039, 0.0031, 0.0031),
        "iris": (0.7106, 0.0637, 0.0072),
        "dot": (0.794, 0.794, 0.739),
        "fin_opacity": 0.35,
    },
    "bronze_corydoras": {
        "r": (0.0397, 0.1065, 0.0637),
        "g": (0.5705, 0.233, 0.055),
        "pupil": (0.0039, 0.0039, 0.0049),
        "iris": (0.0039, 0.0039, 0.0049),
        "dot": (0.794, 0.794, 0.739),
        "fin_opacity": 0.6,
    },
}
CATALOG = """[gd_resource type="Resource" format=3]

[resource]
colour_variants = Array[Color]([Color(0.70980392, 0.7372549, 0.69019608, 1), \
Color(0.90980392, 0.52941176, 0.22745098, 1)])
adult_length_cm = 3.5
"""


class MaterialTest(unittest.TestCase):
    def test_the_earlier_species_keep_their_hard_coded_preview_colours(self) -> None:
        for species, expected in EARLIER.items():
            read = preview.read_material(preview.MATERIAL_DIR / f"{species}.tres")
            for key in ("r", "g", "pupil", "iris", "dot"):
                for got, want in zip(read[key], expected[key]):
                    self.assertAlmostEqual(got, want, delta=6e-4, msg=f"{species} {key}")
            self.assertAlmostEqual(read["fin_opacity"], expected["fin_opacity"], msg=species)

    def test_every_species_material_is_readable(self) -> None:
        for species in fish_species.SPECIES_IDS:
            read = preview.read_material(preview.MATERIAL_DIR / f"{species}.tres")
            self.assertTrue(0.0 < read["fin_opacity"] <= 1.0, species)
            self.assertTrue(0.2 <= read["keep"] <= 0.4, species)
            for key in ("r", "g", "pupil", "iris", "dot"):
                self.assertEqual(len(read[key]), 3, f"{species} {key}")

    def test_a_missing_material_or_parameter_names_the_file(self) -> None:
        with tempfile.TemporaryDirectory() as folder:
            missing = Path(folder) / "nobody.tres"
            with self.assertRaisesRegex(preview.PreviewError, "nobody.tres"):
                preview.read_material(missing)
            partial = Path(folder) / "partial.tres"
            partial.write_text("shader_parameter/fin_opacity = 0.4\n", encoding="utf-8")
            with self.assertRaisesRegex(preview.PreviewError, "partial.tres.*region_r_colour"):
                preview.read_material(partial)

    def test_srgb_to_linear_matches_the_standard_curve(self) -> None:
        self.assertAlmostEqual(preview.srgb_to_linear(0.0), 0.0)
        self.assertAlmostEqual(preview.srgb_to_linear(1.0), 1.0)
        self.assertAlmostEqual(preview.srgb_to_linear(0.5), 0.2140, delta=1e-4)


class CatalogTest(unittest.TestCase):
    def setUp(self) -> None:
        self.folder = tempfile.TemporaryDirectory()
        self.path = Path(self.folder.name) / "guppy.tres"
        self.path.write_text(CATALOG, encoding="utf-8")

    def tearDown(self) -> None:
        self.folder.cleanup()

    def test_the_catalog_length_and_variants_are_read(self) -> None:
        read = preview.read_catalog(self.path)
        self.assertEqual(read["adult_length_cm"], 3.5)
        self.assertEqual(len(read["colour_variants"]), 2)
        self.assertAlmostEqual(read["colour_variants"][1][0], 232 / 255, places=6)

    def test_variant_0_is_untinted_and_variant_1_is_linear(self) -> None:
        self.assertIsNone(preview.variant_tint(self.path, 0))
        tint = preview.variant_tint(self.path, 1)
        self.assertAlmostEqual(tint[0], preview.srgb_to_linear(232 / 255), places=6)

    def test_a_variant_outside_the_list_or_a_missing_catalog_fails(self) -> None:
        with self.assertRaisesRegex(preview.PreviewError, "variant 2 is outside"):
            preview.variant_tint(self.path, 2)
        with self.assertRaisesRegex(preview.PreviewError, "variant -1 is outside"):
            preview.variant_tint(self.path, -1)
        with self.assertRaisesRegex(preview.PreviewError, "missing catalog file"):
            preview.variant_tint(Path(self.folder.name) / "nobody.tres", 1)

    def test_the_shipped_catalog_files_are_readable(self) -> None:
        for path in sorted(preview.CATALOG_DIR.glob("*.tres")):
            read = preview.read_catalog(path)
            self.assertIsNotNone(read["adult_length_cm"], path.name)
            self.assertGreaterEqual(len(read["colour_variants"]), 1, path.name)

    def test_variant_needs_species(self) -> None:
        with self.assertRaises(SystemExit):
            preview.parse_args(["x", "--", "--out-dir", "o", "--variant", "1"])


if __name__ == "__main__":
    unittest.main()
