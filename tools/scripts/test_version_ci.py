"""Static checks for the version wiring (issue #204, ADR 0017).

ci.yml gets the version steps in the lint job, the export stamp and the build check; the owner
gate must not list game/version.cfg; the export must include the file.
"""

import fnmatch
import re
import unittest
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[2]
CI = ROOT / ".github" / "workflows" / "ci.yml"
LABELER = ROOT / ".github" / "labeler.yml"
PRESETS = ROOT / "game" / "export_presets.cfg"


def ci_doc() -> dict:
    with CI.open(encoding="utf-8") as handle:
        return yaml.safe_load(handle)


def steps(job: str) -> list[dict]:
    return ci_doc()["jobs"][job]["steps"]


def step_with(job: str, command: str) -> dict:
    for step in steps(job):
        if command in str(step.get("run", "")):
            return step
    raise AssertionError(f"job {job} has no step running {command!r}")


def index_of(job: str, command: str) -> int:
    for number, step in enumerate(steps(job)):
        if command in str(step.get("run", "")):
            return number
    raise AssertionError(f"job {job} has no step running {command!r}")


class LintJobTest(unittest.TestCase):
    def test_check_format_step_runs_on_every_event_and_even_after_a_failure(self) -> None:
        step = step_with("lint", "game_version.py check-format")
        condition = str(step.get("if", ""))
        self.assertIn("always()", condition)
        self.assertNotIn("event_name", condition)

    def test_check_pr_step_runs_for_pull_requests_into_develop_only(self) -> None:
        step = step_with("lint", "game_version.py check-pr")
        condition = str(step["if"])
        self.assertIn("always()", condition)
        self.assertIn("github.event_name == 'pull_request'", condition)
        self.assertIn("github.base_ref == 'develop'", condition)
        self.assertIn("--pr ${{ github.event.pull_request.number }}", step["run"])
        self.assertEqual(step["env"]["GH_TOKEN"], "${{ github.token }}")

    def test_check_push_step_runs_for_pushes_to_develop_only(self) -> None:
        step = step_with("lint", "game_version.py check-push")
        condition = str(step["if"])
        self.assertIn("always()", condition)
        self.assertIn("github.event_name == 'push'", condition)
        self.assertIn("github.ref == 'refs/heads/develop'", condition)
        run = str(step["run"])
        self.assertIn("--before ${{ github.event.before }}", run)
        self.assertIn("--after ${{ github.sha }}", run)
        self.assertIn("git fetch", run)

    def test_version_steps_come_after_the_existing_lint_steps(self) -> None:
        last_existing = index_of("lint", "python -m unittest discover")
        for command in ("check-format", "check-pr", "check-push"):
            with self.subTest(command=command):
                self.assertGreater(index_of("lint", f"game_version.py {command}"), last_existing)

    def test_lint_job_permissions_are_the_least_needed(self) -> None:
        permissions = ci_doc()["jobs"]["lint"]["permissions"]
        self.assertEqual(permissions, {"contents": "read", "pull-requests": "read"})

    def test_workflow_level_permissions_stay_read_only(self) -> None:
        self.assertEqual(ci_doc()["permissions"], {"contents": "read"})

    def test_no_pull_request_target_anywhere_in_ci(self) -> None:
        self.assertNotIn("pull_request_target", CI.read_text(encoding="utf-8"))

    def test_existing_job_names_and_dependencies_are_kept(self) -> None:
        jobs = ci_doc()["jobs"]
        self.assertEqual(list(jobs), ["lint", "test", "build-windows", "smoke-windows"])
        self.assertEqual(jobs["test"]["needs"], "lint")
        self.assertEqual(jobs["build-windows"]["needs"], "test")
        self.assertEqual(jobs["smoke-windows"]["needs"], "build-windows")

    def test_existing_lint_steps_are_kept(self) -> None:
        for command in ("gdformat --check game", "gdlint game", "check_translations.py",
                        "check_asset_licenses.py", "python -m unittest discover"):
            with self.subTest(command=command):
                step_with("lint", command)


