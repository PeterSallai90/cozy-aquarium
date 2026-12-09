"""Local tests for the species mode of generate_fish.py (#34 AC 11). Needs Blender on PATH.

Not run in CI (ci.yml discovers tools/scripts only; Blender is not installed there). Run from the
repository root, the tests are skipped when Blender is not on PATH:

    python -m unittest discover -s tools/blender -p "test_generate_fish_species.py"

Contract tested (technical plan of #34, group T1): ``--species <id>`` reads
``tools/blender/params/<id>.json`` and writes ``<id>.glb``, ``<id>_mask.png`` and the shared
``fish_palette_atlas.png`` into the folder of ``--out`` (a ``.glb`` path, as in #21). Two runs to
temporary folders give identical files. An unknown species id, a missing parameter file and an
unknown key in it exit non-zero with a ``generate_fish: error:`` message that names the cause, and
leave every committed file untouched. ``--params`` still overrides the parameter file, so the
failure cases need no new committed files.
"""

from __future__ import annotations

import hashlib
import json
import shutil
import struct
import subprocess
import tempfile
import sys
import unittest
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).resolve().parent))

import glb_compare  # noqa: E402
SCRIPT = ROOT / "tools" / "blender" / "generate_fish.py"
PARAMS_DIR = ROOT / "tools" / "blender" / "params"
ASSET_DIR = ROOT / "game" / "assets" / "fish"
THREE = ("neon_tetra", "angelfish", "bronze_corydoras")
BATCH1 = ("guppy", "betta", "discus", "kuhli_loach")
BATCH2 = ("zebra_danio", "harlequin_rasbora", "rummy_nose_tetra", "cherry_barb")
BATCH3 = ("platy", "honey_gourami", "otocinclus", "goldfish")
# The eleven species of earlier batches (#34, B29a and B29b): masks byte for byte and .glb equal as
# on develop 2cfba5f (#181 AC 27).
EARLIER = (*THREE, *BATCH1, *BATCH2)
SPECIES = (*EARLIER, *BATCH3)
# Slots 8 to 11 of the atlas (ADR 0013 rule 13): the slot k sub-cells sit at x = 16 + 2 * (4 * (k % 2)
# + column), y = 48 + 2 * (k // 2); the four #181 species fill them, nothing else may change.
BATCH3_SLOTS = (8, 9, 10, 11)
# SHA-256 of the RGBA8 atlas of develop 2cfba5f with the 16 sub-cells of slots 8 to 11 cleared
# (the value the GdUnit test test_fish_atlas_layout.gd pins; generated, not typed by hand).
DEVELOP_REST_HASH = "a29c4dbf4016f93eba1ac9a3f586517eac83d21121eb2da92a3d1d6f032a6ecb"
ATLAS = "fish_palette_atlas.png"
PREFIX = "generate_fish: error:"
TIMEOUT_SECONDS = 600


WINDOWS_BLENDER = Path("C:/Program Files/Blender Foundation/Blender 5.3/blender.exe")


def _blender() -> str | None:
    found = shutil.which("blender")
    if found:
        return found
    return str(WINDOWS_BLENDER) if WINDOWS_BLENDER.is_file() else None


def _png_pixels(data: bytes) -> tuple[int, int, bytes]:
    """Width, height and RGBA bytes of an 8-bit RGBA or RGB non-interlaced PNG (no PIL needed)."""
    assert data[:8] == b"\x89PNG\r\n\x1a\n", "not a PNG"
    position = 8
    header = b""
    compressed = b""
    while position < len(data):
        length, kind = struct.unpack(">I4s", data[position : position + 8])
        chunk = data[position + 8 : position + 8 + length]
        if kind == b"IHDR":
            header = chunk
        elif kind == b"IDAT":
            compressed += chunk
        position += 12 + length
    width, height, depth, colour, _compression, _filter, interlace = struct.unpack(
        ">IIBBBBB", header
    )
    assert depth == 8 and interlace == 0 and colour in (2, 6), "unsupported PNG format"
    channels = 4 if colour == 6 else 3
    stride = width * channels
    raw = zlib.decompress(compressed)
    previous = bytearray(stride)
    pixels = bytearray()
    offset = 0
    for _row in range(height):
        method = raw[offset]
        line = bytearray(raw[offset + 1 : offset + 1 + stride])
        offset += 1 + stride
        for index in range(stride):
            left = line[index - channels] if index >= channels else 0
            up = previous[index]
            corner = previous[index - channels] if index >= channels else 0
            if method == 1:
                line[index] = (line[index] + left) & 255
            elif method == 2:
                line[index] = (line[index] + up) & 255
            elif method == 3:
                line[index] = (line[index] + ((left + up) >> 1)) & 255
            elif method == 4:
                estimate = left + up - corner
                near_left, near_up, near_corner = (
                    abs(estimate - left),
                    abs(estimate - up),
                    abs(estimate - corner),
                )
                if near_left <= near_up and near_left <= near_corner:
                    predictor = left
                elif near_up <= near_corner:
                    predictor = up
                else:
                    predictor = corner
                line[index] = (line[index] + predictor) & 255
        previous = line
        if channels == 4:
            pixels += line
        else:
            for column in range(width):
                pixels += line[column * 3 : column * 3 + 3] + b"\xff"
    return width, height, bytes(pixels)


