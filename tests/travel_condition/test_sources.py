"""Source contracts: the body condition travels between regions. Never launches BYOND."""
from pathlib import Path
import json
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
TRAVEL = (ROOT / 'code/modules/persistence/region_travel.dm').read_text(encoding='utf-8')
CONDITION = (ROOT / 'code/modules/persistence/region_travel_condition.dm').read_text(encoding='utf-8')


class TravelConditionSources(unittest.TestCase):
    def test_built(self):
        self.assertIn('#include "code\\modules\\persistence\\region_travel_condition.dm"', (ROOT / 'civ13.dme').read_text())

    def test_all_documented_diseases_can_travel(self):
        matrix = json.loads((ROOT / 'code/modules/medicine/treatment_matrix.json').read_text())
        expected = {row['disease'] for row in matrix['ailments'] if 'disease' in row}
        illness_table = CONDITION.split('/proc/region_travel_illnesses()', 1)[1].split('/proc/', 1)[0]
        self.assertEqual(expected, set(re.findall(r'"([a-z]+)"', illness_table)))

    def test_sent_cleaned_and_restored(self):
        self.assertIn('var/list/condition = region_travel_condition()\n\tif(condition)\n\t\tP["condition"] = condition', TRAVEL)
        self.assertIn('if(!islist(P["condition"])) return null\n\t\tP["condition"] = region_travel_condition_clean(P["condition"])', TRAVEL)
        self.assertIn('H.region_travel_restore_condition(P["condition"])', TRAVEL)

    def test_every_lasting_field_is_carried(self):
        for var in ('disease_type', 'disease_progression', 'disease_treatment', 'disease_course', 'disease_resist_checked',
                    'disease_immunity', 'disease_resistance', 'poison_exposure', 'addictions', 'drug_tolerance',
                    'mercury_burden', 'mercury_stage', 'mercury_cause', 'mercury_told', 'hygiene',
                    'pending_deeds', 'carved_deeds', 'studied_paper_sections', 'circumcised',
                    'calories', 'malnourishment', 'diet_reserves'):
            send = CONDITION[CONDITION.index('/mob/living/human/proc/region_travel_condition()'):]
            self.assertIn(var, send.split('/mob/living/human/proc/region_travel_restore_condition', 1)[0], var)
            self.assertIn(var, send.split('/mob/living/human/proc/region_travel_restore_condition', 1)[1], var)

    def test_file_local_defines_undefined(self):
        for name in ('REGION_TRAVEL_STUDIED_MAX', 'REGION_TRAVEL_DEEDS_MAX', 'REGION_TRAVEL_POISONS_MAX'):
            self.assertIn('#undef ' + name, CONDITION)


if __name__ == '__main__':
    unittest.main()
