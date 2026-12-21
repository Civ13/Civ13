"""Source contracts for the Discord view card (agent_discord_view.dm)."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
VIEW = (ROOT / "code/modules/agent_control/agent_discord_view.dm").read_text(encoding="utf-8")


def proc(declaration):
    body = VIEW.split(declaration + "\n", 1)[1]
    return re.split(r"\n(?=\S)", body, maxsplit=1)[0]


class DiscordViewSource(unittest.TestCase):
    def test_included_once_and_defines_are_local(self):
        dme = (ROOT / "civ13.dme").read_text(encoding="utf-8")
        self.assertEqual(dme.count('#include "code\\modules\\agent_control\\agent_discord_view.dm"'), 1)
        for name in re.findall(r"(?m)^#define (\w+)", VIEW):
            self.assertIn(f"#undef {name}", VIEW)

    def test_players_see_only_their_own_and_staff_is_checked_in_game(self):
        act = proc("/datum/agent_control/proc/act_discord_view(datum/agent_identity/A, list/req)")
        self.assertIn("agent_discord_request_id(req)", act)
        self.assertIn("if (target && !(target in own))", act)
        self.assertIn("if (!agent_discord_is_staff(id))", act)
        self.assertIn('agent_fail("refused", "You can only view your own characters.")', act)
        staff = proc("/proc/agent_discord_is_staff(id)")
        self.assertIn('agent_discord_accounts(id) - "d:[id]"', staff)
        self.assertIn("R_MOD | R_ADMIN", staff)

    def test_view_is_fifteen_tiles_without_the_hud(self):
        self.assertIn("#define DISCORD_VIEW_RADIUS 7", VIEW)
        act = proc("/datum/agent_control/proc/act_discord_view(datum/agent_identity/A, list/req)")
        self.assertIn('dump["screen"] = list()', act)
        self.assertIn('dump["hud"] = 0', act)
        self.assertIn("audit_read(A,", act)

    def test_parts_belong_to_one_view(self):
        act = proc("/datum/agent_control/proc/act_discord_view(datum/agent_identity/A, list/req)")
        self.assertIn('agent_fail("view_gone"', act)
        self.assertIn("discord_views[A.name] = held", act)

    def test_a_read_does_not_count_as_playing(self):
        control = (ROOT / "code/modules/agent_control/agent_control.dm").read_text(encoding="utf-8")
        self.assertRegex(control, r'"mail_list", "discord_view"\)\) && !\(spec')
        self.assertIn('"discord_view" = list("scope" = "discord_bridge")', control)


if __name__ == "__main__":
    unittest.main()
