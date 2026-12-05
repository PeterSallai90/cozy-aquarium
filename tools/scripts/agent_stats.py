#!/usr/bin/env python3
"""Agent usage stats: tokens and wall-clock time per agent and per issue (issue #176).

Reads the Claude Code transcripts of one project, read-only, and prints three Markdown
tables: "Per agent", "Tokens per agent" and "Per issue (branch at agent start)". Each table
ends with a `total` row. Standard library only. The transcript format is not an official
interface; see docs/dev-setup.md, "Agent usage stats".

Rules:
- Transcript folder: <config dir>/projects/<name>. The config dir is CLAUDE_CONFIG_DIR when
  set and not empty, else ~/.claude. The name is the absolute project path with every
  character that is not an ASCII letter or digit replaced by "-".
- Files read: <session>.jsonl (row "orchestrator") and <session>/subagents/**/agent-*.jsonl.
  The row of a sub-agent is the "agentType" of its sibling agent-<id>.meta.json, else "other".
- One API message is one id (message.id, else requestId, else the line itself). Within a
  transcript the per-field maximum of the four token fields is used; dedup is per file.
- Time of a run is the last minus the first parsable timestamp (wall-clock, not effort).
- Branch of an agent run is the first gitBranch seen. The orchestrator's tokens go to the
  latest gitBranch seen at or before each message (the first one if none before).
- Never prints transcript content, paths inside the transcript folder, branch slugs or
  exception text. Only counts, fixed text, issue numbers, agent types, models and dates.

Exit codes: 0 tables printed; 1 no transcripts found (or none left after --since);
2 usage error (for example an invalid --since date).

Usage:
    python tools/scripts/agent_stats.py report [PROJECT_DIR] [--since YYYY-MM-DD]
"""

from __future__ import annotations

import argparse
import json
import math
import os
import re
import statistics
import sys
from collections.abc import Mapping
from dataclasses import dataclass, field
from datetime import date, datetime, timezone, tzinfo
from pathlib import Path
from typing import Any, TextIO

ORCHESTRATOR = "orchestrator"
OTHER = "other"
NO_ISSUE = "no issue"
TOTAL = "total"
ISSUE_BRANCH = re.compile(r"^(\d+)-")
DATE_FORMAT = re.compile(r"^\d{4}-\d{2}-\d{2}$")
TOKEN_FIELDS = (
    "input_tokens",
    "cache_creation_input_tokens",
    "cache_read_input_tokens",
    "output_tokens",
)
TITLE_AGENT = "Per agent"
TITLE_TOKENS = "Tokens per agent"
TITLE_ISSUE = "Per issue (branch at agent start)"


@dataclass(frozen=True)
class Usage:
    input: int = 0
    cache_write: int = 0
    cache_read: int = 0
    output: int = 0

    @property
    def total(self) -> int:
        return self.input + self.cache_write + self.cache_read + self.output

    def merge_max(self, other: Usage) -> Usage:
        return Usage(
            max(self.input, other.input),
            max(self.cache_write, other.cache_write),
            max(self.cache_read, other.cache_read),
            max(self.output, other.output),
        )

    def __add__(self, other: Usage) -> Usage:
        return Usage(
            self.input + other.input,
            self.cache_write + other.cache_write,
            self.cache_read + other.cache_read,
            self.output + other.output,
        )


@dataclass
class SkipCounts:
    files: int = 0
    lines: int = 0


@dataclass
class Run:
    role: str
    is_orchestrator: bool
    start: datetime | None
    seconds: float
    branch: str | None
    usage_by_model: dict[str | None, Usage] = field(default_factory=dict)
    usage_by_branch: dict[str | None, Usage] = field(default_factory=dict)

    @property
    def usage(self) -> Usage:
        total = Usage()
        for part in self.usage_by_model.values():
            total = total + part
        return total


@dataclass
class Row:
    label: str
    runs: int
    seconds: float
    mean: float | None
    median: float | None
    min: float | None
    max: float | None
    usage: Usage
    models: list[str]
    per_run: float | None


