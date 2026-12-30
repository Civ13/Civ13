"""Offline source and art contracts for the gateway's cartographer's room."""
from pathlib import Path
import re
import unittest

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
PERSISTENCE = ROOT / "code/modules/persistence"
ROOM = (PERSISTENCE / "region_gateway_room.dm").read_text()
PAGE = (PERSISTENCE / "region_gateway_room_page.dm").read_text()
GATE = (PERSISTENCE / "region_gateway.dm").read_text()
RELAY = (PERSISTENCE / "region_relay.dm").read_text()
LOBBY = (ROOT / "code/game/mob/new_player/lobby_image.dm").read_text()
DME = (ROOT / "civ13.dme").read_text()
NEW_PLAYER = (ROOT / "code/game/mob/new_player/new_player.dm").read_text()
ESCAPE_MENU = (ROOT / "code/modules/client/escape_menu.dm").read_text()
SET = (PERSISTENCE / "region_gateway_room_set.dm").read_text()
MAP = (ROOT / "maps/special/gateway.dmm").read_text()
# Hotspots in map tiles from the room's bottom-left (21x15): the painting on
# the back wall, the chart table, the desk and the front door.
SPOTS = {"painting": (10, 13, 10, 13), "overview": (8, 10, 12, 10), "characters": (4, 8, 5, 8),
         "wake": (10, 3, 10, 3)}
REST = (PERSISTENCE / "character_rest.dm").read_text()
BED = (PERSISTENCE / "bed_return.dm").read_text()
HELPERS = (ROOT / "code/game/mob/living/carbon/human/human_helpers.dm").read_text()
PAINTING = (PERSISTENCE / "region_gateway_room_painting.dm").read_text()
WAKE = (PERSISTENCE / "region_gateway_wake.dm").read_text()
SHARD = (PERSISTENCE / "shard_group.dm").read_text()
DIRECTORY = (ROOT / "core/core/modules/regions/region_directory.dm").read_text()


def proc(source, name):
    return source.split(name, 1)[1].split("\n/", 1)[0]


def dmi(path):
    image = Image.open(ROOT / path)
    meta = image.info["Description"]
    width = int(re.search(r"width = (\d+)", meta)[1])
    height = int(re.search(r"height = (\d+)", meta)[1])
    return image, width, height, re.findall(r'state = "([^"]+)"', meta)


