"""Tests for issue #176: the agent usage stats report (tools/scripts/agent_stats.py).

Acceptance criteria covered here (numbers follow the issue):
- AC1: Per agent table, total row, sort order, data layer numbers, printed headings and a row.
- AC2: Tokens per agent table, model cell, tokens equal the sum of the four fields.
- AC3: agent identity from the meta file (verbatim, other), decoy prefix file, recursive search.
- AC4: Per issue table, first branch wins, orchestrator split per message, no slug printed.
- AC5: time (12 minutes, one timestamp, no timestamp), mean, median, min, max.
- AC6: --since with an injected time zone, invalid dates exit 2.
- AC7: dedup of the lines of one API message (per-field maximum, per file).
- AC8: no double counting between the orchestrator and its agents.
- AC9: skipped files and lines on stderr only.
- AC10: exit 1 for a missing folder, no transcripts, and --since leaving none.
- AC11: no read of the real user profile (injected env and home, one subprocess run).
- AC12: sentinel string never reaches stdout or stderr on any path.
Not automated: AC13 (diff check by the code-reviewer) and the manual run on the real folder.

The script module is imported lazily so that a missing script fails each test for the same
reason: the behaviour does not exist yet. All fixtures are built in a temporary directory.

Run: python -m unittest discover -s tools/scripts -p "test_*.py"
"""

from __future__ import annotations

import datetime as dt
import importlib
import io
import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from types import ModuleType
from typing import Any
from unittest import mock

SCRIPTS_DIR = Path(__file__).resolve().parent
SCRIPT = SCRIPTS_DIR / "agent_stats.py"
SENTINEL = "SENTINEL-7f3a"
UTC = dt.timezone.utc
PLUS2 = dt.timezone(dt.timedelta(hours=2))
TITLE_AGENT = "Per agent"
TITLE_TOKENS = "Tokens per agent"
TITLE_ISSUE = "Per issue (branch at agent start)"
TITLES = (TITLE_AGENT, TITLE_TOKENS, TITLE_ISSUE)
HEAD_AGENT = ["agent", "runs", "time", "mean", "median", "min", "max", "tokens", "per run"]
HEAD_TOKENS = ["agent", "input", "cache write", "cache read", "output", "model"]
HEAD_ISSUE = ["issue", "runs", "time", "mean", "median", "min", "max", "tokens", "per run"]


def stats() -> ModuleType:
    if str(SCRIPTS_DIR) not in sys.path:
        sys.path.insert(0, str(SCRIPTS_DIR))
    return importlib.import_module("agent_stats")


def iso(h: int, m: int, s: int = 0, day: int = 10, month: int = 11) -> str:
    return f"2026-{month:02d}-{day:02d}T{h:02d}:{m:02d}:{s:02d}.000Z"


def usage(i: int = 0, cw: int = 0, cr: int = 0, o: int = 0) -> dict[str, int]:
    return {
        "input_tokens": i,
        "cache_creation_input_tokens": cw,
        "cache_read_input_tokens": cr,
        "output_tokens": o,
    }


def assistant(
    mid: str | None,
    ts: str | None,
    use: Any,
    model: str | None = None,
    branch: str | None = None,
    rid: str | None = None,
    text: str = "reply",
) -> dict[str, Any]:
    message: dict[str, Any] = {"usage": use, "content": [{"type": "text", "text": text}]}
    if mid is not None:
        message["id"] = mid
    if model is not None:
        message["model"] = model
    line: dict[str, Any] = {"type": "assistant", "message": message}
    if ts is not None:
        line["timestamp"] = ts
    if branch is not None:
        line["gitBranch"] = branch
    if rid is not None:
        line["requestId"] = rid
    return line


def user(
    ts: str | None, branch: str | None, text: str = "prompt", extra: dict[str, Any] | None = None
) -> dict[str, Any]:
    line: dict[str, Any] = {"type": "user", "message": {"role": "user", "content": text}}
    if ts is not None:
        line["timestamp"] = ts
    if branch is not None:
        line["gitBranch"] = branch
    if extra:
        line.update(extra)
    return line


def parse_tables(out: str) -> dict[str, list[list[str]]]:
    """Title -> rows of cells (header first, separator row dropped)."""
    result: dict[str, list[list[str]]] = {}
    current: list[list[str]] | None = None
    for raw in out.splitlines():
        line = raw.strip()
        if line in TITLES:
            current = []
            result[line] = current
        elif line.startswith("|") and current is not None:
            cells = [c.strip() for c in line.strip("|").split("|")]
            if all(c and set(c) <= set("-: ") for c in cells):
                continue
            current.append(cells)
    return result


def rows_by_label(rows: list[Any]) -> dict[str, Any]:
    return {row.label: row for row in rows}