@dataclass
class Report:
    per_agent: list[Row]
    per_issue: list[Row]


def sanitize_project_path(path: str) -> str:
    return re.sub(r"[^A-Za-z0-9]", "-", path)


def transcript_dir(project_dir: Path, env: Mapping[str, str], home: Path | None = None) -> Path:
    override = env.get("CLAUDE_CONFIG_DIR", "")
    if override:
        config = Path(override)
    else:
        config = (home if home is not None else Path.home()) / ".claude"
    return config / "projects" / sanitize_project_path(str(project_dir.resolve()))


def discover(folder: Path) -> list[tuple[Path, Path | None]]:
    found: list[tuple[Path, Path | None]] = []
    for path in sorted(folder.glob("*.jsonl")):
        found.append((path, None))
    for path in sorted(folder.glob("*/subagents/**/agent-*.jsonl")):
        found.append((path, path.with_name(path.stem + ".meta.json")))
    return found


def read_agent_type(meta: Path) -> str:
    try:
        data = json.loads(meta.read_text(encoding="utf-8", errors="replace"))
    except (OSError, ValueError):
        return OTHER
    if isinstance(data, dict):
        agent_type = data.get("agentType")
        if isinstance(agent_type, str) and agent_type:
            return agent_type
    return OTHER


def _parse_timestamp(value: Any) -> datetime | None:
    if not isinstance(value, str):
        return None
    try:
        parsed = datetime.fromisoformat(value.replace("Z", "+00:00"))
    except ValueError:
        return None
    if parsed.tzinfo is None:
        parsed = parsed.replace(tzinfo=timezone.utc)
    return parsed


def _read_usage(message: Any) -> Usage | None:
    if not isinstance(message, dict):
        return None
    raw = message.get("usage")
    if not isinstance(raw, dict):
        return None
    values: list[int] = []
    for name in TOKEN_FIELDS:
        value = raw.get(name, 0)
        if isinstance(value, bool) or not isinstance(value, int):
            return None
        values.append(value)
    return Usage(*values)


@dataclass
class _Message:
    usage: Usage
    model: str | None
    branch: str | None


def parse_transcript(
    path: Path, role: str, is_orchestrator: bool, skips: SkipCounts
) -> Run | None:
    messages: dict[Any, _Message] = {}
    stamps: list[datetime] = []
    first_branch: str | None = None
    current_branch: str | None = None
    objects = 0
    bad_lines = 0
    try:
        with open(path, encoding="utf-8", errors="replace") as handle:
            for index, raw in enumerate(handle):
                text = raw.strip()
                if not text:
                    continue
                try:
                    line = json.loads(text)
                except ValueError:
                    bad_lines += 1
                    continue
                if not isinstance(line, dict):
                    bad_lines += 1
                    continue
                objects += 1
                stamp = _parse_timestamp(line.get("timestamp"))
                if stamp is not None:
                    stamps.append(stamp)
                branch = line.get("gitBranch")
                if isinstance(branch, str) and branch:
                    current_branch = branch
                    if first_branch is None:
                        first_branch = branch
                if line.get("type") != "assistant":
                    continue
                message = line.get("message")
                usage = _read_usage(message)
                if usage is None:
                    bad_lines += 1
                    continue
                key: Any = None
                for candidate in (message.get("id"), line.get("requestId")):
                    if isinstance(candidate, str) and candidate:
                        key = candidate
                        break
                if key is None:
                    key = ("line", index)
                known = messages.get(key)
                if known is not None:
                    known.usage = known.usage.merge_max(usage)
                    continue
                model = message.get("model")
                messages[key] = _Message(
                    usage, model if isinstance(model, str) and model else None, current_branch
                )
    except OSError:
        skips.files += 1
        return None
    skips.lines += bad_lines
    if objects == 0:
        skips.files += 1
        return None
    start: datetime | None = None
    seconds = 0.0
    if stamps:
        start = min(stamps)
        seconds = (max(stamps) - start).total_seconds()
    else:
        skips.files += 1
    run = Run(role, is_orchestrator, start, seconds, first_branch)
    for item in messages.values():
        run.usage_by_model[item.model] = run.usage_by_model.get(item.model, Usage()) + item.usage
        if is_orchestrator:
            branch = item.branch if item.branch is not None else first_branch
            run.usage_by_branch[branch] = run.usage_by_branch.get(branch, Usage()) + item.usage
    return run


