"""Tests for .claude/hooks/night_guard.py (issue #203).

Unit tests import the hook as a module and call its pure functions; hook tests run
it as a subprocess. Every run uses NIGHT_GUARD_ROOT (a temp folder) and
NIGHT_GUARD_NOW (a fixed local time), so the real clock, `.claude/state` and
`config/local` are never touched. All times are naive local datetimes.
"""

import contextlib
import dataclasses
import importlib.util
import io
import json
import os
import re
import subprocess
import sys
import tempfile
import unittest
from datetime import date, datetime
from pathlib import Path
from types import ModuleType

ROOT = Path(__file__).resolve().parents[2]
HOOK = ROOT / ".claude" / "hooks" / "night_guard.py"

MONDAY = "2027-03-08"
TUESDAY = "2027-03-09"
EVENTS = ["SessionStart", "UserPromptSubmit", "PostToolUse"]
# Easter Sunday for 2025 to 2028.
EASTER = {
    2025: date(2025, 4, 20),
    2026: date(2026, 4, 5),
    2027: date(2027, 3, 28),
    2028: date(2028, 4, 16),
}
FIXED_HOLIDAYS = [(1, 1), (3, 15), (5, 1), (8, 20), (10, 23), (11, 1), (12, 24), (12, 25), (12, 26)]


def load_hook() -> ModuleType:
    if not HOOK.exists():
        raise AssertionError(f"hook is missing: {HOOK}")
    spec = importlib.util.spec_from_file_location("night_guard", HOOK)
    if spec is None or spec.loader is None:
        raise AssertionError(f"cannot load {HOOK}")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def at(text: str) -> datetime:
    return datetime.strptime(text, "%Y-%m-%d %H:%M")


class HookModuleTest(unittest.TestCase):
    """Base for unit tests: loads the hook in setUpClass, not at import time."""

    hook: ModuleType

    @classmethod
    def setUpClass(cls) -> None:
        cls.hook = load_hook()

    def settings(self, **changes: object) -> object:
        return dataclasses.replace(self.hook.DEFAULTS, **changes)

    def stage(self, text: str, settings: object = None) -> str:
        s = settings if settings is not None else self.hook.DEFAULTS
        return self.hook.check(at(text), s)[0]

    def message(self, text: str, settings: object = None) -> str:
        s = settings if settings is not None else self.hook.DEFAULTS
        return self.hook.check(at(text), s)[1]


class StageBoundaryTest(HookModuleTest):
    def test_ac1_defaults(self) -> None:
        s = self.hook.DEFAULTS
        self.assertEqual(
            (s.shutdown, s.plan, s.wrap_up, s.stop, s.country, s.extra_holidays, s.extra_workdays),
            ("23:55", "22:00", "23:15", "23:40", "HU", (), ()),
        )

    def test_ac1_stage_boundaries_to_the_minute(self) -> None:
        cases = [
            (f"{MONDAY} 21:59", "none"),
            (f"{MONDAY} 22:00", "plan"),
            (f"{MONDAY} 23:14", "plan"),
            (f"{MONDAY} 23:15", "wrapUp"),
            (f"{MONDAY} 23:39", "wrapUp"),
            (f"{MONDAY} 23:40", "stop"),
            (f"{MONDAY} 23:55", "stop"),
            (f"{MONDAY} 23:59", "stop"),
            (f"{TUESDAY} 00:00", "late"),
            (f"{TUESDAY} 04:59", "late"),
            (f"{TUESDAY} 05:00", "none"),
            (f"{TUESDAY} 12:00", "none"),
        ]
        for text, expected in cases:
            with self.subTest(time=text):
                self.assertEqual(self.stage(text), expected)

    def test_ac1_plan_message_content(self) -> None:
        msg = self.message(f"{MONDAY} 22:00")
        self.assertTrue(msg.startswith("Night guard 22:00"), msg)
        for needle in ["2027-03-09", "23:55", "23:15", "115"]:
            self.assertIn(needle, msg)
        self.assertIn("2027-03-09", self.message(f"{MONDAY} 23:14"))

    def test_ac4_every_message_starts_with_night_guard(self) -> None:
        for text in [f"{MONDAY} 22:00", f"{MONDAY} 23:15", f"{MONDAY} 23:40", f"{TUESDAY} 00:00"]:
            with self.subTest(time=text):
                self.assertTrue(self.message(text).startswith("Night guard"))

    def test_ac1_late_message_names_today_and_sleep(self) -> None:
        for text in [f"{TUESDAY} 00:00", f"{TUESDAY} 04:59"]:
            with self.subTest(time=text):
                msg = self.message(text)
                self.assertIn("Today (2027-03-09)", msg)
                self.assertIn("sleep", msg.lower())

    def test_ac4_stop_message_asks_for_saved_state_and_summary(self) -> None:
        msg = self.message(f"{MONDAY} 23:40")
        self.assertIn("commit", msg.lower())
        self.assertIn("handoff note", msg.lower())
        self.assertIn("resume", msg.lower())

    def test_ac4_late_message_says_start_nothing_and_resumable(self) -> None:
        msg = self.message(f"{TUESDAY} 00:30").lower()
        self.assertIn("sleep", msg)
        self.assertRegex(msg, r"nothing|not start|no new")
        self.assertIn("resum", msg)

    def test_ac1_minutes_to_shutdown_never_negative(self) -> None:
        for text in [f"{MONDAY} 23:55", f"{MONDAY} 23:57", f"{MONDAY} 23:59"]:
            with self.subTest(time=text):
                msg = self.message(text)
                self.assertEqual(self.stage(text), "stop")
                self.assertIn("0 min", msg)
                self.assertNotRegex(msg, r"-\d+ ?min")
                self.assertNotIn("-", re.sub(r"\d{4}-\d{2}-\d{2}", "", msg))

    def test_ac1_late_stage_starts_at_midnight_not_at_shutdown(self) -> None:
        self.assertEqual(self.stage(f"{MONDAY} 23:56"), "stop")
        self.assertEqual(self.stage(f"{TUESDAY} 00:00"), "late")

    def test_ac1_custom_times_move_every_boundary(self) -> None:
        s = self.settings(plan="21:00", wrap_up="22:00", stop="22:30", shutdown="23:00")
        cases = [
            ("20:59", "none"),
            ("21:00", "plan"),
            ("21:59", "plan"),
            ("22:00", "wrapUp"),
            ("22:29", "wrapUp"),
            ("22:30", "stop"),
            ("23:00", "stop"),
            ("23:59", "stop"),
        ]
        for clock, expected in cases:
            with self.subTest(time=clock):
                self.assertEqual(self.stage(f"{MONDAY} {clock}", s), expected)
        msg = self.message(f"{MONDAY} 21:00", s)
        self.assertTrue(msg.startswith("Night guard 21:00"), msg)
        self.assertIn("23:00", msg)
        self.assertIn("120", msg)

    def test_ac1_equal_plan_and_wrap_up_skips_plan(self) -> None:
        s = self.settings(plan="22:00", wrap_up="22:00")
        self.assertEqual(self.stage(f"{MONDAY} 21:59", s), "none")
        self.assertEqual(self.stage(f"{MONDAY} 22:00", s), "wrapUp")
        self.assertEqual(self.stage(f"{MONDAY} 22:30", s), "wrapUp")


