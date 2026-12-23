"""Production next-phase and season-request projections, and transition payload checks."""
from pathlib import Path
import re
from types import SimpleNamespace
import unittest

ROOT = Path(__file__).resolve().parents[2]
META = "code/game/objects/map_metadata/_map_metadata.dm"
MAPS = "code/game/objects/map_metadata/"
COUNT = "record_abandonment_season_change(advance_decay)"
DESERT = "/area/caribbean/nomads/desert"
JUNGLE = "/area/caribbean/nomads/forest/Jungle"
SAVANNA = "/area/caribbean/nomads/forest/savanna"
# What each season does to the ground: (old turf, area or None, chance, dry levels only, new turf).
# No season lays or melts snow; the snowfall worker owns that (docs/snowfall-ground.md).
GROUND = {
    "WINTER": [
        ("/turf/floor/dirt/flooded", None, 100, False, "/turf/floor/beach/water/flooded"),
        ("/turf/floor/dirt/ploughed/flooded", None, 100, False, "/turf/floor/beach/water/flooded"),
        ("/turf/floor/beach/drywater", DESERT, 100, False, "/turf/floor/beach/water/swamp"),
        ("/turf/floor/beach/drywater2", DESERT, 100, False, "/turf/floor/beach/water/deep/swamp"),
        ("/turf/floor/dirt/jungledirt", JUNGLE, 50, False, "/turf/floor/grass/jungle"),
        ("/turf/floor/dirt/dry_lava", JUNGLE, 50, False, "/turf/floor/grass/jungle"),
        ("/turf/floor/dirt/jungledirt", SAVANNA, 50, False, "/turf/floor/grass/jungle"),
        ("/turf/floor/dirt/burned", DESERT, 75, False, "/turf/floor/dirt"),
        ("/turf/floor/dirt/burned", JUNGLE, 75, False, "/turf/floor/dirt/jungledirt"),
        ("/turf/floor/dirt/burned", SAVANNA, 75, False, "/turf/floor/dirt/jungledirt")],
    "SUMMER": [
        ("/turf/floor/beach/water/swamp", DESERT, 100, True, "/turf/floor/beach/drywater"),
        ("/turf/floor/beach/water/deep/swamp", DESERT, 100, True, "/turf/floor/beach/drywater2"),
        ("/turf/floor/beach/water/flooded", None, 100, True, "/turf/floor/dirt/flooded")],
    "SPRING": [],
    "FALL": [
        ("/turf/floor/dirt/burned", None, 100, False, "/turf/floor/dirt/jungledirt"),
        ("/turf/floor/dirt/burned", None, 100, False, "/turf/floor/dirt")],
}
PHASES = {"WINTER": {1: 1200}, "SUMMER": {2: 300}, "SPRING": {3: 900, 4: 150, 5: 3000}, "FALL": {6: 900, 7: 100, 8: 15000}}


def body(source, signature):
    return re.search(r"^" + re.escape(signature) + r"\n(.*?)(?=^/|\Z)", source, re.M | re.S).group(1)


class DMList(list):
    """One-based associative lookup adapter, not evidence of native list semantics."""
    def __init__(self, values, associations=None):
        super().__init__(values)
        self.associations = associations or {}

    def lookup(self, key):
        return self.associations.get(key)


def supported(source):
    text = body(source, "/obj/map_metadata/proc/season_edge_supported(previous_phase, next_phase)")
    operations = {
        'if (!(previous_phase in list("SPRING", "SUMMER", "FALL", "WINTER")) || !(next_phase in list("SPRING", "SUMMER", "FALL", "WINTER")) || previous_phase == next_phase)':
            'if previous not in ("SPRING", "SUMMER", "FALL", "WINTER") or target not in ("SPRING", "SUMMER", "FALL", "WINTER") or previous == target:',
        "return FALSE": "return False",
        'return next_phase != "WINTER" || previous_phase == "FALL"': 'return target != "WINTER" or previous == "FALL"',
    }
    lines = ["def projected(previous, target):"]
    for raw in text.splitlines():
        if raw.strip() and not raw.strip().startswith("//"):
            depth = len(raw) - len(raw.lstrip("\t"))
            lines.append("    " * depth + operations[raw.strip()])
    env = {}
    exec("\n".join(lines), env)
    return env["projected"]


def defaults(source):
    text = body(source, "/obj/map_metadata/proc/season_edge_is_default(previous_phase, next_phase)")
    pairs = re.findall(r'if \("([A-Z]+)"\) return next_phase == "([A-Z]+)"', text)
    if len(pairs) != 4 or not text.rstrip().endswith("return FALSE"):
        raise ValueError(text)
    return dict(pairs)


