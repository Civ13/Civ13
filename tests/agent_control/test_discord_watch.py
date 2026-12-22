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
CONTROL = (AGENT / "agent_control.dm").read_text(encoding="utf-8")


class DiscordWatchSource(unittest.TestCase):
    def test_included_once_and_defines_are_local(self):
        dme = (ROOT / "civ13.dme").read_text(encoding="utf-8")
        for file, source in (("agent_discord_watch", WATCH), ("agent_discord_play", PLAY), ("agent_discord_plan", PLAN)):
            self.assertEqual(dme.count(f'#include "code\\modules\\agent_control\\{file}.dm"'), 1)
            for name in re.findall(r"(?m)^#define (\w+)", source):
                self.assertIn(f"#undef {name}", source)

    def test_their_scopes_reach_nothing_else(self):
        catalog = CONTROL.split("/proc/agent_control_actions_table()", 1)[1].split("\n/", 1)[0]
        for scope in ("discord_watch", "discord_play", "discord_plan"):
            self.assertEqual(re.findall(r'"(\w+)" = list\("scope" = "%s"' % scope, catalog), [scope])
        self.assertRegex(CONTROL, r'"discord_view", "discord_watch", "discord_plan"\)\) && !\(spec')  # reads, not playing

    def test_every_new_frame_checks_who_may_see_whom(self):
        act = WATCH.split("act_discord_watch(datum/agent_identity/A, list/req)\n", 1)[1]
        self.assertLess(act.index("agent_discord_view_subject(id, req)"), act.index("W.next_frame(H, play)"))
        self.assertLess(act.index("play.discord != id"), act.index("W.next_frame(H, play)"))  # the HUD and chat are the player's own

    def test_only_an_owner_plays_and_never_beside_the_game(self):
        refusal = PLAY.split("/proc/discord_play_refusal(id, mob/living/human/H)", 1)[1].split("\n/", 1)[0]
        for check in ("if (H.client)", "discord_play_owned(id, H, H.persistence_owner_ckey)", "quickBan_find_ban(", "if (world_moving)", "persistence_sleep_transfer_blocked()", "H.travel_held()", "agent_character_for(H)"):
            self.assertIn(check, refusal)
        start = PLAY.split('if ("start")', 1)[1].split('if ("stop")', 1)[0]
        self.assertLess(start.index("discord_play_refusal(id, H)"), start.index("play = new"))
        self.assertRegex(LOGIN, r"(?s)finish\(.*\n\t\.\.\(\)")
        self.assertNotIn(".rights", PLAY)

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

    @unittest.skipUnless(shutil.which("node"), "node not installed")
    def test_web_service(self):
        run = subprocess.run(["node", "--test", "tests/discord_activity/activity.test.mjs"], cwd=ROOT, capture_output=True, text=True, encoding="utf-8", timeout=120)
        self.assertEqual(run.returncode, 0, run.stdout[-4000:] + run.stderr[-2000:])


if __name__ == "__main__":
    unittest.main()