class WorkdayTest(HookModuleTest):
    def test_ac2_easter_dates(self) -> None:
        for year, expected in EASTER.items():
            with self.subTest(year=year):
                self.assertEqual(self.hook.easter(year), expected)

    def test_ac2_hungarian_holiday_set(self) -> None:
        for year, easter in EASTER.items():
            with self.subTest(year=year):
                days = self.hook.public_holidays(year, "HU")
                expected = {date(year, m, d) for m, d in FIXED_HOLIDAYS}
                expected |= {
                    date.fromordinal(easter.toordinal() - 2),
                    date.fromordinal(easter.toordinal() + 1),
                    date.fromordinal(easter.toordinal() + 50),
                }
                self.assertEqual(set(days), expected)

    def test_ac2_other_country_has_no_holidays(self) -> None:
        self.assertEqual(set(self.hook.public_holidays(2027, "XX")), set())

    def test_ac2_friday_and_saturday_nights_are_silent(self) -> None:
        self.assertEqual(self.stage("2027-03-12 22:30"), "none")  # Friday
        self.assertEqual(self.stage("2027-03-13 22:30"), "none")  # Saturday

    def test_ac2_sunday_to_thursday_nights_plan(self) -> None:
        for day in ["2027-03-07", "2027-03-08", "2027-03-09", "2027-03-10", "2027-03-11"]:
            with self.subTest(day=day):
                self.assertEqual(self.stage(f"{day} 22:30"), "plan")

    def test_ac2_nights_before_holidays_are_silent(self) -> None:
        for text in [
            "2027-03-25 22:30",  # Good Friday 03-26
            "2027-03-28 22:30",  # Easter Monday 03-29
            "2027-05-16 22:30",  # Whit Monday 05-17
            "2026-12-31 22:30",  # 2027-01-01
        ]:
            with self.subTest(time=text):
                self.assertEqual(self.stage(text), "none")

    def test_ac2_every_holiday_is_not_a_workday_and_its_eve_is_silent(self) -> None:
        for year, easter in EASTER.items():
            days = [date(year, m, d) for m, d in FIXED_HOLIDAYS]
            days += [
                date.fromordinal(easter.toordinal() + offset) for offset in (-2, 1, 50)
            ]
            for holiday in days:
                with self.subTest(holiday=holiday.isoformat()):
                    self.assertFalse(self.hook.is_workday(holiday, self.hook.DEFAULTS))
                    eve = date.fromordinal(holiday.toordinal() - 1)
                    self.assertEqual(self.stage(f"{eve.isoformat()} 22:30"), "none")

    def test_ac2_half_past_midnight(self) -> None:
        self.assertEqual(self.stage("2027-03-15 00:30"), "none")  # public holiday
        self.assertEqual(self.stage("2027-03-13 00:30"), "none")  # Saturday
        self.assertEqual(self.stage("2027-03-14 00:30"), "none")  # Sunday
        self.assertEqual(self.stage("2027-03-08 00:30"), "late")  # Monday

    def test_ac2_day_after_holiday_is_a_workday(self) -> None:
        self.assertTrue(self.hook.is_workday(date(2027, 3, 25), self.hook.DEFAULTS))
        self.assertEqual(self.stage("2027-12-26 22:30"), "plan")  # Monday 12-27 works

    def test_ac2_working_saturday(self) -> None:
        s = self.settings(extra_workdays=("2027-01-09",))
        self.assertEqual(self.stage("2027-01-08 22:30", s), "plan")
        self.assertIn("Tomorrow (2027-01-09)", self.message("2027-01-08 22:30", s))
        self.assertEqual(self.stage("2027-01-08 22:30"), "none")
        self.assertEqual(self.stage("2027-01-09 00:30", s), "late")

    def test_ac2_extra_workday_beats_public_holiday_and_extra_holiday(self) -> None:
        s = self.settings(extra_workdays=("2027-03-15",))
        self.assertEqual(self.stage("2027-03-14 22:30", s), "plan")
        both = self.settings(extra_workdays=("2027-03-09",), extra_holidays=("2027-03-09",))
        self.assertTrue(self.hook.is_workday(date(2027, 3, 9), both))

    def test_ac2_bridge_day_is_a_holiday(self) -> None:
        s = self.settings(extra_holidays=("2027-03-09",))
        self.assertEqual(self.stage("2027-03-08 22:30", s), "none")
        self.assertEqual(self.stage("2027-03-09 00:30", s), "none")
        self.assertEqual(self.stage("2027-03-08 22:30"), "plan")

    def test_ac2_other_country_means_weekends_only(self) -> None:
        s = self.settings(country="XX")
        self.assertEqual(self.stage("2027-03-14 22:30", s), "plan")
        self.assertTrue(self.hook.is_workday(date(2027, 3, 15), s))
        self.assertFalse(self.hook.is_workday(date(2027, 3, 13), s))


