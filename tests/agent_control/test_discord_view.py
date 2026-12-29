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
        self.assertIn("agent_discord_view_subject(id, req)", act)
        subject = proc("/proc/agent_discord_view_subject(id, list/req)")
        self.assertIn("if (target && !(target in own))", subject)
        self.assertIn("if (!agent_discord_is_staff(id))", subject)
        self.assertIn('agent_fail("refused", "You can only view your own characters.")', subject)
        staff = proc("/proc/agent_discord_is_staff(id)")
        self.assertIn('agent_discord_accounts(id) - "d:[id]"', staff)
        self.assertIn("R_MOD | R_ADMIN", staff)

    def test_view_is_fifteen_tiles_without_the_hud(self):
        self.assertIn("#define DISCORD_VIEW_RADIUS 7", VIEW)
        act = proc("/datum/agent_control/proc/act_discord_view(datum/agent_identity/A, list/req)")
        self.assertIn('agent_view_dump(H, DISCORD_VIEW_RADIUS, null, TRUE)', act)  # no HUD collected
        self.assertIn("audit_read(A,", act)

    def test_parts_belong_to_one_view(self):
        act = proc("/datum/agent_control/proc/act_discord_view(datum/agent_identity/A, list/req)")
        self.assertIn('agent_fail("view_gone"', act)
        self.assertIn("discord_views[A.name] = held", act)

    def test_a_read_does_not_count_as_playing(self):
        control = (ROOT / "code/modules/agent_control/agent_control.dm").read_text(encoding="utf-8")
        self.assertRegex(control, r'"mail_list", "plans_list", "hotel_read", "discord_view", "discord_watch", "discord_plan"\)\) && !\(spec')
        self.assertIn('"discord_view" = list("scope" = "discord_bridge")', control)


if __name__ == "__main__":
    unittest.main()


PANEL = (ROOT / "code/modules/agent_control/agent_panel_view.dm").read_text(encoding="utf-8")


class PanelViewSource(unittest.TestCase):
    def body(self, declaration):
        body = PANEL.split(declaration + "\n", 1)[1]
        return re.split(r"\n(?=\S)", body, maxsplit=1)[0]

    def test_included_once_and_defines_are_local(self):
        dme = (ROOT / "civ13.dme").read_text(encoding="utf-8")
        self.assertEqual(dme.count('#include "code\\modules\\agent_control\\agent_panel_view.dm"'), 1)
        for name in re.findall(r"(?m)^#define (\w+)", PANEL):
            self.assertIn(f"#undef {name}", PANEL)

    def test_observe_scope_read_without_the_hud(self):
        control = (ROOT / "code/modules/agent_control/agent_control.dm").read_text(encoding="utf-8")
        self.assertIn('"panel_view" = list("scope" = "observe")', control)
        act = self.body("/datum/agent_control/proc/act_panel_view(datum/agent_identity/A, list/req)")
        self.assertIn('agent_view_dump(center, radius, null, TRUE)', act)  # no HUD collected
        self.assertIn("audit_read(A,", act)
        self.assertIn("clamp(round(text2num(\"[req[\"radius\"]]\") || 7), 1, 7)", act)
        self.assertIn("copytext_char(", act)
        self.assertIn('agent_fail("view_gone"', act)

    def test_center_is_a_mob_or_a_tile(self):
        center = self.body("/proc/agent_panel_view_center(datum/target)")
        self.assertIn("if (ismob(at))", center)
        self.assertIn("isarea(target)", center)
        view = (ROOT / "code/modules/agent_control/agent_view.dm").read_text(encoding="utf-8")
        self.assertIn("var/see = M ? M.see_invisible : SEE_INVISIBLE_LIVING", view)
        self.assertIn("view(radius + 1, M || here)", view)
        self.assertIn("T.x < x1 || T.x > x2 || T.y < y1 || T.y > y2", view)  # no tile past the radius

    def test_no_hud_collects_nothing_from_the_screen(self):
        view = (ROOT / "code/modules/agent_control/agent_view.dm").read_text(encoding="utf-8")
        self.assertIn("/proc/agent_view_dump(atom/center, radius, list/extra_screen, no_hud = FALSE, datum/agent_view_dump/D = null)", view)
        self.assertIn("var/list/shown = no_hud ? null : (hud ? M.client.screen : extra_screen)", view)

    def test_panel_watch_observe_scope_incremental_without_hud(self):
        control = (ROOT / "code/modules/agent_control/agent_control.dm").read_text(encoding="utf-8")
        self.assertIn('"panel_watch" = list("scope" = "observe")', control)
        self.assertIn('if ("panel_watch") return act_panel_watch(A, req)', control)
        act = self.body("/datum/agent_control/proc/act_panel_watch(datum/agent_identity/A, list/req)")
        self.assertIn("agent_panel_view_center(target)", act)
        self.assertIn("audit_read(A, \"panel_watch\"", act)
        self.assertIn('agent_fail("watch_gone"', act)
        self.assertIn("copytext_char(", act)
        frame = self.body("/datum/agent_panel_watch/proc/next_frame(atom/center, radius)")
        self.assertIn('out["delta"] = 1', frame)
        self.assertNotIn("client.screen", frame)
        self.assertNotIn("hud_rows", frame)
