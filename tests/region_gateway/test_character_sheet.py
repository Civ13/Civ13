"""Offline source contracts for the gateway's character sheets."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
PERSISTENCE = ROOT / "code/modules/persistence"
SUMMARY = (PERSISTENCE / "character_summary.dm").read_text()
REST = (PERSISTENCE / "character_rest.dm").read_text()
GATE = (PERSISTENCE / "region_gateway.dm").read_text()
PORTRAITS = (PERSISTENCE / "character_portraits.dm").read_text()
EQUIPMENT = (PERSISTENCE / "character_equipment.dm").read_text()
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

    def test_flavour_text_rides_on_the_sheet_filled_capped_and_encoded(self):
        body = proc(SUMMARY, "/mob/living/human/proc/character_summary_body(")
        self.assertIn("html_decode(shown_flavor_text())", body)  # placeholders filled, plain text
        self.assertIn('body["flavor"] = copytext_char(flavor, 1, CHARACTER_SUMMARY_FLAVOR_MAX + 1)', body)
        reader = proc(SUMMARY, "/proc/character_summary_for(")
        self.assertIn('length_char(flavor) <= CHARACTER_SUMMARY_FLAVOR_MAX) ? html_encode(flavor) : null', reader)
        self.assertIn("#undef CHARACTER_SUMMARY_FLAVOR_MAX", SUMMARY)
        self.assertIn('istext(summary["flavor"])', GATE)

    def test_visible_equipment_rides_along_with_examine_text(self):
        # Native check: tests/character_equipment/equipment_probe.dm
        self.assertIn("code\\modules\\persistence\\character_equipment.dm", DME)
        written = proc(SUMMARY, "/mob/living/human/proc/character_summary_note()")
        self.assertIn("character_equipment_note(account, slot)", written)
        body = proc(EQUIPMENT, "/mob/living/human/proc/character_equipment_body(")
        self.assertIn("examine_visible_items()", body)  # never covered items
        note = proc(EQUIPMENT, "/mob/living/human/proc/character_equipment_note(")
        self.assertIn('latest["hash"] == body["hash"]', note)
        self.assertIn('shared_records.add(account, "character_equipment"', note)
        self.assertIn("#undef CHARACTER_EQUIPMENT_TEXT", EQUIPMENT)

    def test_portrait_regexes_accept_only_codec_text(self):
        check = proc(SUMMARY, "/proc/character_summary_portrait_ok(")
        colours = re.search(r'colours = regex\(@"([^"]+)"\)', check)[1]
        digits = re.search(r'digits = regex\(@"([^"]+)"\)', check)[1]
        self.assertTrue(re.match(colours, "#30271e,#a0b0c0"))
        self.assertFalse(re.match(colours, "#30271e,');alert(1)//"))
        self.assertTrue(re.match(digits, "0~12.1a2b"))
        self.assertFalse(re.match(digits, "0~12.1'<"))

    def test_four_facing_portraits_ride_along_with_the_sheet(self):
        self.assertIn("code\\modules\\persistence\\character_portraits.dm", DME)
        written = proc(SUMMARY, "/mob/living/human/proc/character_summary_note()")
        self.assertLess(written.index('"character_summary"'), written.index("character_portraits_note(account, slot)"))
        body = proc(PORTRAITS, "/mob/living/human/proc/character_portraits_body(")
        for facing in ('"south" = SOUTH', '"north" = NORTH', '"east" = EAST', '"west" = WEST'):
            self.assertIn(facing, body)
        note = proc(PORTRAITS, "/mob/living/human/proc/character_portraits_note(")
        # Only a changed picture is written, so bed sleeps do not grow the record file.
        self.assertLess(note.index('latest["hash"] == body["hash"]'), note.index('shared_records.add(account, "character_portraits"'))

    def test_portrait_alphabet_and_cap(self):
        alphabet = re.search(r'#define PORTRAIT_ALPHABET "([^"]+)"', PORTRAITS)[1]
        colours = int(re.search(r"#define PORTRAIT_COLOURS (\d+)", PORTRAITS)[1])
        self.assertEqual(len(alphabet), colours + 1)  # "0" is empty, then one per palette entry
        self.assertEqual(len(set(alphabet)), len(alphabet))
        self.assertNotIn("~", alphabet)
        self.assertNotIn(".", alphabet)
        # Worst case: every colour in the palette and no runs, four facings.
        worst = 4 * (colours * 8 + 32 * 32) + 400
        self.assertLess(worst, 16 * 1024)


if __name__ == "__main__":
    unittest.main()