class FixtureCase(unittest.TestCase):
    def setUp(self) -> None:
        self.mod = stats()
        self._tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self._tmp.cleanup)
        root = Path(self._tmp.name)
        self.config = root / "config"
        self.home = root / "home"
        self.project = root / "proj"
        for d in (self.config, self.home, self.project):
            d.mkdir()
        self.folder = self.folder_for(self.project)

    def folder_for(self, project: Path) -> Path:
        name = self.mod.sanitize_project_path(str(project.resolve()))
        return self.config / "projects" / name

    @staticmethod
    def _dump(lines: list[Any]) -> str:
        return "\n".join(x if isinstance(x, str) else json.dumps(x) for x in lines)

    def write_main(self, session: str, lines: list[Any], folder: Path | None = None) -> Path:
        base = folder or self.folder
        base.mkdir(parents=True, exist_ok=True)
        path = base / f"{session}.jsonl"
        path.write_text(self._dump(lines), encoding="utf-8")
        return path

    def write_agent(
        self,
        session: str,
        agent_id: str,
        lines: list[Any],
        meta: dict[str, Any] | str | None = None,
        sub: str = "",
        folder: Path | None = None,
    ) -> Path:
        base = (folder or self.folder) / session / "subagents"
        if sub:
            base = base / sub
        base.mkdir(parents=True, exist_ok=True)
        path = base / f"agent-{agent_id}.jsonl"
        path.write_text(self._dump(lines), encoding="utf-8")
        if meta is not None:
            text = meta if isinstance(meta, str) else json.dumps(meta)
            (base / f"agent-{agent_id}.meta.json").write_text(text, encoding="utf-8")
        # The decoy: a sibling prefix file with another agentType. It must never be read.
        decoy = {"agentType": "decoy-type", "prefix": "x"}
        (base / f"agent-{agent_id}.prefix.json").write_text(json.dumps(decoy), encoding="utf-8")
        return path

    def run_main(
        self,
        args: list[str] | None = None,
        tz: dt.tzinfo = UTC,
        project: Path | None = None,
    ) -> tuple[int, str, str]:
        argv = ["report", str(project or self.project)] if args is None else args
        out, err = io.StringIO(), io.StringIO()
        code = self.mod.main(
            argv,
            env={"CLAUDE_CONFIG_DIR": str(self.config)},
            home=self.home,
            tz=tz,
            stdout=out,
            stderr=err,
        )
        return code, out.getvalue(), err.getvalue()

    def load(self, since: dt.date | None = None, tz: dt.tzinfo = UTC) -> tuple[Any, Any]:
        """Data layer: (report, skip counts) read from self.folder."""
        skips = self.mod.SkipCounts(files=0, lines=0)
        runs = []
        for path, meta in self.mod.discover(self.folder):
            if meta is None:
                run = self.mod.parse_transcript(path, self.mod.ORCHESTRATOR, True, skips)
            else:
                role = self.mod.read_agent_type(meta)
                run = self.mod.parse_transcript(path, role, False, skips)
            if run is not None:
                runs.append(run)
        runs = self.mod.filter_since(runs, since, tz)
        return self.mod.build_report(runs), skips

    def basic(self) -> None:
        """Orchestrator 1800 s / 3460 tokens, tester 600 s / 11600, developer 720 s / 33000."""
        self.write_main(
            "s1",
            [
                user(iso(10, 0), "develop"),
                assistant("m1", iso(10, 0, 10), usage(100, 0, 1000, 50)),
                assistant("m2", iso(10, 30), usage(200, 10, 2000, 100)),
            ],
        )
        self.write_agent(
            "s1",
            "a1",
            [
                user(iso(11, 0), "142-cut-token-use"),
                assistant("t1", iso(11, 10), usage(1000, 100, 10000, 500), model="model-sonnet"),
            ],
            meta={"agentType": "tester", "isBuiltIn": False},
        )
        self.write_agent(
            "s1",
            "a2",
            [
                user(iso(12, 0), "142-cut-token-use"),
                assistant("d1", iso(12, 12), usage(2000, 0, 30000, 1000), model="model-opus"),
            ],
            meta={"agentType": "developer", "isBuiltIn": False},
        )


class TestFormatting(FixtureCase):
    def test_ac1_format_tokens_fixed_cases(self) -> None:
        cases = {
            0: "0",
            999: "999",
            1000: "1.0k",
            12345: "12.3k",
            1_000_000: "1.0M",
            380_500_000: "380.5M",
        }
        for number, expected in cases.items():
            self.assertEqual(expected, self.mod.format_tokens(number), str(number))

    def test_ac1_format_duration_fixed_cases(self) -> None:
        self.assertEqual("0:00:00", self.mod.format_duration(0))
        self.assertEqual("0:01:00", self.mod.format_duration(59.5))
        self.assertEqual("0:00:01", self.mod.format_duration(0.5))
        self.assertEqual("0:12:00", self.mod.format_duration(720))
        self.assertEqual("1:01:01", self.mod.format_duration(3661))
        self.assertEqual("-", self.mod.format_duration(None))


