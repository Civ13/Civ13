"""Source contracts for the play-in-Discord view (agent_discord_watch.dm) and its web service."""
from pathlib import Path
import re
import shutil
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[2]
AGENT = ROOT / "code/modules/agent_control"
WATCH = (AGENT / "agent_discord_watch.dm").read_text(encoding="utf-8")
CONTROL = (AGENT / "agent_control.dm").read_text(encoding="utf-8")


class DiscordWatchSource(unittest.TestCase):
    def test_included_once_and_defines_are_local(self):
        dme = (ROOT / "civ13.dme").read_text(encoding="utf-8")
        self.assertEqual(dme.count('#include "code\\modules\\agent_control\\agent_discord_watch.dm"'), 1)
        for name in re.findall(r"(?m)^#define (\w+)", WATCH):
            self.assertIn(f"#undef {name}", WATCH)

    def test_its_scope_reaches_nothing_else(self):
        catalog = CONTROL.split("/proc/agent_control_actions_table()", 1)[1].split("\n/", 1)[0]
        self.assertEqual(re.findall(r'"(\w+)" = list\("scope" = "discord_watch"', catalog), ["discord_watch"])
        self.assertRegex(CONTROL, r'"discord_view", "discord_watch"\)\) && !\(spec')  # a read, not playing

    def test_every_new_frame_checks_who_may_see_whom(self):
        act = WATCH.split("act_discord_watch(datum/agent_identity/A, list/req)\n", 1)[1]
        self.assertLess(act.index("agent_discord_view_subject(id, req)"), act.index("W.next_frame(H)"))
        self.assertIn("agent_view_dump(H, DISCORD_WATCH_RADIUS, null, TRUE, dump)", WATCH)  # no HUD collected

    @unittest.skipUnless(shutil.which("node"), "node not installed")
    def test_web_service(self):
        run = subprocess.run(["node", "--test", "tests/discord_activity/activity.test.mjs"], cwd=ROOT, capture_output=True, text=True, encoding="utf-8", timeout=120)
        self.assertEqual(run.returncode, 0, run.stdout[-4000:] + run.stderr[-2000:])


if __name__ == "__main__":
    unittest.main()
