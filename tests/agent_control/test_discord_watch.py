"""Source contracts for the play-in-Discord page (agent_discord_watch.dm, agent_discord_plan.dm) and its web service."""
from pathlib import Path
import re
import shutil
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[2]
AGENT = ROOT / "code/modules/agent_control"
WATCH = (AGENT / "agent_discord_watch.dm").read_text(encoding="utf-8")
PLAN = (AGENT / "agent_discord_plan.dm").read_text(encoding="utf-8")
CONTROL = (AGENT / "agent_control.dm").read_text(encoding="utf-8")


class DiscordWatchSource(unittest.TestCase):
    def test_included_once_and_defines_are_local(self):
        dme = (ROOT / "civ13.dme").read_text(encoding="utf-8")
        for file, source in (("agent_discord_watch", WATCH), ("agent_discord_plan", PLAN)):
            self.assertEqual(dme.count(f'#include "code\\modules\\agent_control\\{file}.dm"'), 1)
            for name in re.findall(r"(?m)^#define (\w+)", source):
                self.assertIn(f"#undef {name}", source)

    def test_their_scopes_reach_nothing_else(self):
        catalog = CONTROL.split("/proc/agent_control_actions_table()", 1)[1].split("\n/", 1)[0]
        for scope in ("discord_watch", "discord_plan"):
            self.assertEqual(re.findall(r'"(\w+)" = list\("scope" = "%s"' % scope, catalog), [scope])
        self.assertRegex(CONTROL, r'"discord_view", "discord_watch", "discord_plan"\)\) && !\(spec')  # reads, not playing

    def test_every_new_frame_checks_who_may_see_whom(self):
        act = WATCH.split("act_discord_watch(datum/agent_identity/A, list/req)\n", 1)[1]
        self.assertLess(act.index("agent_discord_view_subject(id, req)"), act.index("W.next_frame(H)"))
        self.assertIn("agent_view_dump(H, DISCORD_WATCH_RADIUS, null, TRUE, dump)", WATCH)  # no HUD collected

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