class SettingsTest(HookModuleTest):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self._tmp.cleanup)
        self.path = Path(self._tmp.name) / "night-guard.json"

    def load(self, content: str | bytes | None) -> tuple[object, str]:
        if isinstance(content, str):
            self.path.write_text(content, encoding="utf-8")
        elif isinstance(content, bytes):
            self.path.write_bytes(content)
        err = io.StringIO()
        with contextlib.redirect_stderr(err):
            loaded = self.hook.load_settings(self.path)
        return loaded, err.getvalue()

    def test_ac3_missing_file_gives_defaults(self) -> None:
        loaded, _ = self.load(None)
        self.assertEqual(loaded, self.hook.DEFAULTS)

    def test_ac3_empty_invalid_null_and_array_give_defaults(self) -> None:
        for content in ["", "   \n", "not json", "{", "null", "[]", '["plan"]', "42", '"x"']:
            with self.subTest(content=content):
                loaded, _ = self.load(content)
                self.assertEqual(loaded, self.hook.DEFAULTS)

    def test_ac3_invalid_utf8_does_not_crash(self) -> None:
        loaded, _ = self.load(b"\xff\xfe\x00{")
        self.assertEqual(loaded, self.hook.DEFAULTS)

    def test_ac3_bom_file_is_read(self) -> None:
        content = b"\xef\xbb\xbf" + json.dumps({"stop": "23:30", "country": "XX"}).encode()
        loaded, _ = self.load(content)
        self.assertEqual(loaded.stop, "23:30")
        self.assertEqual(loaded.country, "XX")

    def test_ac3_valid_values_are_kept(self) -> None:
        data = {
            "plan": "21:00",
            "wrapUp": "22:00",
            "stop": "22:30",
            "shutdown": "23:00",
            "country": "XX",
            "extraHolidays": ["2027-03-09"],
            "extraWorkdays": ["2027-01-09", "2027-03-15"],
        }
        loaded, err = self.load(json.dumps(data))
        self.assertEqual(
            (loaded.plan, loaded.wrap_up, loaded.stop, loaded.shutdown, loaded.country),
            ("21:00", "22:00", "22:30", "23:00", "XX"),
        )
        self.assertEqual(tuple(loaded.extra_holidays), ("2027-03-09",))
        self.assertEqual(tuple(loaded.extra_workdays), ("2027-01-09", "2027-03-15"))
        self.assertEqual(err, "")

    def test_ac3_each_invalid_value_falls_back_to_its_own_default(self) -> None:
        for bad in ["soon", "25:00", "23:5", "", "22:30\n", " 22:30", "22:60", 2230, None, ["22:30"]]:
            with self.subTest(bad=bad):
                loaded, _ = self.load(json.dumps({"plan": bad, "stop": "23:30"}))
                self.assertEqual(loaded.plan, "22:00")
                self.assertEqual(loaded.stop, "23:30")
                self.assertEqual(loaded.wrap_up, "23:15")
                self.assertEqual(loaded.shutdown, "23:55")

    def test_ac3_invalid_values_never_produce_nan(self) -> None:
        data = {"plan": "soon", "wrapUp": "25:00", "stop": "23:5", "shutdown": "x"}
        loaded, _ = self.load(json.dumps(data))
        for text in [f"{MONDAY} 22:10", f"{MONDAY} 23:20", f"{MONDAY} 23:50", f"{TUESDAY} 00:10"]:
            self.assertNotIn("NaN", self.hook.check(at(text), loaded)[1])

    def test_ac3_out_of_order_values_return_all_four_to_defaults(self) -> None:
        cases = [
            {"plan": "23:30", "wrapUp": "23:15"},
            {"stop": "23:50", "shutdown": "23:00"},
            {"plan": "23:50"},  # alone, against the default wrap-up 23:15
            {"wrapUp": "23:50"},
            {"shutdown": "23:30"},
        ]
        for data in cases:
            with self.subTest(data=data):
                full = dict(data, country="XX", extraHolidays=["2027-03-09"])
                loaded, err = self.load(json.dumps(full))
                self.assertEqual(
                    (loaded.plan, loaded.wrap_up, loaded.stop, loaded.shutdown),
                    ("22:00", "23:15", "23:40", "23:55"),
                )
                self.assertEqual(loaded.country, "XX")
                self.assertEqual(tuple(loaded.extra_holidays), ("2027-03-09",))
                self.assertEqual(len(err.strip().splitlines()), 1, err)

    def test_ac3_out_of_order_other_valid_values_do_not_survive(self) -> None:
        data = {"plan": "21:00", "wrapUp": "22:00", "stop": "23:50", "shutdown": "23:00"}
        loaded, _ = self.load(json.dumps(data))
        self.assertEqual(loaded.plan, "22:00")

    def test_ac3_stop_alone_after_default_wrap_up_is_fine(self) -> None:
        loaded, err = self.load(json.dumps({"stop": "23:50"}))
        self.assertEqual(loaded.stop, "23:50")
        self.assertEqual(err, "")

    def test_ac3_equal_neighbours_are_in_order(self) -> None:
        data = {"plan": "22:00", "wrapUp": "22:00", "stop": "22:00", "shutdown": "22:00"}
        loaded, err = self.load(json.dumps(data))
        self.assertEqual((loaded.plan, loaded.shutdown), ("22:00", "22:00"))
        self.assertEqual(err, "")

    def test_ac3_out_of_order_stages_never_skip(self) -> None:
        loaded, _ = self.load(json.dumps({"plan": "23:30", "wrapUp": "23:15"}))
        self.assertEqual(self.hook.check(at(f"{MONDAY} 22:00"), loaded)[0], "plan")

    def test_ac3_wrong_list_types_become_empty(self) -> None:
        for value in [None, 5, "2027-03-09", ["2027-03-09", 5], [None], {"a": 1}]:
            with self.subTest(value=value):
                data = {"extraHolidays": value, "extraWorkdays": value}
                loaded, _ = self.load(json.dumps(data))
                self.assertEqual(tuple(loaded.extra_holidays), ())
                self.assertEqual(tuple(loaded.extra_workdays), ())

    def test_ac3_wrong_country_type_falls_back(self) -> None:
        for value in [None, 5, ["HU"]]:
            with self.subTest(value=value):
                loaded, _ = self.load(json.dumps({"country": value}))
                self.assertEqual(loaded.country, "HU")

    def test_ac3_file_is_read_on_every_call(self) -> None:
        first, _ = self.load(json.dumps({"stop": "23:30"}))
        second, _ = self.load(json.dumps({"stop": "23:45"}))
        self.assertEqual((first.stop, second.stop), ("23:30", "23:45"))
        self.path.unlink()
        third, _ = self.load(None)
        self.assertEqual(third, self.hook.DEFAULTS)


