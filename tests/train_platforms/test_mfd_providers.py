"""Source contracts for Phase 3a pure /datum MFD sources and composable providers. Never launches BYOND."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
PROVIDERS = (ROOT / 'code/modules/mfd/mfd_providers.dm').read_text(encoding='utf-8')
CONTEXT = (ROOT / 'code/modules/mfd/context_mfd.dm').read_text(encoding='utf-8')
HULL = (ROOT / 'code/modules/naval/hull_mfd.dm').read_text(encoding='utf-8')
WHEEL = (ROOT / 'code/modules/naval/wheel_mfd.dm').read_text(encoding='utf-8')

SURVEY_TYPES = (
    'context_work_survey',
    'context_room_survey',
    'context_travel_survey',
    'evidence_board',
    'home_survey',
    'storey_plan_survey',
)


class MfdDatumSourcesAndProviders(unittest.TestCase):
    def test_providers_file_is_compiled_and_has_no_eager_globals(self):
        dme = (ROOT / 'civ13.dme').read_text(encoding='utf-8')
        self.assertIn('#include "code\\modules\\mfd\\mfd_providers.dm"', dme)
        self.assertLess(dme.index('code\\modules\\mfd\\mfd.dm'), dme.index('code\\modules\\mfd\\mfd_providers.dm'))
        self.assertNotRegex(PROVIDERS, r'(?m)^var/global/')
        self.assertNotIn('spawn(', PROVIDERS)

    def test_all_six_survey_proxies_are_pure_datums(self):
        files = (
            'code/modules/mfd/context_work.dm',
            'code/modules/mfd/context_room.dm',
            'code/modules/mfd/context_travel.dm',
            'code/modules/mfd/evidence_mfd.dm',
            'code/modules/mfd/home_mfd.dm',
            'code/modules/multiz/storey_plan_mfd.dm',
            'code/modules/mfd/context_mfd.dm',
            'tests/recognition/probe.dm',
            'tests/room_descriptions/probe.dm',
            'tests/storey_plan/probe.dm',
            'tests/streamed_ground/probe.dm',
        )
        obj_pat = re.compile(r'/obj/(?:' + '|'.join(SURVEY_TYPES) + r')\b')
        for rel in files:
            text = (ROOT / rel).read_text(encoding='utf-8')
            self.assertIsNone(obj_pat.search(text), rel)
        for name in SURVEY_TYPES:
            self.assertIn('/datum/%s' % name, '\n'.join((ROOT / f).read_text(encoding='utf-8') for f in files[:6]))

    def test_context_display_uses_datum_sources_and_mfd_v2_timer_loop(self):
        self.assertIn('var/tmp/datum/pinned = null', CONTEXT)
        self.assertIn('var/datum/A = pick_source()', CONTEXT)
        tick = CONTEXT[CONTEXT.index('/datum/mfd/context/tick()'):CONTEXT.index('/datum/mfd/context/handle(')]
        self.assertIn('if (QDELETED(src))', tick)
        self.assertNotIn('addtimer(', tick)

    def test_composable_providers_exist_and_share_chart_channel_order(self):
        for name in (
            'helm_chart',
            'vehicle_pages',
            'airship_gas',
            'dive_board',
            'sonar_station',
            'reactor_desk',
            'train_cab',
            'building_plan',
            'virtual_blueprint',
        ):
            self.assertIn('/datum/mfd_page_provider/%s' % name, PROVIDERS)
        self.assertIn('/datum/mfd_blueprint_preview', PROVIDERS)
        self.assertIn('sea_mfd_provider_channel_order(', HULL)
        self.assertIn('sea_mfd_provider_channel_order(', WHEEL)


if __name__ == '__main__':
    unittest.main()
