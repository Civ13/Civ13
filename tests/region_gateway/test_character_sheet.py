"""Offline source contracts for the gateway's character sheets."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
PERSISTENCE = ROOT / "code/modules/persistence"
SUMMARY = (PERSISTENCE / "character_summary.dm").read_text()
REST = (PERSISTENCE / "character_rest.dm").read_text()
GATE = (PERSISTENCE / "region_gateway.dm").read_text()
DME = (ROOT / "civ13.dme").read_text()


def proc(source, name):
    return source.split(name, 1)[1].split("\n/", 1)[0]


class CharacterSheets(unittest.TestCase):
    def test_included_and_written_on_every_bed_sleep(self):
        self.assertIn("code\\modules\\persistence\\character_summary.dm", DME)
        note = proc(REST, "/mob/living/human/proc/character_rest_note(")
        # Before the "only a change" early return, so every bed sleep refreshes it.
        self.assertLess(note.index("character_summary_note()"), note.index("== resting"))
        self.assertIn("if(resting)", note)
        written = proc(SUMMARY, "/mob/living/human/proc/character_summary_note()")
        self.assertIn("set waitfor = FALSE", written)
        self.assertIn('shared_records.add(account, "character_summary"', written)

    def test_gateway_reads_only_the_signed_in_account(self):
        roster = proc(GATE, "/proc/region_gateway_show_roster(")
        self.assertIn("var/account = accolade_client_ckey(C)", roster)
        self.assertIn("character_summary_for(account, slot)", roster)

    def test_every_field_is_checked_again_on_the_way_out(self):
        reader = proc(SUMMARY, "/proc/character_summary_for(")
        self.assertIn('for(var/field in list("name", "land", "faction", "sign", "sign_text"))', reader)
        self.assertIn("html_encode(value)", reader)
        self.assertIn("character_summary_portrait_ok(", reader)
        self.assertIn("character_local_body_skills()", reader)  # only known skill names
        check = proc(SUMMARY, "/proc/character_summary_portrait_ok(")
        for needed in ("painting_unpack(packed, w * h)", "painting_max_index(plain)", "regex("):
            self.assertIn(needed, check)

    def test_portrait_regexes_accept_only_codec_text(self):
        check = proc(SUMMARY, "/proc/character_summary_portrait_ok(")
        colours = re.search(r'colours = regex\(@"([^"]+)"\)', check)[1]
        digits = re.search(r'digits = regex\(@"([^"]+)"\)', check)[1]
        self.assertTrue(re.match(colours, "#30271e,#a0b0c0"))
        self.assertFalse(re.match(colours, "#30271e,');alert(1)//"))
        self.assertTrue(re.match(digits, "0~12.1a2b"))
        self.assertFalse(re.match(digits, "0~12.1'<"))


if __name__ == "__main__":
    unittest.main()
