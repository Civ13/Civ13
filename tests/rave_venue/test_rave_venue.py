"""Offline checks for the rave venue map and its stage lights. Nothing here runs BYOND.

    python3 -I -B tests/rave_venue/test_rave_venue.py
"""
from pathlib import Path
import re
import subprocess
import sys
import unittest

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.path.insert(1, str(ROOT / "tests/sprites"))
import build_map  # noqa: E402
import create_concert as gear  # noqa: E402

GEAR = ROOT / "code/modules/1713/concert_gear.dm"
PAPER = ROOT / "code/modules/1713/concert_paper.dm"


class Venue(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.levels = build_map.build()

    def test_levels_match_the_generator(self):
        self.assertEqual(build_map.LEVELS_PATH.read_text(), build_map.render(self.levels), "run tests/rave_venue/build_map.py --fold")

    def test_every_room_is_reached_on_foot(self):
        self.assertEqual(build_map.problems(self.levels), [])

    def test_rooms_are_furnished(self):
        for level in self.levels[:3]:
            self.assertLessEqual(build_map.bare(level), 0.4, level.title)

    def test_each_gallery_stands_back_from_the_one_below(self):
        """A camera on the top gallery must see the floor and the lower gallery's front row."""
        first, second = self.levels[1], self.levels[2]
        for y in range(15, 27):
            if y in build_map.CATWALKS.values():
                continue
            for x in range(build_map.BX + 1, build_map.BX + 31):
                if second.char[x, y] != " ":
                    self.assertNotEqual(first.char[x, y], " ", (x, y))
            self.assertGreaterEqual(sum(first.char[x, y] != " " and second.char[x, y] == " " for x in range(build_map.BX + 1, build_map.BX + 31)), 6)

    def test_every_length_of_truss_has_a_walkway(self):
        """Somebody has to be able to reach the lamps: a catwalk or a gallery runs beside all of the rig."""
        hung = [(level, x, y) for level in self.levels[1:3] for (x, y), things in level.things.items() if any(re.search(r"/concert/truss(?!_leg)", t) for t in things)]
        self.assertGreater(len(hung), 70)
        for level, x, y in hung:
            beside = {level.char.get((x + dx, y + dy), " ") for dx, dy in ((0, 1), (0, -1), (1, 0), (-1, 0))}
            self.assertTrue(beside - set(" #="), (level.title, x, y))

    def test_nothing_hangs_from_a_board_of_its_own(self):
        """Folding lays a floor board under everything. One with no other beside it shows from the dance floor as a loose plank in the air."""
        text = build_map.FOLDED_PATH.read_text()
        tiles = dict(re.findall(r'^"(\w+)" = \((.*)\)$', text, re.M))
        grid = re.search(r'^\(1,1,1\) = \{"\n(.*?)\n"\}', text, re.M | re.S).group(1).split("\n")
        wide = len(next(iter(tiles)))
        at = {(c // wide + 1, len(grid) - r): tiles[row[c:c + wide]] for r, row in enumerate(grid) for c in range(0, len(row), wide)}
        for storey in (1, 2):
            boards = {tile for tile, things in at.items() for board in re.findall(r"/obj/structure/loft/built(?:\{([^}]*)\})?,", things)
                      if (re.search(r"storey = (\d)", board) or [0, "1"])[1] == str(storey)}
            self.assertGreater(len(boards), 300)
            alone = [(x, y) for x, y in boards if not boards & {(x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)}]
            self.assertEqual(alone, [], storey)
        hung = [tile for tile, things in at.items() if re.search(r"/concert/mirror_ball\{[^}]*storey_fitting = 2", things)]
        self.assertEqual(len(hung), 1)

    def test_what_hangs_has_something_to_hang_from(self):
        """The roof is open for cameras, so a thing hung from it would float: speakers stand on the floor, and the ball and the lamps are on truss."""
        ground, first, second, roof = self.levels
        for level in (first, second, roof):
            self.assertFalse([tile for tile, things in level.things.items() if any("/concert/line_array" in t for t in things)], level.title)
        speakers = [tile for tile, things in ground.things.items() if any("/concert/line_array" in t for t in things)]
        self.assertEqual(sorted(speakers), [(22, 23), (39, 23)])
        balls = [tile for tile, things in second.things.items() if any("/concert/mirror_ball" in t for t in things)]
        self.assertEqual(len(balls), 1)
        for x, y in balls:
            self.assertTrue(any("/concert/truss{dir = 1; pixel_y = 14}" in t for t in second.things[x, y + 1]), (x, y))
        for level in (first, second):
            for tile, things in level.things.items():
                if any(re.search(r"/light/(?:mover|laser|strobe)", t) for t in things):
                    self.assertTrue(any("/concert/truss{" in t for t in things), (level.title, tile))

    def test_no_wall_light_hangs_behind_something_tall(self):
        """A picture two tiles high reaches up over the wall behind it, and over the light on that wall."""

        def height(path):
            with Image.open(path) as sheet:
                return re.search(r"height = (\d+)", sheet.info["Description"]).group(1)

        code = (ROOT / "code/modules/1713/concert_gear.dm").read_text()
        tall = {kind for kind, sheet in re.findall(r"^(/obj/structure/concert/[\w/]+)\n(?:\t.*\n)*?\ticon = '([^']+)'", code, re.M) if int(height(ROOT / sheet)) > 32}
        self.assertIn("/obj/structure/concert/amp_rack", tall)
        lights = 0
        for level in self.levels:
            for (x, y), things in level.things.items():
                if level.char[x, y] == "#" and any("/lamp/lamp_big" in t and "dir = 1" not in t and "dir = 4" not in t and "dir = 8" not in t for t in things):
                    lights += 1
                    below = level.things.get((x, y - 1), [])
                    self.assertEqual([t for t in below if re.match(r"[\w/]+", t).group(0).startswith(tuple(tall))], [], (level.title, x, y))
        self.assertGreater(lights, 20)

    def test_cases_stand_in_groups_with_an_open_one(self):
        """A shut case says nothing about why it is there: every group has one open, and there are few of them."""
        for level in self.levels:
            cases = {tile: any("flight_case/open" in t for t in things) for tile, things in level.things.items() if any("/flight_case" in t for t in things)}
            self.assertLessEqual(len(cases), 12, level.title)
            while cases:
                group, reach = [], [next(iter(cases))]
                while reach:
                    x, y = reach.pop()
                    if (x, y) in cases:
                        group.append(cases.pop((x, y)))
                        reach += [(x + dx, y + dy) for dx in range(-1, 2) for dy in range(-1, 2)]
                self.assertTrue(len(group) == 1 or any(group), (level.title, x, y))

    def test_lamps_face_out_from_their_walkway(self):
        """Nobody hangs a lamp to shine at the catwalk it is reached from."""
        seen = 0
        for storey, y, x, lamp in ((s, y, x, t) for s in (1, 2) for (x, y), things in self.levels[s].things.items() for t in things if "/light/mover" in t or "/light/laser" in t):
            aim = float(re.search(r"rest_angle = (-?[\d.]+)", lamp).group(1))
            side = {build_map.BX + 4: -75, build_map.BX + 27: 75}.get(x) if storey == 2 and y < 27 else None
            out = side or (180 if storey == 1 and y > build_map.CATWALKS[1] else 0)
            self.assertLessEqual(abs((aim - out + 180) % 360 - 180), 30, (storey, x, y))
            seen += 1
        self.assertGreater(seen, 30)

    def test_light_starts_at_the_lens(self):
        """A beam that starts beside its lamp shows at once, so the numbers in the game are held against the pictures from every side."""
        code, drawn = GEAR.read_text(), (gear.mover, gear.laser, gear.strobe, gear.par, gear.light_stand, gear.follow_spot)
        for draw in drawn:
            name = draw.__name__
            path = {"par": "", "light_stand": "/stand"}.get(name, "/" + name)
            spots = re.search(r"\n/obj/structure/concert/light" + path + r"(?:/proc)?/lens_spots\(\)\n\treturn list\(([^)]*)\)", code).group(1)
            numbers = [int(n) for n in spots.split(",")]
            self.assertEqual(tuple(zip(numbers[::2], numbers[1::2])), gear.LENS[name], name)
            for way, (right, up) in zip(("S", "SE", "E", "NE", "N"), gear.LENS[name]):
                dark, lit = draw(False, way).im, draw(True, way).im
                at = [(x, y) for y in range(lit.height) for x in range(lit.width) if lit.getpixel((x, y)) != dark.getpixel((x, y)) and sum(lit.getpixel((x, y))[:3]) > 600]
                box = lit.getbbox()
                self.assertTrue(box[0] <= 16 + right <= box[2] and box[1] <= lit.height - 16 - up <= box[3], (name, way))
                if at:
                    self.assertLessEqual(abs(sum(x + 0.5 for x, _ in at) / len(at) - 16 - right), 1.5, (name, way))
                    self.assertLessEqual(abs(lit.height - 16 - sum(y + 0.5 for _, y in at) / len(at) - up), 1.5, (name, way))

    def test_every_kind_of_gear_has_a_shape_in_the_tilted_view(self):
        """Gear with neither a shape nor pictures from every side lies flat there or turns to face the viewer. Only what is listed here may."""
        facing = {"light", "confetti", "mic_stand"}  # lamps have a picture for each of eight ways, the others look alike all round
        lying = {"cable_ramp"}
        pictures = []
        for name in ("concert_tilt", "concert_tilt_wide"):
            with Image.open(ROOT / f"icons/obj/{name}.dmi") as sheet:
                pictures += re.findall(r'state = "([a-z_]+)-0"', sheet.info["Description"])
        blocks = re.findall(r"^/obj/structure/concert/([\w/]+)\n((?:\t.*\n)+)", GEAR.read_text(), re.M)
        self.assertGreater(len(blocks), 25)
        own = {path: re.search(r"^\ttilt_(state|shape) = (\S+)", block, re.M) for path, block in blocks}
        for path in own:
            above = [path[:end] for end in [m.start() for m in re.finditer("/", path)] + [len(path)]]
            shape = next((own[p] for p in reversed(above) if own.get(p)), None)
            if shape and shape.group(1) == "state":
                self.assertIn(shape.group(2).strip('"'), pictures, path)
            elif not shape and path != "light/panel":  # panels only come as a screen or a strip
                self.assertIn(path.split("/")[0], facing | lying, path)

    def test_sofas_have_an_arm_at_each_end(self):
        """The l and r pieces are the left and right arms of whoever sits there, so facing south r is the west end."""
        ends = 0
        for level in self.levels:
            sofas = {at: re.search(r"fancy_sofa(?:/([lr]))?(?:\{dir = (\d)\})?$", thing).groups()
                     for at, things in level.things.items() for thing in things if "/fancy_sofa" in thing}
            for (x, y), (end, facing) in sofas.items():
                west_end = "l" if facing == "1" else "r"
                beside = {side: sofas.get((x + side, y), (None, None))[1] == facing for side in (-1, 1)}
                self.assertEqual(beside, {-1: end != west_end, 1: end is None or end == west_end}, (level.title, x, y))
                ends += end is not None
        self.assertGreater(ends, 40)

    def test_seats_face_a_table_or_the_room(self):
        """Nobody sits looking at the wall in front of their knees: a couch or chair faces its table, or the deeper side of the room."""
        steps = {"1": (0, 1), "2": (0, -1), "4": (1, 0), "8": (-1, 0)}
        tables = set("TtnqyWH@CLO$PB&_")  # what a person sits at, "_" being the second tile of a wide desk
        seats = 0
        for level in self.levels:
            facing = {at: re.search(r"dir = (\d)", thing).group(1) for at, things in level.things.items() for thing in things if "/bed/chair/" in thing and "dir" in thing}

            def depth(x, y, dx, dy):
                """-> tiles from here to the wall, that way."""
                n = 0
                while level.char.get((x + dx * (n + 1), y + dy * (n + 1)), "#") not in "#=+~":
                    n += 1
                return n

            for (x, y), way in facing.items():
                dx, dy = steps[way]
                row = [(x, y)]
                if "fancy_sofa" in " ".join(level.things[x, y]):  # a table before any part of a couch will do
                    for side in (-1, 1):
                        at = x + side
                        while facing.get((at, y)) == way and "fancy_sofa" in " ".join(level.things[at, y]):
                            row.append((at, y))
                            at += side
                before = [(X + dx, Y + dy) for X, Y in row]
                at_table = any(level.char.get(at) in tables or "/table/" in " ".join(level.things.get(at, ())) for at in before)
                self.assertTrue(at_table or depth(x, y, dx, dy) > depth(x, y, -dx, -dy), (level.title, x, y, way))
                seats += 1
        self.assertGreater(seats, 150)

    def test_both_pieces_of_a_flight_face_the_way_it_climbs(self):
        """The view draws the steps by the direction of the pieces, so the upper one has to match the lower one."""
        for (storey, x, y), way in build_map.FLIGHTS.items():
            for level, piece in ((storey, "stairsup"), (storey + 1, "stairsdown")):
                self.assertIn(f"/ww2/{piece}{{dir = {way}}}", " ".join(self.levels[level].things[x, y]), (level, x, y))

    def test_the_band_stands_where_it_can_play(self):
        """Whoever plays the drums or the keyboard faces them from the tile behind."""
        stage = self.levels[0]
        for ch in "&$":
            (x, y), = [at for at, c in stage.char.items() if c == ch and at[1] < 27]
            self.assertIn(stage.char[x, y + 1], build_map.WAYS_OUT_OF_FLOOR)


class Lights(unittest.TestCase):
    """No lamp may flash more than three times a second: faster flashes can bring on fits."""

    def setUp(self):
        self.text = GEAR.read_text()

    def define(self, name):
        return float(re.search(rf"#define {name} ([\d.]+)", self.text).group(1))

    def test_flashes_keep_under_three_a_second(self):
        self.assertGreater(self.define("CONCERT_FLASH_GAP"), 10 / 3)
        for look in ("BEAT", "STROBE"):
            self.assertRegex(self.text, rf"CONCERT_LOOK_{look}\b")
        self.assertGreaterEqual(self.text.count("flash_gap() -"), 2)

    def test_shortest_fade_is_over_two_seconds(self):
        self.assertGreaterEqual(self.define("CONCERT_BEAT_MIN") * self.define("CONCERT_FADE_BEATS"), 20)

    def test_every_animation_is_timed_by_the_beat(self):
        calls = [line for line in self.text.splitlines() if re.search(r"\banimate\(", line)]
        self.assertGreater(len(calls), 8)
        for line in calls:
            self.assertRegex(line, r"time = (slow\(|time\b|quarter\b|lead_in\(|step\[2\])", line.strip())
            self.assertIn("SINE_EASING", line)
        for beats in re.findall(r"time = slow\((\d+)\)", self.text):
            self.assertGreaterEqual(int(beats), self.define("CONCERT_FADE_BEATS"))


class Paper(unittest.TestCase):
    """The confetti cannons and the paper they throw, and the glowsticks that a crowd holds up."""

    def setUp(self):
        self.text = PAPER.read_text()

    def define(self, name):
        return float(re.search(rf"#define {name} ([\d.]+)", self.text).group(1))

    def test_cannons_have_open_floor_in_front(self):
        """Each cannon's fan, as tiles_ahead() lays it out, must hold most of the crowd's floor on its side."""
        levels = build_map.build()
        floor = levels[0]
        cannons = [(x, y, t) for (x, y), things in floor.things.items() for t in things if "/concert/confetti" in t]
        self.assertEqual(len(cannons), 2)
        for x, y, thing in cannons:
            self.assertNotIn("dir =", thing)  # they face south, where the crowd is
            fan = [(x + dx, y - far) for far in range(1, int(self.define("CONFETTI_REACH")) + 1) for dx in range(-far - 2, far + 3)]
            self.assertGreater(sum((X, Y) in floor.char and floor.char[X, Y] not in " #" for X, Y in fan), 60)
            open_above = [tile for tile in fan if tile in floor.char and floor.char[tile] not in " #" and all(level.char.get(tile, " ") == " " for level in levels[1:3])]
            self.assertGreater(len(open_above), 25)

    def test_every_picture_of_the_paper_is_drawn(self):
        states = {state[0] for state in gear.sheets()["icons/effects/falling_paper.dmi"][2]}
        for i in range(1, int(self.define("CONFETTI_PICTURES")) + 1):
            self.assertLessEqual({f"fall_{i}", f"down_{i}"}, states)
        self.assertIn("none", states)

    def test_paper_is_never_saved_and_always_goes(self):
        for kind in ("falling_paper", "paper_bits"):
            body = self.text.split(f"/obj/effect/{kind}\n")[1].split("\n\n")[0]
            self.assertIn("should_save = FALSE", body)
        self.assertEqual(self.text.count("QDEL_IN(src"), 2)  # after it rose, and after it lay on the floor

    def test_glowsticks_in_the_hand_match_their_script(self):
        done = subprocess.run([sys.executable, str(ROOT / "tests/sprites/create_glowsticks_held.py"), "--check"], capture_output=True, text=True)
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr + "rerun tests/sprites/create_glowsticks_held.py")


if __name__ == "__main__":
    unittest.main()