def project(source):
    instructions = {
        'var/list/cycle = isnull(season_cycle) ? list("SPRING", "SUMMER", "FALL", "WINTER") : season_cycle':
            'cycle = DMList(["SPRING", "SUMMER", "FALL", "WINTER"]) if policy is None else policy',
        "if (!islist(cycle) || cycle.len < 2 || cycle.len > 4)":
            "if not isinstance(cycle, DMList) or len(cycle) < 2 or len(cycle) > 4:",
        "return null": "return None",
        "var/list/seen = list()": "seen = []",
        "for (var/phase in cycle)": "for phase in cycle:",
        'if (!(phase in list("SPRING", "SUMMER", "FALL", "WINTER")) || (phase in seen) || !isnull(cycle[phase]))':
            'if phase not in ["SPRING", "SUMMER", "FALL", "WINTER"] or phase in seen or cycle.lookup(phase) is not None:',
        "seen += phase": "seen.append(phase)",
        "for (var/i = 1, i <= cycle.len, i++)": "for i in range(1, len(cycle) + 1):",
        "if (!season_edge_supported(cycle[i], cycle[(i % cycle.len) + 1]))": "if not edge_supported(cycle[i - 1], cycle[i % len(cycle)]):",
        "var/position = cycle.Find(season)": "position = cycle.index(current) + 1 if current in cycle else 0",
        "if (!position)": "if not position:",
        "return cycle[(position % cycle.len) + 1]": "return cycle[position % len(cycle)]",
    }
    lines = ["def projected(policy, current):"]
    for raw in body(source, "/obj/map_metadata/proc/season_next_phase()").splitlines():
        if raw.strip() and not raw.strip().startswith("//"):
            depth = len(raw) - len(raw.lstrip("\t"))
            lines.append("    " * depth + instructions[raw.strip()])
    env = dict(DMList=DMList, edge_supported=supported(source))
    exec("\n".join(lines), env)
    return env["projected"]


def blocks(text, opening):
    """(opening line, indented body) of every block that starts with a line matching opening."""
    lines, found = text.splitlines(), []
    for i, line in enumerate(lines):
        if re.fullmatch(opening, line.strip()):
            depth = len(line) - len(line.lstrip("\t"))
            end = i + 1
            while end < len(lines) and (not lines[end].strip() or len(lines[end]) - len(lines[end].lstrip("\t")) > depth):
                end += 1
            found.append((line.strip(), "\n".join(line[depth + 1:] for line in lines[i + 1:end]).strip("\n") + "\n"))
    return found


def request(source):
    """seasons() as Python over an explicit map and calendar state."""
    instructions = {
        "if (season_retired || map != src)": "if self.season_retired or not self.current:",
        "return": "return",
        "advance_decay = season_decay_requested(force, advance_decay)": "advance_decay = (not force) if advance_decay is None else advance_decay",
        "if (looping)": "if looping:",
        "season_schedule_loop()": "self.loops += 1",
        "if (world_calendar_seasons_on())": "if self.calendar is not None:",
        "if (force)": "if force:",
        "var/list/c = world_calendar_season()": "left = self.calendar",
        "world_calendar_season_hold = world.time + round(c[3] * 600)": "self.hold = self.now + round(left * 600)",
        "else if (!world_calendar_season_due())": "elif not self.due:",
        "for (var/i = 1, i <= season_queue.len, i += 4)": "for i in range(0, len(self.queue), 4):",
        'if (season_queue[i] == "transition" && season_queue[i+2])': 'if self.queue[i] == "transition" and self.queue[i + 2]:',
        "season_queue[i+1] = looping": "self.queue[i + 1] = looping",
        "season_queue[i+3] = advance_decay": "self.queue[i + 3] = advance_decay",
        'season_queue += list("transition", looping, force, advance_decay)': 'self.queue += ["transition", looping, force, advance_decay]',
        "season_run_queue()": "self.runs += 1",
    }
    lines = ["def projected(self, looping=True, force=False, advance_decay=None):"]
    text = body(source, "/obj/map_metadata/proc/seasons(var/looping = TRUE, var/force = FALSE, var/advance_decay = null)")
    for raw in text.splitlines():
        if raw.strip() and not raw.strip().startswith("//"):
            depth = len(raw) - len(raw.lstrip("\t"))
            lines.append("    " * depth + instructions[raw.strip()])
    env = {}
    exec("\n".join(lines), env)
    return env["projected"]