class TestAc1PerAgent(FixtureCase):
    def test_ac1_per_agent_rows_equal_hand_computed_values(self) -> None:
        self.basic()
        report, _ = self.load()
        rows = rows_by_label(report.per_agent)
        self.assertEqual({"orchestrator", "tester", "developer", "total"}, set(rows))
        orch, tester, dev = rows["orchestrator"], rows["tester"], rows["developer"]
        self.assertEqual((1, 1800, 3460), (orch.runs, orch.seconds, orch.usage.total))
        self.assertEqual((1, 600, 11600), (tester.runs, tester.seconds, tester.usage.total))
        self.assertEqual((1, 720, 33000), (dev.runs, dev.seconds, dev.usage.total))
        self.assertEqual((720, 720, 720, 720), (dev.mean, dev.median, dev.min, dev.max))
        self.assertAlmostEqual(33000, dev.per_run)
        self.assertAlmostEqual(3460, orch.per_run)

    def test_ac1_per_agent_sorted_by_tokens_descending_total_last(self) -> None:
        self.basic()
        report, _ = self.load()
        labels = [r.label for r in report.per_agent]
        self.assertEqual(["developer", "tester", "orchestrator", "total"], labels)

    def test_ac1_ties_sorted_by_name(self) -> None:
        for agent_id, name in (("a1", "zeta"), ("a2", "alpha")):
            self.write_agent(
                "s1",
                agent_id,
                [user(iso(9, 0), "develop"), assistant(agent_id, iso(9, 1), usage(o=500))],
                meta={"agentType": name},
            )
        report, _ = self.load()
        self.assertEqual(["alpha", "zeta", "total"], [r.label for r in report.per_agent])

    def test_ac1_total_row_semantics(self) -> None:
        self.basic()
        report, _ = self.load()
        total = rows_by_label(report.per_agent)["total"]
        self.assertEqual(3, total.runs)
        self.assertEqual(3120, total.seconds)
        self.assertEqual(48060, total.usage.total)
        self.assertAlmostEqual(1040, total.mean)
        self.assertAlmostEqual(720, total.median)
        self.assertEqual(600, total.min)
        self.assertEqual(1800, total.max)
        self.assertAlmostEqual(16020, total.per_run)

    def test_ac1_total_tokens_equal_in_all_tables(self) -> None:
        self.basic()
        report, _ = self.load()
        per_agent = rows_by_label(report.per_agent)["total"].usage.total
        per_issue = rows_by_label(report.per_issue)["total"].usage.total
        self.assertEqual(per_agent, per_issue)

    def test_ac1_end_to_end_headings_and_rows(self) -> None:
        self.basic()
        code, out, err = self.run_main()
        self.assertEqual(0, code, err)
        self.assertEqual("", err)
        tables = parse_tables(out)
        self.assertEqual(set(TITLES), set(tables))
        first = tables[TITLE_AGENT]
        self.assertEqual(HEAD_AGENT, first[0])
        by_label = {row[0]: row for row in first[1:]}
        self.assertEqual(
            ["developer", "1", "0:12:00", "0:12:00", "0:12:00", "0:12:00", "0:12:00"]
            + ["33.0k", "33.0k"],
            by_label["developer"],
        )
        self.assertEqual(
            ["total", "3", "0:52:00", "0:17:20", "0:12:00", "0:10:00", "0:30:00", "48.1k", "16.0k"],
            first[-1],
        )
        self.assertEqual(HEAD_TOKENS, tables[TITLE_TOKENS][0])
        self.assertEqual(HEAD_ISSUE, tables[TITLE_ISSUE][0])
        self.assertEqual(
            "Per agent",
            [line for line in out.splitlines() if line.strip()][0].strip(),
        )


class TestAc2TokensPerAgent(FixtureCase):
    def test_ac2_columns_match_fields_and_sum_to_tokens(self) -> None:
        self.basic()
        report, _ = self.load()
        fmt = self.mod.format_tokens
        for row in report.per_agent:
            u = row.usage
            self.assertEqual(row.usage.total, u.input + u.cache_write + u.cache_read + u.output)
        code, out, _ = self.run_main()
        self.assertEqual(0, code)
        rows = {r[0]: r for r in parse_tables(out)[TITLE_TOKENS][1:]}
        self.assertEqual(
            ["developer", fmt(2000), fmt(0), fmt(30000), fmt(1000), "model-opus"],
            rows["developer"],
        )
        self.assertEqual(
            ["tester", fmt(1000), fmt(100), fmt(10000), fmt(500), "model-sonnet"], rows["tester"]
        )
        self.assertEqual(
            ["orchestrator", fmt(300), fmt(10), fmt(3000), fmt(150), "-"], rows["orchestrator"]
        )
        self.assertEqual("total", list(rows)[-1])

    def test_ac2_model_cell_lists_models_by_tokens_descending(self) -> None:
        self.write_agent(
            "s1",
            "a1",
            [user(iso(9, 0), "develop"), assistant("x1", iso(9, 5), usage(o=5000), model="model-a")],
            meta={"agentType": "architect"},
        )
        self.write_agent(
            "s1",
            "a2",
            [
                user(iso(10, 0), "develop"),
                assistant("y1", iso(10, 5), usage(o=9000), model="model-b"),
                assistant("y2", iso(10, 6), usage(o=100)),
            ],
            meta={"agentType": "architect"},
        )
        report, _ = self.load()
        row = rows_by_label(report.per_agent)["architect"]
        self.assertEqual(["model-b", "model-a"], list(row.models))
        self.assertEqual(14100, row.usage.total)
        code, out, _ = self.run_main()
        self.assertEqual(0, code)
        cells = {r[0]: r for r in parse_tables(out)[TITLE_TOKENS][1:]}
        self.assertEqual("model-b, model-a", cells["architect"][-1])


