"""Night guard hook (SessionStart, UserPromptSubmit, PostToolUse).

On a night before a work day it reminds the owner and Claude that the PC goes
off at the shutdown time, so long runs are planned to finish in time. It only
reminds: it always exits 0 and never blocks (errors go to stderr as one line).

Hook use (.claude/settings.json): py .claude/hooks/night_guard.py <Event>
Check by hand:  py .claude/hooks/night_guard.py status
Test a time:    NIGHT_GUARD_NOW=2026-12-08T23:20 py .claude/hooks/night_guard.py status

NIGHT_GUARD_NOW is a local wall-clock time, YYYY-MM-DDTHH:MM or with :SS (seconds
are ignored; a space may replace the T). A Z or offset suffix or any other format
is rejected, never converted.
NIGHT_GUARD_ROOT replaces the root folder for the settings and the state file;
unset, the root is the repository of this hook. Tests set it to a temp folder.

Settings (optional, gitignored): config/local/night-guard.json, for example
  {"shutdown": "23:55", "plan": "22:00", "wrapUp": "23:15", "stop": "23:40",
   "country": "HU", "extraHolidays": ["2027-01-02"], "extraWorkdays": ["2027-01-09"]}
extraWorkdays are Saturdays made work days; extraHolidays are bridge days off.
The clock values must satisfy plan <= wrapUp <= stop <= shutdown, otherwise all
four return to the defaults.

State: .claude/state/night-guard.json, {"seen": {"<session_id>|<agent_id>": "<day>|<stage>"}}.
After a tool call the hook speaks once per speaker, day and stage.
"""

import json
import os
import re
import sys
import tempfile
from dataclasses import dataclass, replace
from datetime import date, datetime, timedelta
from pathlib import Path

CLOCK = re.compile(r"([01]\d|2[0-3]):[0-5]\d", re.ASCII)
NOW_FORMAT = re.compile(r"\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}(:\d{2})?", re.ASCII)
EVENTS = ("SessionStart", "UserPromptSubmit", "PostToolUse")
KEEP_DAYS = 2


@dataclass(frozen=True)
class Settings:
    shutdown: str
    plan: str
    wrap_up: str
    stop: str
    country: str
    extra_holidays: tuple[str, ...]
    extra_workdays: tuple[str, ...]


DEFAULTS: Settings = Settings("23:55", "22:00", "23:15", "23:40", "HU", (), ())


def root() -> Path:
    env: str = os.environ.get("NIGHT_GUARD_ROOT", "")
    if env:
        return Path(env)
    return Path(__file__).resolve().parents[2]


def minutes_of(hhmm: str) -> int:
    hours, minutes = hhmm.split(":")
    return int(hours) * 60 + int(minutes)


def load_settings(path: Path) -> Settings:
    try:
        raw: object = json.loads(path.read_text(encoding="utf-8-sig"))
    except (OSError, ValueError):
        return DEFAULTS
    if not isinstance(raw, dict):
        return DEFAULTS

    def clock(key: str, default: str) -> str:
        value: object = raw.get(key)
        if isinstance(value, str) and CLOCK.fullmatch(value):
            return value
        return default

    def names(key: str) -> tuple[str, ...]:
        value: object = raw.get(key)
        if isinstance(value, list) and all(isinstance(x, str) for x in value):
            return tuple(value)
        return ()

    country: object = raw.get("country")
    loaded: Settings = Settings(
        shutdown=clock("shutdown", DEFAULTS.shutdown),
        plan=clock("plan", DEFAULTS.plan),
        wrap_up=clock("wrapUp", DEFAULTS.wrap_up),
        stop=clock("stop", DEFAULTS.stop),
        country=country if isinstance(country, str) else DEFAULTS.country,
        extra_holidays=names("extraHolidays"),
        extra_workdays=names("extraWorkdays"),
    )
    order: list[int] = [
        minutes_of(v) for v in (loaded.plan, loaded.wrap_up, loaded.stop, loaded.shutdown)
    ]
    if order != sorted(order):
        sys.stderr.write("night-guard: clock times out of order, using defaults\n")
        loaded = replace(
            loaded,
            shutdown=DEFAULTS.shutdown,
            plan=DEFAULTS.plan,
            wrap_up=DEFAULTS.wrap_up,
            stop=DEFAULTS.stop,
        )
    return loaded


def easter(year: int) -> date:
    # Anonymous Gregorian algorithm
    a: int = year % 19
    b: int = year // 100
    c: int = year % 100
    d: int = b // 4
    e: int = b % 4
    f: int = (b + 8) // 25
    g: int = (b - f + 1) // 3
    h: int = (19 * a + b - d - g + 15) % 30
    i: int = c // 4
    k: int = c % 4
    ell: int = (32 + 2 * e + 2 * i - h - k) % 7
    m: int = (a + 11 * h + 22 * ell) // 451
    month: int = (h + ell - 7 * m + 114) // 31
    day: int = (h + ell - 7 * m + 114) % 31 + 1
    return date(year, month, day)


def public_holidays(year: int, country: str) -> set[date]:
    if country != "HU":
        return set()
    sunday: date = easter(year)
    fixed: list[tuple[int, int]] = [
        (1, 1),
        (3, 15),
        (5, 1),
        (8, 20),
        (10, 23),
        (11, 1),
        (12, 24),
        (12, 25),
        (12, 26),
    ]
    days: set[date] = {date(year, m, d) for m, d in fixed}
    for offset in (-2, 1, 50):
        days.add(sunday + timedelta(days=offset))
    return days