class ParseNowTest(HookModuleTest):
    def test_ac4_valid_forms(self) -> None:
        expected = datetime(2027, 3, 8, 22, 5)
        for value in ["2027-03-08T22:05", "2027-03-08T22:05:00", "2027-03-08T22:05:59", "2027-03-08 22:05"]:
            with self.subTest(value=value):
                self.assertEqual(self.hook.parse_now(value), expected)

    def test_ac4_result_is_naive(self) -> None:
        self.assertIsNone(self.hook.parse_now("2027-03-08T22:05").tzinfo)

    def test_ac4_zone_suffix_and_other_formats_are_rejected(self) -> None:
        for value in [
            "2027-03-08T22:05Z",
            "2027-03-08T22:05:00Z",
            "2027-03-08T22:05+01:00",
            "2027-03-08T22:05:00-05:00",
            "2027-03-08T22:05+0100",
            "garbage",
            "",
            "2027-03-08",
            "22:05",
            "2027-03-08T25:00",
            "2027-02-30T10:00",
            "2027-03-08T22:05\n",
            "2027-03-08T22:5",
            "8/3/2027 22:05",
        ]:
            with self.subTest(value=value):
                with self.assertRaises(ValueError):
                    self.hook.parse_now(value)


class SpeakerTest(HookModuleTest):
    def test_ac5_speaker_keys(self) -> None:
        cases = [
            ({"session_id": "abc"}, "abc|"),
            ({"session_id": "abc", "agent_id": "sub1"}, "abc|sub1"),
            ({}, "|"),
            (None, "|"),
            ([], "|"),
            ("text", "|"),
            (7, "|"),
            ({"session_id": 5, "agent_id": "a"}, "|a"),
            ({"session_id": "abc", "agent_id": None}, "abc|"),
            ({"session_id": ["x"], "agent_id": {"y": 1}}, "|"),
        ]
        for payload, expected in cases:
            with self.subTest(payload=payload):
                self.assertEqual(self.hook.speaker(payload), expected)


