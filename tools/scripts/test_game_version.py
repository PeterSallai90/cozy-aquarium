"""Tests for tools/scripts/game_version.py (issue #204, ADR 0017).

Pure logic only: GitHub data is injected through Snapshot and function arguments, there is no
network. The module is imported lazily so that each test fails on its own while it is missing.
"""

import importlib
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "tools" / "scripts" / "game_version.py"
VERSION_FILE = ROOT / "game" / "version.cfg"
PRESETS = ROOT / "game" / "export_presets.cfg"


def gv():
    return importlib.import_module("game_version")


def v(text: str):
    return gv().parse_version(text)


def snap(develop=None, open_prs=None, closed_prs=None, playtest=None):
    return gv().Snapshot(
        develop=v(develop) if develop else None,
        open_prs={n: (v(t) if t else None) for n, t in (open_prs or {}).items()},
        closed_prs={n: (v(t) if t else None) for n, t in (closed_prs or {}).items()},
        playtest=[v(t) for t in (playtest or [])],
    )


def cfg(value_line: str) -> str:
    return f"; comment\n[version]\n{value_line}\n"


class ParseVersionTest(unittest.TestCase):
    def test_valid_values_parse(self) -> None:
        for text in ("0.0.0", "0.0.1", "1.2.3", "0.1.0", "10.20.30", "0.0.10"):
            with self.subTest(text=text):
                parsed = v(text)
                self.assertIsNotNone(parsed)
                self.assertEqual(str(parsed), text)

    def test_invalid_values_are_rejected(self) -> None:
        for text in ("1.2.3-beta", "01.2.3", "1.02.3", "1.2.03", "1.2", "1", "", "a.b.c", "1.2.3.4",
                     " 1.2.3", "1.2.3 ", "v1.2.3", "1.2.3\n", "-1.2.3"):
            with self.subTest(text=text):
                self.assertIsNone(v(text))

    def test_fields_and_numeric_order(self) -> None:
        parsed = v("1.2.3")
        self.assertEqual((parsed.major, parsed.minor, parsed.patch), (1, 2, 3))
        self.assertGreater(v("0.0.10"), v("0.0.9"))
        self.assertGreater(v("0.1.0"), v("0.0.99"))
        self.assertGreater(v("1.0.0"), v("0.99.99"))


class ReadVersionTextTest(unittest.TestCase):
    """AC 1: the format check."""

    def test_valid_file_passes(self) -> None:
        version, reason = gv().read_version_text(cfg('number="0.0.1"'))
        self.assertEqual(str(version), "0.0.1")
        self.assertEqual(reason, "")

    def test_missing_file_fails(self) -> None:
        version, reason = gv().read_version_text(None)
        self.assertIsNone(version)
        self.assertIn("missing file", reason)

    def test_missing_key_or_section_fails(self) -> None:
        for text in (
            "[version]\n",
            '[version]\nother="0.0.1"\n',
            'number="0.0.1"\n',
            '[other]\nnumber="0.0.1"\n',
            "",
        ):
            with self.subTest(text=text):
                version, reason = gv().read_version_text(text)
                self.assertIsNone(version)
                self.assertIn("missing [version] number", reason)

    def test_malformed_values_fail_with_the_value_in_the_reason(self) -> None:
        for value in ("1.2.3-beta", "01.2.3", "1.2"):
            with self.subTest(value=value):
                version, reason = gv().read_version_text(cfg(f'number="{value}"'))
                self.assertIsNone(version)
                self.assertIn("not MAJOR.MINOR.PATCH", reason)
                self.assertIn(value, reason)

    def test_unquoted_value_fails(self) -> None:
        version, reason = gv().read_version_text(cfg("number=0.0.1"))
        self.assertIsNone(version)
        self.assertNotEqual(reason, "")


