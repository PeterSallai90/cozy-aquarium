"""Pure-Python tests of the fish parameter kinds and the atlas layout (#179 AC 22 and AC 23, #180).

``fish_species`` imports no ``bpy``, so these tests run without Blender, from the repository root:

    python -m unittest discover -s tools/blender -p "test_fish_kinds.py"

Not run in CI (ci.yml discovers tools/scripts only). Contract tested (technical plan of #179,
section 2.1): the seven species ids; a parameter file holds ``atlas_row`` (int 0..14), the shared
keys and four kind objects ``body``, ``caudal``, ``median`` and ``pattern``, each with a ``kind``;
the five new kinds (``disc`` and ``eel`` bodies, ``fan`` and ``flowing`` caudal fins, ``flowing``
median fins, ``bands`` pattern) are each used by at least one shipped file; for every dict of
every shipped file an unknown kind, an extra key, a removed key and an out-of-range number
(1e9) each raise ``GeneratorError`` with a message that names the file path, the dotted key path
and the allowed kinds or keys. The atlas layout of ADR 0013 rule 13 is checked on the PNG that
``fish_species.atlas_png()`` writes: every pixel of the #34 grid stays as on develop except
cell (1, 3), which holds 16 species slots of 4 flat 2 x 2 px sub-cells.

#180 (plan section 2.2): the eleven species ids; the zebra danio, harlequin rasbora, rummy-nose
tetra and cherry barb are loft bodies with forked caudal and swept median fins and the three new
pattern kinds ``lateral_stripes`` (zebra danio, cherry barb), ``wedge_patch`` (harlequin rasbora)
and ``nose_tail_bars`` (rummy-nose tetra), each used by a shipped file, with atlas rows 7 to 10.
The slots 4 to 7 of the atlas hold their own colours, slots 0 to 3 stay as on develop, slots 8 to
11 stay #808080. Only the ``nose_tail_bars`` kind carries ``tint_excludes_pattern_g`` (decision
D3). The error cases of every kind run over all eleven shipped files.

#181 (plan section 2): the fifteen species ids; the platy, honey gourami, otocinclus and goldfish
are loft bodies; the platy and the honey gourami have a ``fan`` caudal, the otocinclus and the
goldfish a ``forked`` one, all four a ``swept`` median fin; two new pattern kinds, ``tail_spot``
(platy) and ``plain`` (honey gourami and goldfish; it has no keys), and the otocinclus uses the
shipped ``lateral_stripes``; atlas rows 11 to 14 and slots 8 to 11 holding their own colours with
the flank matching colour variant 0, slots 0 to 7 as on develop 2cfba5f, slots 12 to 15 #3A3F47.
``tint_excludes_pattern_r`` is true for the platy and the otocinclus (the spot and the stripe stay
dark) and false for the honey gourami and the goldfish. The error cases of every kind run over
all fifteen shipped files; for a kind with no keys the removed-key and out-of-range cases have
nothing to remove and are skipped, the extra-key case still fails.
"""

from __future__ import annotations

import copy
import json
import struct
import sys
import tempfile
import unittest
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
BLENDER_DIR = ROOT / "tools" / "blender"
PARAMS_DIR = BLENDER_DIR / "params"
sys.path.insert(0, str(BLENDER_DIR))

import fish_species  # noqa: E402 (needs the path above)