class CartographersRoom(unittest.TestCase):
    def test_room_is_included_and_the_lobby_camera_replaces_the_picture(self):
        for name in ("region_gateway_room.dm", "region_gateway_room_page.dm",
                     "region_gateway_room_painting.dm", "region_gateway_room_set.dm", "character_rest.dm"):
            self.assertIn(f"code\\modules\\persistence\\{name}", DME)
        # The picture stays the fallback when a map has no room.
        self.assertIn("lobby_icon = 'icons/lobby/gateway_room.dmi'", GATE)
        self.assertIn("gateway_room_show()", proc(LOBBY, "/mob/new_player/proc/show_lobby_image()"))
        show = proc(ROOM, "/mob/new_player/proc/gateway_room_show()")
        self.assertLess(show.index("if(!middle)\n\t\treturn"), show.index("client.screen -= lobby_image"))
        self.assertIn("client.eye = middle", show)
        self.assertIn("client.perspective = EYE_PERSPECTIVE", show)
        clear = proc(ROOM, "/mob/new_player/proc/gateway_room_clear()")
        self.assertIn("C.eye = src", clear)
        self.assertIn("C.perspective = MOB_PERSPECTIVE", clear)

    def test_pictures_have_the_lobby_states_and_frame_sizes(self):
        for path, size in (("icons/lobby/gateway_room.dmi", 480), ("icons/lobby/gateway_room_wide.dmi", 672)):
            _, width, height, states = dmi(path)
            self.assertEqual((size, 480), (width, height), path)
            for state in ("lobby", "hover_painting", "hover_atlas", "hover_desk", "hover_door"):
                self.assertIn(state, states, path)

    def map_grid(self):
        keys = dict(re.findall(r'^"(\w+)" = \((.*)\)$', MAP, re.M))
        rows = MAP.split('(1,1,1) = {"\n', 1)[1].split('\n"}', 1)[0].split("\n")
        width = len(rows[0]) // 2
        self.assertEqual((21, 15), (width, len(rows)))
        return {(x, len(rows) - 1 - y): keys[row[2 * x:2 * x + 2]] for y, row in enumerate(rows) for x in range(width)}

    def test_map_spots_cover_exactly_the_drawn_hotspots(self):
        grid = self.map_grid()
        for action, (x1, y1, x2, y2) in SPOTS.items():
            want = {(x, y) for x in range(x1, x2 + 1) for y in range(y1, y2 + 1)}
            have = {pos for pos, tile in grid.items() if f"/obj/effect/gateway_room_spot/{action}" in tile}
            self.assertEqual(want, have, action)
            self.assertIn(f"/obj/effect/gateway_room_spot/{action}\n", SET)
        self.assertEqual([(10, 7)], [pos for pos, tile in grid.items() if "/obj/effect/gateway_room_camera" in tile])
        self.assertEqual([(10, 13)], [pos for pos, tile in grid.items() if "/obj/structure/gateway_room_painting" in tile])
        self.assertTrue(all(tile.endswith("/area/caribbean/gateway") for tile in grid.values()))
        # The camera looks 6 tiles up for the painting.
        self.assertIn("locate(middle.x, middle.y + 6, middle.z)", proc(ROOM, "/mob/new_player/proc/gateway_room_show()"))

    def test_spots_sit_on_their_furniture_and_lights_are_lit(self):
        grid = self.map_grid()
        for action, (x1, y1, x2, y2) in SPOTS.items():
            want = {"painting": "/obj/structure/gateway_room_painting", "overview": "wood_table",
                    "characters": "good_desk", "wake": "icon_state = \"wood\""}[action]
            for x in range(x1, x2 + 1):
                for y in range(y1, y2 + 1):
                    self.assertIn(want, grid[(x, y)], (action, x, y))
        torches = sorted(pos for pos, tile in grid.items() if "/obj/item/flashlight/torch/on/unlimited" in tile)
        self.assertEqual([(8, 13), (12, 13)], torches)
        candles = sorted(pos for pos, tile in grid.items() if "/obj/item/weapon/flame/candle/eternal" in tile)
        self.assertEqual([(5, 8), (12, 10)], candles)
        # One plain door in the south wall, onto the path to the lane.
        self.assertIn("/turf/floor/plating/cobblestone", grid[(10, 2)])
        self.assertEqual(1, sum("material_doors_leonister" in tile for tile in grid.values()))

    def test_highlight_is_private_and_outlines_the_spot_furniture(self):
        glow = proc(ROOM, "/mob/new_player/proc/gateway_room_highlight(")
        self.assertIn("for(var/obj/effect/gateway_room_spot/S in gateway_room_spots)", glow)
        self.assertIn('filter(type = "outline"', glow)
        self.assertIn("client.images += glow", glow)
        self.assertIn("LAZYADD(gateway_room_spots, src)", proc(SET, "/obj/effect/gateway_room_spot/New()"))

    def test_lights_never_burn_down(self):
        self.assertIn("unlimited = TRUE", (ROOT / "code/modules/1713/lantern.dm").read_text().split(
            "/obj/item/flashlight/torch/on/unlimited", 1)[1].split("\n\n", 1)[0])
        burn = proc(SET, "/obj/item/weapon/flame/candle/eternal/process_interval(")
        self.assertNotIn("wax", burn)
        self.assertIn("lit = TRUE", proc(SET, "/obj/item/weapon/flame/candle/eternal/New()"))
        self.assertIn("wax = initial(wax)", proc(SET, "/obj/item/weapon/flame/candle/eternal/New()"))

    def test_spots_only_answer_lobby_players(self):
        click = proc(SET, "/obj/effect/gateway_room_spot/Click(")
        self.assertIn("if(!istype(lobby) || !lobby.client)", click)
        self.assertIn("region_gateway_room_act(lobby, action)", click)
        self.assertNotIn("region_gateway_forward", SET)

    def test_no_screen_object_forwards_mismatched_new_arguments(self):
        base = re.compile(r"^(/obj/screen[\w/]*)/New\(([^)]*)\)\n((?:[ \t].*\n|\n)*)", re.M)
        allowed = ("name", "screen_loc", "parentmob", "icon", "icon_state")
        bad = []
        for path in (ROOT / "code").rglob("*.dm"):
            for match in base.finditer(path.read_text(errors="ignore")):
                params = [p.strip().split("/")[-1].split("=")[0].strip().lstrip("_").lower()
                          for p in match[2].split(",") if p.strip()]
                if not params or not re.search(r"^\t\.\.\(\)\s*$", match[3], re.M):
                    continue
                if any(a != b and not (b == "parentmob" and a in ("m", "mob", "user"))
                       for a, b in zip(params, allowed)):
                    bad.append(f"{path.relative_to(ROOT)}: {match[1]}")
        self.assertEqual([], bad)

    def test_room_never_moves_wakes_or_reads_routes_itself(self):
        wanted = "/proc/region_gateway_room_stop(" + proc(ROOM, "/proc/region_gateway_room_stop(")
        rest = ROOM.replace(wanted, "")
        for forbidden in ("wake_peer", "send_player", "transfer_bridge", "refresh_peer", "region_go",
                          'peer["address"]', "world.Export", "character_slot_switch("):
            self.assertNotIn(forbidden, rest)
            self.assertNotIn(forbidden, PAGE)
        # The only directory call is the read-only home lookup.
        self.assertEqual(1, ROOM.count("transfer_bridge.request("))
        # The door goes through the gateway's ordinary forward or the roster's Continue.
        act = proc(ROOM, "/proc/region_gateway_room_act(")
        self.assertIn("region_gateway_forward(lobby)", act)
        self.assertIn("region_gateway_choose_character(lobby, region_gateway_active_slot(", act)

    def test_room_is_refused_to_read_only_overview_and_guests_get_no_roster(self):
        for name in ("/proc/region_gateway_room_act(", "/proc/region_gateway_room_show(",
                     "/mob/new_player/proc/gateway_room_show()"):
            self.assertIn("region_gateway_overview_session(", proc(ROOM, name))
        characters = proc(ROOM, "/proc/region_gateway_room_act(").split('if("characters")', 1)[1].split('if("stay")', 1)[0]
        self.assertLess(characters.index("IsGuestKey(C.key) || !accolade_client_ckey(C)"),
                        characters.index("C.gateway_character_lobby = TRUE"))

    def test_topic_is_after_the_read_only_cut_and_checks_the_clicker(self):
        topic = proc(RELAY, "/client/Topic(href, href_list, hsrc)")
        room = topic.index('if(href_list["gateway_room"])')
        self.assertLess(topic.index("if(region_gateway_overview_session(src))"), room)
        branch = topic[room:].split("return", 1)[0]
        self.assertIn("usr == mob", branch)
        act = proc(ROOM, "/proc/region_gateway_room_act(")
        self.assertIn("next_gateway_tab > world.time", act)

    def test_login_keeps_explicit_connections_out_of_the_room(self):
        login = proc(RELAY, "/mob/new_player/Login()")
        self.assertIn("!client.gateway_character_lobby && !region_gateway_overview_session(client) && region_gateway_room_login(src)", login)
        self.assertIn("region_gateway_forward(src)", login)

    def test_unspawned_lobby_return_stops_in_the_room_without_claiming_a_body(self):
        panel = proc(NEW_PLAYER, "/mob/new_player/proc/new_player_panel_proc()")
        self.assertLess(panel.index("if (region_gateway_lobby_room_url())"), panel.index("return_to_gateway=1"))
        topic = proc(NEW_PLAYER, "/mob/new_player/Topic(")
        self.assertIn('if (href_list["return_to_gateway"])\n\t\treturn region_gateway_lobby_return(src)', topic)
        go = proc(GATE, "/proc/region_gateway_lobby_return(")
        for guard in ("usr != lobby", "C.mob != lobby", "lobby.spawning",
                      "lobby.lobby_join_active", "lobby.region_home_checking", "C.next_region_go > world.time"):
            self.assertLess(go.index(guard), go.index("C << link(device_login_link(C, civ13_voice_link(C, launcher_presence_link(C, url, shard_group.gate))))"))
        for unwanted in ("send_player(", "region_home_admit(", "region_home_ask(", "region_gateway_choose_character("):
            self.assertNotIn(unwanted, go)
        url = proc(GATE, "/proc/region_gateway_lobby_room_url()")
        self.assertIn("region_gateway_roster_address()", url)
        self.assertIn('"byond://[address]?gateway_room=1"', url)
        login = proc(ROOM, "/proc/region_gateway_room_wanted(")
        self.assertLess(login.index("C.gateway_stop_in_room"), login.index("region_gateway_room_stop("))

    def test_escape_menu_quits_to_cartographers_room_without_bed_sleep(self):
        available = proc(ESCAPE_MENU, "/proc/escape_menu_cartographers_room_available()")
        self.assertIn("escape_menu_persistent()", available)
        self.assertIn("region_gateway_lobby_room_url()", available)
        entries = proc(ESCAPE_MENU, "/datum/escape_menu/proc/entries()")
        self.assertLess(entries.index("escape_menu_cartographers_room_available()"), entries.index('L["cartographers_room"]'))
        self.assertIn("!istype(owner.mob, /mob/living/human/practice)", entries)
        topic = proc(ESCAPE_MENU, "/datum/escape_menu/Topic(")
        self.assertIn('"cartographers_room"', topic)
        self.assertIn("region_gateway_room_return(owner)", topic)
        go = proc(GATE, "/proc/region_gateway_room_return(")
        link_call = "C << link(device_login_link(C, civ13_voice_link(C, launcher_presence_link(C, url, shard_group.gate))))"
        for guard in ("usr != C.mob", "QDELETED(C.mob)", "C.next_region_go > world.time",
                      "lobby.spawning", "lobby.lobby_join_active", "lobby.region_home_checking"):
            self.assertLess(go.index(guard), go.index(link_call))
        self.assertIn("region_gateway_lobby_room_url()", go)
        for unwanted in ("send_player(", "region_home_admit(", "region_home_ask(",
                         "region_gateway_choose_character(", "character_rest_note("):
            self.assertNotIn(unwanted, go)

    def test_join_reopens_the_gateway_room_without_admission(self):
        panel = proc(NEW_PLAYER, "/mob/new_player/proc/new_player_panel_proc()")
        self.assertRegex(panel, r"region_gateway_room_here\(\)[^\n]*\n[^\n]*late_join=1[^\n]*Open Cartographer")
        native = proc(NEW_PLAYER, "/mob/new_player/proc/native_join_round()")
        self.assertIn('region_gateway_room_here() ? "late_join" : lobby_join_mode()', native)
        self.assertIn("handle_lobby_join(join_request, TRUE)", native)
        handler = proc(NEW_PLAYER, "/mob/new_player/proc/handle_lobby_join(")
        room = handler.index("return region_gateway_room_show(src)")
        self.assertLess(handler.index("client.mob != src"), room)
        self.assertLess(room, handler.index("map_storage.allow_new_character(src)"))
        self.assertLess(room, handler.index("process_lobby_join(href_list)"))

    def test_only_bed_sleepers_and_new_players_stop_in_the_room(self):
        self.assertIn("IsGuestKey(C.key)", proc(ROOM, "/proc/region_gateway_room_wanted("))
        wanted = proc(ROOM, "/proc/region_gateway_room_stop(")
        self.assertIn("character_rest_resting(account, slot)", wanted)
        self.assertIn('transfer_bridge.request("/lobby/home"', wanted)  # read-only lookup, never a claim
        self.assertNotIn('"/account"', wanted)
        self.assertIn('status?["state"] == "NO_HOME"', wanted)
        login = proc(ROOM, "/proc/region_gateway_room_login(")
        self.assertIn("region_gateway_room_show(lobby)", login)
        self.assertIn("region_gateway_forward(lobby)", login)

    def test_bed_sleep_and_waking_note_the_rest(self):
        sleep = proc(BED, "/mob/living/human/proc/enter_saved_bed_sleep()")
        self.assertIn("character_rest_note(TRUE)", sleep)
        self.assertIn("character_rest_note(FALSE)", proc(HELPERS, "/mob/living/human/verb/mob_wakeup()"))
        self.assertIn("character_rest_note(FALSE)", proc(HELPERS, "/mob/living/human/proc/finish_wake_up()"))
        note = proc(REST, "/mob/living/human/proc/character_rest_note(")
        self.assertIn('shared_records.add(account, "character_rest"', note)
        self.assertIn("== resting", note)  # only a change is written

    def test_painting_is_a_valid_wall_canvas(self):
        packed = "".join(re.findall(r'packed \+?= "([0-9a-f~.]*)"', PAINTING))
        found = re.search(r'return list\((\d+), (\d+), "([^"]+)", packed\)', PAINTING)
        self.assertEqual(("64", "64"), found.groups()[:2])
        palette = found[3].split(",")
        self.assertLessEqual(len(palette), 16)
        self.assertTrue(all(re.fullmatch(r"#[0-9a-f]{6}", c, re.I) for c in palette))
        plain, i = [], 0
        while i < len(packed):
            c = packed[i]
            i += 1
            run = 1
            if i < len(packed) and packed[i] == "~":
                end = packed.index(".", i)
                run = int(packed[i + 1:end])
                i = end + 1
            plain.append(c * run)
        plain = "".join(plain)
        self.assertEqual(64 * 64, len(plain))
        self.assertLess(max(int(c, 16) for c in plain), len(palette))
        show = proc(ROOM, "/proc/region_gateway_room_painting()")
        self.assertLess(show.index("painting = new"), show.index("painting.finished = TRUE"))

    def test_saved_portrait_is_private_to_the_active_slot_and_removed_on_leave(self):
        active = proc(GATE, "/proc/region_gateway_active_summary(")
        for guard in ("region_gateway_overview_session(C)", "IsGuestKey(C.key)", "if(!account)"):
            self.assertLess(active.index(guard), active.index("character_summary_for(account, slot)"))
        self.assertIn("region_gateway_active_slot(C, state)", active)
        self.assertIn('summary["name"] != html_encode(named[1])', active)
        show = proc(ROOM, "/mob/new_player/proc/gateway_room_show()")
        # Only this player sees their portrait: an image over the shared painting.
        self.assertIn("gateway_room_portrait.override = TRUE", show)
        self.assertIn("client.images += gateway_room_portrait", show)
        self.assertNotIn("painting.icon", show)
        clear = proc(ROOM, "/mob/new_player/proc/gateway_room_clear()")
        self.assertIn("C.images -= gateway_room_portrait", clear)
        self.assertIn("gateway_room_portrait_data = null", clear)
        examine = proc(ROOM, "/proc/region_gateway_room_show_painting(")
        self.assertLess(examine.index("region_gateway_overview_session(C)"), examine.index("lobby.gateway_room_portrait_data"))
        self.assertIn("painting_show_full(lobby, region_gateway_room_painting())", examine)

    def test_wake_panel_follows_the_wake_and_offers_retry_only_on_failure(self):
        self.assertIn("code\\modules\\persistence\\region_gateway_wake.dm", DME)
        # The shared core tells each step of a wake; Civ13 also shows it on the lobby's panel.
        wake = proc(DIRECTORY, "/datum/region_directory/proc/wake_peer(")
        for phase in ("waking", "ready", "failed"):
            self.assertIn(f'wake_told(notify, id, "{phase}"', wake)
        self.assertIn('wake_told(notify, id, "waking"', proc(DIRECTORY, "/datum/region_directory/proc/await_peer("))
        told = proc(SHARD, "/datum/shard_group/wake_told(")
        self.assertIn("istype(notify, /mob/new_player)", told)
        self.assertIn("region_gateway_wake_panel(notify, region_name(id), phase, line)", told)
        self.assertIn('"sending"', GATE)
        # An awake land opens no panel around link() (Val, 2026-12-02).
        awake = GATE.index('var/awake = peer && peer["state"] == "UP"')
        self.assertLess(awake, GATE.index('region_gateway_wake_panel(lobby, name, "sending"'))
        self.assertLess(awake, GATE.index('if(shard_group.send_player(C, home'))
        self.assertIn("region_gateway_wake_close(", GATE)
        panel = proc(WAKE, "/proc/region_gateway_wake_panel(")
        self.assertIn('phase == "failed" ? "byond://?gateway_retry=1" : null', panel)
        page = proc(WAKE, "/proc/region_gateway_wake_page(")
        self.assertNotIn("cancel", page.lower().replace("no state offers a cancel", ""))
        for text in re.findall(r'"([^"\n]*)"', WAKE):
            self.assertNotIn("Persistence", text)

    def test_public_text_does_not_name_the_mode(self):
        for source in (ROOM, PAGE):
            for text in re.findall(r'"([^"\n]*)"', source):
                self.assertNotIn("Persistence", text)


if __name__ == "__main__":
    unittest.main()
