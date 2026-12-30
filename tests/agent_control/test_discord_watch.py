"""Source contracts for the play-in-Discord page (agent_discord_watch.dm, agent_discord_play.dm, agent_discord_plan.dm) and its web service."""
from pathlib import Path
import re
import shutil
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[2]
AGENT = ROOT / "code/modules/agent_control"
WATCH = (AGENT / "agent_discord_watch.dm").read_text(encoding="utf-8")
LOGIN = (ROOT / "code/game/mob/living/login.dm").read_text(encoding="utf-8")
PLAN = (AGENT / "agent_discord_plan.dm").read_text(encoding="utf-8")
PLAY = (AGENT / "agent_discord_play.dm").read_text(encoding="utf-8")
ENTRY = (AGENT / "agent_discord_entry.dm").read_text(encoding="utf-8")
TILT = (AGENT / "agent_discord_tilt.dm").read_text(encoding="utf-8")
LIMBS = (AGENT / "agent_discord_limbs.dm").read_text(encoding="utf-8")
LINK = (AGENT / "agent_discord_link.dm").read_text(encoding="utf-8")
PAGE = (AGENT / "agent_discord_page.dm").read_text(encoding="utf-8")
REST = (AGENT / "agent_discord_rest.dm").read_text(encoding="utf-8")
LOBBY = (AGENT / "agent_discord_lobby.dm").read_text(encoding="utf-8")
ADOPTION = (ROOT / "code/modules/accounts/discord_adoption.dm").read_text(encoding="utf-8")
CONTROL = (AGENT / "agent_control.dm").read_text(encoding="utf-8")
CORE_ACTIVITY = (ROOT / "core/core/modules/discord/discord_activity.dm").read_text(encoding="utf-8")


