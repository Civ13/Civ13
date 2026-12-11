"""Contracts for room descriptions (code/modules/1713/room_descriptions.dm)."""
import json
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding="utf-8")


class RoomDescriptionSource(unittest.TestCase):
    def setUp(self):
        self.core = read("code/modules/1713/room_descriptions.dm")
        self.view = read("code/modules/1713/room_descriptions_view.dm")

    def test_walking_in_only_looks_up_an_index(self):
        human = read("code/game/mob/living/carbon/human/human.dm")
        self.assertIn("room_description_step() // room_descriptions.dm", human)
        step = self.core.split("/mob/living/human/proc/room_description_step()", 1)[1].split("\n/", 1)[0]
        self.assertIn("room_description_entering(loc, last, storey_of(src))", step)
        self.assertNotIn("room_description_tiles(", step)
        entering = self.core.split("/proc/room_description_entering(turf/T, last, storey = 0)", 1)[1].split("\n/", 1)[0]
        # A step inside the same room is one index lookup; the room is only
        # re-read on walking into a different one.
        in_room = entering.index("var/obj/structure/room_description/D = markers[1]")
        self.assertLess(entering.index("if (seen == last)"), in_room)
        # Only an unindexed indoor tile retries descriptions left unplaced
        # (a wall hole that has since been rebuilt), at most every 10 seconds.
        retry = entering.split("if (!markers && length(room_description_unplaced)", 1)[1][:600]
        self.assertIn("world.time - D.room_tiles_at >= 10 SECONDS", retry)

    def test_joined_rooms_keep_every_description(self):
        self.assertIn("room_description_index[room_place_key(T, room_storey)] = markers", self.core)
        self.assertIn("/proc/room_description_keep(", self.core)
        self.assertIn("room_description_same_tiles(before_tiles, shown_tiles)", self.core)
        self.assertIn("/proc/room_description_chat_lines(list/markers)", self.view)

    def test_walk_in_line_is_flavor_chat(self):
        self.assertIn('#define CHAT_FLAVOR\t"flavor"', read("code/__defines/chat.dm"))
        self.assertIn("CHAT_TYPED(CHAT_FLAVOR,", self.view)
        html = read("interface/chat/chat.html")
        self.assertIn("{ name: 'Flavor', types: ['flavor'], auto: 'flavor' }", html)
        self.assertIn("const ADDED_TYPES = ['prayer', 'flavor'];", html)

    def test_persistent_worlds_only_and_globals_are_lazy(self):
        self.assertIn("map.persistence", self.core)
        for line in self.core.splitlines():
            if line.startswith("var/global/list/"):
                self.assertTrue(line.endswith("= null"), line)

    def test_runtime_room_cache_is_not_saved(self):
        self.assertIn('key == "room_tiles" || key == "room_tiles_at"', self.core)

    def test_exits_come_from_real_doors_and_climbs(self):
        exits = self.core.split("/proc/room_description_exits(list/tiles, storey = 0)", 1)[1].split("\n/", 1)[0]
        self.assertIn("/obj/structure/simple_door", exits)
        self.assertIn("/obj/structure/multiz", exits)
        self.assertIn("H.click_route_to(T)", self.core)
        self.assertIn("!exits[key]", self.core)

    def test_land_registry_decides_who_may_describe(self):
        refusal = self.core.split("/proc/room_description_refusal(", 1)[1].split("\n/", 1)[0]
        self.assertIn("map.land_plot_at(T)", refusal)
        self.assertIn("room_description_holds_deed(H, plot)", refusal)
        self.assertIn('"registry"', refusal)
        self.assertIn("faction_house_same(D.author_house, house)", refusal)

    def test_region_texts_are_plain_and_public(self):
        texts = json.loads(read("config/region_look_around.json"))
        self.assertIn("default", texts)
        self.assertIn("gaia", texts)
        for key, entry in texts.items():
            if key.startswith("_"):
                continue
            self.assertTrue(entry["name"] and entry["text"], key)
            for value in entry.values():
                self.assertNotIn("<", value)
                self.assertNotIn("Persistence", value)
                self.assertNotIn("—", value)

    def test_landmarks_are_one_lookup_per_step(self):
        landmarks = read("code/modules/1713/place_landmarks.dm")
        step = self.core.split("/mob/living/human/proc/room_description_step()", 1)[1].split("\n/", 1)[0]
        self.assertIn("place_landmark_step() // place_landmarks.dm", step)
        walk = landmarks.split("/mob/living/human/proc/place_landmark_step()", 1)[1].split("\n/", 1)[0]
        self.assertIn("place_landmark_reach[place_landmark_reach_key(get_turf(src), storey_of(src))]", walk)
        self.assertNotIn("place_landmarks_near(", walk)
        # Landmark indexes stay lazy (civ13-global-init-limit).
        self.assertIn("var/global/list/place_landmarks = null", landmarks)
        self.assertIn("var/global/list/place_landmark_reach = null", landmarks)
        self.assertIn("#define PLACE_LANDMARK_NEARBY", read("code/__defines/place_landmarks.dm"))


if __name__ == "__main__":
    unittest.main()