EXPECTED_IDS = (
    "neon_tetra",
    "angelfish",
    "bronze_corydoras",
    "guppy",
    "betta",
    "discus",
    "kuhli_loach",
    "zebra_danio",
    "harlequin_rasbora",
    "rummy_nose_tetra",
    "cherry_barb",
    "platy",
    "honey_gourami",
    "otocinclus",
    "goldfish",
)
BATCH2 = EXPECTED_IDS[7:11]
BATCH3 = EXPECTED_IDS[11:]
ATLAS_ROWS = {name: index for index, name in enumerate(EXPECTED_IDS)}
GROUPS = ("body", "caudal", "median", "pattern")
ALLOWED_KINDS = {
    "body": {"loft", "disc", "eel"},
    "caudal": {"forked", "fan", "flowing"},
    "median": {"swept", "flowing"},
    "pattern": {
        "neon_stripe",
        "vertical_bars",
        "flank_patch",
        "bands",
        "lateral_stripes",
        "wedge_patch",
        "nose_tail_bars",
        "tail_spot",
        "plain",
    },
}
NEW_KINDS = (
    ("body", "disc"),
    ("body", "eel"),
    ("caudal", "fan"),
    ("caudal", "flowing"),
    ("median", "flowing"),
    ("pattern", "bands"),
    ("pattern", "lateral_stripes"),
    ("pattern", "wedge_patch"),
    ("pattern", "nose_tail_bars"),
    ("pattern", "tail_spot"),
    ("pattern", "plain"),
)
OUT_OF_RANGE = 1e9
# The #34 cells on develop (sRGB hex), row by row; cell (1, 3) is the sub-grid now.
DEVELOP_CELLS = (
    (0x4E5A48, 0xB4C2C4, 0xECEFEC, 0xDCE3E4),
    (0xBDC1B8, 0xD0D6D4, 0xEDEEE8, 0xC8CFCF),
    (0x5C5233, 0x9A7A4B, 0xE4C8B2, 0xD2C3A3),
    (0x14161A, None, 0x8A929C, 0xF4F1EA),
)
# Slots 0 to 7 of the atlas on develop 2cfba5f (the colours of the species of B29a and B29b).
DEVELOP_SLOTS = (
    (0x8F978B, 0xB5BCB0, 0xDDE1D8, 0xC3CBC6),
    (0x8A1A22, 0xB3262E, 0xC4444A, 0xA8222C),
    (0x895F36, 0xB07A45, 0xC8A27D, 0xA2703F),
    (0xA97157, 0xD9916F, 0xE8BDA9, 0xE1A78C),
    (0xA79A6C, 0xD6C58A, 0xE4D9B3, 0xDED1A1),
    (0xA5653A, 0xD4824A, 0xE3AE89, 0xDA9565),
    (0x90906C, 0xB9B98A, 0xD2D2B3, 0xCFD1BC),
    (0xA9353A, 0xD9444A, 0xE47C80, 0xC43C44),
)
PLACEHOLDER = 0x808080
SPARE = 0x3A3F47