def season_map(**values):
    state = dict(season_retired=False, current=True, calendar=None, due=False, hold=0, now=5000, queue=[], loops=0, runs=0)
    return SimpleNamespace(**{**state, **values})


class FlowTests(unittest.TestCase):
    def setUp(self):
        self.source = (ROOT / META).read_text()
        self.next = project(self.source)

    def test_default_order_wraparound_and_idempotent_lookup(self):
        for a, b in (("SPRING", "SUMMER"), ("SUMMER", "FALL"), ("FALL", "WINTER"), ("WINTER", "SPRING")):
            self.assertEqual(self.next(None, a), b)
            self.assertEqual(self.next(None, a), b)

    def test_configured_skip_and_order(self):
        policy = DMList(["SPRING", "FALL", "WINTER", "SUMMER"])
        before = policy.copy()
        for a, b in (("SPRING", "FALL"), ("FALL", "WINTER"), ("WINTER", "SUMMER"), ("SUMMER", "SPRING")):
            self.assertEqual(self.next(policy, a), b)
        self.assertEqual(policy, before)
        self.assertIsNone(self.next(policy, "EVENT"))

    def test_empty_singleton_unknown_duplicate_malformed_and_associative_fail_closed(self):
        for policy in (DMList([]), DMList(["SPRING"]), DMList(["SPRING", "SPRING"]),
                       DMList(["SPRING", "EVENT"]), DMList(["SPRING", 3]), "SUMMER", 0,
                       DMList(["SPRING", "SUMMER"], {"SPRING": "payload"}),
                       DMList(["SPRING", "SUMMER", "FALL", "WINTER", "SPRING"])):
            self.assertIsNone(self.next(policy, "SPRING"), policy)

    def test_current_season_absent_and_reload_select_from_actual_current(self):
        policy = DMList(["SUMMER", "FALL"])
        self.assertIsNone(self.next(policy, "SPRING"))
        self.assertEqual(self.next(policy, "FALL"), "SUMMER")
        # There is no saved pointer to advance twice when a current season is restored.
        self.assertEqual(self.next(DMList(policy), "FALL"), "SUMMER")

    def test_invalid_policy_is_rejected_before_epoch_cancellation_or_completion(self):
        queue = body(self.source, "/obj/map_metadata/proc/season_run_queue()")
        guard = queue.index("if (!isnull(season_cycle) && !season_next_phase())")
        for effect in ("season_epoch++", "durable_cancel_season_phases()", "season_apply(force, advance_decay, epoch)", "season_transition_complete(epoch)"):
            self.assertLess(guard, queue.index(effect))
        self.assertIn("if (!isnull(season_cycle) && !season_next_phase())\n\t\t\t\t\tcontinue", queue)
        apply = body(self.source, "/obj/map_metadata/proc/season_apply(var/force, var/advance_decay, var/epoch)")
        self.assertLess(apply.index("if (!next_phase)"), apply.index('season = "WINTER"'))

    def test_each_transition_keeps_its_payload_and_counts_once(self):
        apply = body(self.source, "/obj/map_metadata/proc/season_apply(var/force, var/advance_decay, var/epoch)")
        self.assertEqual(apply.count(COUNT), 4)
        branches = {re.search(r'"(\w+)"', opening)[1]: text for opening, text in
                    blocks(apply, r'(?:else )?if \(next_phase == "\w+"\)')}
        self.assertEqual(set(branches), set(GROUND))
        self.assertNotIn("ChangeTurf", apply.split('if (next_phase == "WINTER")')[0])
        for season, text in branches.items():
            with self.subTest(season=season):
                # The season, then its one count, before any work that can yield.
                self.assertTrue(text.startswith(f'season = "{season}"\n{COUNT}\nto_chat(world, '), text[:200])
                self.assertEqual(text.count("season = "), 1)
                self.assertEqual("change_weather_somehow()" in text, season in ("WINTER", "SUMMER"))
                phases = re.findall(r'season_schedule_phase\((\d+), "season_phase_(\d)", epoch\)', text)
                self.assertEqual({int(phase): int(delay) for delay, phase in phases}, PHASES[season])
                self.assertEqual(self.ground(text), GROUND[season])
                self.assertNotIn("/winter", text)

    def ground(self, text):
        """Every turf change of a transition, after checking each loop's yield and staleness guards."""
        found = []
        for opening, loop in blocks(text, r"for ?\(var/.*"):
            head = re.fullmatch(r"for ?\(var(/[\w/]+)/(\w+) in (?:season_world_candidates\((/[\w/]+), epoch\)"
                                r"|get_area_turfs\((/[\w/]+), null, (/[\w/]+|null), src, epoch\))\)", opening)
            self.assertIsNotNone(head, "Unsupported candidate scan: " + opening)
            kind, name, scanned, area, filtered = head.groups()
            self.assertIn(scanned or filtered, (kind, "null"), opening)
            self.assertTrue(loop.startswith("if (!season_work_pause(epoch, ++season_work))\n\treturn\n"
                                            f"if (!season_candidate_valid({name}, {kind}))\n\tcontinue\n"), opening)
            chance = re.search(r"if \(prob\((\d+)\)\)\n\t+" + name + r"\.ChangeTurf", loop)
            dry = f"if ({name}.z >= season_dry_min_z)\n\t{name}.ChangeTurf(" in loop
            for new in re.findall(name + r"\.ChangeTurf\((/[\w/]+)\)", loop):
                found.append((kind, area, int(chance[1]) if chance else 100, dry, new))
        return found

    def test_follow_up_phases_stop_when_stale_and_never_lay_snow(self):
        for number in range(1, 10):
            phase = body(self.source, f"/obj/map_metadata/proc/season_phase_{number}(var/epoch)")
            self.assertTrue(phase.startswith("\tif (!season_worker_valid(epoch))\n\t\treturn\n"), number)
            self.assertNotIn("/winter", phase)
            self.assertNotIn("record_abandonment_season_change", phase)
        self.assertIn('season_schedule_phase(1200, "season_phase_9", epoch)',
                      body(self.source, "/obj/map_metadata/proc/season_phase_8(var/epoch)"))

    def test_natural_requests_queue_and_forced_ones_coalesce(self):
        seasons = request(self.source)
        world = season_map()
        seasons(world)
        seasons(world)
        self.assertEqual(world.queue, ["transition", True, False, True] * 2, "Each natural request is kept and ages debris")
        self.assertEqual((world.loops, world.runs), (2, 2))
        seasons(world, False, True)
        self.assertEqual(world.queue[8:], ["transition", False, True, False], "A forced change keeps debris age")
        seasons(world, True, True, True)
        self.assertEqual(world.queue[8:], ["transition", True, True, True], "The last forced request wins")
        self.assertEqual((len(world.queue), world.runs, world.loops), (12, 3, 3))
        for retired in (season_map(season_retired=True), season_map(current=False)):
            before = vars(retired).copy()
            seasons(retired)
            self.assertEqual(vars(retired), before)

    def test_world_calendar_only_steps_toward_its_season(self):
        seasons = request(self.source)
        early = season_map(calendar=40)
        seasons(early)
        self.assertEqual((early.queue, early.runs, early.hold), ([], 0, 0), "Not due yet")
        self.assertEqual(early.loops, 1, "The loop still waits for the next boundary")
        due = season_map(calendar=40, due=True)
        seasons(due)
        self.assertEqual((due.queue, due.runs, due.hold), (["transition", True, False, True], 1, 0))
        forced = season_map(calendar=40)
        seasons(forced, False, True, False)
        self.assertEqual((forced.queue, forced.runs), (["transition", False, True, False], 1))
        self.assertEqual(forced.hold, 5000 + 40 * 600, "An admin's season holds until the calendar's next one")

    def test_loop_admin_request_and_special_calendars_count_once(self):
        schedule = body(self.source, "/obj/map_metadata/proc/season_schedule_loop()")
        order = ["if (season_retired || season_loop_scheduled || map != src)\n\t\treturn", "season_loop_scheduled = TRUE",
                 "var/delay = season_loop_delay()", "season_note_next_change(delay)",
                 'if(durable_schedule("season_loop", delay)) return', "spawn(delay)\n\t\tseason_loop_scheduled = FALSE",
                 "if (!season_retired && map == src)\n\t\t\tseasons()"]
        places = [schedule.index(step) for step in order]
        self.assertEqual(places, sorted(places))
        admin = body((ROOT / "code/modules/admin/verbs/weather.dm").read_text(), "/client/proc/change_season()")
        self.assertEqual(admin.count("map.seasons(FALSE, TRUE, advance_decay)"), 1)
        self.assertLess(admin.index('if (!decay_choice || decay_choice == "Cancel")\n\t\treturn'), admin.index("map.seasons("))
        self.assertIn('var/advance_decay = decay_choice == "Advance decay age"', admin)
        # These maps run their own year. Whatever it is, each change names its season and counts it once.
        for name, kind, turns, waits, durable in (
                ("nomads/nomads_mountain", "nomads/mountain", ["WET", "DRY"], ["18000"], True),
                ("nomads/nomads_ice_age", "nomads/ice_age", ["WINTER", "SUMMER"], ["9000", "27000"], True),
                ("colonia", "colonia", ["WINTER", "SUMMER", "SPRING", "FALL"], [], False),
                ("pepelsibirsk", "pepelsibirsk", ["WINTER", "SUMMER", "SPRING", "FALL"], ["30 MINUTES"], False)):
            with self.subTest(calendar=name):
                own = body((ROOT / f"{MAPS}{name}.dm").read_text(),
                           f"/obj/map_metadata/{kind}/seasons(looping = TRUE, force = FALSE, advance_decay = null)")
                start = "\tadvance_decay = season_decay_requested(force, advance_decay)\n"
                if durable:
                    start = "\tif(uses_durable_metadata()) return durable_nomads_seasons(looping, force, advance_decay)\n" + start
                self.assertTrue(own.startswith(start))
                self.assertEqual(re.findall(r"\n\t\tseason = SEASON_(\w+)\n\t\t" + re.escape(COUNT) + r"\n", own), turns)
                self.assertEqual((own.count(COUNT), len(re.findall(r"(?<!real_)season = ", own))), (len(turns), len(turns)))
                self.assertEqual(re.findall(r"\t(?:else )?if \(looping[^\n]*\)\n\t\tseason_note_next_change\(([^\n]+)\)\n"
                                            r"\t\tspawn\(\1\)\n\t\t\tseasons\(\)", own), waits)
                self.assertEqual(len(re.findall(r"\bseasons\(", own)), len(waits))
                self.assertNotRegex(own, r"ChangeTurf\(/turf/floor/(?:dirt/)?winter")

    def test_all_twelve_edges_and_entire_cycle_rejection_before_mutation(self):
        allows = supported(self.source)
        phases = ("SPRING", "SUMMER", "FALL", "WINTER")
        rejected = {("SPRING", "WINTER"), ("SUMMER", "WINTER")}
        for previous in phases:
            for target in phases:
                self.assertEqual(allows(previous, target), previous != target and (previous, target) not in rejected)
        self.assertFalse(allows("EVENT", "SUMMER"))
        for policy in (DMList(["SPRING", "WINTER"]), DMList(["SPRING", "SUMMER", "WINTER"])):
            for current in policy:
                self.assertIsNone(self.next(policy, current), "later invalid edge was partially admitted")

    def test_default_queue_order_preserved_with_one_new_reconciliation_boundary(self):
        queue = body(self.source, "/obj/map_metadata/proc/season_run_queue()")
        self.assertLess(queue.index("var/previous_phase = season"), queue.index("season_epoch++"))
        self.assertLess(queue.index("season_apply(force, advance_decay, epoch)"), queue.index("season_reconcile_edge(previous_phase, season, epoch)"))
        self.assertLess(queue.index("season_reconcile_edge(previous_phase, season, epoch)"), queue.index("season_transition_complete(epoch)"))
        self.assertEqual(queue.count("season_apply(force, advance_decay, epoch)"), 1)
        self.assertEqual(queue.count("season_transition_complete(epoch)"), 1)
        start = self.source.index("/obj/map_metadata/proc/season_edge_supported")
        end = self.source.index("/obj/map_metadata/proc/season_schedule_loop()", start)
        helpers = self.source[start:end]
        self.assertNotIn("record_abandonment_season_change", helpers)
        self.assertNotIn("seasons(", helpers)
        self.assertNotIn("spawn(", helpers)
        self.assertNotIn("season_schedule_phase(", helpers)
        self.assertNotIn("prob(", helpers)

    def test_policy_is_not_durable_payload_and_extraction_retains_helper_and_field(self):
        self.assertIn('"season_cycle"', body(self.source, "/obj/map_metadata/persistence_runtime_var(var/key)"))
        self.assertNotIn('"season_cycle"', (ROOT / "code/modules/persistence/durable_contract.dm").read_text())
        import importlib.util
        runner = ROOT / "tests/season_transition/run.py"
        spec = importlib.util.spec_from_file_location("season_source_preparation", runner)
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        files, _ = module.prepare(ROOT, "candidate", "small", None)
        self.assertIn("/obj/map_metadata/proc/season_next_phase()", files["production.dm"])
        self.assertIn("var/list/season_cycle = null", files["production.dm"])


if __name__ == "__main__":
    unittest.main()
