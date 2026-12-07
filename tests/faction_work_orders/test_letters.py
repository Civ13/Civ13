"""Source contracts for letters between faction members (faction_letters.dm)."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding="utf-8")


def proc(text, declaration):
    body = text.split(declaration + "\n", 1)[1]
    return re.split(r"\n(?=\S)", body, maxsplit=1)[0]


class FactionLetterSource(unittest.TestCase):
    def setUp(self):
        self.letters = read("code/game/objects/structures/faction_letters.dm")
        self.bridge = read("code/modules/agent_control/agent_discord_bridge.dm")

    def test_included_once_and_defines_are_local(self):
        self.assertEqual(read("civ13.dme").count('#include "code\\game\\objects\\structures\\faction_letters.dm"'), 1)
        for name in re.findall(r"(?m)^#define (\w+)", self.letters):
            self.assertIn(f"#undef {name}", self.letters)

    def test_letters_stay_in_the_faction(self):
        members = proc(self.letters, "/obj/structure/noticeboard/proc/letters_members(mob/living/human/except = null)")
        self.assertIn("H.civilization == work_order_faction", members)
        self.assertIn("discord_notice_account(H.persistence_owner_ckey)", members)
        refusal = proc(self.letters, "/obj/structure/noticeboard/proc/letters_send_refusal(mob/living/human/sender, name, text)")
        self.assertIn("work_orders_remote_member(sender)", refusal)
        self.assertIn("persistence_admission_blocked()", refusal)
        self.assertIn("matches.len > 1", refusal)

    def test_only_the_addressee_collects(self):
        collect = proc(self.letters, "/obj/structure/noticeboard/proc/letters_collect(mob/living/human/H)")
        self.assertIn("letters_for(H.persistence_owner_ckey)", collect)
        self.assertIn("noticeboard_can_handle(H)", collect)
        self.assertIn("html_encode(L[\"text\"])", collect)
        self.assertIn('apply_wax_seal("red")', collect)

    def test_bridge_never_sends_owner_keys(self):
        listing = proc(self.bridge, "/datum/agent_control/proc/act_mail_list(datum/agent_identity/A, list/req)")
        self.assertIn('"from" = L["from_name"]', listing)
        self.assertNotIn('L["from"]', listing)
        self.assertNotIn('L["to"]', listing)
        self.assertNotIn("persistence_owner_ckey)\n", listing.replace("B.letters_for(H.persistence_owner_ckey)", "").replace("B.letters_on_the_way(H.persistence_owner_ckey)", ""))
        send = proc(self.bridge, "/datum/agent_control/proc/act_mail_send(datum/agent_identity/A, list/req)")
        self.assertIn("letters_send_refusal(H, name, text)", send)
        self.assertIn('"to" = letter["to_name"]', send)


if __name__ == "__main__":
    unittest.main()
