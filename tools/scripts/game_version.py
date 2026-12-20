#!/usr/bin/env python3
"""Game version helper and CI checks (issue #204, ADR 0017).

The version lives in game/version.cfg as MAJOR.MINOR.PATCH. PATCH rises with every pull request
into develop and with every owner playtest round. Commands:

    game_version.py bump                        write the next free number, print it
    game_version.py repair                      keep a good number, replace a stale or colliding one
    game_version.py check-format [path]         CI: the file is valid
    game_version.py check-pr --pr N             CI: pull request into develop
    game_version.py check-push --before S --after S    CI: push to develop (backstop)
    game_version.py stamp-preset PATH           CI: write the version into the Windows preset

Exit codes: 0 ok, 1 check failed, 2 setup error (gh missing, API failure, no git checkout).
bump and repair only write the file; they never commit, push or post. Standard library only; the
gh CLI supplies the GitHub data.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
from dataclasses import dataclass, field
from pathlib import Path
from typing import NamedTuple

VERSION_FILE = "game/version.cfg"
ROOT = Path(__file__).resolve().parents[2]
VERSION_PATH = ROOT / VERSION_FILE
SECTION = "version"
KEY = "number"
HEADER = "; Game version (ADR 0017). Raise it only with tools/scripts/game_version.py."
# Closed pull requests and comments older than this cannot hold the file or a playtest number.
VERSIONING_START = "2026-12-20"
TRUSTED_ASSOCIATIONS = ("OWNER", "MEMBER", "COLLABORATOR")

_NUMBER = r"(0|[1-9][0-9]*)"
_VERSION_RE = re.compile(rf"{_NUMBER}\.{_NUMBER}\.{_NUMBER}")
_PLAYTEST_RE = re.compile(rf"Playtest version: ({_NUMBER}\.{_NUMBER}\.{_NUMBER})")


class SetupError(Exception):
    """gh missing, API failure or no git checkout: exit code 2."""


class Version(NamedTuple):
    major: int
    minor: int
    patch: int

    def __str__(self) -> str:
        return f"{self.major}.{self.minor}.{self.patch}"


ZERO = Version(0, 0, 0)


def parse_version(text: str) -> Version | None:
    match = _VERSION_RE.fullmatch(text)
    if match is None:
        return None
    return Version(int(match.group(1)), int(match.group(2)), int(match.group(3)))


def read_version_text(text: str | None) -> tuple[Version | None, str]:
    """The version in the file text and the error reason ("" when valid). None: no such file."""
    if text is None:
        return None, "missing file"
    section = ""
    raw: str | None = None
    for line in text.splitlines():
        stripped = line.strip()
        if stripped.startswith(";") or stripped == "":
            continue
        if stripped.startswith("[") and stripped.endswith("]"):
            section = stripped[1:-1]
            continue
        if section == SECTION:
            name, separator, value = stripped.partition("=")
            if separator and name.strip() == KEY:
                raw = value.strip()
    if raw is None:
        return None, f"missing [{SECTION}] {KEY}"
    if len(raw) < 2 or not (raw.startswith('"') and raw.endswith('"')):
        return None, f'{KEY} is not a quoted string: {raw}, expected number="MAJOR.MINOR.PATCH"'
    value = raw[1:-1]
    version = parse_version(value)
    if version is None:
        return None, f'not MAJOR.MINOR.PATCH: "{value}"'
    return version, ""


@dataclass
class Snapshot:
    """Every number in use: develop, open pull requests, closed unmerged ones, playtest comments."""

    develop: Version | None = None
    open_prs: dict[int, Version | None] = field(default_factory=dict)
    closed_prs: dict[int, Version | None] = field(default_factory=dict)
    playtest: list[Version] = field(default_factory=list)


def highest_in_use(s: Snapshot) -> Version:
    found: list[Version] = [s.develop or ZERO]
    found.extend(x for x in s.open_prs.values() if x is not None)
    found.extend(x for x in s.closed_prs.values() if x is not None)
    found.extend(s.playtest)
    return max(found)


def next_bump(s: Snapshot) -> Version:
    top = highest_in_use(s)
    return Version(top.major, top.minor, top.patch + 1)


def repair(current: Version | None, own_pr: int | None, s: Snapshot) -> Version:
    """Keep current when it is above develop and no other open pull request has it."""
    if current is not None and current > (s.develop or ZERO):
        taken = any(v == current for n, v in s.open_prs.items() if n != own_pr)
        if not taken:
            return current
    return next_bump(s)


def check_pr(
    own: Version | None,
    own_pr: int,
    develop: Version | None,
    open_prs: dict[int, Version | None],
) -> list[str]:
    if own is None:
        return [f"{VERSION_FILE} has no valid version"]
    errors: list[str] = []
    base = develop or ZERO
    if own <= base:
        errors.append(f"version {own} is not above develop ({base}); run bump or repair")
    for number in sorted(open_prs):
        other = open_prs[number]
        if number != own_pr and other is not None and other == own:
            errors.append(f"version {own} is the same version as #{number}; run repair")
    return errors


def check_push(before: Version | None, after: Version | None) -> list[str]:
    if after is None:
        return [f"{VERSION_FILE} has no valid version after the push"]
    base = before or ZERO
    if after <= base:
        return [f"develop's version {after} did not rise above {base}"]
    return []


def playtest_version(body: str, author_association: str, user_type: str) -> Version | None:
    """The number of a `Playtest version: X.Y.Z` first line from a trusted, non-bot account."""
    if user_type == "Bot" or author_association not in TRUSTED_ASSOCIATIONS:
        return None
    first = body.split("\n", 1)[0].rstrip(" \r")
    match = _PLAYTEST_RE.fullmatch(first)
    return parse_version(match.group(1)) if match else None


def stamp_preset(text: str, v: Version) -> str:
    """Set the Windows file and product version in the Windows Desktop preset options."""
    lines = text.split("\n")
    index = _windows_preset_index(lines)
    if index is None:
        raise ValueError("no Windows Desktop preset found")
    header = f"[preset.{index}.options]"
    start = lines.index(header) if header in lines else -1
    if start < 0:
        raise ValueError(f"no {header} section found")
    end = start + 1
    while end < len(lines) and not (lines[end].startswith("[") and lines[end].endswith("]")):
        end += 1
    wanted = {
        "application/modify_resources": "true",
        "application/file_version": f'"{v}.0"',
        "application/product_version": f'"{v}.0"',
    }
    last_content = end
    while last_content > start + 1 and lines[last_content - 1].strip() == "":
        last_content -= 1
    seen: set[str] = set()
    for position in range(start + 1, end):
        name = lines[position].partition("=")[0]
        if name in wanted:
            lines[position] = f"{name}={wanted[name]}"
            seen.add(name)
    missing = [f"{name}={value}" for name, value in wanted.items() if name not in seen]
    lines[last_content:last_content] = missing
    return "\n".join(lines)


def _windows_preset_index(lines: list[str]) -> int | None:
    current: int | None = None
    for line in lines:
        header = re.fullmatch(r"\[preset\.(\d+)\]", line)
        if header:
            current = int(header.group(1))
        elif current is not None and line.strip() == 'platform="Windows Desktop"':
            return current
    return None


def version_file_text(v: Version) -> str:
    return f'{HEADER}\n[{SECTION}]\n{KEY}="{v}"\n'


# GitHub data -----------------------------------------------------------------------------------


class GhSource:
    """GitHub data through the gh CLI (the user's login locally, GH_TOKEN in CI)."""

    def __init__(self) -> None:
        self.repo = os.environ.get("GITHUB_REPOSITORY") or self._repo_name()

    @staticmethod
    def _run(args: list[str]) -> subprocess.CompletedProcess[str]:
        try:
            return subprocess.run(
                ["gh", *args], capture_output=True, text=True, encoding="utf-8", check=False
            )
        except OSError as error:
            raise SetupError(f"gh CLI not available: {error}") from error

    def _repo_name(self) -> str:
        result = self._run(["repo", "view", "--json", "nameWithOwner"])
        if result.returncode != 0:
            raise SetupError(f"gh repo view failed: {result.stderr.strip()}")
        try:
            return str(json.loads(result.stdout)["nameWithOwner"])
        except (ValueError, KeyError, TypeError) as error:
            raise SetupError(f"gh repo view returned unexpected data: {error}") from error

    def _pages(self, path: str) -> list[dict]:
        result = self._run(["api", "--paginate", "--slurp", path])
        if result.returncode != 0:
            raise SetupError(f"gh api {path} failed: {result.stderr.strip()}")
        try:
            return [item for page in json.loads(result.stdout) for item in page]
        except (ValueError, TypeError) as error:
            raise SetupError(f"gh api {path} returned unexpected data: {error}") from error

    def file_at(self, ref: str) -> str | None:
        path = f"repos/{self.repo}/contents/{VERSION_FILE}?ref={ref}"
        result = self._run(["api", "-H", "Accept: application/vnd.github.raw", path])
        if result.returncode == 0:
            return result.stdout
        if "404" in result.stderr or "Not Found" in result.stderr:
            return None
        raise SetupError(f"gh api {path} failed: {result.stderr.strip()}")

    def version_at(self, ref: str) -> Version | None:
        return read_version_text(self.file_at(ref))[0]

    def develop_version(self) -> Version | None:
        return self.version_at("develop")

    def open_pulls(self) -> list[dict]:
        return self._pages(f"repos/{self.repo}/pulls?state=open&base=develop&per_page=100")

    def head_version(self, number: int) -> Version | None:
        return self.version_at(f"refs/pull/{number}/head")

    def closed_unmerged_pulls(self) -> list[dict]:
        pulls = self._pages(f"repos/{self.repo}/pulls?state=closed&base=develop&per_page=100")
        return [
            p
            for p in pulls
            if p.get("merged_at") is None and str(p.get("closed_at") or "") >= VERSIONING_START
        ]

    def playtest_versions(self) -> list[Version]:
        comments = self._pages(
            f"repos/{self.repo}/issues/comments?since={VERSIONING_START}T00:00:00Z&per_page=100"
        )
        found: list[Version] = []
        for comment in comments:
            if "/pull/" not in str(comment.get("html_url", "")):
                continue
            user = comment.get("user") or {}
            version = playtest_version(
                str(comment.get("body") or ""),
                str(comment.get("author_association", "")),
                str(user.get("type", "")),
            )
            if version is not None:
                found.append(version)
        return found


def build_snapshot(source: GhSource) -> tuple[Snapshot, list[dict]]:
    pulls = source.open_pulls()
    snapshot = Snapshot(
        develop=source.develop_version(),
        open_prs={int(p["number"]): source.head_version(int(p["number"])) for p in pulls},
        closed_prs={
            int(p["number"]): source.head_version(int(p["number"]))
            for p in source.closed_unmerged_pulls()
        },
        playtest=source.playtest_versions(),
    )
    return snapshot, pulls


# Commands --------------------------------------------------------------------------------------


def report(messages: list[str]) -> None:
    in_ci = os.environ.get("GITHUB_ACTIONS") == "true"
    for message in messages:
        text = f"{VERSION_FILE}: {message}"
        print(f"::error file={VERSION_FILE}::{text}" if in_ci else f"error: {text}")


def read_file(path: str) -> str | None:
    file = Path(path)
    return file.read_text(encoding="utf-8") if file.is_file() else None


def write_version(v: Version) -> None:
    VERSION_PATH.write_bytes(version_file_text(v).encode("utf-8"))


def run_git(*args: str) -> subprocess.CompletedProcess[str]:
    try:
        return subprocess.run(
            ["git", *args],
            capture_output=True,
            text=True,
            encoding="utf-8",
            check=False,
            cwd=ROOT,
        )
    except OSError as error:
        raise SetupError(f"git not available: {error}") from error


def git(*args: str) -> str:
    result = run_git(*args)
    if result.returncode != 0:
        raise SetupError(f"git {' '.join(args)} failed: {result.stderr.strip()}")
    return result.stdout


def version_in_commit(sha: str) -> Version | None:
    """The version at a commit. Only a missing commit or file counts as no version (0.0.0)."""
    git("rev-parse", "--git-dir")  # git missing or not a checkout: setup error
    if re.fullmatch(r"0+", sha):
        return None
    spec = f"{sha}:{VERSION_FILE}"
    if run_git("cat-file", "-e", f"{sha}^{{commit}}").returncode != 0:
        return None
    if run_git("cat-file", "-e", spec).returncode != 0:
        return None
    return read_version_text(git("show", spec))[0]


def cmd_check_format(args: argparse.Namespace) -> int:
    version, reason = read_version_text(read_file(args.path))
    if version is None:
        report([reason])
        return 1
    print(f"{VERSION_FILE}: {version}")
    return 0


def cmd_check_pr(args: argparse.Namespace) -> int:
    source = GhSource()
    own, reason = read_version_text(read_file(str(VERSION_PATH)))
    open_prs = {
        int(p["number"]): source.head_version(int(p["number"])) for p in source.open_pulls()
    }
    errors = check_pr(own, args.pr, source.develop_version(), open_prs)
    if own is None:
        errors = [reason]
    if errors:
        report(errors)
        return 1
    print(f"{VERSION_FILE}: {own} is above develop and unique among open pull requests")
    return 0


def cmd_check_push(args: argparse.Namespace) -> int:
    errors = check_push(version_in_commit(args.before), version_in_commit(args.after))
    if errors:
        report(errors)
        return 1
    print("develop's version rose")
    return 0


def cmd_bump(_: argparse.Namespace) -> int:
    snapshot, _pulls = build_snapshot(GhSource())
    new = next_bump(snapshot)
    write_version(new)
    print(new)
    return 0


def cmd_repair(_: argparse.Namespace) -> int:
    source = GhSource()
    snapshot, pulls = build_snapshot(source)
    branch = git("rev-parse", "--abbrev-ref", "HEAD").strip()
    own_pr = next((int(p["number"]) for p in pulls if p["head"]["ref"] == branch), None)
    current = read_version_text(read_file(str(VERSION_PATH)))[0]
    new = repair(current, own_pr, snapshot)
    if current == new:
        print(f"unchanged {new}")
    else:
        write_version(new)
        print(f"{current or 'missing'} -> {new}")
    return 0


def cmd_stamp_preset(args: argparse.Namespace) -> int:
    version, reason = read_version_text(read_file(str(VERSION_PATH)))
    if version is None:
        report([reason])
        return 1
    path = Path(args.path)
    path.write_bytes(stamp_preset(path.read_text(encoding="utf-8"), version).encode("utf-8"))
    print(f"stamped {path} with {version}.0")
    return 0


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description=__doc__.split("\n", 1)[0])
    sub = parser.add_subparsers(dest="command", required=True)
    sub.add_parser("bump").set_defaults(func=cmd_bump)
    sub.add_parser("repair").set_defaults(func=cmd_repair)
    fmt = sub.add_parser("check-format")
    fmt.add_argument("path", nargs="?", default=str(VERSION_PATH))
    fmt.set_defaults(func=cmd_check_format)
    pr = sub.add_parser("check-pr")
    pr.add_argument("--pr", type=int, required=True)
    pr.set_defaults(func=cmd_check_pr)
    push = sub.add_parser("check-push")
    push.add_argument("--before", required=True)
    push.add_argument("--after", required=True)
    push.set_defaults(func=cmd_check_push)
    stamp = sub.add_parser("stamp-preset")
    stamp.add_argument("path")
    stamp.set_defaults(func=cmd_stamp_preset)
    return parser


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    try:
        return int(args.func(args))
    except (KeyError, TypeError, ValueError) as error:
        print(f"error: unexpected data: {error!r}")
        return 2
    except SetupError as error:
        print(f"::error::{error}" if os.environ.get("GITHUB_ACTIONS") == "true" else f"error: {error}")
        return 2


if __name__ == "__main__":
    sys.exit(main())