def issue_key(branch: str | None) -> int | None:
    if not branch:
        return None
    match = ISSUE_BRANCH.match(branch)
    return int(match.group(1)) if match else None


def parse_since(text: str) -> date | None:
    if not DATE_FORMAT.match(text):
        raise ValueError("invalid date")
    return date.fromisoformat(text)


def filter_since(runs: list[Run], since: date | None, tz: tzinfo | None) -> list[Run]:
    if since is None:
        return list(runs)
    return [r for r in runs if r.start is not None and r.start.astimezone(tz).date() >= since]


def _row(
    label: str,
    runs: list[Run],
    usage: Usage,
    models: dict[str | None, int],
) -> Row:
    times = [r.seconds for r in runs]
    named = sorted(((m, t) for m, t in models.items() if m is not None), key=lambda x: (-x[1], x[0]))
    return Row(
        label=label,
        runs=len(runs),
        seconds=sum(times),
        mean=statistics.mean(times) if times else None,
        median=statistics.median(times) if times else None,
        min=min(times) if times else None,
        max=max(times) if times else None,
        usage=usage,
        models=[m for m, _ in named],
        per_run=usage.total / len(runs) if runs else None,
    )


def build_report(runs: list[Run]) -> Report:
    by_role: dict[str, list[Run]] = {}
    for run in runs:
        by_role.setdefault(run.role, []).append(run)
    agent_rows: list[Row] = []
    all_models: dict[str | None, int] = {}
    for role, group in by_role.items():
        usage = Usage()
        models: dict[str | None, int] = {}
        for run in group:
            usage = usage + run.usage
            for model, part in run.usage_by_model.items():
                models[model] = models.get(model, 0) + part.total
                all_models[model] = all_models.get(model, 0) + part.total
        agent_rows.append(_row(role, group, usage, models))
    agent_rows.sort(key=lambda r: (-r.usage.total, r.label))
    grand = Usage()
    for row in agent_rows:
        grand = grand + row.usage
    agent_rows.append(_row(TOTAL, list(runs), grand, all_models))

    issue_runs: dict[int | None, list[Run]] = {}
    issue_usage: dict[int | None, Usage] = {}
    for run in runs:
        if run.is_orchestrator:
            for branch, part in run.usage_by_branch.items():
                key = issue_key(branch)
                issue_usage[key] = issue_usage.get(key, Usage()) + part
        else:
            key = issue_key(run.branch)
            issue_runs.setdefault(key, []).append(run)
            issue_usage[key] = issue_usage.get(key, Usage()) + run.usage
    keys = set(issue_runs) | set(issue_usage)
    ordered = sorted((k for k in keys if k is not None)) + ([None] if None in keys else [])
    issue_rows: list[Row] = []
    for key in ordered:
        label = NO_ISSUE if key is None else f"#{key}"
        issue_rows.append(_row(label, issue_runs.get(key, []), issue_usage[key], {}))
    agent_only = [r for r in runs if not r.is_orchestrator]
    issue_total = Usage()
    for part in issue_usage.values():
        issue_total = issue_total + part
    issue_rows.append(_row(TOTAL, agent_only, issue_total, all_models))
    return Report(agent_rows, issue_rows)


def format_tokens(n: float) -> str:
    if n >= 1_000_000:
        return f"{n / 1e6:.1f}M"
    if n >= 1_000:
        return f"{n / 1e3:.1f}k"
    return str(int(n))


