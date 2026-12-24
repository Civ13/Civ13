"""Offline checks for shared season defaults, overrides and timer wiring."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding="utf-8")


def body(source, signature):
    return re.search(r"^" + re.escape(signature) + r"\n(.*?)(?=^/|\Z)", source, re.M | re.S).group(1)


def delay(source, default, override=None, configured=None, calendar_remaining=None):
    instructions = {
        "if (map == src && world_calendar_seasons_on())": "if calendar_remaining is not None:",
        "var/list/c = world_calendar_season()": "remaining = calendar_remaining",
        "return max(100, round(c[3] * 600) + 50)": "return max(100, int(remaining * 600) + 50)",
        "var/minutes = season_duration_minutes": "minutes = override",
        "if (isnull(minutes))": "if minutes is None:",
        "minutes = config ? config.season_duration_minutes : DEFAULT_SEASON_DURATION_MINUTES":
            "minutes = configured if configured is not None else default",
        "if (!isnum(minutes) || minutes < 1 || minutes > 1440)":
            "if not isinstance(minutes, (int, float)) or minutes < 1 or minutes > 1440:",
        "minutes = DEFAULT_SEASON_DURATION_MINUTES": "minutes = default",
        "return minutes * 600": "return minutes * 600",
    }
    lines = ["def projected(default, override, configured, calendar_remaining):"]
    for raw in body(source, "/obj/map_metadata/proc/season_loop_delay()").splitlines():
        instruction = raw.strip()
        if not instruction or instruction.startswith("//"):
            continue
        depth = len(raw) - len(raw.lstrip("\t"))
        lines.append("    " * depth + instructions[instruction])
    env = {}
    exec("\n".join(lines), env)
    return env["projected"](default, override, configured, calendar_remaining)


class DurationTests(unittest.TestCase):
    def setUp(self):
        self.metadata = read("code/game/objects/map_metadata/_map_metadata.dm")
        self.config = read("code/datums/configuration.dm")
        self.default = int(re.search(r"^#define DEFAULT_SEASON_DURATION_MINUTES (\d+)$",
                                     read("code/__defines/seasons.dm"), re.M)[1])

    def test_bundled_config_inherits_ninety_minutes(self):
        self.assertEqual(self.default, 90)
        self.assertEqual(delay(self.metadata, self.default), 54000)
        self.assertIn("var/season_duration_minutes = DEFAULT_SEASON_DURATION_MINUTES", self.config)
        self.assertNotRegex(read("config/config.txt"), r"(?m)^\s*SEASON_DURATION_MINUTES\s")
        shared = body(read("code/modules/1713/world_calendar.dm"), "/proc/world_calendar_season_minutes()")
        self.assertEqual(shared.count("DEFAULT_SEASON_DURATION_MINUTES"), 2)

    def test_configured_and_per_map_durations(self):
        for minutes in (1, 30, 60, 90, 1440, 1.5):
            self.assertEqual(delay(self.metadata, self.default, configured=minutes), minutes * 600)
            self.assertEqual(delay(self.metadata, self.default, override=minutes, configured=17), minutes * 600)

    def test_invalid_runtime_values_fall_back_to_shared_default(self):
        for bad in (0, -1, 1441, "60"):
            self.assertEqual(delay(self.metadata, self.default, configured=bad), 54000)
            self.assertEqual(delay(self.metadata, self.default, override=bad), 54000)

    def test_synced_loop_waits_for_the_next_shared_boundary(self):
        self.assertEqual(delay(self.metadata, self.default, override=30, configured=60, calendar_remaining=90), 54050)
        self.assertEqual(delay(self.metadata, self.default, calendar_remaining=0.05), 100)

    def test_file_parser_marks_only_a_valid_override_for_lineage_dates(self):
        block = self.config.split('if ("season_duration_minutes")', 1)[1].split('\n\t\t\t\tif (', 1)[0]
        self.assertIn("var/minutes = text2num(value)", block)
        self.assertIn('isnum(minutes) && minutes >= 1 && minutes <= 1440 && "[minutes]" == trim(value)', block)
        self.assertTrue(block.rstrip().endswith("season_duration_minutes = minutes\n\t\t\t\t\t\tseason_duration_configured = TRUE"))

    def test_durable_and_sleeping_branches_use_same_singleton_delay(self):
        schedule = body(self.metadata, "/obj/map_metadata/proc/season_schedule_loop()")
        self.assertIn("season_retired || season_loop_scheduled || map != src", schedule)
        self.assertEqual(schedule.count("season_loop_scheduled = TRUE"), 1)
        self.assertIn("var/delay = season_loop_delay()", schedule)
        self.assertIn('if(durable_schedule("season_loop", delay)) return\n\tspawn(delay)', schedule)

    def test_independent_special_maps_keep_explicit_timing(self):
        for name, delays in (("mountain", (18000,)), ("ice_age", (9000, 27000))):
            source = read(f"code/game/objects/map_metadata/nomads/nomads_{name}.dm")
            self.assertIn("season_duration_minutes = 30", source)
            self.assertNotIn("world_longitude =", source)
            self.assertIn("durable_nomads_seasons(looping, force, advance_decay)", source)
            for ticks in delays:
                self.assertIn(f"season_note_next_change({ticks})", source)
        durable = body(read("code/modules/persistence/durable_nomads.dm"), "/obj/map_metadata/proc/durable_nomads_apply_work(looping, advance_decay)")
        self.assertIn("delay = 18000", durable)
        self.assertIn("delay = winter ? 27000 : 9000", durable)

    def test_timer_restore_uses_saved_remaining_time(self):
        runtime = body(self.metadata, "/obj/map_metadata/persistence_runtime_var(var/key)")
        self.assertIn('"season_duration_minutes"', runtime)
        self.assertNotIn('"season_duration_minutes"', read("code/modules/persistence/durable_contract.dm"))
        timers = body(read("code/modules/persistence/durable_timers.dm"), "/datum/durable_timer_queue/proc/restore(list/state)")
        self.assertLess(timers.index("cancel_all()"), timers.index("schedule(key, state[key])"))
        world = body(read("code/modules/persistence/durable_world.dm"), "/map_storage/proc/restore_durable_world()")
        self.assertIn('abandonment_season_changes = E["abandonment_season_changes"]', world)
        # The brackets matter: DM's "in" binds looser than "=", so without them the flag took the text and not the answer.
        self.assertIn('map.season_loop_scheduled = ("season_loop" in timers)\n\tmap.durable_timer_queue().restore(timers)', world)


if __name__ == "__main__":
    unittest.main()