class DiscordWatchSource(unittest.TestCase):
    def test_included_once_and_defines_are_local(self):
        dme = (ROOT / "civ13.dme").read_text(encoding="utf-8")
        for file, source in (("agent_discord_watch", WATCH), ("agent_discord_play", PLAY), ("agent_discord_plan", PLAN), ("agent_discord_entry", ENTRY), ("agent_discord_limbs", LIMBS), ("agent_discord_tilt", TILT), ("agent_discord_link", LINK), ("agent_discord_lobby", LOBBY), ("agent_discord_page", PAGE), ("agent_discord_rest", REST)):
            self.assertEqual(dme.count(f'#include "code\\modules\\agent_control\\{file}.dm"'), 1)
            for name in re.findall(r"(?m)^#define (\w+)", source):
                self.assertIn(f"#undef {name}", source)

    def test_the_way_a_body_was_left_is_noted_and_told_once(self):
        logout = ROOT / "code/game/mob/living/logout.dm"
        self.assertIn("note_leaving()", logout.read_text(encoding="utf-8"))
        self.assertIn("note_leaving()", PLAY)
        recap = REST.split("/datum/discord_activity/civ13/page_recap(", 1)[1].split("\n/", 1)[0]
        self.assertLess(recap.index("H.left_as = null"), recap.index("You were away for"))
        self.assertIn("predator_will_hunt(H)", REST)  # beasts that keep away from people are no danger

    def test_their_scopes_reach_nothing_else(self):
        catalog = CONTROL.split("/proc/agent_control_actions_table()", 1)[1].split("\n/", 1)[0]
        for scope in ("discord_watch", "discord_play", "discord_plan"):
            self.assertEqual(re.findall(r'"(\w+)" = list\("scope" = "%s"' % scope, catalog), [scope])
        self.assertRegex(CONTROL, r'"discord_view", "discord_watch", "discord_plan"\)\) && !\(spec')  # reads, not playing

    def test_every_new_frame_checks_who_may_see_whom(self):
        act = WATCH.split("act_discord_watch(datum/agent_identity/A, list/req)\n", 1)[1]
        self.assertIn("discord_activity().handle_watch(A, req)", act)
        core_watch = CORE_ACTIVITY.split("/datum/discord_activity/proc/handle_watch(datum/A, list/req)\n", 1)[1].split("\n/datum/discord_activity/proc/", 1)[0]
        self.assertLess(core_watch.index("validate_watch_target(W, req)"), core_watch.index("build_watch_frame(W)"))
        self.assertLess(core_watch.index("resolve_watch_mob(A, discord_id, req)"), core_watch.index("build_watch_frame(W)"))
        validate = WATCH.split("/datum/discord_activity/civ13/validate_watch_target(", 1)[1].split("\n/datum/", 1)[0]
        resolve = WATCH.split("/datum/discord_activity/civ13/resolve_watch_mob(", 1)[1].split("\n/datum/", 1)[0]
        self.assertIn("agent_discord_view_subject(", validate)
        self.assertIn("agent_discord_view_subject(", resolve)
        frame = WATCH.split("/datum/discord_activity/civ13/build_watch_frame(", 1)[1].split("\n/datum/", 1)[0]
        self.assertLess(frame.index("play.discord != W.discord_id"), frame.index("play.screen_objects()"))  # the HUD and chat are the player's own
        self.assertLess(frame.index("play.discord != W.discord_id"), frame.index("play.news(W)"))

    def test_only_an_owner_plays_and_never_beside_the_game(self):
        refusal = PLAY.split("/proc/discord_play_refusal(id, mob/living/human/H, device)", 1)[1].split("\n/", 1)[0]
        for check in ("if (H.client)", "discord_play_owned(id, H, H.persistence_owner_ckey)", "discord_ban(id, device)", "if (world_moving)", "persistence_sleep_transfer_blocked()", "H.travel_held()", "agent_character_for(H)"):
            self.assertIn(check, refusal)
        self.assertIn("discord_activity().handle_play(A, req)", PLAY.split("act_discord_play(datum/agent_identity/A, list/req)\n", 1)[1])
        core_play = CORE_ACTIVITY.split("/datum/discord_activity/proc/handle_play(datum/A, list/req)\n", 1)[1].split("\n#ifdef CORE_HAS_AGENT_API", 1)[0]
        self.assertLess(core_play.index("check_play_access(A, W, M, req)"), core_play.index("on_play_start(A, W, M, req)"))
        access = PLAY.split("/datum/discord_activity/civ13/check_play_access(", 1)[1].split("\n/datum/", 1)[0]
        start = PLAY.split("/datum/discord_activity/civ13/on_play_start(", 1)[1].split("\n/datum/", 1)[0]
        self.assertIn("discord_play_refusal(id, H, W.device)", access)
        self.assertIn("play = agent_control.discord_play_begin(", start)
        self.assertRegex(LOGIN, r"(?s)finish\(.*\n\t\.\.\(\)")
        self.assertNotIn(".rights", PLAY)

    def test_nobody_without_a_byond_key_gets_in_unchecked(self):
        """Bans and the bot's word come before the page may start, make or go on playing a character."""
        ban = ENTRY.split("/proc/discord_ban(", 1)[1].split("\n/", 1)[0]
        self.assertIn('list("d:[id]") | shared_records.accounts_with(device)', ban)
        self.assertIn("quickBan_find_ban(account, device, null, type, any_info = TRUE)", ban)
        core_play = CORE_ACTIVITY.split("/datum/discord_activity/proc/handle_play(datum/A, list/req)\n", 1)[1].split("\n#ifdef CORE_HAS_AGENT_API", 1)[0]
        self.assertLess(core_play.index("check_play_access(A, W, M, req)"), core_play.index("on_play_start(A, W, M, req)"))
        access = PLAY.split("/datum/discord_activity/civ13/check_play_access(", 1)[1].split("\n/datum/", 1)[0]
        start = PLAY.split("/datum/discord_activity/civ13/on_play_start(", 1)[1].split("\n/datum/", 1)[0]
        self.assertIn("discord_entry_refusal(", access)
        self.assertIn("discord_play_begin(", start)
        opened = LOBBY.split("/proc/discord_lobby_open(", 1)[1].split("\n/", 1)[0]
        for check in ("agent_player_links_current()", "discord_character_settled(owner)", "discord_can_start_here()", "discord_entry(id, W.device)", "discord_new_land(owner)", "discord_new_refusal(id, owner, W.device)"):
            self.assertLess(opened.index(check), opened.index("L = new"), check)
        self.assertLess(opened.index("discord_can_start_here()"), opened.index("discord_entry(id, W.device)"), "gateways and non-start lands fail locally before calling the bot")
        self.assertLess(opened.index("discord_entry(id, W.device)"), opened.index("discord_new_land(owner)"), "world-directory placement only runs after Discord eligibility passes")
        self.assertIn("agent_control.discord_new_refusal(discord, owner, device)", LOBBY.split("/proc/join_refusal()", 1)[1].split("\n/", 1)[0])
        self.assertIn("recheck_entry()", PLAY.split("/proc/watch_page()", 1)[1].split("\n/", 1)[0])
        # The slot must still be theirs when the character is made, and a ban ends a view that is open.
        self.assertIn("discord_new_owner(discord) != owner", LOBBY.split("/proc/join_refusal()", 1)[1].split("\n/", 1)[0])
        self.assertIn("world.time >= W.next_bans", WATCH)
        # An answer that never came, or makes no sense, is never a yes.
        asked = ENTRY.split("/datum/agent_control/proc/discord_entry(", 1)[1].split("\n/", 1)[0]
        self.assertIn('discord_bot_endpoint("discord_entry")', asked)
        self.assertIn('game_log("AGENT", "discord_entry unavailable', asked)
        self.assertIn('return list("no", ', asked)

    def test_a_character_made_in_discord_takes_a_slot_or_waits_for_a_choice(self):
        settle = ADOPTION.split("/proc/discord_character_place(", 1)[1].split("\n/", 1)[0]
        self.assertLess(settle.index('if ("wait")'), settle.index("discord_character_retire("))
        self.assertLess(settle.index("owner_key_whereabouts(owner_key_for(ckey, slot))"), settle.index("discord_character_adopt("))
        choose = ADOPTION.split("/proc/discord_character_choose(", 1)[1].split("\n/", 1)[0]
        self.assertEqual(choose.count("discord_character_lose_refusal(owner, lost)"), 2)  # before and after the question
        self.assertLess(choose.index("WWinput("), choose.index("discord_character_retire("))
        # Only the land a character is in knows whether they may be given up.
        self.assertIn('if ("away")', ADOPTION.split("/proc/discord_character_lose_refusal(", 1)[1].split("\n/", 1)[0])
        slots = (ROOT / "code/modules/accolades/character_slots.dm").read_text(encoding="utf-8")
        restore = slots.split("/client/proc/character_slot_restore()", 1)[1].split("\n/", 1)[0]
        self.assertLess(restore.index("discord_character_settle(ckey, src)"), restore.index("character_slot_state(ckey)"))
        self.assertIn("character_retired_sweep()", slots.split("/proc/character_slots_tick()", 1)[1].split("\n/", 1)[0])

    def test_a_player_hears_what_the_whole_world_is_told(self):
        world = (ROOT / "code/modules/chat/chat.dm").read_text(encoding="utf-8").split("if (target == world)", 1)[1].split("// Final fallback", 1)[0]
        self.assertIn("discord_players_hear(message)", world)

    def test_the_menu_offers_what_the_game_would(self):
        """An item's or person's command is shown to someone beside it only when its own `set src` says so."""
        for path, name in (("obj/item", "loose"), ("mob", "other_people")):
            found = set()
            for file in (ROOT / "code").rglob("*.dm"):
                text = file.read_text(encoding="utf-8", errors="replace")
                for verb, given, body in re.findall(r"(?m)^/%s[\w/]*/verb/(\w+)\(([^\n]*)\)[^\n]*\n((?:[ \t]+[^\n]*\n|[ \t]*\n)*)" % path, text):
                    reach = re.search(r"(?m)^\s*set src\s*(?:=|in)\s*([^\n/]+)", body)
                    if reach and not given.strip() and not re.match(r"usr(\.|$)", reach.group(1).strip()):
                        found.add(verb)
            listed = re.search(r'var/static/%s = "([^"]*)"' % name, PLAY).group(1).split()
            self.assertEqual(sorted(found), sorted(listed), name)

    def test_a_short_answer_is_not_held_back(self):
        self.assertGreater(int(re.search(r"#define AGENT_CONTROL_SWIFT_BYTES (\d+)", CONTROL).group(1)), 4096)
        rates = [int(re.search(r"#define %s (\d+)" % name, source).group(1)) for name, source in (("DISCORD_WATCH_RATE", WATCH), ("AGENT_CONTROL_RATE_PLAY", CONTROL))]
        self.assertLess(*rates)

    def test_the_light_follows_the_time_of_day(self):
        view = (AGENT / "agent_view.dm").read_text(encoding="utf-8")
        self.assertIn("for (var/obj/screen/plane_master/light_mask/P in .)\n\t\tP.backdrop(M)", view.split("/proc/agent_view_masters_for(", 1)[1].split("\n/", 1)[0])
        self.assertIn("in agent_view_masters_for(M)", view)
        self.assertIn("in agent_view_masters_for(H)", WATCH)
        self.assertIn('out["light"] = 1', WATCH)

    def test_the_page_stands_up_what_the_game_does(self):
        # The page knows the shapes by their numbers (core/core/__defines/free_view.dm).
        page = (ROOT / "core/tools/discord_activity/public/tilt.js").read_text(encoding="utf-8")
        shapes = dict(re.findall(r"#define TILT_SHAPE_(\w+) (\d+)", (ROOT / "core/core/__defines/free_view.dm").read_text(encoding="utf-8")))
        stands = set(re.search(r"STANDS = new Set\(\[([\d, ]+)\]\)", page).group(1).split(", "))
        self.assertEqual(stands, {shapes[name] for name in ("BOX", "FACE", "SOFA", "CHAIR", "STOOL", "DOOR")} | {re.search(r"DISCORD_TILT_STANDS (\d+)", TILT).group(1)})
        self.assertIn("TABLE = %s," % shapes["TABLE"], page)

    def test_the_side_tabs_ask_the_game_before_they_do_anything(self):
        for name in ("page_frame", "page_panel", "page_act", "page_dances"):
            self.assertIn(f"/datum/discord_activity/civ13/{name}(", PAGE)
            self.assertIn(f"/datum/discord_activity/proc/{name}(", CORE_ACTIVITY)
        allowed = PAGE.split("/datum/discord_activity/civ13/can_act(", 1)[1].split("\n/", 1)[0]
        self.assertIn("held_still()", allowed)
        # A plain page keeps its HUD; the tabs take over only what they show.
        self.assertIn("var/tabs = !isnull(watch?.panel)", PLAY)

    def test_overlays_and_sight_follow_the_wide_picture(self):
        self.assertIn("fit_fullscreen_overlays(list(discord_activity().reach_across(watch) * 2 + 1, 15))", PLAY)
        self.assertIn("across = discord_activity().reach_across(src)", TILT)

    def test_what_a_page_stopped_reading_is_let_go(self):
        # The things of the last frame are held by reference, which would keep a deleted one from going.
        sweep = WATCH.split("/datum/discord_activity/civ13/proc/sweep_tick()", 1)[1].split("\n/datum/", 1)[0]
        self.assertIn("reap_idle_watches()", sweep)
        self.assertIn("addtimer(CALLBACK(src, PROC_REF(sweep_tick)), DISCORD_WATCH_SWEEP)", sweep)
        self.assertEqual(WATCH.count("sweeping = TRUE"), 1)
        reap = CORE_ACTIVITY.split("/datum/discord_activity/proc/reap_idle_watches()\n", 1)[1].split("\n/", 1)[0]
        for name in re.findall(r"var/tmp/list/(near\w*)", CORE_ACTIVITY):
            self.assertIn("W.%s = null" % name, reap)
        self.assertIn("watches -= did", reap)

    def test_limbs_are_noted_only_while_a_page_is_read(self):
        note = LIMBS.split("/proc/page_note()", 1)[1].split("\n/", 1)[0]
        self.assertLess(note.index("world.time >= agent_control.discord_watched_until"), note.index("LAZYINITLIST(page_moves)"))
        # Whoever walks or breathes since before the page came is on a round that was sent only once.
        begin = LIMBS.split("/proc/page_begin()", 1)[1].split("\n/", 1)[0]
        self.assertRegex(begin, r"gait_loop\(.*\)\n\telse\n\t\tbreath_resend\(\)")
        act = WATCH.split("act_discord_watch(datum/agent_identity/A, list/req)\n", 1)[1]
        self.assertIn("discord_watched()", act)
        # A rig that goes must not be held by a watch, and a page's own viewer counts as someone who sees.
        self.assertRegex(WATCH, r"limb_news\(W\.rigs\)\n\tW\.rigs = null")
        motion = (ROOT / "code/game/mob/living/carbon/human/body_motion.dm").read_text(encoding="utf-8")
        self.assertEqual(motion.count("discord_watcher_near(here)"), 2)
        views = (ROOT / "code/game/mob/living/carbon/human/dance_views.dm").read_text(encoding="utf-8")
        for proc in ("/obj/effect/dance_rig/put_on(", "/obj/effect/dance_rig/note_holds("):
            body = views.split(proc, 1)[1].split("\n/", 1)[0]
            self.assertIn("\n\tpage_look()", body)
            self.assertNotIn("limb_tracks_watched()", body)

    def test_a_walk_is_drawn_once_without_the_dream_seeker_slide(self):
        # The page moves a body between its tiles; the server's pixel_w/pixel_z step
        # slide (made for Dream Seeker spectators) would shift it a tile ahead too.
        view = (AGENT / "agent_view.dm").read_text(encoding="utf-8")
        self.assertIn("stepper.step_slide_pending()", WATCH)
        # People and animals both queue that slide until the end of the tick.
        humans = (ROOT / "code/game/mob/living/carbon/human/subtile_movement.dm").read_text(encoding="utf-8")
        animals = (ROOT / "code/game/mob/living/simple_animal/smooth_draw.dm").read_text(encoding="utf-8")
        self.assertIn("/mob/living/human/step_slide_pending()\n\treturn !client && human_tile_slide_pending_time > 0", humans)
        self.assertIn("/mob/living/simple_animal/step_slide_pending()\n\treturn !client && npc_smooth_pending_time > 0", animals)
        self.assertIn("dump.app_index(A, key, TRUE)", WATCH)
        self.assertIn("slide_free_apps", view)
        self.assertIn('"pixel_w" = no_step_slide ? 0 : M.pixel_w', view)

    def test_the_roof_mask_never_whitens_the_view(self):
        masters = (AGENT / "agent_view.dm").read_text(encoding="utf-8").split("/proc/agent_view_masters()", 1)[1].split("\n/", 1)[0]
        self.assertRegex(masters, r'findtext\(P\.render_target, "\*"\) == 1\)\n\t+qdel\(P\)\n\t+continue')

    def test_every_kind_of_design_sheet_has_a_planner_in_the_app(self):
        table = (ROOT / "code/modules/naval/draught_kinds.dm").read_text(encoding="utf-8").split("/proc/draught_kinds_list()", 1)[1].split("\n\t)\n", 1)[0]
        kinds = re.findall(r'(?m)^\t\t"([A-Z]+)" = list\(', table)
        self.assertGreaterEqual(len(kinds), 14)
        rows = PLAN.split("/proc/discord_plan_row(kind)", 1)[1].split("\n/", 1)[0]
        page = (ROOT / "tools/discord_activity/public/planners.js").read_text(encoding="utf-8")
        cards = page.split("const GROUPS = ", 1)[1].split("\n", 1)[0]
        for kind in kinds:
            self.assertIn(f'"{kind}"', rows)
            self.assertRegex(page, rf"(?m)^  {kind}: \[")
            self.assertIn(f"'{kind}'", cards)

    def test_the_land_s_age_is_only_set_aside_while_a_page_is_answered(self):
        act = PLAN.split("act_discord_plan(datum/agent_identity/A, list/req)\n", 1)[1]
        self.assertEqual(act.count("design_any_age = FALSE"), 2)  # after an answer and after a refusal
        for file in (ROOT / "code").rglob("*.dm"):
            if file.name not in ("agent_discord_plan.dm", "draught_kinds.dm"):
                self.assertNotIn("design_any_age", file.read_text(encoding="utf-8", errors="replace"), file)

    def test_own_and_carried_commands_and_session_group(self):
        own = PLAY.split("/datum/agent_character/discord/proc/own_commands()", 1)[1].split("\n/", 1)[0]
        for key, label in (
            ("discord_who", "Who"),
            ("discord_ooc", "OOC"),
            ("discord_looc", "LOOC"),
            ("discord_help", "Help"),
            ("discord_adminhelp", "Adminhelp"),
        ):
            self.assertIn(f'"{key}" = "{label}"', own)
        carried = PLAY.split("/datum/agent_character/discord/proc/carried_commands(", 1)[1].split("\n/", 1)[0]
        for check in ("get_active_hand()", "get_inactive_hand()", "get_equipped_items()", "W.menu_id(I)", "verbs_of(I)"):
            self.assertIn(check, carried)
        self.assertIn('"items" = play.carried_commands(W)', PLAY)
        self.assertIn("show_browse(body, html", PLAY)
        self.assertNotIn(".rights", PLAY)
        self.assertNotIn("<< browse(", PLAY)
        adminhelp = (ROOT / "code/modules/admin/verbs/adminhelp.dm").read_text(encoding="utf-8")
        self.assertIn("/proc/discord_adminhelp_send(", adminhelp)

    def test_typed_commands_see_what_is_carried_and_stop_for_danger(self):
        carried = PAGE.split("/datum/discord_activity/civ13/page_carried(", 1)[1].split("\n/", 1)[0]
        for part in ("get_active_hand()", "storage_contents_accessible()", "discord_page_slots()", '"hands" = list('):
            self.assertIn(part, carried)
        self.assertIn('steer(W, text2num("[row["dir"]]"), text2num("[row["steps"]]") || 0)', PLAY)
        danger = PLAY.split("/datum/discord_activity/civ13/stride_danger(", 1)[1].split("\n/", 1)[0]
        self.assertIn("M.health < W.stride_health", danger)
        self.assertIn("click_route_hostiles_near(M)", danger)
        self.assertIn("return !M.may_do_after", PLAY)

    def test_parameterized_verbs_are_supported_and_removed_from_asking(self):
        asking = re.search(r'var/static/asking = "([^"]*)"', PLAY).group(1).split()
        for verb in (
            "give",
            "add_memory",
            "forage_for",
            "set_default_language",
            "howl_verb",
            "mob_sleep",
            "mob_wakeup",
            "spot_enemy",
            "teach_recipe_group",
        ):
            self.assertNotIn(verb, asking, verb)
            self.assertIn(f'if ("{verb}")', PLAY, verb)
        menu = PLAY.split("/datum/agent_character/discord/proc/menu(", 1)[1].split("\n/", 1)[0]
        for verb in ("give", "teach_recipe_group", "spot_enemy"):
            self.assertIn(f'commands["{verb}"]', menu)
        choose = PLAY.split("/datum/agent_character/discord/proc/choose_verb(", 1)[1].split("\n/", 1)[0]
        self.assertIn('row["onto"]', choose)
        self.assertIn("still_playing()", choose)
        foraging = (ROOT / "code/modules/ecology/foraging.dm").read_text(encoding="utf-8")
        self.assertIn("return window_viewer(src)", foraging.split("/proc/foraging_connected()", 1)[1].split("\n/", 1)[0])
        self.assertIn("if (!window_viewer(src))", foraging.split("/proc/foraging_show_panel()", 1)[1].split("\n/", 1)[0])

    def test_status_snapshot_and_world_hover_names(self):
        snap = PLAY.split("/datum/agent_character/discord/proc/status_snapshot()", 1)[1].split("\n/", 1)[0]
        for field in (
            '"name"',
            '"health"',
            '"max_health"',
            '"stat"',
            '"condition"',
            '"intent"',
            '"zone"',
            '"active_hand"',
            '"inactive_hand"',
            '"active_side"',
            '"area"',
            '"resting"',
            '"pulling"',
            '"asleep"',
            '"deep_sleep"',
            '"hunger"',
            '"thirst"',
            '"blood"',
            '"stamina"',
        ):
            self.assertIn(field, snap, field)
        self.assertNotIn(".client", snap)
        self.assertNotIn(".rights", PLAY)
        news = PLAY.split("/datum/agent_character/discord/proc/news(", 1)[1].split("\n/", 1)[0]
        self.assertIn("discord_activity().build_play_news(W, body)", news)
        core_news = CORE_ACTIVITY.split("/datum/discord_activity/proc/build_play_news(", 1)[1].split("\n/", 1)[0]
        self.assertIn('"status" = status_snapshot(W, M)', core_news)
        self.assertIn("play.status_snapshot()", PLAY.split("/datum/discord_activity/civ13/status_snapshot(", 1)[1].split("\n/", 1)[0])
        for name in re.findall(r"(?m)^#define (\w+)", PLAY):
            self.assertIn(f"#undef {name}", PLAY)
        self.assertIn('out["names"] = W.new_names', WATCH)
        self.assertIn('out["turf_names"] = W.new_turf_names', WATCH)

    def test_follow_owner_hardening_keybindings_and_window_routing(self):
        show_page = PLAY.split("/datum/agent_character/discord/proc/show_page(", 1)[1].split("\n/", 1)[0]
        self.assertIn("owner_ref = null", show_page)
        self.assertIn("watch.open_page(window, title, width, height, html, modern, null, owner_ref)", show_page)
        open_page = CORE_ACTIVITY.split("/datum/discord_watch/proc/open_page(", 1)[1].split("\n/", 1)[0]
        self.assertIn("istext(owner_ref) && length(owner_ref) ? owner_ref : null", open_page)
        follow = PLAY.split("/datum/agent_character/discord/proc/follow(", 1)[1].split("\n/", 1)[0]
        self.assertIn('var/src_ref = istext(fields["src"]) && length(fields["src"]) ? fields["src"] : null', follow)
        self.assertIn("page.len >= 9 ? page[9] : null", follow)
        self.assertIn("src_ref && owner_ref && src_ref == owner_ref", follow)
        screens = (AGENT / "agent_screens.dm").read_text(encoding="utf-8")
        self.assertIn("play.show_page(window_id, title, width, height, get_html(), !plain_page, src_object ? ref(src_object) : null)", screens)
        kb = PLAY.split("/datum/agent_character/discord/proc/keybindings_snapshot()", 1)[1].split("\n/", 1)[0]
        self.assertNotRegex(kb, r"\.client\b")
        self.assertIn("sanitize_action_keybindings()", kb)
        self.assertIn('parts[1] == "hotkeymode"', kb)
        core_news = CORE_ACTIVITY.split("/datum/discord_activity/proc/build_play_news(", 1)[1].split("\n/", 1)[0]
        self.assertIn('"keybindings" = keybindings_for(W, M)', core_news)
        self.assertIn("play.keybindings_snapshot()", PLAY.split("/datum/discord_activity/civ13/keybindings_for(", 1)[1].split("\n/", 1)[0])
        press = PLAY.split("/datum/agent_character/discord/proc/press(key)", 1)[1].split("\n/", 1)[0]
        self.assertIn('if ("sights")', press)
        self.assertIn("H.on_press_spacebar()", press)
        self.assertNotIn(".rights", PLAY)
        for name in re.findall(r"(?m)^#define (\w+)", PLAY):
            self.assertIn(f"#undef {name}", PLAY)
        storage = (ROOT / "code/modules/storage_window/storage_window.dm").read_text(encoding="utf-8")
        self.assertIn("if (discord_play_session(src))", storage.split("/mob/living/human/proc/storage_window_possible()", 1)[1].split("\n/", 1)[0])
        self.assertIn("window_viewer(viewer)", storage.split("/datum/storage_window/proc/still_valid(", 1)[1].split("\n/", 1)[0])
        self.assertIn("play.show_picture(", storage.split("/datum/storage_window/proc/picture(", 1)[1].split("\n/", 1)[0])
        self.assertIn("play.show_picture(", storage.split("/datum/storage_window/proc/picture_of_atom(", 1)[1].split("\n/", 1)[0])
        inspect = (ROOT / "code/modules/1713/weapons/weapon_inspect.dm").read_text(encoding="utf-8")
        self.assertIn("play.show_picture(", inspect.split("/proc/weapon_inspect_picture(", 1)[1].split("\n/", 1)[0])
        chem = (ROOT / "code/modules/reagents/Chemistry-Machinery.dm").read_text(encoding="utf-8")
        self.assertIn('play.show_picture("pill[i].png"', chem.split("/obj/structure/chem_master/ui_interact(", 1)[1].split("\n/", 1)[0])
        magic = (ROOT / "code/modules/magic/magic_npcs_friendly.dm").read_text(encoding="utf-8")
        self.assertIn('play.show_picture("shop_item1.png"', magic)
        self.assertIn("!window_viewer(usr)", magic.split("/mob/living/simple_animal/wizard/big_brenda/Topic(", 1)[1].split("\n/", 1)[0])

    def test_non_persistence_modes_and_job_selection(self):
        self.assertIn("discord_persistence_nomads()", LOBBY)
        self.assertIn("available_jobs()", LOBBY)
        self.assertIn("MAP_TDM_BARRACKS", LOBBY)
        self.assertIn("MAP_OUTBREAK", LOBBY)
        self.assertIn("MAP_HOTEL_DELPHINE", LOBBY)
        self.assertIn('"jobs" = jobs', LOBBY)
        self.assertIn('"job" = L.chosen_job', LOBBY)
        self.assertIn('L.chosen_job = copytext(req["job"], 1, 65)', PLAY)
        view = (AGENT / "agent_discord_view.dm").read_text(encoding="utf-8")
        self.assertIn("owner_key_account(H.persistence_owner_ckey) in accounts", view)
        survivors = (ROOT / "code/modules/outbreak/survivors.dm").read_text(encoding="utf-8")
        self.assertIn("(!H.client && !discord_play_session(H))", survivors)
        self.assertIn("!H.client && !discord_play_session(H) && world.time - last_there[key] > OUTBREAK_LEAVE_AFTER", survivors)

    def test_lobby_handoff_and_reconnect_keep_watch_playing(self):
        finish = PLAY.split("/datum/agent_character/discord/proc/finish(reason)", 1)[1].split("\n/", 1)[0]
        self.assertIn("var/mob/watched = W?.target_mob()", finish)
        self.assertIn("if (W && (!watched || watched == body))", finish)
        self.assertLess(finish.index("if (W && (!watched || watched == body))"), finish.index("discord_activity().close_watch(W, reason)"))

        handoff = LOBBY.split("/datum/agent_character/discord/lobby/proc/play_body(", 1)[1].split("\n/", 1)[0]
        self.assertLess(handoff.index("watch = null"), handoff.index("agent_control.discord_play_begin("))
        self.assertLess(handoff.index("discord_activity().close_all_windows(W)"), handoff.index("agent_control.discord_play_begin("))
        self.assertLess(handoff.index("W.set_target(H)"), handoff.index("agent_control.discord_play_begin("))
        self.assertIn("W.playing = TRUE", handoff)

        joined = LOBBY.split("/datum/agent_character/discord/lobby/proc/join_now()", 1)[1].split("\n/", 1)[0]
        self.assertLess(joined.index("lobby.place_late_character(H)"), joined.index("discord_play_session(H)?.hear_area(H.lastarea)"))

        sync = WATCH.split("/datum/discord_activity/civ13/proc/sync_play_watch(", 1)[1].split("\n/datum/", 1)[0]
        self.assertIn("play.watch = W", sync)
        self.assertIn("W.playing = TRUE", sync)
        self.assertIn("W.playing = FALSE", sync)
        created = WATCH.split("/datum/discord_activity/civ13/on_watch_created(", 1)[1].split("\n/datum/", 1)[0]
        self.assertIn("sync_play_watch(W, M)", created)
        before = WATCH.split("/datum/discord_activity/civ13/on_before_frame(", 1)[1].split("\n/datum/", 1)[0]
        self.assertIn("sync_play_watch(W, M)", before)
        frame = WATCH.split("/datum/discord_activity/civ13/build_watch_frame(", 1)[1].split("\n/datum/", 1)[0]
        self.assertIn("if (play?.busy || W.busy)", frame)
        self.assertIn("W.busy = FALSE", frame)

        access = PLAY.split("/datum/discord_activity/civ13/check_play_access(", 1)[1].split("\n/datum/", 1)[0]
        self.assertIn("play.watch = W", access)
        self.assertIn("W.playing = TRUE", access)
        applied = PLAY.split("/datum/discord_activity/civ13/apply_play_input(", 1)[1].split("\n/datum/", 1)[0]
        self.assertIn("play.busy = TRUE", applied)
        status = PLAY.split("/datum/discord_activity/civ13/status_snapshot(", 1)[1].split("\n/datum/", 1)[0]
        self.assertIn('"condition" = "Character setup"', status)

    def test_web_client_voice_attach_and_cleanup_contracts(self):
        finish = PLAY.split("/datum/agent_character/discord/proc/finish(reason)", 1)[1].split("\n/", 1)[0]
        self.assertIn("discord_voice().detach_mob(H)", finish)
        access = PLAY.split("/datum/discord_activity/civ13/check_play_access(", 1)[1].split("\n/datum/", 1)[0]
        self.assertIn('op == "voice_detach"', access)
        stop = PLAY.split("/datum/discord_activity/civ13/on_play_stop(", 1)[1].split("\n/datum/", 1)[0]
        self.assertIn("discord_voice().detach_mob(M)", stop)
        ckey_hook = PLAY.split("/datum/discord_activity/civ13/voice_account_ckey(", 1)[1].split("\n/datum/", 1)[0]
        self.assertIn("owner_key_account(H.persistence_owner_ckey)", ckey_hook)
        self.assertIn('copytext(account, 1, 3) != "d:"', ckey_hook)

    @unittest.skipUnless(shutil.which("node"), "node not installed")
    def test_web_service(self):
        run = subprocess.run(["node", "--test", "tests/discord_activity/activity.test.mjs", "tests/discord_activity/browser_login.test.mjs"], cwd=ROOT, capture_output=True, text=True, encoding="utf-8", timeout=120)
        self.assertEqual(run.returncode, 0, run.stdout[-4000:] + run.stderr[-2000:])


if __name__ == "__main__":
    unittest.main()