def is_workday(day: date, s: Settings) -> bool:
    text: str = day.isoformat()
    if text in s.extra_workdays:
        return True
    if text in s.extra_holidays:
        return False
    if day.weekday() >= 5:
        return False
    return day not in public_holidays(day.year, s.country)


def check(now: datetime, s: Settings) -> tuple[str, str]:
    mins: int = now.hour * 60 + now.minute
    after_midnight: bool = mins < 5 * 60
    next_day: date = now.date() + timedelta(days=0 if after_midnight else 1)
    if not is_workday(next_day, s):
        return "none", ""
    left: int = max(0, minutes_of(s.shutdown) - mins)
    clock: str = f"{now.hour:02d}:{now.minute:02d}"
    word: str = "Today" if after_midnight else "Tomorrow"
    ahead: str = (
        f"{word} ({next_day.isoformat()}) is a work day; "
        f"the owner turns the PC off at {s.shutdown}."
    )
    if after_midnight:
        return "late", (
            f"Night guard {clock}: past the owner's bedtime. {ahead} Do not start anything new: "
            "leave the work in a resumable state (commit or handoff note) and tell the owner "
            "to go to sleep."
        )
    if mins >= minutes_of(s.stop):
        return "stop", (
            f"Night guard {clock}: {left} min to shutdown. {ahead} Stop now: no new runs; "
            "save the state (commit or handoff note) and give the owner a short summary of "
            "where to resume."
        )
    if mins >= minutes_of(s.wrap_up):
        return "wrapUp", (
            f"Night guard {clock}: {left} min to shutdown. {ahead} Wrap up: finish only what "
            f"ends well before {s.stop}; start no long runs; plan the rest for tomorrow."
        )
    if mins >= minutes_of(s.plan):
        return "plan", (
            f"Night guard {clock}: {left} min to shutdown. {ahead} Plan accordingly: only "
            f"start work that finishes before {s.wrap_up}; split longer runs and leave a "
            "resumable state."
        )
    return "none", ""


def parse_now(value: str) -> datetime:
    if not NOW_FORMAT.fullmatch(value):
        raise ValueError(f"NIGHT_GUARD_NOW must be local YYYY-MM-DDTHH:MM, got {value!r}")
    return datetime.strptime(value[:10] + " " + value[11:16], "%Y-%m-%d %H:%M")


def speaker(payload: object) -> str:
    if not isinstance(payload, dict):
        return "|"
    session: object = payload.get("session_id")
    agent: object = payload.get("agent_id")
    return f"{session if isinstance(session, str) else ''}|{agent if isinstance(agent, str) else ''}"


def read_seen(state_path: Path) -> dict[str, str]:
    try:
        data: object = json.loads(state_path.read_text(encoding="utf-8-sig"))
    except (OSError, ValueError):
        return {}
    if not isinstance(data, dict):
        return {}
    seen: object = data.get("seen")
    if not isinstance(seen, dict):
        return {}
    return {k: v for k, v in seen.items() if isinstance(k, str) and isinstance(v, str)}


def should_speak(state_path: Path, who: str, day: date, stage: str, event: str) -> bool:
    seen: dict[str, str] = read_seen(state_path)
    key: str = f"{day.isoformat()}|{stage}"
    if event == "PostToolUse" and seen.get(who) == key:
        return False
    seen[who] = key
    oldest: date = day - timedelta(days=KEEP_DAYS)
    kept: dict[str, str] = {}
    for name, value in seen.items():
        try:
            entry_day: date = date.fromisoformat(value.split("|")[0])
        except ValueError:
            continue
        if entry_day >= oldest:
            kept[name] = value
    tmp_name: str = ""
    try:
        state_path.parent.mkdir(parents=True, exist_ok=True)
        fd, tmp_name = tempfile.mkstemp(dir=state_path.parent, prefix="night-guard-", suffix=".tmp")
        with os.fdopen(fd, "w", encoding="utf-8", newline="\n") as handle:
            handle.write(json.dumps({"seen": kept}) + "\n")
        os.replace(tmp_name, state_path)
        tmp_name = ""
    except OSError as error:
        sys.stderr.write(f"night-guard: cannot write state: {error}\n")
        if tmp_name:
            try:
                os.unlink(tmp_name)
            except OSError:
                pass
    return True


def read_payload() -> object:
    try:
        text: str = sys.stdin.buffer.read().decode("utf-8", errors="replace")
        return json.loads(text)
    except (OSError, ValueError):
        return None


def main(argv: list[str]) -> int:
    event: str = argv[1] if len(argv) > 1 else "status"
    if event != "status" and event not in EVENTS:
        sys.stderr.write(f"night-guard: unknown argument {event!r}\n")
        return 0
    fake: str = os.environ.get("NIGHT_GUARD_NOW", "")
    now: datetime = parse_now(fake) if fake else datetime.now()
    stage, message = check(now, load_settings(root() / "config" / "local" / "night-guard.json"))
    if event == "status":
        sys.stdout.write((message or "Night guard: no reminder now.") + "\n")
        return 0
    if stage == "none":
        return 0
    who: str = speaker(read_payload())
    if not should_speak(root() / ".claude" / "state" / "night-guard.json", who, now.date(), stage, event):
        return 0
    sys.stdout.write(
        json.dumps(
            {
                "systemMessage": message,
                "hookSpecificOutput": {"hookEventName": event, "additionalContext": message},
            }
        )
    )
    return 0


if __name__ == "__main__":
    try:
        code: int = main(sys.argv)
    except Exception as error:  # a reminder hook must never break a session
        sys.stderr.write(f"night-guard: {error}\n")
        code = 0
    sys.exit(code)
