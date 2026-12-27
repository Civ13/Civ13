"""The building plan display: offline seam checks.

The native probe (probe.dm, run.py) checks the behaviour in a real build:
which storeys are listed, what the footprint leaves blank, the support grades,
the rows sent only when they change, and the orders. These checks keep the
hooks that mark a plan out of date, and the page layouts, in place.
"""
import sys
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


PLAN = read('code/modules/multiz/storey_plan_mfd.dm')
LOFT = read('code/modules/multiz/loft_storeys.dm')
SUPPORT = read('code/modules/multiz/storey_support.dm')
FITTINGS = read('code/modules/multiz/storey_fittings.dm')
from tests.train_platforms.mfd_bundle import mfd_assembled_html

PAGE = mfd_assembled_html()


class StoreyPlanSources(unittest.TestCase):
    def test_included_after_fittings(self):
        dme = read('civ13.dme')
        self.assertLess(dme.index('multiz\\storey_fittings.dm'), dme.index('multiz\\storey_plan_mfd.dm'))
        self.assertLess(dme.index('multiz\\storey_plan_mfd.dm'), dme.index('multiz\\storey_support.dm'))

    def test_changes_mark_plans_stale(self):
        self.assertEqual(LOFT.count('storey_plan_changed()'), 2)
        self.assertIn('/obj/structure/loft/proc/storey_set_sagging(on)\n\tstorey_plan_changed()', SUPPORT)
        self.assertIn('\tstorey_plan_changed()\n\tfor (var/obj/structure/loft/P in range(radius, T))', SUPPORT)
        self.assertIn('\tstorey_fitting = storey\n\tstorey_plan_changed()', FITTINGS)

    def test_no_per_tick_work(self):
        # The frame's timed reading reuses the snapshot; nothing here starts a timer or a loop of its own.
        self.assertNotIn('addtimer', PLAN)
        self.assertNotIn('spawn', PLAN)
        self.assertNotIn('START_PROCESSING', PLAN)
        self.assertIn('if (snapshot && world.time < taken_at + STOREY_PLAN_MIN_GAP)', PLAN)

    def test_lazy_shared_memo(self):
        self.assertIn('var/static/list/memo', PLAN)
        self.assertNotIn('var/global/list', PLAN)

    def test_secrets_kept(self):
        # Below the floor is listed only to someone there or where a way down is in sight.
        self.assertIn('if (low < 0 && low != mine && !ways_down["[low]"])', PLAN)
        # The footprint is the trace rule: what the viewer can walk to.
        self.assertIn('return house_trace_seen(start, x1, y1, x2, y2)', PLAN)

    def test_pages_drawn(self):
        self.assertIn("'building/PLAN'", PAGE)
        self.assertIn("'building/SUPPORT'", PAGE)
        for name in ('SERVICES', 'WATER', 'EXITS', 'SHEET'):
            self.assertIn("'building/%s':building" % name, PAGE)
            self.assertIn("id='p_building_%s'" % name, PAGE)
        # The storey strip's fault dot follows the page shown.
        self.assertIn('d.faults_by&&own(d.faults_by,pg)', PAGE)
        self.assertIn('No way off this storey in the part you can see.', PAGE)
        # SHEET draws the held plan's rows and asks for a sheet when none is held.
        self.assertIn('return list("PLAN", "SUPPORT", "SERVICES", "WATER", "EXITS", "SHEET")', PLAN)
        for row in ('E.pp', 'E.ps', 'd.sheet', 'E.plan_name'):
            self.assertIn(row, PAGE)
        self.assertIn('Hold a pegged-out or traced house plan to check it against the building', PAGE)

    def test_trace_and_designer_keys(self):
        # Every building page carries the two keys, and the survey answers both orders.
        for order in ('trace', 'designer'):
            self.assertIn("id='bp_%s' onclick=\"bGo('%s')\"" % (order, order), PAGE)
            self.assertIn('if ("%s")' % order, PLAN)
        self.assertIn("k==84?'trace':k==68?'designer':''", PAGE)
        # TRACE is dim while a storey other than the viewer's shows.
        self.assertIn("cls('bp_trace',!E||n!=here)", PAGE)

    def test_fish_keys(self):
        # SERVICES offers fishing on a wall of the storey stood on; the survey answers both orders.
        self.assertIn('if ("fish_cable", "fish_pipe")', PLAN)
        self.assertIn('return order == "fish_cable" ? storey_fish_cable(owner, W) : storey_fish_pipe(owner, W)', PLAN)
        self.assertIn("function bFishable(pg,p){return pg=='SERVICES'&&bKind(p)=='wall'&&p!='X'&&BLD.shown==BLD.here&&!!BLD.sel;}", PAGE)
        self.assertIn('onclick="bFish(\\\'fish_cable\\\')"', PAGE)
        self.assertIn("bFish(k==67?'fish_cable':'fish_pipe')", PAGE)
        # Pipes have their own key on the services rows.
        self.assertIn('return "p"', PLAN)
        self.assertIn("order='cpsudb!UDB?'", PAGE)

    def test_survey_lifecycle_and_weak_owner(self):
        self.assertIn('if (!free_slot)', PLAN)
        self.assertLess(PLAN.index('if (!free_slot)'), PLAN.index('new /obj/storey_plan_survey(null, H)'))
        self.assertIn('SET_WEAK(owner, H)', PLAN)
        self.assertIn('SET_WEAK(owner, null)', PLAN)
        self.assertIn('/obj/storey_plan_survey/mfd_closed(', PLAN)
        self.assertIn('if (!mfd_source_still_open(src, view))\n\t\tqdel(src)', PLAN)

    def test_static_layers_repeat_resend_and_sync_recovery(self):
        self.assertIn('world.time - view.last_reading_sent >= mfd_frame().repeat', PLAN)
        self.assertIn('view.set_setting("steady_reset", TRUE)', PLAN)
        self.assertIn('if ("sync")', PLAN)
        self.assertIn("go('sync',String(rv))", PAGE)


if __name__ == '__main__':
    unittest.main()