class TestAc3Identity(FixtureCase):
    NAMES = {
        "general-purpose": 1,
        "Explore": 2,
        "Plan": 4,
        "fork": 8,
        "workflow-agent": 16,
        "tester": 32,
        "unknown-consultant-x": 64,
    }

    def build(self) -> None:
        for n, (name, out) in enumerate(self.NAMES.items()):
            self.write_agent(
                "s1",
                f"id{n}",
                [user(iso(9, 0), "develop"), assistant(f"m{n}", iso(9, 1), usage(o=out))],
                meta={"agentType": name, "isBuiltIn": name[0].isupper()},
            )
        others: list[dict[str, Any] | str | None] = [
            None,
            {"isBuiltIn": False},
            "{not valid json",
            {"agentType": 123},
        ]
        for n, meta in enumerate(others):
            self.write_agent(
                "s1",
                f"other{n}",
                [user(iso(9, 0), "develop"), assistant(f"o{n}", iso(9, 1), usage(o=128 << n))],
                meta=meta,
            )
        self.write_agent(
            "s1",
            "nested",
            [user(iso(9, 0), "develop"), assistant("nn", iso(9, 1), usage(o=2048))],
            meta={"agentType": "workflow-agent"},
            sub="workflow",
        )
        self.write_main("s1", [user(iso(8, 0), "develop"), assistant("mm", iso(8, 1), usage(o=4096))])
        # Files that must be ignored.
        ignored = self.folder / "s1" / "tool-results"
        ignored.mkdir(parents=True)
        (ignored / "agent-z.jsonl").write_text(
            json.dumps(assistant("z", iso(9, 0), usage(o=100000))), encoding="utf-8"
        )
        memory = self.folder / "s1" / "memory"
        memory.mkdir()
        (memory / "notes.jsonl").write_text(
            json.dumps(assistant("z2", iso(9, 0), usage(o=100000))), encoding="utf-8"
        )
        (self.folder / "notes.json").write_text("{}", encoding="utf-8")

    def test_ac3_each_agent_type_is_its_own_row_verbatim(self) -> None:
        self.build()
        report, _ = self.load()
        rows = rows_by_label(report.per_agent)
        for name, out in self.NAMES.items():
            if name == "workflow-agent":
                continue
            self.assertEqual(out, rows[name].usage.total, name)
            self.assertEqual(1, rows[name].runs, name)

    def test_ac3_missing_or_bad_meta_goes_to_other_and_decoy_is_ignored(self) -> None:
        self.build()
        report, _ = self.load()
        rows = rows_by_label(report.per_agent)
        self.assertNotIn("decoy-type", rows)
        self.assertEqual(4, rows["other"].runs)
        self.assertEqual(128 + 256 + 512 + 1024, rows["other"].usage.total)

    def test_ac3_nested_subagent_folder_is_found(self) -> None:
        self.build()
        report, _ = self.load()
        row = rows_by_label(report.per_agent)["workflow-agent"]
        self.assertEqual(2, row.runs)
        self.assertEqual(16 + 2048, row.usage.total)

    def test_ac3_sum_of_rows_equals_distinct_messages(self) -> None:
        self.build()
        report, _ = self.load()
        rows = rows_by_label(report.per_agent)
        expected = sum(self.NAMES.values()) + 1920 + 2048 + 4096
        total = sum(r.usage.total for label, r in rows.items() if label != "total")
        self.assertEqual(expected, total)
        self.assertEqual(expected, rows["total"].usage.total)
        self.assertEqual(4096, rows["orchestrator"].usage.total)

    def test_ac3_unknown_files_in_the_folder_are_ignored_end_to_end(self) -> None:
        self.build()
        code, out, _ = self.run_main()
        self.assertEqual(0, code)
        self.assertNotIn("decoy-type", out)