class BuildJobsTest(unittest.TestCase):
    def test_windows_preset_is_stamped_before_the_export(self) -> None:
        stamp = index_of("build-windows", "game_version.py stamp-preset game/export_presets.cfg")
        export = index_of("build-windows", "--export-release")
        self.assertLess(stamp, export)

    def test_smoke_job_checks_the_version_after_the_boot(self) -> None:
        names = [str(step.get("name", "")) for step in steps("smoke-windows")]
        boot = names.index("Boot exported build")
        check = names.index("Check the version in the build")
        self.assertGreater(check, boot)
        run = str(steps("smoke-windows")[check]["run"])
        self.assertIn("version.cfg", run)
        self.assertIn("Cozy Aquarium version", run)
        self.assertIn("ProductVersion", run)

    def test_prerelease_workflow_is_not_wired_to_the_version_check(self) -> None:
        text = (ROOT / ".github" / "workflows" / "prerelease.yml").read_text(encoding="utf-8")
        self.assertNotIn("game_version.py", text)
        self.assertIn("develop-latest", text)


class OwnerGateTest(unittest.TestCase):
    """AC 15: a version-only pull request keeps auto-merge."""

    def globs(self) -> list[str]:
        with LABELER.open(encoding="utf-8") as handle:
            doc = yaml.safe_load(handle)
        found: list[str] = []
        for rule in doc["needs:owner"]:
            for entry in rule["changed-files"]:
                found.extend(entry["any-glob-to-any-file"])
        return found

    @staticmethod
    def matches(path: str, glob: str) -> bool:
        # Translate the labeler (minimatch) glob: ** crosses folders, * does not.
        pattern = re.escape(glob).replace(r"\*\*", ".*").replace(r"\*", "[^/]*")
        return re.fullmatch(pattern, path) is not None

    def test_version_file_is_not_a_gate_path(self) -> None:
        self.assertFalse(any(self.matches("game/version.cfg", g) for g in self.globs()))
        self.assertFalse(any(fnmatch.fnmatch("game/version.cfg", g) for g in self.globs()))

    def test_version_file_is_not_named_in_the_labeler(self) -> None:
        self.assertNotIn("version.cfg", LABELER.read_text(encoding="utf-8"))

    def test_project_godot_stays_on_the_list(self) -> None:
        self.assertIn("game/project.godot", self.globs())
        self.assertTrue(any(self.matches("game/project.godot", g) for g in self.globs()))

    def test_the_helper_script_is_not_a_gate_path_either(self) -> None:
        self.assertFalse(any(self.matches("tools/scripts/game_version.py", g) for g in self.globs()))


class ExportIncludeFilterTest(unittest.TestCase):
    """AC 3: version.cfg is not a resource, so the include filter must name it."""

    def filters(self) -> list[str]:
        return re.findall(r'^include_filter="([^"]*)"$', PRESETS.read_text(encoding="utf-8"), re.M)

    def test_all_three_presets_include_the_version_file(self) -> None:
        filters = self.filters()
        self.assertEqual(len(filters), 3)
        for text in filters:
            with self.subTest(filter=text):
                self.assertIn("version.cfg", [part.strip() for part in text.split(",")])

    def test_the_existing_includes_are_kept(self) -> None:
        for text in self.filters():
            with self.subTest(filter=text):
                self.assertIn("assets/fonts/*/OFL.txt", text)
                self.assertIn("assets/substrate/bake/*.bin", text)

    def test_the_tests_stay_excluded(self) -> None:
        self.assertEqual(
            PRESETS.read_text(encoding="utf-8").count('exclude_filter="tests/*, addons/gdUnit4/*, reports/*"'),
            3,
        )


if __name__ == "__main__":
    unittest.main()
