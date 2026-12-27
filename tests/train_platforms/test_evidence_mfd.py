"""Source contracts for the evidence display (code/modules/mfd/evidence_mfd.dm). Never launches BYOND."""
from pathlib import Path
import re
import sys
import unittest

ROOT = Path(__file__).resolve().parents[2]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))
from tests.train_platforms.mfd_bundle import mfd_assembled_html

PAGE = mfd_assembled_html()
EVIDENCE = (ROOT / 'code/modules/mfd/evidence_mfd.dm').read_text(encoding='utf-8')
RECORDS = (ROOT / 'code/modules/recognition/person_records.dm').read_text(encoding='utf-8')
PAGES = ('PEOPLE', 'THINGS', 'RECORDS', 'CASE')


def body(text, head):
    start = text.index(head)
    nxt = re.search(r'(?m)^/', text[start + 1:])
    return text[start:start + 1 + nxt.start()] if nxt else text[start:]


class EvidenceMfdSources(unittest.TestCase):
    def test_compiled(self):
        dme = (ROOT / 'civ13.dme').read_text(encoding='utf-8')
        self.assertIn('#include "code\\modules\\mfd\\evidence_mfd.dm"', dme)
        self.assertIn('#include "code\\modules\\recognition\\person_records.dm"', dme)

    def test_only_the_owner(self):
        self.assertIn('user == owner()', body(EVIDENCE, '/datum/evidence_board/mfd_pages('))
        self.assertIn('user == H', body(EVIDENCE, '/datum/evidence_board/mfd_usable('))
        self.assertIn('user != H', body(EVIDENCE, '/datum/evidence_board/mfd_order('))

    def test_board_holds_its_owner_weakly(self):
        self.assertIn('var/datum/weakref/owner_ref', EVIDENCE)
        self.assertIn('var/tmp/datum/evidence_board/evidence_board = null', EVIDENCE)

    def test_never_shows_real_names(self):
        for secret in ('real_name', 'ckey', 'get_visible_name'):
            self.assertNotIn(secret, EVIDENCE)

    def test_orders(self):
        order = body(EVIDENCE, '/datum/evidence_board/mfd_order(')
        for name in ('forget', 'pin', 'record', 'read', 'copy', 'unpin', 'note', 'link', 'unlink', 'clear'):
            self.assertIn('"%s"' % name, order)

    def test_page_draws_and_sends_them(self):
        html = PAGE
        for page in PAGES:
            self.assertIn("'evidence/%s':" % page, html)
            self.assertIn("p_evidence_%s" % page, html)

    def test_records_keep_original_times(self):
        copy = body(RECORDS, '/mob/living/human/proc/copy_person_record(')
        self.assertIn('C.as_of = R.as_of', copy)
        self.assertIn('R.facts.Copy()', copy)
        merge = body(RECORDS, '/proc/person_record_merge_facts(')
        self.assertIn('source["[part]t"] > target["[part]t"]', merge)

    def test_lifted_prints_never_clip(self):
        self.assertIn('if (!card.subject_token)', body(RECORDS, '/obj/item/weapon/person_record/proc/clip_card('))

    def test_case_orders_require_case_page_capacitation_and_prompt_guard(self):
        order = body(EVIDENCE, '/datum/evidence_board/mfd_order(')
        self.assertIn('if (H.incapacitated() || H.restrained())', order)
        for name in ('unpin', 'note', 'link', 'unlink', 'clear'):
            branch = order.split('if ("%s")' % name, 1)[1][:120]
            self.assertIn('if (page != "CASE")', branch, name)
        self.assertIn('if (prompting)', order)
        self.assertIn('QDELETED(H) || H.stat != CONSCIOUS', order)
        link = body(EVIDENCE, '/mob/living/human/proc/case_link(')
        self.assertIn('QDELETED(src) || stat != CONSCIOUS', link)

    def test_records_hoists_get_contents(self):
        recs = body(EVIDENCE, '/mob/living/human/proc/evidence_records(')
        self.assertIn('get_contents()', recs)
        self.assertLess(recs.index('get_contents()'), recs.index('for (var/obj/item/weapon/person_record/R in near)'))

    def test_human_destroy_cleans_up_evidence_board(self):
        human = (ROOT / 'code/game/mob/living/carbon/human/human.dm').read_text(encoding='utf-8')
        self.assertIn('QDEL_NULL(evidence_board)', body(human, '/mob/living/human/Destroy('))


if __name__ == '__main__':
    unittest.main()