class TestAc4PerIssue(FixtureCase):
    def build(self) -> None:
        def agent(agent_id: str, name: str, lines: list[Any]) -> None:
            self.write_agent("s1", agent_id, lines, meta={"agentType": name})

        agent(
            "r142",
            "tester",
            [
                user(iso(9, 0), "142-cut-token-use"),
                user(iso(9, 5), "28-substrate-types"),
                assistant("a", iso(9, 10), usage(o=1000)),
            ],
        )
        agent(
            "r28",
            "developer",
            [user(iso(9, 0), "28-substrate-types"), assistant("b", iso(9, 20), usage(o=2000))],
        )
        agent(
            "rdev",
            "architect",
            [user(iso(9, 0), "develop"), assistant("c", iso(9, 30), usage(o=4000))],
        )
        agent(
            "rhead",
            "board-keeper",
            [user(iso(9, 0), "HEAD"), assistant("d", iso(9, 40), usage(o=8000))],
        )
        agent(
            "rnone",
            "code-reviewer",
            [user(iso(9, 0), None), assistant("e", iso(9, 50), usage(o=16000))],
        )
        self.write_main(
            "s1",
            [
                assistant("A", iso(8, 0), usage(o=1)),
                user(iso(8, 1), "develop"),
                assistant("B", iso(8, 2), usage(o=2)),
                user(iso(8, 3), "28-substrate-types"),
                assistant("C", iso(8, 4), usage(o=4)),
                user(iso(8, 5), "develop"),
                assistant("D", iso(8, 6), usage(o=8)),
                user(iso(8, 7), "99-only-orchestrator"),
                assistant("E", iso(8, 8), usage(o=16)),
            ],
        )

    def test_ac4_rows_ordered_by_issue_number_no_issue_last(self) -> None:
        self.build()
        report, _ = self.load()
        labels = [r.label for r in report.per_issue]
        self.assertEqual(["#28", "#99", "#142", "no issue", "total"], labels)

    def test_ac4_first_branch_wins_and_odd_branches_are_no_issue(self) -> None:
        self.build()
        report, _ = self.load()
        rows = rows_by_label(report.per_issue)
        self.assertEqual(
            (1, 600, 1000), (rows["#142"].runs, rows["#142"].seconds, rows["#142"].usage.total)
        )
        self.assertEqual(1, rows["#28"].runs)
        self.assertEqual(1200, rows["#28"].seconds)
        self.assertEqual(2000 + 4, rows["#28"].usage.total)
        self.assertEqual(3, rows["no issue"].runs)
        self.assertEqual(4000 + 8000 + 16000 + 1 + 2 + 8, rows["no issue"].usage.total)

    def test_ac4_orchestrator_adds_tokens_only_no_runs_or_time(self) -> None:
        self.build()
        report, _ = self.load()
        rows = rows_by_label(report.per_issue)
        only = rows["#99"]
        self.assertEqual(0, only.runs)
        self.assertEqual(0, only.seconds)
        self.assertEqual(16, only.usage.total)
        self.assertIsNone(only.mean)
        self.assertIsNone(only.median)
        self.assertIsNone(only.min)
        self.assertIsNone(only.max)
        self.assertIsNone(only.per_run)
        self.assertEqual(5, rows["total"].runs)
        self.assertEqual(600 + 1200 + 1800 + 2400 + 3000, rows["total"].seconds)

    def test_ac4_orchestrator_only_row_prints_dash_for_statistics(self) -> None:
        self.build()
        code, out, _ = self.run_main()
        self.assertEqual(0, code)
        row = {r[0]: r for r in parse_tables(out)[TITLE_ISSUE][1:]}["#99"]
        self.assertEqual("0", row[1])
        self.assertEqual(["-", "-", "-", "-"], row[3:7])
        self.assertEqual("-", row[8])
        self.assertEqual(self.mod.format_tokens(16), row[7])

    def test_ac4_total_tokens_match_per_agent_table(self) -> None:
        self.build()
        report, _ = self.load()
        per_agent = rows_by_label(report.per_agent)["total"].usage.total
        per_issue = rows_by_label(report.per_issue)["total"].usage.total
        self.assertEqual(31031, per_issue)
        self.assertEqual(per_agent, per_issue)

    def test_ac4_slug_is_never_printed(self) -> None:
        self.build()
        code, out, err = self.run_main()
        self.assertEqual(0, code)
        for slug in ("cut-token-use", "substrate-types", "only-orchestrator"):
            self.assertNotIn(slug, out + err)
        labels = {r[0] for r in parse_tables(out)[TITLE_ISSUE][1:]}
        self.assertEqual({"#28", "#99", "#142", "no issue", "total"}, labels)