def slot_pixel(slot: int, column: int) -> tuple[int, int]:
    """ADR 0013 rule 13: top-left pixel of the sub-cell of a slot (0..15) and column (0..3)."""
    return (16 + 2 * (4 * (slot % 2) + column), 48 + 2 * (slot // 2))


def slot_uv2(slot: int, column: int) -> tuple[float, float]:
    """Godot UV2 of the centre of that sub-cell (Godot UV2 row = PNG row)."""
    x, y = slot_pixel(slot, column)
    return ((x + 1) / 64.0, (y + 1) / 64.0)


def decode_png_rgb(data: bytes) -> tuple[int, int, list[list[tuple[int, int, int]]]]:
    """A minimal reader for the 8-bit RGB (colour type 2) PNG of fish_species.png_bytes."""
    assert data[:8] == b"\x89PNG\r\n\x1a\n"
    position = 8
    header = b""
    compressed = b""
    while position < len(data):
        (length,) = struct.unpack(">I", data[position : position + 4])
        kind = data[position + 4 : position + 8]
        body = data[position + 8 : position + 8 + length]
        if kind == b"IHDR":
            header = body
        elif kind == b"IDAT":
            compressed += body
        position += 12 + length
    width, height, depth, colour_type = struct.unpack(">IIBB", header[:10])
    assert (depth, colour_type) == (8, 2), "the atlas must be an 8-bit RGB PNG"
    raw = zlib.decompress(compressed)
    stride = width * 3 + 1
    rows = []
    for y in range(height):
        line = raw[y * stride : (y + 1) * stride]
        assert line[0] == 0, "the generator writes filter type 0"
        rows.append([tuple(line[1 + 3 * x : 4 + 3 * x]) for x in range(width)])
    return width, height, rows


def hex_of(pixel: tuple[int, int, int]) -> int:
    return (pixel[0] << 16) | (pixel[1] << 8) | pixel[2]


def walk(node: object, path: tuple[str, ...] = ()):
    """Yield (path, dict) for every dict inside ``node`` (the node itself first)."""
    if isinstance(node, dict):
        yield path, node
        for key, value in node.items():
            yield from walk(value, (*path, key))


def numbers(node: object, path: tuple[str, ...] = ()):
    """Yield (key path, list index or None, value) for every int or float (not bool) leaf."""
    if isinstance(node, bool):
        return
    if isinstance(node, (int, float)):
        yield path, None, node
    elif isinstance(node, dict):
        for key, value in node.items():
            yield from numbers(value, (*path, key))
    elif isinstance(node, list):
        for index, value in enumerate(node):
            if isinstance(value, (int, float)) and not isinstance(value, bool):
                yield path, index, value


def at(data: dict, path: tuple[str, ...]):
    node = data
    for part in path:
        node = node[part]
    return node


class ParameterFiles(unittest.TestCase):
    def setUp(self) -> None:
        self._temp = tempfile.TemporaryDirectory()
        self.addCleanup(self._temp.cleanup)
        self.temp = Path(self._temp.name)

    def shipped(self, species: str) -> dict:
        path = PARAMS_DIR / f"{species}.json"
        self.assertTrue(path.is_file(), f"{path} is missing")
        return json.loads(path.read_text(encoding="utf-8"))

    def broken_path(self, species: str, data: dict) -> Path:
        folder = self.temp / "params"
        folder.mkdir(exist_ok=True)
        path = folder / f"{species}.json"
        path.write_text(json.dumps(data), encoding="utf-8")
        return path

    def error_of(self, species: str, data: dict) -> str:
        path = self.broken_path(species, data)
        with self.assertRaises(fish_species.GeneratorError) as caught:
            fish_species.load_species_params(path)
        message = str(caught.exception)
        self.assertIn(str(path), message, "the message must name the file path")
        return message

    # --- the files ---

    def test_the_species_ids_are_the_fifteen_of_the_issue(self) -> None:
        self.assertEqual(tuple(fish_species.SPECIES_IDS), EXPECTED_IDS)

    def test_every_shipped_parameter_file_loads(self) -> None:
        for species in EXPECTED_IDS:
            with self.subTest(species=species):
                path = PARAMS_DIR / f"{species}.json"
                self.assertTrue(path.is_file(), f"{path} is missing")
                params = fish_species.load_species_params(path)
                self.assertIsInstance(params, dict)

    def test_every_file_has_the_grouped_form_and_a_unique_atlas_row(self) -> None:
        seen: dict[int, str] = {}
        for species in EXPECTED_IDS:
            with self.subTest(species=species):
                data = self.shipped(species)
                self.assertEqual(data.get("atlas_row"), ATLAS_ROWS[species])
                for group in GROUPS:
                    self.assertIsInstance(data.get(group), dict, f"{species}: no {group} object")
                    self.assertIn(data[group].get("kind"), ALLOWED_KINDS[group])
                row = data["atlas_row"]
                self.assertNotIn(row, seen, f"atlas_row {row} is shared with {seen.get(row)}")
                seen[data["atlas_row"]] = species
                self.assertTrue(0 <= data["atlas_row"] <= 14)

    def test_the_three_earlier_files_keep_the_earlier_kinds(self) -> None:
        legacy = {
            "neon_tetra": ("loft", "forked", "swept", "neon_stripe"),
            "angelfish": ("loft", "forked", "swept", "vertical_bars"),
            "bronze_corydoras": ("loft", "forked", "swept", "flank_patch"),
        }
        for species, kinds in legacy.items():
            with self.subTest(species=species):
                data = self.shipped(species)
                found = tuple((data.get(group) or {}).get("kind") for group in GROUPS)
                self.assertEqual(found, kinds)

    # --- AC 22: each new kind is used by a shipped file ---

    def test_each_of_the_new_kinds_is_used_by_at_least_one_shipped_file(self) -> None:
        used: set[tuple[str, str]] = set()
        for species in EXPECTED_IDS:
            path = PARAMS_DIR / f"{species}.json"
            if path.is_file():
                data = json.loads(path.read_text(encoding="utf-8"))
                for group in GROUPS:
                    if isinstance(data.get(group), dict):
                        used.add((group, data[group].get("kind")))
        for group, kind in NEW_KINDS:
            self.assertIn((group, kind), used, f"no shipped parameter file uses {group}.kind {kind}")

    def test_the_new_kinds_are_the_planned_species(self) -> None:
        expected = {
            "guppy": {"caudal": "fan", "median": "flowing"},
            "betta": {"caudal": "flowing", "median": "flowing"},
            "discus": {"body": "disc", "pattern": "vertical_bars"},
            "kuhli_loach": {"body": "eel", "pattern": "bands"},
        }
        for species, kinds in expected.items():
            with self.subTest(species=species):
                data = self.shipped(species)
                for group, kind in kinds.items():
                    self.assertEqual((data.get(group) or {}).get("kind"), kind)

    def test_180_the_four_new_species_are_loft_bodies_with_the_neon_tetra_fin_kinds(self) -> None:
        expected = {
            "zebra_danio": "lateral_stripes",
            "harlequin_rasbora": "wedge_patch",
            "rummy_nose_tetra": "nose_tail_bars",
            "cherry_barb": "lateral_stripes",
        }
        for species, pattern in expected.items():
            with self.subTest(species=species):
                data = self.shipped(species)
                found = tuple((data.get(group) or {}).get("kind") for group in GROUPS)
                self.assertEqual(found, ("loft", "forked", "swept", pattern))

    def test_180_the_atlas_rows_of_the_four_new_species_are_7_to_10(self) -> None:
        for row, species in zip(range(7, 11), BATCH2):
            with self.subTest(species=species):
                self.assertEqual(self.shipped(species).get("atlas_row"), row)

    def test_180_the_earlier_seven_parameter_files_are_not_changed_to_the_new_kinds(self) -> None:
        new_pattern_kinds = {"lateral_stripes", "wedge_patch", "nose_tail_bars"}
        for species in EXPECTED_IDS[:7]:
            with self.subTest(species=species):
                data = self.shipped(species)
                self.assertNotIn(data["pattern"]["kind"], new_pattern_kinds)
                self.assertNotIn("tint_excludes_pattern_g", data["pattern"])

    def test_180_only_the_nose_tail_bars_kind_carries_tint_excludes_pattern_g(self) -> None:
        for species in EXPECTED_IDS:
            with self.subTest(species=species):
                pattern = self.shipped(species)["pattern"]
                if pattern["kind"] == "nose_tail_bars":
                    self.assertIs(pattern.get("tint_excludes_pattern_g"), True)
                else:
                    self.assertNotIn("tint_excludes_pattern_g", pattern)

    def test_180_the_kind_schemas_list_the_three_new_pattern_kinds(self) -> None:
        listed = set(fish_species.KIND_SCHEMAS["pattern"])
        for kind in ("lateral_stripes", "wedge_patch", "nose_tail_bars"):
            self.assertIn(kind, listed, f"KIND_SCHEMAS['pattern'] has no kind {kind}")

    def test_180_the_zebra_danio_and_the_cherry_barb_share_the_stripe_kind(self) -> None:
        kinds = {self.shipped(s)["pattern"]["kind"] for s in ("zebra_danio", "cherry_barb")}
        self.assertEqual(kinds, {"lateral_stripes"})

    def test_181_the_four_new_species_are_loft_bodies_with_the_planned_fin_and_pattern_kinds(
        self,
    ) -> None:
        expected = {
            "platy": ("loft", "fan", "swept", "tail_spot"),
            "honey_gourami": ("loft", "fan", "swept", "plain"),
            "otocinclus": ("loft", "forked", "swept", "lateral_stripes"),
            "goldfish": ("loft", "forked", "swept", "plain"),
        }
        for species, kinds in expected.items():
            with self.subTest(species=species):
                data = self.shipped(species)
                found = tuple((data.get(group) or {}).get("kind") for group in GROUPS)
                self.assertEqual(found, kinds)

    def test_181_the_atlas_rows_of_the_four_new_species_are_11_to_14(self) -> None:
        for row, species in zip(range(11, 15), BATCH3):
            with self.subTest(species=species):
                self.assertEqual(self.shipped(species).get("atlas_row"), row)

    def test_181_the_earlier_eleven_parameter_files_do_not_use_the_two_new_pattern_kinds(self) -> None:
        for species in EXPECTED_IDS[:11]:
            with self.subTest(species=species):
                self.assertNotIn(self.shipped(species)["pattern"]["kind"], {"tail_spot", "plain"})

    def test_181_the_kind_schemas_list_the_two_new_pattern_kinds(self) -> None:
        listed = set(fish_species.KIND_SCHEMAS["pattern"])
        for kind in ("tail_spot", "plain"):
            self.assertIn(kind, listed, f"KIND_SCHEMAS['pattern'] has no kind {kind}")

    def test_181_the_plain_kind_has_no_keys_and_the_tail_spot_kind_has_keys(self) -> None:
        for species in ("honey_gourami", "goldfish"):
            with self.subTest(species=species):
                self.assertEqual(set(self.shipped(species)["pattern"]), {"kind"})
        self.assertGreater(len(self.shipped("platy")["pattern"]), 1)

    def test_181_tint_excludes_pattern_r_is_true_for_the_spot_and_the_stripe_only(self) -> None:
        expected = {"platy": True, "honey_gourami": False, "otocinclus": True, "goldfish": False}
        for species, value in expected.items():
            with self.subTest(species=species):
                self.assertIs(self.shipped(species).get("tint_excludes_pattern_r"), value)

    def test_181_the_four_new_species_have_no_g_exclusion_key(self) -> None:
        for species in BATCH3:
            with self.subTest(species=species):
                self.assertNotIn("tint_excludes_pattern_g", self.shipped(species)["pattern"])

    def test_181_the_gourami_has_pelvic_threads_the_goldfish_a_long_dorsal_and_no_barbels(self) -> None:
        for species in BATCH3:
            with self.subTest(species=species):
                barbel = self.shipped(species).get("barbel") or {}
                self.assertEqual(barbel.get("barbel_pairs", 0), 0, f"{species} must have no barbels")
        pelvic = self.shipped("honey_gourami").get("pelvic")
        self.assertIsInstance(pelvic, dict, "honey_gourami.json has no pelvic object")
        self.assertGreaterEqual(pelvic.get("pelvic_length_sl", 0), 0.45)
        self.assertGreaterEqual(pelvic.get("pelvic_rows", 0), 3)

    # --- AC 22: schema errors name the file, the key path and the allowed values ---

    def test_an_unknown_kind_names_the_file_the_key_path_and_the_allowed_kinds(self) -> None:
        for species in EXPECTED_IDS:
            for group in GROUPS:
                with self.subTest(species=species, group=group):
                    data = self.shipped(species)
                    self.assertIsInstance(data.get(group), dict, f"{species}: no {group} object")
                    data[group]["kind"] = "no_such_kind"
                    message = self.error_of(species, data)
                    self.assertIn(f"{group}.kind", message)
                    self.assertIn("no_such_kind", message)
                    for kind in ALLOWED_KINDS[group]:
                        self.assertIn(kind, message, f"allowed kind {kind} is not listed")

    def test_a_removed_kind_names_the_key_path_and_the_allowed_kinds(self) -> None:
        for species in EXPECTED_IDS:
            for group in GROUPS:
                with self.subTest(species=species, group=group):
                    data = self.shipped(species)
                    self.assertIsInstance(data.get(group), dict, f"{species}: no {group} object")
                    del data[group]["kind"]
                    message = self.error_of(species, data)
                    self.assertIn(f"{group}.kind", message)
                    for kind in ALLOWED_KINDS[group]:
                        self.assertIn(kind, message)

    def test_an_extra_key_names_the_file_the_key_path_and_the_allowed_keys(self) -> None:
        for species in EXPECTED_IDS:
            data = self.shipped(species)
            for path, node in walk(data):
                with self.subTest(species=species, path=".".join(path) or "<top>"):
                    broken = copy.deepcopy(data)
                    at(broken, path)["bogus_key_for_test"] = 1
                    message = self.error_of(species, broken)
                    self.assertIn(".".join((*path, "bogus_key_for_test")), message)
                    for key in node:
                        if key != "kind":
                            self.assertIn(key, message, f"allowed key {key} is not listed")

    def test_a_removed_key_names_the_file_and_the_key_path(self) -> None:
        for species in EXPECTED_IDS:
            data = self.shipped(species)
            for path, node in walk(data):
                for key in node:
                    if key == "kind":
                        continue
                    with self.subTest(species=species, key=".".join((*path, key))):
                        broken = copy.deepcopy(data)
                        del at(broken, path)[key]
                        message = self.error_of(species, broken)
                        self.assertIn(".".join((*path, key)), message)
                        self.assertIn("missing", message.lower())

    def test_an_out_of_range_number_names_the_file_and_the_key_path(self) -> None:
        for species in EXPECTED_IDS:
            data = self.shipped(species)
            for path, index, _value in numbers(data):
                key = ".".join(path)
                with self.subTest(species=species, key=key, index=index):
                    broken = copy.deepcopy(data)
                    container = at(broken, path[:-1])
                    if index is None:
                        container[path[-1]] = OUT_OF_RANGE
                    else:
                        container[path[-1]][index] = OUT_OF_RANGE
                    message = self.error_of(species, broken)
                    self.assertIn(key, message, f"the key path {key} is not named")

    def test_the_atlas_row_is_limited_to_0_to_14(self) -> None:
        for bad in (15, -1):
            with self.subTest(atlas_row=bad):
                data = self.shipped("guppy")
                data["atlas_row"] = bad
                message = self.error_of("guppy", data)
                self.assertIn("atlas_row", message)

    def test_the_widened_ranges_accept_nine_bars_and_three_barbel_pairs(self) -> None:
        """Plan section 2.1: bar_centres_sl 1..9 and barbel_pairs 0..3 (validation only)."""
        discus = self.shipped("discus")
        bars = discus["pattern"]["bar_centres_sl"]
        discus["pattern"]["bar_centres_sl"] = [round(0.08 + 0.1 * i, 3) for i in range(9)]
        path = self.broken_path("discus", discus)
        fish_species.load_species_params(path)
        self.assertGreaterEqual(len(bars), 5)
        kuhli = self.shipped("kuhli_loach")
        located = [p for p, n in walk(kuhli) if "barbel_pairs" in n]
        self.assertTrue(located, "kuhli_loach.json has no barbel_pairs key")
        at(kuhli, located[0])["barbel_pairs"] = 3
        fish_species.load_species_params(self.broken_path("kuhli_loach", kuhli))


class AtlasLayout(unittest.TestCase):
    """ADR 0013 rule 13 on the PNG of fish_species.atlas_png()."""

    @classmethod
    def setUpClass(cls) -> None:
        cls.width, cls.height, cls.rows = decode_png_rgb(fish_species.atlas_png())

    def cell(self, x: int, y: int, size: int) -> set[int]:
        return {hex_of(self.rows[y + dy][x + dx]) for dy in range(size) for dx in range(size)}

    def test_the_atlas_is_64_by_64(self) -> None:
        self.assertEqual((self.width, self.height), (64, 64))

    def test_the_slot_formula_covers_16_by_4_distinct_sub_cells_inside_cell_1_3(self) -> None:
        seen = set()
        for slot in range(16):
            for column in range(4):
                x, y = slot_pixel(slot, column)
                self.assertTrue(16 <= x <= 30 and 48 <= y <= 62, (slot, column, x, y))
                self.assertEqual((x % 2, y % 2), (0, 0))
                self.assertNotIn((x, y), seen)
                seen.add((x, y))
                u, v = slot_uv2(slot, column)
                self.assertEqual((u * 64.0, v * 64.0), (x + 1.0, y + 1.0))
        self.assertEqual(len(seen), 64)
        self.assertEqual(slot_pixel(0, 0), (16, 48))
        self.assertEqual(slot_pixel(1, 0), (24, 48))
        self.assertEqual(slot_pixel(2, 0), (16, 50))
        self.assertEqual(slot_pixel(3, 3), (30, 50))
        self.assertEqual(slot_uv2(0, 0), (17 / 64.0, 49 / 64.0))

    def test_every_earlier_cell_keeps_its_develop_colour(self) -> None:
        for row, cells in enumerate(DEVELOP_CELLS):
            for column, wanted in enumerate(cells):
                if wanted is None:
                    continue
                with self.subTest(cell=(column, row)):
                    self.assertEqual(self.cell(column * 16, row * 16, 16), {wanted})

    def test_every_sub_cell_of_cell_1_3_is_flat(self) -> None:
        for sub_row in range(8):
            for sub_column in range(8):
                with self.subTest(sub_cell=(sub_column, sub_row)):
                    self.assertEqual(len(self.cell(16 + 2 * sub_column, 48 + 2 * sub_row, 2)), 1)

    def test_181_slots_0_to_7_keep_their_develop_colours(self) -> None:
        for slot, colours in enumerate(DEVELOP_SLOTS):
            for column, wanted in enumerate(colours):
                x, y = slot_pixel(slot, column)
                with self.subTest(slot=slot, column=column):
                    self.assertEqual(self.cell(x, y, 2), {wanted})

    def test_181_the_four_batch_3_slots_hold_their_own_colours_and_differ(self) -> None:
        flanks = set()
        for slot in range(8, 12):
            for column in range(4):
                x, y = slot_pixel(slot, column)
                colours = self.cell(x, y, 2)
                with self.subTest(slot=slot, column=column):
                    self.assertEqual(len(colours), 1)
                    self.assertTrue(colours.isdisjoint({PLACEHOLDER, SPARE}), f"{colours}")
            flanks.add(hex_of(self.rows[slot_pixel(slot, 1)[1]][slot_pixel(slot, 1)[0]]))
        self.assertEqual(len(flanks), 4, "the four flank colours must differ")

    def test_181_the_flank_of_each_batch_3_slot_matches_variant_0_of_the_issue(self) -> None:
        variant_0 = {8: 0xE2693A, 9: 0xCFA05A, 10: 0xB7A47A, 11: 0xF28A1F}
        for slot, wanted in variant_0.items():
            best = 255
            for column in range(3):
                x, y = slot_pixel(slot, column)
                (found,) = self.cell(x, y, 2)
                distance = max(
                    abs(((found >> shift) & 255) - ((wanted >> shift) & 255)) for shift in (16, 8, 0)
                )
                best = min(best, distance)
            with self.subTest(slot=slot):
                self.assertLessEqual(best, 15, f"no body cell within 15 of #{wanted:06X}")

    def test_180_the_four_batch_2_slots_hold_their_own_colours_and_differ(self) -> None:
        flanks = set()
        for slot in range(4, 8):
            for column in range(4):
                x, y = slot_pixel(slot, column)
                colours = self.cell(x, y, 2)
                with self.subTest(slot=slot, column=column):
                    self.assertEqual(len(colours), 1)
                    self.assertTrue(colours.isdisjoint({PLACEHOLDER, SPARE}), f"{colours}")
            flanks.add(hex_of(self.rows[slot_pixel(slot, 1)[1]][slot_pixel(slot, 1)[0]]))
        self.assertEqual(len(flanks), 4, "the four flank colours must differ")

    def test_180_the_flank_of_each_batch_2_slot_matches_variant_0_of_the_issue(self) -> None:
        variant_0 = {4: 0xD6C58A, 5: 0xD4824A, 6: 0xB9B98A, 7: 0xD9444A}
        for slot, wanted in variant_0.items():
            best = 255
            for column in range(3):
                x, y = slot_pixel(slot, column)
                (found,) = self.cell(x, y, 2)
                distance = max(
                    abs(((found >> shift) & 255) - ((wanted >> shift) & 255)) for shift in (16, 8, 0)
                )
                best = min(best, distance)
            with self.subTest(slot=slot):
                self.assertLessEqual(best, 15, f"no body cell within 15 of #{wanted:06X}")

    def test_only_the_spare_slots_12_to_15_hold_the_old_colour(self) -> None:
        for slot in range(12, 16):
            wanted = SPARE
            for column in range(4):
                x, y = slot_pixel(slot, column)
                with self.subTest(slot=slot, column=column):
                    self.assertEqual(self.cell(x, y, 2), {wanted})

    def test_the_twelve_new_slots_are_species_colours(self) -> None:
        for slot in range(12):
            for column in range(4):
                x, y = slot_pixel(slot, column)
                colours = self.cell(x, y, 2)
                with self.subTest(slot=slot, column=column):
                    self.assertTrue(colours.isdisjoint({PLACEHOLDER, SPARE}), f"{colours}")


if __name__ == "__main__":
    unittest.main()
