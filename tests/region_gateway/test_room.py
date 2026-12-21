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
SPOTS = {"painting": (7, 13, 7, 13), "overview": (7, 9, 12, 11), "characters": (1, 6, 3, 8),
         "wake": (6, 0, 8, 1)}
REST = (PERSISTENCE / "character_rest.dm").read_text()
BED = (PERSISTENCE / "bed_return.dm").read_text()
HELPERS = (ROOT / "code/game/mob/living/carbon/human/human_helpers.dm").read_text()
PAINTING = (PERSISTENCE / "region_gateway_room_painting.dm").read_text()
WAKE = (PERSISTENCE / "region_gateway_wake.dm").read_text()
SHARD = (PERSISTENCE / "shard_group.dm").read_text()


def proc(source, name):
    return source.split(name, 1)[1].split("\n/", 1)[0]


def dmi(path):
    image = Image.open(ROOT / path)
    meta = image.info["Description"]
    width = int(re.search(r"width = (\d+)", meta)[1])
    height = int(re.search(r"height = (\d+)", meta)[1])
    return image, width, height, re.findall(r'state = "([^"]+)"', meta)


class CartographersRoom(unittest.TestCase):
    def test_room_is_included_and_is_the_gateway_lobby_picture(self):
        for name in ("region_gateway_room.dm", "region_gateway_room_page.dm",
                     "region_gateway_room_painting.dm", "character_rest.dm"):
            self.assertIn(f"code\\modules\\persistence\\{name}", DME)
        self.assertIn("lobby_icon = 'icons/lobby/gateway_room.dmi'", GATE)
        self.assertIn("lobby_icon_wide = 'icons/lobby/gateway_room_wide.dmi'", GATE)
        self.assertIn("gateway_room_show()", proc(LOBBY, "/mob/new_player/proc/show_lobby_image()"))

    def test_pictures_have_the_lobby_states_and_frame_sizes(self):
        for path, size in (("icons/lobby/gateway_room.dmi", 480), ("icons/lobby/gateway_room_wide.dmi", 672)):
            _, width, height, states = dmi(path)
            self.assertEqual((size, 480), (width, height), path)
            for state in ("lobby", "hover_painting", "hover_atlas", "hover_desk", "hover_door"):
                self.assertIn(state, states, path)

    def test_hotspots_match_the_drawn_rects_and_fit_the_room(self):
        show = proc(ROOM, "/mob/new_player/proc/gateway_room_show()")
        for action, rect in SPOTS.items():
            self.assertIn(f'"{action}"', show)
            self.assertIn("region_gateway_room_rect(left, wide, %d, %d, %d, %d)" % rect, show)
            if action == "painting":
                self.assertIn("gateway_room_portrait.screen_loc = frame_loc", show)
                self.assertRegex(show, r'"painting"[^\n]+, frame_loc\)')
            x1, y1, x2, y2 = rect
            self.assertTrue(0 <= x1 <= x2 <= 14 and 0 <= y1 <= y2 <= 14)

    def test_spots_pass_only_screen_arguments_to_the_base_new(self):
        # /obj/screen/New(_name, _screen_loc, _parentmob, ...) would read a
        # bare ..() as the owner, action and spot name, and runtime on
        # "<spot name>".client, so no spot loads.
        new = proc(ROOM, "/obj/screen/gateway_room_spot/New(")
        self.assertNotRegex(new, r"\.\.\(\s*\)")
        self.assertIn("..(spot_name, spot_loc)", new)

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
            self.assertLess(go.index(guard), go.index("C << link(launcher_presence_link(C, url, shard_group.gate))"))
        for unwanted in ("send_player(", "region_home_admit(", "region_home_ask(", "region_gateway_choose_character("):
            self.assertNotIn(unwanted, go)
        url = proc(GATE, "/proc/region_gateway_lobby_room_url()")
        self.assertIn("region_gateway_roster_address()", url)
        self.assertIn('"byond://[address]?gateway_room=1"', url)
        login = proc(ROOM, "/proc/region_gateway_room_wanted(")
        self.assertLess(login.index("C.gateway_stop_in_room"), login.index("region_gateway_room_stop("))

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
        self.assertIn("client.screen += gateway_room_portrait", show)
        self.assertNotIn("lobby_image.icon =", show)
        clear = proc(ROOM, "/mob/new_player/proc/gateway_room_clear()")
        self.assertIn("C.screen -= gateway_room_portrait", clear)
        self.assertIn("gateway_room_portrait_data = null", clear)
        examine = proc(ROOM, "/proc/region_gateway_room_show_painting(")
        self.assertLess(examine.index("region_gateway_overview_session(C)"), examine.index("lobby.gateway_room_portrait_data"))
        self.assertIn("painting_show_full(lobby, region_gateway_room_painting())", examine)

    def test_wake_panel_follows_the_wake_and_offers_retry_only_on_failure(self):
        self.assertIn("code\\modules\\persistence\\region_gateway_wake.dm", DME)
        self.assertIn('wake_panel(notify, id, "failed"', proc(SHARD, "/datum/shard_group/proc/wake_peer("))
        self.assertIn('wake_panel(notify, id, "waking"', proc(SHARD, "/datum/shard_group/proc/await_peer("))
        self.assertIn('wake_panel(notify, id, "ready"', proc(SHARD, "/datum/shard_group/proc/ready_notice("))
        self.assertIn("istype(notify, /mob/new_player)", proc(SHARD, "/datum/shard_group/proc/wake_panel("))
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