class TestAc5Time(FixtureCase):
    def test_ac5_twelve_minute_run_is_720_seconds(self) -> None:
        self.basic()
        report, _ = self.load()
        self.assertEqual(720, rows_by_label(report.per_agent)["developer"].seconds)

    def test_ac5_one_timestamp_run_counts_with_time_zero(self) -> None:
        self.write_agent(
            "s1",
            "a1",
            [user(None, "develop"), assistant("m", iso(9, 0), usage(o=100))],
            meta={"agentType": "tester"},
        )
        report, skips = self.load()
        row = rows_by_label(report.per_agent)["tester"]
        self.assertEqual((1, 0, 100), (row.runs, row.seconds, row.usage.total))
        self.assertEqual((0, 0), (skips.files, skips.lines))

    def test_ac5_no_timestamp_run_counts_tokens_and_is_excluded_by_since(self) -> None:
        self.write_agent(
            "s1",
            "a1",
            [user(None, "develop"), assistant("m", None, usage(o=100))],
            meta={"agentType": "tester"},
        )
        self.write_agent(
            "s1",
            "a2",
            [user(iso(9, 0), "develop"), assistant("n", iso(9, 5), usage(o=50))],
            meta={"agentType": "developer"},
        )
        report, skips = self.load()
        row = rows_by_label(report.per_agent)["tester"]
        self.assertEqual((1, 0, 100), (row.runs, row.seconds, row.usage.total))
        self.assertEqual(1, skips.files)
        code, out, err = self.run_main()
        self.assertEqual(0, code)
        self.assertEqual("skipped 1 files, 0 lines\n", err)
        self.assertIn("tester", out)
        code, out, err = self.run_main(["report", str(self.project), "--since", "2026-01-01"])
        self.assertEqual(0, code)
        self.assertNotIn("tester", out)
        self.assertIn("developer", out)

    def test_ac5_statistics_for_an_even_number_of_runs(self) -> None:
        for n, secs in enumerate((60, 120, 300, 600)):
            self.write_agent(
                "s1",
                f"a{n}",
                [
                    user(iso(9, 0), "develop"),
                    assistant(f"m{n}", iso(9, secs // 60, secs % 60), usage(o=10)),
                ],
                meta={"agentType": "developer"},
            )
        report, _ = self.load()
        row = rows_by_label(report.per_agent)["developer"]
        self.assertEqual(4, row.runs)
        self.assertEqual(1080, row.seconds)
        self.assertAlmostEqual(270, row.mean)
        self.assertAlmostEqual(210, row.median)
        self.assertEqual(60, row.min)
        self.assertEqual(600, row.max)


class TestAc6Since(FixtureCase):
    def build(self) -> None:
        runs = {
            "architect": iso(21, 30, day=9),
            "tester": iso(23, 30, day=9),
            "developer": iso(0, 30, day=10),
        }
        for n, (name, start) in enumerate(runs.items()):
            h, m = int(start[11:13]), int(start[14:16])
            self.write_agent(
                "s1",
                f"a{n}",
                [
                    user(start, "5-feature"),
                    assistant(f"m{n}", iso(h, m + 10, day=int(start[8:10])), usage(o=100)),
                ],
                meta={"agentType": name},
            )

    def agents(self, out: str) -> set[str]:
        rows = parse_tables(out)[TITLE_AGENT][1:]
        return {r[0] for r in rows if r[0] != "total"}

    def test_ac6_utc_boundary(self) -> None:
        self.build()
        code, out, _ = self.run_main(["report", str(self.project), "--since", "2026-11-10"], UTC)
        self.assertEqual(0, code)
        self.assertEqual({"developer"}, self.agents(out))

    def test_ac6_plus_two_zone_boundary(self) -> None:
        self.build()
        code, out, _ = self.run_main(["report", str(self.project), "--since", "2026-11-10"], PLUS2)
        self.assertEqual(0, code)
        self.assertEqual({"tester", "developer"}, self.agents(out))

    def test_ac6_runs_before_the_date_leave_all_three_tables(self) -> None:
        self.build()
        _, out, _ = self.run_main(["report", str(self.project), "--since", "2026-11-10"], UTC)
        tables = parse_tables(out)
        self.assertEqual(
            {"developer"}, {r[0] for r in tables[TITLE_TOKENS][1:] if r[0] != "total"}
        )
        issue = {r[0]: r for r in tables[TITLE_ISSUE][1:]}
        self.assertEqual("1", issue["#5"][1])

    def test_ac6_data_layer_filter_is_inclusive_and_uses_the_zone(self) -> None:
        self.build()
        report, _ = self.load(since=dt.date(2026, 11, 10), tz=UTC)
        self.assertEqual({"developer", "total"}, set(rows_by_label(report.per_agent)))
        report, _ = self.load(since=dt.date(2026, 11, 10), tz=PLUS2)
        self.assertEqual(
            {"tester", "developer", "total"}, set(rows_by_label(report.per_agent))
        )

    def test_ac6_without_since_everything_is_counted(self) -> None:
        self.build()
        code, out, _ = self.run_main(None)
        self.assertEqual(0, code)
        self.assertEqual({"architect", "tester", "developer"}, self.agents(out))

    def test_ac6_invalid_dates_exit_2_with_one_line_and_no_table(self) -> None:
        self.build()
        for bad in ("10-11-2026", "20261110", "2026-02-30", "2026-1-5", "yesterday"):
            code, out, err = self.run_main(["report", str(self.project), "--since", bad])
            self.assertEqual(2, code, bad)
            self.assertEqual("", out, bad)
            self.assertEqual(1, len(err.strip().splitlines()), bad)
            self.assertNotIn(bad, err, bad)


class TestAc7Dedup(FixtureCase):
    def orchestrator(self, lines: list[Any]) -> Any:
        self.write_main("s1", [user(iso(9, 0), "develop"), *lines])
        report, _ = self.load()
        return rows_by_label(report.per_agent)["orchestrator"]

    def test_ac7_same_message_id_counts_once_with_per_field_maximum(self) -> None:
        row = self.orchestrator(
            [
                assistant("m1", iso(9, 1), usage(100, 0, 0, 5)),
                assistant("m1", iso(9, 2), usage(100, 0, 200, 20)),
                assistant("m1", iso(9, 3), usage(80, 10, 200, 50)),
            ]
        )
        u = row.usage
        self.assertEqual((100, 10, 200, 50), (u.input, u.cache_write, u.cache_read, u.output))
        self.assertEqual(360, u.total)

    def test_ac7_request_id_is_used_when_there_is_no_message_id(self) -> None:
        row = self.orchestrator(
            [
                assistant(None, iso(9, 1), usage(5, 0, 0, 1), rid="r1"),
                assistant(None, iso(9, 2), usage(5, 0, 0, 9), rid="r1"),
            ]
        )
        self.assertEqual(14, row.usage.total)

    def test_ac7_line_with_neither_key_counts_on_its_own(self) -> None:
        row = self.orchestrator(
            [
                assistant(None, iso(9, 1), usage(7, 0, 0, 3)),
                assistant(None, iso(9, 2), usage(7, 0, 0, 3)),
            ]
        )
        self.assertEqual(20, row.usage.total)

    def test_ac7_dedup_is_per_file(self) -> None:
        self.write_main("s1", [user(iso(9, 0), "develop"), assistant("dup", iso(9, 1), usage(o=1000))])
        self.write_agent(
            "s1",
            "a1",
            [user(iso(9, 0), "develop"), assistant("dup", iso(9, 1), usage(o=1000))],
            meta={"agentType": "tester"},
        )
        report, _ = self.load()
        rows = rows_by_label(report.per_agent)
        self.assertEqual(1000, rows["orchestrator"].usage.total)
        self.assertEqual(1000, rows["tester"].usage.total)
        self.assertEqual(2000, rows["total"].usage.total)


class TestAc8NoDoubleCount(FixtureCase):
    def test_ac8_agent_tokens_only_in_the_agent_row(self) -> None:
        meta_line = user(
            iso(9, 2),
            "develop",
            text="agent finished",
            extra={"toolUseResult": {"agentId": "a1", "status": "completed", "description": "x"}},
        )
        self.write_main(
            "s1",
            [user(iso(9, 0), "develop"), assistant("m1", iso(9, 1), usage(o=300)), meta_line],
        )
        self.write_agent(
            "s1",
            "a1",
            [user(iso(9, 0), "develop"), assistant("t1", iso(9, 1), usage(o=7000))],
            meta={"agentType": "tester"},
        )
        report, _ = self.load()
        rows = rows_by_label(report.per_agent)
        self.assertEqual(300, rows["orchestrator"].usage.total)
        self.assertEqual(7000, rows["tester"].usage.total)
        self.assertEqual(7300, rows["total"].usage.total)


class TestAc9Skips(FixtureCase):
    def build_dirty(self) -> None:
        bad_bool = usage(o=5)
        bad_bool["input_tokens"] = True
        bad_str = usage(o=5)
        bad_str["input_tokens"] = "12"
        self.write_main(
            "s1",
            [
                user(iso(9, 0), "develop"),
                assistant("g1", iso(9, 1), usage(100, 0, 0, 10)),
                "this is not json",
                "[1, 2, 3]",
                {"type": "assistant", "timestamp": iso(9, 2), "message": {"id": "nu", "content": []}},
                assistant("sv", iso(9, 3), bad_str),
                assistant("bv", iso(9, 4), bad_bool),
                assistant("g2", iso(9, 5), usage(200, 0, 0, 20)),
                '{"type": "assistant", "timestamp": "2026-',
            ],
        )
        self.write_agent("s1", "empty", [], meta={"agentType": "tester"})
        # A directory named like a transcript cannot be opened as a file.
        (self.folder / "s1" / "subagents" / "agent-dir.jsonl").mkdir()

    def test_ac9_skips_reported_on_stderr_only_and_the_rest_is_counted(self) -> None:
        self.build_dirty()
        code, out, err = self.run_main()
        self.assertEqual(0, code, err)
        self.assertEqual("skipped 2 files, 6 lines\n", err)
        report, skips = self.load()
        self.assertEqual((2, 6), (skips.files, skips.lines))
        self.assertEqual(330, rows_by_label(report.per_agent)["orchestrator"].usage.total)

    def test_ac9_stdout_holds_only_the_tables(self) -> None:
        self.build_dirty()
        _, out, _ = self.run_main()
        for line in out.splitlines():
            if line.strip():
                self.assertTrue(line.strip() in TITLES or line.strip().startswith("|"), line)
        self.assertNotIn("skipped", out)

    def test_ac9_clean_fixture_prints_nothing_on_stderr(self) -> None:
        self.basic()
        code, _, err = self.run_main()
        self.assertEqual(0, code)
        self.assertEqual("", err)


class TestAc10Failures(FixtureCase):
    def assert_one_line_failure(self, code: int, out: str, err: str) -> None:
        self.assertEqual(1, code)
        self.assertEqual("", out)
        self.assertNotIn("Per agent", out)
        self.assertEqual(1, len(err.strip().splitlines()), err)

    def test_ac10_missing_folder_exits_1_and_says_where_it_looked(self) -> None:
        code, out, err = self.run_main()
        self.assert_one_line_failure(code, out, err)
        self.assertIn("no transcripts found", err)
        self.assertIn(self.folder.name, err)

    def test_ac10_empty_folder_exits_1(self) -> None:
        self.folder.mkdir(parents=True)
        code, out, err = self.run_main()
        self.assert_one_line_failure(code, out, err)
        self.assertIn("no transcripts found", err)

    def test_ac10_only_empty_transcripts_exit_1_and_keep_the_skip_line(self) -> None:
        self.write_main("s1", [])
        code, out, err = self.run_main()
        self.assertEqual(1, code)
        self.assertEqual("", out)
        self.assertIn("no transcripts found", err)
        self.assertIn("skipped 1 files, 0 lines", err)

    def test_ac10_since_leaves_none_exits_1_with_count_and_date(self) -> None:
        self.basic()
        code, out, err = self.run_main(["report", str(self.project), "--since", "2026-12-31"])
        self.assert_one_line_failure(code, out, err)
        self.assertIn("3 transcripts found", err)
        self.assertIn("2026-12-31", err)


class TestAc11NoProfileRead(FixtureCase):
    def test_ac11_sanitize_project_path(self) -> None:
        sanitize = self.mod.sanitize_project_path
        self.assertEqual("C--Dev-cozy-aquarium", sanitize("C:\\Dev\\cozy-aquarium"))
        self.assertEqual("C--Dev-cozy-aquarium", sanitize("C:/Dev/cozy-aquarium"))
        self.assertEqual("-home-u-x", sanitize("/home/u/x"))
        self.assertEqual("-home-u-t-st", sanitize("/home/u/t\u00e9st"))

    def test_ac11_transcript_dir_uses_the_env_override(self) -> None:
        got = self.mod.transcript_dir(self.project, {"CLAUDE_CONFIG_DIR": str(self.config)}, self.home)
        self.assertEqual(self.folder, got)

    def test_ac11_empty_env_value_falls_back_to_home(self) -> None:
        got = self.mod.transcript_dir(self.project, {"CLAUDE_CONFIG_DIR": ""}, self.home)
        name = self.mod.sanitize_project_path(str(self.project.resolve()))
        self.assertEqual(self.home / ".claude" / "projects" / name, got)
        got = self.mod.transcript_dir(self.project, {}, self.home)
        self.assertEqual(self.home / ".claude" / "projects" / name, got)

    def test_ac11_home_is_not_touched_when_the_env_override_is_given(self) -> None:
        self.basic()
        out, err = io.StringIO(), io.StringIO()
        with mock.patch.object(Path, "home", side_effect=AssertionError("profile read")):
            code = self.mod.main(
                ["report", str(self.project)],
                env={"CLAUDE_CONFIG_DIR": str(self.config)},
                tz=UTC,
                stdout=out,
                stderr=err,
            )
        self.assertEqual(0, code, err.getvalue())
        self.assertIn(TITLE_AGENT, out.getvalue())

    def test_ac11_entry_point_runs_as_a_script(self) -> None:
        self.basic()
        env = dict(os.environ)
        env["CLAUDE_CONFIG_DIR"] = str(self.config)
        done = subprocess.run(
            [sys.executable, "-I", str(SCRIPT), "report", str(self.project)],
            capture_output=True,
            text=True,
            env=env,
            check=False,
        )
        self.assertEqual(0, done.returncode, done.stderr)
        self.assertIn(TITLE_AGENT, done.stdout)
        self.assertEqual("", done.stderr)

    def test_ac11_project_dir_defaults_to_the_current_directory(self) -> None:
        self.basic()
        env = dict(os.environ)
        env["CLAUDE_CONFIG_DIR"] = str(self.config)
        done = subprocess.run(
            [sys.executable, "-I", str(SCRIPT), "report"],
            capture_output=True,
            text=True,
            env=env,
            cwd=self.project,
            check=False,
        )
        self.assertEqual(0, done.returncode, done.stderr)
        self.assertIn(TITLE_AGENT, done.stdout)

    def test_ac11_entry_point_bad_date_exits_2(self) -> None:
        env = dict(os.environ)
        env["CLAUDE_CONFIG_DIR"] = str(self.config)
        done = subprocess.run(
            [sys.executable, "-I", str(SCRIPT), "report", str(self.project), "--since", "20261110"],
            capture_output=True,
            text=True,
            env=env,
            check=False,
        )
        self.assertEqual(2, done.returncode)
        self.assertEqual("", done.stdout)


class TestAc12NoLeak(FixtureCase):
    def build_sentinel(self) -> None:
        branch = f"142-{SENTINEL}-slug"
        self.write_main(
            "s1",
            [
                user(iso(9, 0), branch, text=f"prompt {SENTINEL}"),
                assistant("m1", iso(9, 1), usage(o=10), text=f"reply {SENTINEL}", model="model-x"),
                user(
                    iso(9, 2),
                    branch,
                    extra={"toolUseResult": {"agentId": "a1", "content": f"out {SENTINEL}"}},
                ),
                f'{{"type": "assistant", "text": "{SENTINEL}',
            ],
        )
        self.write_agent(
            "s1",
            "a1",
            [user(iso(9, 0), branch, text=SENTINEL), assistant("t1", iso(9, 5), usage(o=20))],
            meta={"agentType": "tester", "description": f"task {SENTINEL}"},
        )
        self.write_agent(
            "s1", "a2", [f"{SENTINEL} not json", SENTINEL], meta={"agentType": "developer"}
        )
        (self.folder / "s1" / "subagents" / f"agent-{SENTINEL}.jsonl").mkdir()

    def assert_clean(self, code: int, out: str, err: str, expected: int) -> None:
        self.assertEqual(expected, code, err)
        self.assertNotIn(SENTINEL, out)
        self.assertNotIn(SENTINEL, err)
        self.assertNotIn("slug", out + err)

    def test_ac12_normal_and_skip_path(self) -> None:
        self.build_sentinel()
        code, out, err = self.run_main()
        self.assert_clean(code, out, err, 0)
        self.assertIn("tester", out)
        self.assertIn("skipped", err)

    def test_ac12_since_filters_everything(self) -> None:
        self.build_sentinel()
        code, out, err = self.run_main(["report", str(self.project), "--since", "2099-01-01"])
        self.assert_clean(code, out, err, 1)

    def test_ac12_bad_date(self) -> None:
        self.build_sentinel()
        code, out, err = self.run_main(["report", str(self.project), "--since", "nope"])
        self.assert_clean(code, out, err, 2)

    def test_ac12_no_transcripts_path(self) -> None:
        other = self.project.parent / "proj2"
        other.mkdir()
        folder = self.folder_for(other)
        self.write_main("junk", [f"{SENTINEL} garbage", SENTINEL], folder=folder)
        (folder / "s1" / "subagents").mkdir(parents=True)
        (folder / "s1" / "subagents" / f"agent-{SENTINEL}.jsonl").mkdir()
        code, out, err = self.run_main(project=other)
        self.assert_clean(code, out, err, 1)
        self.assertIn("no transcripts found", err)


if __name__ == "__main__":
    unittest.main()
