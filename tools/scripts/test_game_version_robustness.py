"""Robustness tests for tools/scripts/game_version.py (issue #204 review): paths, git errors and
malformed API data. No network."""

import importlib
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "tools" / "scripts" / "game_version.py"


def gv():
    return importlib.import_module("game_version")


class PathsTest(unittest.TestCase):
    def test_default_path_is_the_repository_file_not_the_working_folder(self) -> None:
        self.assertEqual(gv().VERSION_PATH, ROOT / "game" / "version.cfg")

    def test_check_format_default_works_from_another_folder(self) -> None:
        result = subprocess.run(
            [sys.executable, str(SCRIPT), "check-format"],
            cwd=ROOT / "game",
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_write_version_never_creates_folders(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            target = Path(tmp) / "missing" / "version.cfg"
            with mock.patch.object(gv(), "VERSION_PATH", target):
                with self.assertRaises(OSError):
                    gv().write_version(gv().Version(0, 0, 1))
            self.assertFalse(target.parent.exists())


class GitErrorsTest(unittest.TestCase):
    def test_git_missing_is_a_setup_error(self) -> None:
        with mock.patch.object(gv().subprocess, "run", side_effect=FileNotFoundError("git")):
            with self.assertRaises(gv().SetupError):
                gv().version_in_commit("a" * 40)

    def test_not_a_checkout_is_a_setup_error(self) -> None:
        failed = subprocess.CompletedProcess([], 128, "", "fatal: not a git repository")
        with mock.patch.object(gv().subprocess, "run", return_value=failed):
            with self.assertRaises(gv().SetupError):
                gv().version_in_commit("a" * 40)

    def test_all_zero_sha_is_no_version(self) -> None:
        self.assertIsNone(gv().version_in_commit("0" * 40))

    def test_unknown_commit_is_no_version(self) -> None:
        self.assertIsNone(gv().version_in_commit("1" * 40))

    def test_existing_commit_without_the_file_is_no_version(self) -> None:
        first = subprocess.run(
            ["git", "rev-list", "--max-parents=0", "HEAD"],
            cwd=ROOT,
            capture_output=True,
            text=True,
            check=False,
        )
        if first.returncode != 0 or not first.stdout.strip():
            self.skipTest("no git history available")
        root_commit = first.stdout.split()[0]
        has_file = subprocess.run(
            ["git", "cat-file", "-e", f"{root_commit}:game/version.cfg"],
            cwd=ROOT,
            capture_output=True,
            check=False,
        )
        if has_file.returncode == 0:
            self.skipTest("root commit has the file")
        self.assertIsNone(gv().version_in_commit(root_commit))


class MalformedDataTest(unittest.TestCase):
    def run_main(self, argv: list[str], **env) -> int:
        with mock.patch.dict(os.environ, {"GITHUB_REPOSITORY": "o/r", **env}):
            return gv().main(argv)

    def test_invalid_json_from_gh_exits_two(self) -> None:
        bad = subprocess.CompletedProcess([], 0, "not json", "")
        with mock.patch.object(gv().GhSource, "_run", return_value=bad):
            self.assertEqual(self.run_main(["bump"]), 2)

    def test_pull_request_without_head_ref_exits_two_in_repair(self) -> None:
        source = mock.Mock()
        source.open_pulls.return_value = [{"number": 1}]
        source.develop_version.return_value = None
        source.head_version.return_value = None
        source.closed_unmerged_pulls.return_value = []
        source.playtest_versions.return_value = []
        with mock.patch.object(gv(), "GhSource", return_value=source):
            with mock.patch.object(gv(), "git", return_value="branch\n"):
                self.assertEqual(self.run_main(["repair"]), 2)


if __name__ == "__main__":
    unittest.main()