class CheckFormatCliTest(unittest.TestCase):
    """AC 1 through the command line: exit code 1 and a message that names the file."""

    def run_check(self, text: str | None) -> subprocess.CompletedProcess:
        self.assertTrue(SCRIPT.exists(), "tools/scripts/game_version.py does not exist")
        with tempfile.TemporaryDirectory() as tmp:
            target = Path(tmp) / "game" / "version.cfg"
            target.parent.mkdir()
            if text is not None:
                target.write_bytes(text.encode("utf-8"))
            return subprocess.run(
                [sys.executable, str(SCRIPT), "check-format", "game/version.cfg"],
                cwd=tmp,
                capture_output=True,
                text=True,
                check=False,
            )

    def test_valid_file_exits_zero(self) -> None:
        result = self.run_check(cfg('number="0.0.1"'))
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_invalid_files_exit_one_and_name_the_file(self) -> None:
        cases = {
            "missing file": None,
            "missing key": "[version]\n",
            "suffix": cfg('number="1.2.3-beta"'),
            "leading zero": cfg('number="01.2.3"'),
            "two parts": cfg('number="1.2"'),
            "unquoted": cfg("number=0.0.1"),
        }
        for label, text in cases.items():
            with self.subTest(case=label):
                result = self.run_check(text)
                self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
                self.assertIn("game/version.cfg", result.stdout + result.stderr)

    def test_default_path_checks_the_committed_file(self) -> None:
        self.assertTrue(SCRIPT.exists(), "tools/scripts/game_version.py does not exist")
        result = subprocess.run(
            [sys.executable, str(SCRIPT), "check-format"],
            cwd=ROOT,
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_setup_error_exits_two_when_gh_is_missing(self) -> None:
        # bump needs the gh CLI; with no gh on PATH it must stop with exit code 2 and leave
        # the file alone.
        self.assertTrue(SCRIPT.exists(), "tools/scripts/game_version.py does not exist")
        before = VERSION_FILE.read_bytes() if VERSION_FILE.exists() else None
        with tempfile.TemporaryDirectory() as empty:
            env = dict(os.environ, PATH=empty)
            env.pop("GITHUB_REPOSITORY", None)
            result = subprocess.run(
                [sys.executable, str(SCRIPT), "bump"],
                cwd=ROOT,
                env=env,
                capture_output=True,
                text=True,
                check=False,
            )
        self.assertEqual(result.returncode, 2, result.stdout + result.stderr)
        after = VERSION_FILE.read_bytes() if VERSION_FILE.exists() else None
        self.assertEqual(before, after)


class CommittedVersionFileTest(unittest.TestCase):
    """The file this pull request creates: 0.0.1, exact three-line form, UTF-8, LF."""

    def test_file_exists_and_is_valid(self) -> None:
        self.assertTrue(VERSION_FILE.exists(), "game/version.cfg does not exist")
        version, reason = gv().read_version_text(VERSION_FILE.read_text(encoding="utf-8"))
        self.assertIsNotNone(version, reason)

    def test_file_has_lf_endings_and_a_trailing_newline(self) -> None:
        self.assertTrue(VERSION_FILE.exists(), "game/version.cfg does not exist")
        raw = VERSION_FILE.read_bytes()
        self.assertNotIn(b"\r", raw)
        self.assertTrue(raw.endswith(b"\n"))
        self.assertFalse(raw.endswith(b"\n\n"))
        raw.decode("utf-8")

    def test_file_is_a_comment_the_section_and_the_number(self) -> None:
        self.assertTrue(VERSION_FILE.exists(), "game/version.cfg does not exist")
        lines = VERSION_FILE.read_text(encoding="utf-8").split("\n")
        self.assertEqual(len(lines), 4, lines)  # three lines and the empty tail
        self.assertTrue(lines[0].startswith(";"))
        self.assertEqual(lines[1], "[version]")
        self.assertRegex(lines[2], r'^number="(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)"$')


class CheckPrTest(unittest.TestCase):
    """AC 4, 5, 6, 7 (the failing check), 12, 13."""

    def check(self, own, develop, others=None, own_pr=10):
        open_prs = {n: (v(t) if t else None) for n, t in (others or {}).items()}
        return gv().check_pr(v(own) if own else None, own_pr, v(develop) if develop else None, open_prs)

    def test_ac4_missing_develop_file_counts_as_zero(self) -> None:
        self.assertEqual(self.check("0.0.1", None), [])

    def test_ac4_zero_zero_zero_fails_against_a_missing_develop_file(self) -> None:
        self.assertNotEqual(self.check("0.0.0", None), [])

    def test_ac5_numeric_comparison(self) -> None:
        self.assertEqual(self.check("0.0.10", "0.0.9"), [])
        for own in ("0.0.9", "0.0.8"):
            with self.subTest(own=own):
                errors = self.check(own, "0.0.9")
                self.assertNotEqual(errors, [])
                self.assertIn("not above develop", errors[0])
                self.assertIn("0.0.9", errors[0])

    def test_ac6_same_version_as_another_open_pull_request_fails_on_either(self) -> None:
        on_a = self.check("0.0.2", "0.0.1", {11: "0.0.2"}, own_pr=10)
        on_b = self.check("0.0.2", "0.0.1", {10: "0.0.2"}, own_pr=11)
        self.assertTrue(any("same version as #11" in m for m in on_a), on_a)
        self.assertTrue(any("same version as #10" in m for m in on_b), on_b)

    def test_ac6_one_message_per_colliding_pull_request(self) -> None:
        errors = self.check("0.0.2", "0.0.1", {11: "0.0.2", 12: "0.0.2", 13: "0.0.3"})
        self.assertEqual(len(errors), 2, errors)
        self.assertTrue(any("#11" in m for m in errors))
        self.assertTrue(any("#12" in m for m in errors))
        self.assertFalse(any("#13" in m for m in errors))

    def test_ac6_own_entry_and_unreadable_versions_are_ignored(self) -> None:
        self.assertEqual(self.check("0.0.2", "0.0.1", {10: "0.0.2", 11: None}, own_pr=10), [])

    def test_ac7_stale_pull_request_fails(self) -> None:
        errors = self.check("0.0.2", "0.0.3")
        self.assertNotEqual(errors, [])
        self.assertIn("not above develop", errors[0])

    def test_ac12_equal_to_develop_fails_and_there_is_no_exemption(self) -> None:
        self.assertNotEqual(self.check("0.0.5", "0.0.5"), [])
        import inspect

        parameters = list(inspect.signature(gv().check_pr).parameters)
        self.assertEqual(parameters, ["own", "own_pr", "develop", "open_prs"])

    def test_ac13_release_prep_jump_passes_and_next_bump_follows(self) -> None:
        self.assertEqual(self.check("0.1.0", "0.0.57"), [])
        self.assertEqual(str(gv().next_bump(snap(develop="0.1.0"))), "0.1.1")

    def test_missing_or_invalid_own_value_is_an_error(self) -> None:
        self.assertNotEqual(self.check(None, "0.0.1"), [])
        self.assertNotEqual(self.check(None, None), [])


class CheckPushTest(unittest.TestCase):
    """AC 14: the backstop on develop."""

    def test_unchanged_or_lower_version_fails(self) -> None:
        self.assertNotEqual(gv().check_push(v("0.0.3"), v("0.0.3")), [])
        self.assertNotEqual(gv().check_push(v("0.0.3"), v("0.0.2")), [])

    def test_higher_version_passes(self) -> None:
        self.assertEqual(gv().check_push(v("0.0.3"), v("0.0.4")), [])
        self.assertEqual(gv().check_push(v("0.0.9"), v("0.0.10")), [])

    def test_missing_before_counts_as_zero(self) -> None:
        self.assertEqual(gv().check_push(None, v("0.0.1")), [])
        self.assertNotEqual(gv().check_push(None, v("0.0.0")), [])

    def test_missing_or_invalid_after_fails(self) -> None:
        self.assertNotEqual(gv().check_push(v("0.0.1"), None), [])


class NextBumpTest(unittest.TestCase):
    """AC 8, 9, 10: the number a new owner build gets."""

    def test_highest_in_use_ignores_unreadable_entries(self) -> None:
        s = snap(develop="0.0.1", open_prs={1: None, 2: "0.0.4"}, closed_prs={3: None}, playtest=["0.0.2"])
        self.assertEqual(str(gv().highest_in_use(s)), "0.0.4")

    def test_highest_in_use_of_an_empty_snapshot_is_zero(self) -> None:
        self.assertEqual(str(gv().highest_in_use(snap())), "0.0.0")

    def test_highest_in_use_counts_every_source(self) -> None:
        self.assertEqual(str(gv().highest_in_use(snap(develop="0.0.7"))), "0.0.7")
        self.assertEqual(str(gv().highest_in_use(snap(closed_prs={4: "0.0.8"}))), "0.0.8")
        self.assertEqual(str(gv().highest_in_use(snap(playtest=["0.0.9"]))), "0.0.9")

    def test_ac8_develop_and_open_pull_request(self) -> None:
        s = snap(develop="0.0.3", open_prs={7: "0.0.5"})
        self.assertEqual(str(gv().next_bump(s)), "0.0.6")

    def test_ac8_missing_develop_file_bumps_to_zero_zero_one(self) -> None:
        self.assertEqual(str(gv().next_bump(snap())), "0.0.1")

    def test_numeric_not_textual_order(self) -> None:
        self.assertEqual(str(gv().next_bump(snap(develop="0.0.9"))), "0.0.10")

    def test_ac9_closed_pull_request_number_is_not_given_out_again(self) -> None:
        # A was tested at 0.0.2, closed, and a force-push removed 0.0.2 from its head.
        s = snap(develop="0.0.1", closed_prs={5: None}, playtest=["0.0.2"])
        self.assertGreaterEqual(gv().next_bump(s), v("0.0.3"))

    def test_ac9_closed_head_still_counts(self) -> None:
        s = snap(develop="0.0.1", closed_prs={5: "0.0.4"})
        self.assertGreaterEqual(gv().next_bump(s), v("0.0.5"))

    def test_ac10_fix_round_differs_from_every_open_value(self) -> None:
        s = snap(develop="0.0.0", open_prs={5: "0.0.1", 6: "0.0.2"})
        bumped = gv().next_bump(s)
        self.assertEqual(str(bumped), "0.0.3")
        for other in s.open_prs.values():
            self.assertNotEqual(bumped, other)

    def test_ac10_own_pushed_head_is_raised_by_one(self) -> None:
        s = snap(develop="0.0.0", open_prs={5: "0.0.1"})
        self.assertEqual(str(gv().next_bump(s)), "0.0.2")


class RepairTest(unittest.TestCase):
    """AC 7: repair keeps a good number and replaces a stale or colliding one."""

    def test_ac7_stale_number_becomes_the_next_bump_and_repair_is_idempotent(self) -> None:
        s = snap(develop="0.0.3", open_prs={20: "0.0.2"})
        fixed = gv().repair(v("0.0.2"), 20, s)
        self.assertEqual(str(fixed), "0.0.4")
        # The same pull request is now pushed at 0.0.4 and repair runs again.
        again = snap(develop="0.0.3", open_prs={20: "0.0.4"})
        self.assertEqual(str(gv().repair(fixed, 20, again)), "0.0.4")

    def test_valid_number_is_kept(self) -> None:
        s = snap(develop="0.0.3", open_prs={20: "0.0.5"})
        self.assertEqual(str(gv().repair(v("0.0.5"), 20, s)), "0.0.5")

    def test_number_equal_to_another_open_pull_request_is_replaced(self) -> None:
        s = snap(develop="0.0.1", open_prs={20: "0.0.2", 21: "0.0.2"})
        fixed = gv().repair(v("0.0.2"), 20, s)
        self.assertGreater(fixed, v("0.0.2"))
        self.assertNotEqual(fixed, v("0.0.2"))

    def test_own_open_entry_is_not_a_collision(self) -> None:
        s = snap(develop="0.0.1", open_prs={20: "0.0.2"})
        self.assertEqual(str(gv().repair(v("0.0.2"), 20, s)), "0.0.2")

    def test_no_pull_request_yet_keeps_a_number_above_develop(self) -> None:
        s = snap(develop="0.0.1", open_prs={21: "0.0.3"})
        self.assertEqual(str(gv().repair(v("0.0.2"), None, s)), "0.0.2")

    def test_missing_current_value_gets_the_next_bump(self) -> None:
        s = snap(develop="0.0.3")
        self.assertEqual(str(gv().repair(None, None, s)), "0.0.4")

    def test_equal_to_develop_is_replaced(self) -> None:
        s = snap(develop="0.0.3")
        self.assertEqual(str(gv().repair(v("0.0.3"), None, s)), "0.0.4")

    def test_missing_develop_counts_as_zero(self) -> None:
        self.assertEqual(str(gv().repair(v("0.0.1"), None, snap())), "0.0.1")


class PlaytestVersionTest(unittest.TestCase):
    """Only the owner's or the orchestrator's exact comment counts."""

    def pv(self, body: str, assoc: str = "OWNER", user_type: str = "User"):
        return gv().playtest_version(body, assoc, user_type)

    def test_exact_first_line_from_a_trusted_account(self) -> None:
        for assoc in ("OWNER", "MEMBER", "COLLABORATOR"):
            with self.subTest(assoc=assoc):
                self.assertEqual(str(self.pv("Playtest version: 0.0.2", assoc)), "0.0.2")

    def test_trailing_spaces_and_more_lines_are_allowed(self) -> None:
        self.assertEqual(str(self.pv("Playtest version: 0.0.2   \nPlease test the tank.")), "0.0.2")

    def test_untrusted_associations_are_ignored(self) -> None:
        for assoc in ("NONE", "CONTRIBUTOR", "FIRST_TIME_CONTRIBUTOR", "FIRST_TIMER", ""):
            with self.subTest(assoc=assoc):
                self.assertIsNone(self.pv("Playtest version: 0.0.2", assoc))

    def test_bots_are_ignored(self) -> None:
        self.assertIsNone(self.pv("Playtest version: 0.0.2", "OWNER", "Bot"))

    def test_other_shapes_are_ignored(self) -> None:
        for body in (
            "> Playtest version: 0.0.2",
            " Playtest version: 0.0.2",
            "\tPlaytest version: 0.0.2",
            "Hello\nPlaytest version: 0.0.2",
            "\nPlaytest version: 0.0.2",
            "Playtest version: 1.2",
            "Playtest version: 01.2.3",
            "Playtest version: 1.2.3-beta",
            "Playtest version:0.0.2",
            "playtest version: 0.0.2",
            "Playtest version: 0.0.2 now",
            "",
        ):
            with self.subTest(body=body):
                self.assertIsNone(self.pv(body))


PRESET = """[preset.0]

name="Windows Desktop"
platform="Windows Desktop"
include_filter="version.cfg"

[preset.0.options]

binary_format/embed_pck=true
application/modify_resources=false
application/icon=""
application/file_version=""
application/product_version=""
application/product_name="Cozy Aquarium"

[preset.1]

name="Linux"
platform="Linux"

[preset.1.options]

application/modify_resources=false
application/file_version=""
application/product_version=""

[preset.2]

name="macOS"

[preset.2.options]

application/file_version=""
"""


def sections(text: str) -> dict[str, list[str]]:
    result: dict[str, list[str]] = {}
    current = ""
    for line in text.split("\n"):
        if line.startswith("[") and line.endswith("]"):
            current = line
            result[current] = []
        else:
            result.setdefault(current, []).append(line)
    return result


class StampPresetTest(unittest.TestCase):
    def test_windows_options_get_the_three_keys(self) -> None:
        out = sections(gv().stamp_preset(PRESET, v("1.2.3")))["[preset.0.options]"]
        self.assertIn("application/modify_resources=true", out)
        self.assertIn('application/file_version="1.2.3.0"', out)
        self.assertIn('application/product_version="1.2.3.0"', out)

    def test_other_windows_lines_and_other_presets_are_untouched(self) -> None:
        before = sections(PRESET)
        after = sections(gv().stamp_preset(PRESET, v("1.2.3")))
        self.assertEqual(list(before), list(after))
        for name in before:
            if name != "[preset.0.options]":
                self.assertEqual(before[name], after[name], name)
        for line in ("binary_format/embed_pck=true", 'application/icon=""',
                     'application/product_name="Cozy Aquarium"'):
            self.assertIn(line, after["[preset.0.options]"])

    def test_keys_are_set_once_not_duplicated(self) -> None:
        out = gv().stamp_preset(PRESET, v("0.0.1"))
        self.assertEqual(out.count("application/file_version="), 3)  # one per preset, none added
        self.assertEqual(sections(out)["[preset.0.options]"].count('application/file_version="0.0.1.0"'), 1)

    def test_stamping_twice_gives_the_same_text(self) -> None:
        once = gv().stamp_preset(PRESET, v("0.0.1"))
        self.assertEqual(gv().stamp_preset(once, v("0.0.1")), once)

    def test_real_presets_file_gets_only_windows_lines_changed(self) -> None:
        text = PRESETS.read_text(encoding="utf-8")
        out = gv().stamp_preset(text, v("0.0.1"))
        before, after = sections(text), sections(out)
        self.assertEqual(list(before), list(after))
        for name in before:
            if name != "[preset.0.options]":
                self.assertEqual(before[name], after[name], name)


if __name__ == "__main__":
    unittest.main()