def format_duration(seconds: float | None) -> str:
    if seconds is None:
        return "-"
    whole = int(math.floor(seconds + 0.5))
    return f"{whole // 3600}:{whole % 3600 // 60:02d}:{whole % 60:02d}"


def _table(header: list[str], rows: list[list[str]]) -> list[str]:
    lines = ["| " + " | ".join(header) + " |", "| " + " | ".join("---" for _ in header) + " |"]
    lines.extend("| " + " | ".join(cells) + " |" for cells in rows)
    return lines


def _stat_cells(row: Row) -> list[str]:
    per_run = "-" if row.per_run is None else format_tokens(int(math.floor(row.per_run + 0.5)))
    return [
        str(row.runs),
        format_duration(row.seconds),
        format_duration(row.mean),
        format_duration(row.median),
        format_duration(row.min),
        format_duration(row.max),
        format_tokens(row.usage.total),
        per_run,
    ]


def render(report: Report) -> str:
    head = ["runs", "time", "mean", "median", "min", "max", "tokens", "per run"]
    blocks: list[str] = []
    rows = [[r.label, *_stat_cells(r)] for r in report.per_agent]
    blocks.append("\n".join([TITLE_AGENT, "", *_table(["agent", *head], rows), ""]))
    rows = [
        [
            r.label,
            format_tokens(r.usage.input),
            format_tokens(r.usage.cache_write),
            format_tokens(r.usage.cache_read),
            format_tokens(r.usage.output),
            ", ".join(r.models) if r.models else "-",
        ]
        for r in report.per_agent
    ]
    header = ["agent", "input", "cache write", "cache read", "output", "model"]
    blocks.append("\n".join([TITLE_TOKENS, "", *_table(header, rows), ""]))
    rows = [[r.label, *_stat_cells(r)] for r in report.per_issue]
    blocks.append("\n".join([TITLE_ISSUE, "", *_table(["issue", *head], rows), ""]))
    return "\n".join(blocks)


def main(
    argv: list[str] | None = None,
    *,
    env: Mapping[str, str] | None = None,
    home: Path | None = None,
    tz: tzinfo | None = None,
    stdout: TextIO | None = None,
    stderr: TextIO | None = None,
) -> int:
    out = stdout if stdout is not None else sys.stdout
    err = stderr if stderr is not None else sys.stderr
    environment = env if env is not None else os.environ
    parser = argparse.ArgumentParser(description="Agent usage stats from Claude Code transcripts.")
    sub = parser.add_subparsers(dest="command", required=True)
    report_cmd = sub.add_parser("report", help="print the three usage tables")
    report_cmd.add_argument("project_dir", nargs="?", default=".")
    report_cmd.add_argument("--since", default=None, help="YYYY-MM-DD, local date, inclusive")
    args = parser.parse_args(argv)

    since: date | None = None
    if args.since is not None:
        try:
            since = parse_since(args.since)
        except ValueError:
            err.write("invalid --since date, expected YYYY-MM-DD\n")
            return 2

    folder = transcript_dir(Path(args.project_dir), environment, home)
    skips = SkipCounts()
    runs: list[Run] = []
    try:
        found = discover(folder) if folder.is_dir() else []
    except OSError:
        found = []
    for path, meta in found:
        if meta is None:
            run = parse_transcript(path, ORCHESTRATOR, True, skips)
        else:
            run = parse_transcript(path, read_agent_type(meta), False, skips)
        if run is not None:
            runs.append(run)

    def skip_line() -> None:
        if skips.files or skips.lines:
            err.write(f"skipped {skips.files} files, {skips.lines} lines\n")

    skip_line()
    if not runs:
        err.write(f"no transcripts found in {folder}\n")
        return 1
    kept = filter_since(runs, since, tz)
    if not kept:
        err.write(f"{len(runs)} transcripts found, none start on or after {since}\n")
        return 1
    reconfigure = getattr(out, "reconfigure", None)
    if callable(reconfigure):
        reconfigure(errors="replace")
    out.write(render(build_report(kept)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
