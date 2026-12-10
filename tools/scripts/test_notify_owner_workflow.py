"""Static checks for .github/workflows/notify-owner.yml (issue #192).

GitHub blocks pull_request_target in public repositories by default, so the workflow must use
pull_request. Inside a called workflow github.event_name is the caller's event, so the job
condition must test the label value, not the event name.
"""

import unittest
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[2]
WORKFLOW = ROOT / ".github" / "workflows" / "notify-owner.yml"


def load() -> dict:
    with WORKFLOW.open(encoding="utf-8") as handle:
        return yaml.safe_load(handle)


def triggers(doc: dict) -> dict:
    # PyYAML (YAML 1.1) parses the bare key `on` as boolean True.
    return doc["on"] if "on" in doc else doc[True]


class NotifyOwnerWorkflowTest(unittest.TestCase):
    def test_no_pull_request_target_trigger(self) -> None:
        self.assertNotIn("pull_request_target", triggers(load()))

    def test_pull_request_labeled_trigger_present(self) -> None:
        self.assertEqual(triggers(load())["pull_request"]["types"], ["labeled"])

    def test_issues_and_workflow_call_triggers_kept(self) -> None:
        on = triggers(load())
        self.assertEqual(on["issues"]["types"], ["labeled"])
        inputs = on["workflow_call"]["inputs"]
        self.assertEqual(inputs["number"]["type"], "number")
        self.assertEqual(inputs["label"]["type"], "string")

    def test_job_condition_keys_on_label_value(self) -> None:
        condition = str(load()["jobs"]["notify"]["if"])
        self.assertIn("inputs.label", condition)
        self.assertIn("github.event.label.name", condition)
        self.assertIn("needs:owner", condition)
        self.assertIn("needs:decision", condition)

    def test_job_condition_does_not_depend_on_event_name(self) -> None:
        # In a workflow_call the event name is the caller's (pull_request), so it cannot tell
        # the labeler path apart.
        condition = str(load()["jobs"]["notify"]["if"])
        self.assertNotIn("event_name", condition)
        self.assertNotIn("pull_request_target", condition)

    def test_job_skips_pull_requests_from_forks(self) -> None:
        condition = str(load()["jobs"]["notify"]["if"])
        self.assertIn("github.event.pull_request.head.repo.fork", condition)

    def test_permissions_unchanged(self) -> None:
        doc = load()
        self.assertEqual(doc["permissions"], {})
        self.assertEqual(
            doc["jobs"]["notify"]["permissions"],
            {"issues": "write", "pull-requests": "write"},
        )

    def test_no_checkout_step(self) -> None:
        for step in load()["jobs"]["notify"]["steps"]:
            self.assertNotIn("actions/checkout", str(step.get("uses", "")))


if __name__ == "__main__":
    unittest.main()