def _slot_pixels(slots: tuple[int, ...]) -> set[tuple[int, int]]:
    """Atlas pixel coordinates of every sub-cell of the given slots."""
    covered: set[tuple[int, int]] = set()
    for slot in slots:
        for column in range(4):
            x = 16 + 2 * (4 * (slot % 2) + column)
            y = 48 + 2 * (slot // 2)
            covered |= {(x + dx, y + dy) for dx in range(2) for dy in range(2)}
    return covered


def _digest(folder: Path) -> dict[str, str]:
    """SHA-256 of every file below ``folder`` by relative path (empty when it does not exist)."""
    result: dict[str, str] = {}
    if folder.is_dir():
        for path in sorted(folder.rglob("*")):
            if path.is_file():
                result[path.relative_to(folder).as_posix()] = hashlib.sha256(
                    path.read_bytes()
                ).hexdigest()
    return result


@unittest.skipUnless(_blender(), "Blender is not on PATH")
class SpeciesModeTest(unittest.TestCase):
    def setUp(self) -> None:
        self._temp = tempfile.TemporaryDirectory()
        self.addCleanup(self._temp.cleanup)
        self.temp = Path(self._temp.name)

    def _run(self, *arguments: str) -> subprocess.CompletedProcess[str]:
        command = [
            str(_blender()),
            "--background",
            "--python",
            str(SCRIPT),
            "--",
            *arguments,
        ]
        return subprocess.run(
            command,
            capture_output=True,
            text=True,
            cwd=ROOT,
            timeout=TIMEOUT_SECONDS,
            check=False,
        )

    def _committed(self) -> tuple[dict[str, str], dict[str, str]]:
        return _digest(ASSET_DIR), _digest(PARAMS_DIR)

    def _generate(self, species: str, folder: Path) -> subprocess.CompletedProcess[str]:
        folder.mkdir(parents=True, exist_ok=True)
        return self._run("--species", species, "--out", str(folder / f"{species}.glb"))

    def test_criterion_11_two_runs_for_each_species_give_identical_files(self) -> None:
        self.assertEqual(len(SPECIES), 15)
        for species in SPECIES:
            first = self.temp / f"{species}_a"
            second = self.temp / f"{species}_b"
            for folder in (first, second):
                result = self._generate(species, folder)
                self.assertEqual(result.returncode, 0, f"{species}: {result.stderr[-2000:]}")
            expected = {f"{species}.glb", f"{species}_mask.png", ATLAS}
            self.assertTrue(
                expected <= set(_digest(first)), f"{species}: wrote only {sorted(_digest(first))}"
            )
            for name in expected:
                data = (first / name).read_bytes()
                self.assertGreater(len(data), 0, f"{species}: {name} is empty")
                self.assertEqual(data, (second / name).read_bytes(), f"{species}: {name} differs")

    def test_criterion_11_generating_to_a_temporary_folder_leaves_committed_files_alone(
        self,
    ) -> None:
        before = self._committed()
        result = self._generate("neon_tetra", self.temp / "out")
        self.assertEqual(result.returncode, 0, result.stderr[-2000:])
        self.assertEqual(self._committed(), before)

    def test_criterion_11_an_unknown_species_id_fails_names_it_and_changes_nothing(self) -> None:
        before = self._committed()
        result = self._generate("no_such_fish", self.temp / "out")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn(PREFIX, result.stderr)
        self.assertIn("no_such_fish", result.stderr)
        self.assertEqual(self._committed(), before)
        self.assertEqual(_digest(self.temp / "out"), {})

    def test_criterion_11_a_missing_params_file_fails_names_it_and_changes_nothing(self) -> None:
        before = self._committed()
        missing = self.temp / "missing_params.json"
        out = self.temp / "out"
        out.mkdir()
        result = self._run(
            "--species", "neon_tetra", "--params", str(missing), "--out", str(out / "neon_tetra.glb")
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertIn(PREFIX, result.stderr)
        self.assertIn("missing_params.json", result.stderr)
        self.assertEqual(self._committed(), before)
        self.assertEqual(_digest(out), {})

    def test_criterion_11_an_unknown_key_in_the_params_fails_names_it_and_changes_nothing(
        self,
    ) -> None:
        before = self._committed()
        source = PARAMS_DIR / "neon_tetra.json"
        self.assertTrue(source.is_file(), f"{source} is missing")
        data = json.loads(source.read_text(encoding="utf-8"))
        data["bogus_key_for_test"] = 1
        broken = self.temp / "broken_params.json"
        broken.write_text(json.dumps(data), encoding="utf-8")
        out = self.temp / "out"
        out.mkdir()
        result = self._run(
            "--species", "neon_tetra", "--params", str(broken), "--out", str(out / "neon_tetra.glb")
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertIn(PREFIX, result.stderr)
        self.assertIn("bogus_key_for_test", result.stderr)
        self.assertEqual(self._committed(), before)
        self.assertEqual(_digest(out), {})

    def test_179_all_with_out_dir_twice_gives_identical_files(self) -> None:
        folders = [self.temp / "all_a", self.temp / "all_b"]
        for folder in folders:
            result = self._run("--all", "--out-dir", str(folder))
            self.assertEqual(result.returncode, 0, result.stderr[-2000:])
        first, second = (_digest(folder) for folder in folders)
        for species in SPECIES:
            for name in (f"{species}.glb", f"{species}_mask.png"):
                self.assertIn(name, first, f"--all did not write {name}")
        self.assertEqual(first, second, "two --all runs differ")

    def test_181_ac15_all_writes_one_glb_and_one_mask_for_each_of_the_15_species(self) -> None:
        out = self.temp / "all"
        result = self._run("--all", "--out-dir", str(out))
        self.assertEqual(result.returncode, 0, result.stderr[-2000:])
        written = _digest(out)
        self.assertEqual(
            sorted(name for name in written if name.endswith(".glb")),
            sorted(f"{species}.glb" for species in SPECIES),
        )
        self.assertEqual(
            sorted(name for name in written if name.endswith("_mask.png")),
            sorted(f"{species}_mask.png" for species in SPECIES),
        )

    def test_181_ac15_each_new_species_has_its_parameter_file(self) -> None:
        for species in BATCH3:
            self.assertTrue((PARAMS_DIR / f"{species}.json").is_file(), f"{species}: no params")

    def test_181_ac15_an_unknown_key_in_a_new_params_file_fails_names_it_and_changes_nothing(
        self,
    ) -> None:
        for species in BATCH3:
            before = self._committed()
            source = PARAMS_DIR / f"{species}.json"
            self.assertTrue(source.is_file(), f"{source} is missing")
            data = json.loads(source.read_text(encoding="utf-8"))
            data["bogus_key_for_test"] = 1
            broken = self.temp / f"{species}_broken.json"
            broken.write_text(json.dumps(data), encoding="utf-8")
            out = self.temp / f"{species}_out"
            out.mkdir()
            result = self._run(
                "--species", species, "--params", str(broken), "--out", str(out / f"{species}.glb")
            )
            self.assertNotEqual(result.returncode, 0, species)
            self.assertIn(PREFIX, result.stderr)
            self.assertIn("bogus_key_for_test", result.stderr)
            self.assertEqual(self._committed(), before)
            self.assertEqual(_digest(out), {})

    def test_179_all_conflicts_with_species_params_and_out(self) -> None:
        before = self._committed()
        for extra in (
            ("--species", "guppy"),
            ("--params", str(self.temp / "p.json")),
            ("--out", str(self.temp / "x.glb")),
        ):
            result = self._run("--all", "--out-dir", str(self.temp / "o"), *extra)
            self.assertEqual(result.returncode, 1, f"{extra}: {result.stderr[-1000:]}")
            self.assertIn(PREFIX, result.stderr)
            self.assertIn(extra[0], result.stderr, f"{extra[0]} not named in the conflict")
        self.assertEqual(self._committed(), before)

    def test_181_ac27_all_reproduces_the_eleven_earlier_species_files(self) -> None:
        out = self.temp / "all"
        result = self._run("--all", "--out-dir", str(out))
        self.assertEqual(result.returncode, 0, result.stderr[-2000:])
        for species in EARLIER:
            mask = f"{species}_mask.png"
            self.assertTrue((out / mask).is_file(), f"{species}: {mask} not written")
            self.assertEqual(
                (out / mask).read_bytes(),
                (ASSET_DIR / mask).read_bytes(),
                f"{species}: {mask} differs from the committed file",
            )
            name = f"{species}.glb"
            self.assertTrue((out / name).is_file(), f"{species}: {name} not written")
            ok, why = glb_compare.same(out / name, ASSET_DIR / name)
            self.assertTrue(ok, f"{species}: {name} differs from the committed file: {why}")

    def test_181_ac27_all_leaves_the_earlier_atlas_pixels_as_on_develop(self) -> None:
        """Only the 16 sub-cells of slots 8 to 11 may differ from develop 2cfba5f (AC 27).

        The develop atlas is pinned by the SHA-256 of its RGBA8 data with those sub-cells cleared
        to transparent black (the same value the GdUnit test test_fish_atlas_layout.gd pins).
        """
        out = self.temp / "all"
        result = self._run("--all", "--out-dir", str(out))
        self.assertEqual(result.returncode, 0, result.stderr[-2000:])
        self.assertTrue((out / ATLAS).is_file(), f"--all did not write {ATLAS}")
        width, height, built = _png_pixels((out / ATLAS).read_bytes())
        self.assertEqual((width, height), (64, 64), "the atlas size changed")
        free = _slot_pixels(BATCH3_SLOTS)
        rest = bytearray(built)
        for x, y in free:
            index = (y * width + x) * 4
            rest[index : index + 4] = bytes(4)
        self.assertEqual(
            hashlib.sha256(bytes(rest)).hexdigest(),
            DEVELOP_REST_HASH,
            "an atlas pixel outside the slots 8 to 11 differs from develop",
        )
        placeholder = bytes((128, 128, 128, 255))
        for x, y in sorted(free):
            index = (y * width + x) * 4
            self.assertNotEqual(
                built[index : index + 4], placeholder, f"slot pixel ({x}, {y}) is still the placeholder"
            )

    def test_181_ac15_each_new_species_alone_twice_is_identical_and_writes_its_files(self) -> None:
        for species in BATCH3:
            first = self.temp / f"{species}_one"
            second = self.temp / f"{species}_two"
            for folder in (first, second):
                result = self._generate(species, folder)
                self.assertEqual(result.returncode, 0, f"{species}: {result.stderr[-2000:]}")
            for name in (f"{species}.glb", f"{species}_mask.png", ATLAS):
                self.assertTrue((first / name).is_file(), f"{species}: {name} not written")
                self.assertEqual((first / name).read_bytes(), (second / name).read_bytes(), name)

    def test_181_ac15_a_missing_params_file_of_a_new_species_fails_and_names_it(self) -> None:
        before = self._committed()
        for species in BATCH3:
            missing = self.temp / f"{species}_missing.json"
            out = self.temp / f"{species}_out"
            out.mkdir()
            result = self._run(
                "--species", species, "--params", str(missing), "--out", str(out / f"{species}.glb")
            )
            self.assertNotEqual(result.returncode, 0, species)
            self.assertIn(PREFIX, result.stderr)
            self.assertIn(f"{species}_missing.json", result.stderr)
            self.assertEqual(_digest(out), {})
        self.assertEqual(self._committed(), before)

    def test_181_ac27_all_leaves_the_earlier_files_of_the_asset_folder_alone(self) -> None:
        before = self._committed()
        result = self._run("--all", "--out-dir", str(self.temp / "all"))
        self.assertEqual(result.returncode, 0, result.stderr[-2000:])
        self.assertEqual(self._committed(), before)

    def test_179_ac22_a_bad_kind_exits_non_zero_names_the_key_and_changes_nothing(self) -> None:
        before = self._committed()
        source = PARAMS_DIR / "guppy.json"
        self.assertTrue(source.is_file(), f"{source} is missing")
        data = json.loads(source.read_text(encoding="utf-8"))
        data["body"]["kind"] = "no_such_kind"
        broken = self.temp / "broken_kind.json"
        broken.write_text(json.dumps(data), encoding="utf-8")
        out = self.temp / "out"
        out.mkdir()
        result = self._run(
            "--species", "guppy", "--params", str(broken), "--out", str(out / "guppy.glb")
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertIn(PREFIX, result.stderr)
        self.assertIn("body.kind", result.stderr)
        self.assertEqual(self._committed(), before)
        self.assertEqual(_digest(out), {})

    def test_criterion_11_the_proof_default_still_needs_no_species(self) -> None:
        """The #21 interface (--params, --out, no --species) is unchanged: proof files stay put."""
        before = self._committed()
        out = self.temp / "proof"
        out.mkdir()
        result = self._run("--out", str(out / "proof_fish.glb"))
        self.assertEqual(result.returncode, 0, result.stderr[-2000:])
        self.assertEqual(self._committed(), before)
        self.assertTrue((out / "proof_fish.glb").is_file())


if __name__ == "__main__":
    unittest.main()