class ShouldSpeakTest(HookModuleTest):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self._tmp.cleanup)
        self.path = Path(self._tmp.name) / "state" / "night-guard.json"
        self.path.parent.mkdir()

    def seen(self) -> dict:
        return json.loads(self.path.read_text(encoding="utf-8"))["seen"]

    def test_ac5_post_tool_use_speaks_once_per_stage(self) -> None:
        day = date(2027, 3, 8)
        steps = [("plan", True), ("plan", False), ("wrapUp", True), ("wrapUp", False), ("stop", True)]
        for stage, expected in steps:
            with self.subTest(stage=stage, expected=expected):
                self.assertEqual(self.hook.should_speak(self.path, "abc|", day, stage, "PostToolUse"), expected)
        self.assertEqual(self.seen()["abc|"], "2027-03-08|stop")

    def test_ac5_speakers_are_independent(self) -> None:
        day = date(2027, 3, 8)
        self.assertTrue(self.hook.should_speak(self.path, "abc|sub1", day, "plan", "PostToolUse"))
        self.assertTrue(self.hook.should_speak(self.path, "abc|", day, "plan", "PostToolUse"))
        self.assertFalse(self.hook.should_speak(self.path, "abc|", day, "plan", "PostToolUse"))
        self.assertTrue(self.hook.should_speak(self.path, "abc|sub2", day, "plan", "PostToolUse"))

    def test_ac5_next_evening_speaks_again(self) -> None:
        self.assertTrue(self.hook.should_speak(self.path, "abc|", date(2027, 3, 8), "plan", "PostToolUse"))
        self.assertTrue(self.hook.should_speak(self.path, "abc|", date(2027, 3, 9), "plan", "PostToolUse"))

    def test_ac5_session_start_and_prompt_always_speak_and_record(self) -> None:
        day = date(2027, 3, 8)
        for event in ["SessionStart", "UserPromptSubmit", "SessionStart"]:
            with self.subTest(event=event):
                self.assertTrue(self.hook.should_speak(self.path, "abc|", day, "plan", event))
        self.assertFalse(self.hook.should_speak(self.path, "abc|", day, "plan", "PostToolUse"))

    def test_ac5_corrupt_or_wrong_shape_state_counts_as_empty(self) -> None:
        for content in ["", "not json", "null", "[]", '{"seen": []}', '{"seen": "x"}', '{"seen": {"abc|": 5}}', "{}"]:
            with self.subTest(content=content):
                self.path.write_text(content, encoding="utf-8")
                self.assertTrue(self.hook.should_speak(self.path, "abc|", date(2027, 3, 8), "plan", "PostToolUse"))
                self.assertEqual(self.seen()["abc|"], "2027-03-08|plan")

    def test_ac5_entries_older_than_two_days_are_dropped_on_write(self) -> None:
        state = {"seen": {"old|": "2027-03-01|plan", "bad|": "garbage", "recent|": "2027-03-07|plan"}}
        self.path.write_text(json.dumps(state), encoding="utf-8")
        self.assertTrue(self.hook.should_speak(self.path, "new|", date(2027, 3, 8), "plan", "PostToolUse"))
        seen = self.seen()
        self.assertNotIn("old|", seen)
        self.assertNotIn("bad|", seen)
        self.assertEqual(seen["recent|"], "2027-03-07|plan")
        self.assertEqual(seen["new|"], "2027-03-08|plan")


class HookRunTest(unittest.TestCase):
    """Runs the hook as a subprocess against a temp root and a fixed local time."""

    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self._tmp.cleanup)
        self.root = Path(self._tmp.name)
        self.state = self.root / ".claude" / "state" / "night-guard.json"

    def write_settings(self, content: str | bytes) -> None:
        path = self.root / "config" / "local" / "night-guard.json"
        path.parent.mkdir(parents=True, exist_ok=True)
        if isinstance(content, bytes):
            path.write_bytes(content)
        else:
            path.write_text(content, encoding="utf-8")

    def write_state(self, content: str) -> None:
        self.state.parent.mkdir(parents=True, exist_ok=True)
        self.state.write_text(content, encoding="utf-8")

    def seen(self) -> dict:
        return json.loads(self.state.read_text(encoding="utf-8"))["seen"]

    def run_hook(
        self,
        args: list[str],
        now: str,
        payload: object = None,
        raw_stdin: str | None = None,
    ) -> subprocess.CompletedProcess:
        env = dict(os.environ, NIGHT_GUARD_ROOT=str(self.root), NIGHT_GUARD_NOW=now)
        if raw_stdin is None:
            raw_stdin = "" if payload is None else json.dumps(payload)
        result = subprocess.run(
            [sys.executable, str(HOOK), *args],
            input=raw_stdin,
            capture_output=True,
            text=True,
            env=env,
            check=False,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        return result

    def speaks(self, event: str, now: str, payload: object = None) -> bool:
        result = self.run_hook([event], now, payload)
        if not result.stdout.strip():
            return False
        data = json.loads(result.stdout)
        self.assertEqual(data["hookSpecificOutput"]["hookEventName"], event)
        return True


class OutputTest(HookRunTest):
    def test_ac4_json_shape_for_all_events(self) -> None:
        for event in EVENTS:
            with self.subTest(event=event):
                result = self.run_hook([event], f"{MONDAY}T22:10", {"session_id": f"s-{event}"})
                data = json.loads(result.stdout)
                self.assertEqual(set(data), {"systemMessage", "hookSpecificOutput"})
                out = data["hookSpecificOutput"]
                self.assertEqual(out["hookEventName"], event)
                self.assertEqual(out["additionalContext"], data["systemMessage"])
                self.assertTrue(data["systemMessage"].startswith("Night guard"))
                self.assertTrue(data["systemMessage"].isascii())

    def test_ac4_stage_none_prints_nothing_and_writes_no_state(self) -> None:
        for event in EVENTS:
            with self.subTest(event=event):
                result = self.run_hook([event], f"{MONDAY}T21:59", {"session_id": "s1"})
                self.assertEqual(result.stdout, "")
                self.assertFalse(self.state.exists())
        for now in ["2027-03-12T22:30", f"{TUESDAY}T05:00"]:
            with self.subTest(now=now):
                self.assertEqual(self.run_hook(["SessionStart"], now).stdout, "")
        self.assertFalse(self.state.exists())

    def test_ac4_seconds_and_space_form_are_accepted(self) -> None:
        for now in [f"{MONDAY}T22:10:30", f"{MONDAY} 22:10", f"{MONDAY} 22:10:59"]:
            with self.subTest(now=now):
                self.assertTrue(self.speaks("UserPromptSubmit", now))

    def test_ac4_status_prints_plain_text(self) -> None:
        for args in (["status"], []):
            with self.subTest(args=args):
                out = self.run_hook(args, "2026-12-21T23:20").stdout.strip()
                self.assertTrue(out.startswith("Night guard"), out)
                self.assertNotIn("{", out)
        self.assertFalse(self.state.exists())

    def test_ac4_status_with_no_reminder(self) -> None:
        for args in (["status"], []):
            with self.subTest(args=args):
                out = self.run_hook(args, "2027-03-12T22:30").stdout.strip()
                self.assertEqual(out, "Night guard: no reminder now.")

    def test_ac4_status_does_not_wait_for_stdin(self) -> None:
        env = dict(os.environ, NIGHT_GUARD_ROOT=str(self.root), NIGHT_GUARD_NOW=f"{MONDAY}T22:10")
        # stdin stays open and silent, like a terminal: status must not read it.
        with subprocess.Popen(
            [sys.executable, str(HOOK), "status"],
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            env=env,
        ) as proc:
            try:
                out, _ = proc.communicate(timeout=20)
            except subprocess.TimeoutExpired:
                proc.kill()
                proc.communicate()
                self.fail("status waited for stdin")
        self.assertEqual(proc.returncode, 0)
        self.assertIn("Night guard", out)

    def test_ac4_rejected_now_values_print_nothing_and_note_on_stderr(self) -> None:
        bad = ["2027-03-08T22:10Z", "2027-03-08T22:10:00Z", "2027-03-08T22:10+01:00", "garbage", "2027-03-08T25:00"]
        for now in bad:
            for args in (["status"], [], *([event] for event in EVENTS)):
                with self.subTest(now=now, args=args):
                    result = self.run_hook(args, now, {"session_id": "s1"})
                    self.assertEqual(result.stdout, "")
                    self.assertTrue(result.stderr.strip())
                    self.assertFalse(self.state.exists())

    def test_ac4_unknown_event_argument_is_a_stderr_note(self) -> None:
        result = self.run_hook(["Bogus"], f"{MONDAY}T22:10")
        self.assertEqual(result.stdout, "")
        self.assertTrue(result.stderr.strip())

    def test_ac4_unreadable_state_file_exits_zero(self) -> None:
        self.state.mkdir(parents=True)  # a folder where the file should be
        result = self.run_hook(["PostToolUse"], f"{MONDAY}T22:10", {"session_id": "s1"})
        if result.stdout.strip():
            json.loads(result.stdout)

    def test_ac4_settings_file_is_used_by_the_hook(self) -> None:
        self.write_settings(json.dumps({"plan": "21:00", "wrapUp": "22:00", "stop": "22:30", "shutdown": "23:00"}))
        msg = json.loads(self.run_hook(["SessionStart"], f"{MONDAY}T21:00").stdout)["systemMessage"]
        self.assertTrue(msg.startswith("Night guard 21:00"), msg)

    def test_ac3_bad_settings_files_never_break_the_hook(self) -> None:
        for content in ["", "not json", "null", "[]", b"\xef\xbb\xbf{bad", b"\xff\xfe\x00"]:
            with self.subTest(content=content):
                self.write_settings(content)
                self.assertTrue(self.speaks("UserPromptSubmit", f"{MONDAY}T22:10"))

    def test_ac3_out_of_order_settings_note_on_stderr_and_defaults_apply(self) -> None:
        self.write_settings(json.dumps({"plan": "23:30", "wrapUp": "23:15"}))
        result = self.run_hook(["UserPromptSubmit"], f"{MONDAY}T22:00")
        self.assertTrue(result.stderr.strip())
        self.assertTrue(json.loads(result.stdout)["systemMessage"].startswith("Night guard 22:00"))

    def test_ac3_bom_settings_file_is_used(self) -> None:
        self.write_settings(b"\xef\xbb\xbf" + json.dumps({"plan": "21:00"}).encode())
        self.assertTrue(self.speaks("UserPromptSubmit", f"{MONDAY}T21:05"))

    def test_ac3_settings_change_applies_on_next_run(self) -> None:
        self.write_settings(json.dumps({"extraHolidays": [TUESDAY]}))
        self.assertFalse(self.speaks("UserPromptSubmit", f"{MONDAY}T22:10"))
        (self.root / "config" / "local" / "night-guard.json").write_text("{}", encoding="utf-8")
        self.assertTrue(self.speaks("UserPromptSubmit", f"{MONDAY}T22:10"))

    def test_ac4_real_state_and_settings_are_never_touched(self) -> None:
        real_state = ROOT / ".claude" / "state" / "night-guard.json"
        before = real_state.read_bytes() if real_state.exists() else None
        self.run_hook(["PostToolUse"], f"{MONDAY}T22:10", {"session_id": "isolation-check"})
        after = real_state.read_bytes() if real_state.exists() else None
        self.assertEqual(before, after)
        self.assertTrue(self.state.exists())


class ThrottleTest(HookRunTest):
    SESSION = {"session_id": "abc"}

    def test_ac5_post_tool_use_speaks_once_per_stage(self) -> None:
        steps = [
            (f"{MONDAY}T22:10", True, "2027-03-08|plan"),
            (f"{MONDAY}T22:40", False, "2027-03-08|plan"),
            (f"{MONDAY}T23:16", True, "2027-03-08|wrapUp"),
            (f"{MONDAY}T23:20", False, "2027-03-08|wrapUp"),
            (f"{MONDAY}T23:41", True, "2027-03-08|stop"),
            (f"{MONDAY}T23:50", False, "2027-03-08|stop"),
            (f"{TUESDAY}T00:30", True, "2027-03-09|late"),
            (f"{TUESDAY}T00:40", False, "2027-03-09|late"),
        ]
        for now, expected, recorded in steps:
            with self.subTest(now=now):
                self.assertEqual(self.speaks("PostToolUse", now, self.SESSION), expected)
                self.assertEqual(self.seen()["abc|"], recorded)

    def test_ac5_subagent_does_not_use_up_the_main_session_reminder(self) -> None:
        sub1 = {"session_id": "abc", "agent_id": "sub1"}
        sub2 = {"session_id": "abc", "agent_id": "sub2"}
        self.assertTrue(self.speaks("PostToolUse", f"{MONDAY}T22:10", sub1))
        self.assertTrue(self.speaks("PostToolUse", f"{MONDAY}T22:12", self.SESSION))
        self.assertFalse(self.speaks("PostToolUse", f"{MONDAY}T22:14", self.SESSION))
        self.assertFalse(self.speaks("PostToolUse", f"{MONDAY}T22:15", sub1))
        self.assertTrue(self.speaks("PostToolUse", f"{MONDAY}T22:16", sub2))
        self.assertFalse(self.speaks("PostToolUse", f"{MONDAY}T22:17", sub2))
        seen = self.seen()
        self.assertEqual(seen["abc|sub1"], "2027-03-08|plan")
        self.assertEqual(seen["abc|"], "2027-03-08|plan")
        self.assertEqual(seen["abc|sub2"], "2027-03-08|plan")

    def test_ac5_other_sessions_are_separate_speakers(self) -> None:
        self.assertTrue(self.speaks("PostToolUse", f"{MONDAY}T22:10", {"session_id": "one"}))
        self.assertTrue(self.speaks("PostToolUse", f"{MONDAY}T22:11", {"session_id": "two"}))

    def test_ac5_session_start_then_post_tool_use_is_silent(self) -> None:
        self.assertTrue(self.speaks("SessionStart", f"{MONDAY}T22:10", self.SESSION))
        self.assertFalse(self.speaks("PostToolUse", f"{MONDAY}T22:11", self.SESSION))
        self.assertEqual(self.seen()["abc|"], "2027-03-08|plan")

    def test_ac5_user_prompt_then_post_tool_use_is_silent(self) -> None:
        self.assertTrue(self.speaks("UserPromptSubmit", f"{MONDAY}T23:20", self.SESSION))
        self.assertFalse(self.speaks("PostToolUse", f"{MONDAY}T23:21", self.SESSION))
        self.assertTrue(self.speaks("PostToolUse", f"{MONDAY}T23:41", self.SESSION))

    def test_ac5_session_start_and_prompt_always_speak(self) -> None:
        for event in ["SessionStart", "UserPromptSubmit", "SessionStart", "UserPromptSubmit"]:
            with self.subTest(event=event):
                self.assertTrue(self.speaks(event, f"{MONDAY}T22:10", self.SESSION))

    def test_ac5_next_evening_speaks_again(self) -> None:
        self.assertTrue(self.speaks("PostToolUse", f"{MONDAY}T22:10", self.SESSION))
        self.assertFalse(self.speaks("PostToolUse", f"{MONDAY}T22:30", self.SESSION))
        self.assertTrue(self.speaks("PostToolUse", f"{TUESDAY}T22:10", self.SESSION))
        self.assertEqual(self.seen()["abc|"], "2027-03-09|plan")

    def test_ac5_missing_and_invalid_stdin_is_one_shared_speaker(self) -> None:
        for raw in ["", "not json", "[]", "null", "5", '"text"', "{"]:
            with self.subTest(raw=raw):
                if self.state.exists():
                    self.state.unlink()
                first = self.run_hook(["PostToolUse"], f"{MONDAY}T22:10", raw_stdin=raw)
                self.assertTrue(json.loads(first.stdout)["systemMessage"].startswith("Night guard"))
                self.assertEqual(self.seen(), {"|": "2027-03-08|plan"})
                second = self.run_hook(["PostToolUse"], f"{MONDAY}T22:20", raw_stdin=raw)
                self.assertEqual(second.stdout, "")

    def test_ac5_corrupt_state_file_means_nothing_said_yet(self) -> None:
        for content in ["", "not json", "null", "[]", '{"seen": []}', '{"seen": {"abc|": 5}}', "\x00\x01"]:
            with self.subTest(content=content):
                self.write_state(content)
                self.assertTrue(self.speaks("PostToolUse", f"{MONDAY}T22:10", self.SESSION))
                self.assertEqual(self.seen()["abc|"], "2027-03-08|plan")
                self.assertFalse(self.speaks("PostToolUse", f"{MONDAY}T22:20", self.SESSION))

    def test_ac5_old_entries_are_dropped_on_write(self) -> None:
        self.write_state(json.dumps({"seen": {"old|": "2027-03-01|plan", "junk|": "nope"}}))
        self.assertTrue(self.speaks("PostToolUse", f"{MONDAY}T22:10", self.SESSION))
        self.assertEqual(self.seen(), {"abc|": "2027-03-08|plan"})

    def test_ac5_state_file_is_the_documented_shape(self) -> None:
        self.speaks("PostToolUse", f"{MONDAY}T22:10", {"session_id": "abc"})
        self.assertEqual(json.loads(self.state.read_text(encoding="utf-8")), {"seen": {"abc|": "2027-03-08|plan"}})


class FileChecksTest(unittest.TestCase):
    def test_ac6_claude_md_has_night_rule(self) -> None:
        text = (ROOT / "CLAUDE.md").read_text(encoding="utf-8")
        self.assertRegex(text, r"(?m)^#{1,6}\s+Night rule\s*$")
        for needle in [
            "Night guard",
            "Resume:",
            "night_guard.py status",
            "py .claude/hooks/night_guard.py status",
            ".claude/state/handoff/<issue>/",
            "main or develop directly",
        ]:
            with self.subTest(needle=needle):
                self.assertIn(needle, text)

    def test_ac6_night_rule_sits_before_orchestrator_section(self) -> None:
        text = (ROOT / "CLAUDE.md").read_text(encoding="utf-8")
        night = re.search(r"(?m)^## Night rule\s*$", text)
        orchestrator = re.search(r"(?m)^## Orchestrator\s*$", text)
        self.assertIsNotNone(night, "no '## Night rule' heading")
        self.assertIsNotNone(orchestrator)
        self.assertLess(night.start(), orchestrator.start())
        self.assertGreater(night.start(), text.index("## Workflow"))

    def test_ac6_settings_json_wires_the_three_events(self) -> None:
        hooks = json.loads((ROOT / ".claude" / "settings.json").read_text(encoding="utf-8"))["hooks"]
        for event in EVENTS:
            with self.subTest(event=event):
                self.assertIn(event, hooks)
                handlers = [h for group in hooks[event] for h in group["hooks"]]
                mine = [h for h in handlers if any("night_guard.py" in a for a in h.get("args", []))]
                self.assertEqual(len(mine), 1)
                handler = mine[0]
                self.assertEqual(handler["type"], "command")
                self.assertEqual(handler["command"], "py")
                self.assertTrue(handler["args"][0].endswith("/.claude/hooks/night_guard.py"))
                self.assertEqual(handler["args"][1], event)
                self.assertLessEqual(handler["timeout"], 10)

    def test_ac6_session_start_matcher(self) -> None:
        hooks = json.loads((ROOT / ".claude" / "settings.json").read_text(encoding="utf-8"))["hooks"]
        matchers = [group.get("matcher") for group in hooks["SessionStart"]]
        self.assertIn("startup|resume|clear|compact", matchers)

    def test_ac6_require_review_hook_is_still_wired(self) -> None:
        hooks = json.loads((ROOT / ".claude" / "settings.json").read_text(encoding="utf-8"))["hooks"]
        args = [a for g in hooks["PreToolUse"] for h in g["hooks"] for a in h.get("args", [])]
        self.assertTrue(any(a.endswith("require_review.py") for a in args))

    def test_ac6_gitignore_has_config_local(self) -> None:
        lines = (ROOT / ".gitignore").read_text(encoding="utf-8").splitlines()
        self.assertIn("config/local/", [line.strip() for line in lines])
        result = subprocess.run(
            ["git", "check-ignore", "-q", "config/local/night-guard.json"],
            cwd=ROOT,
            capture_output=True,
            check=False,
        )
        self.assertEqual(result.returncode, 0)

    def test_ac6_state_folder_is_still_ignored(self) -> None:
        result = subprocess.run(
            ["git", "check-ignore", "-q", ".claude/state/night-guard.json"],
            cwd=ROOT,
            capture_output=True,
            check=False,
        )
        self.assertEqual(result.returncode, 0)

    def test_ac6_hook_is_standard_library_only_and_has_a_docstring(self) -> None:
        self.assertTrue(HOOK.exists(), f"hook is missing: {HOOK}")
        text = HOOK.read_text(encoding="utf-8")
        self.assertTrue(text.lstrip().startswith(('"""', "#!")))
        self.assertIn("NIGHT_GUARD_NOW", text)
        self.assertIn("NIGHT_GUARD_ROOT", text)
        self.assertNotIn("sys.exit(2)", text)


if __name__ == "__main__":
    unittest.main()
