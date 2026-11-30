"""Source contracts for trail markers. Never launches BYOND.

Lands are reached over the map edges (docs/ocean-regions.md), so nobody builds,
places, requests or approves a trail any more. The type stays because launch
pads are trail markers and saves keep their path; old markers in a save become
signposts (region_posts_retire.dm).
"""
import os
import re
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))


def read(path):
    with open(os.path.join(ROOT, path), encoding='utf-8-sig') as f:
        return f.read().replace('\r\n', '\n')


def proc(source, name):
    start = source.index('\n' + name + '(') + 1
    end = re.search(r'\n(?=[^\s#])', source[start + 1:])
    return source[start:start + 1 + end.start()] if end else source[start:]


TRAILS = read('code/modules/persistence/region_trails.dm')
MARKER = '/obj/structure/region_gate/trail_marker'


class TrailMarkerTests(unittest.TestCase):
    def test_included_after_the_gate(self):
        dme = read('civ13.dme')
        self.assertLess(dme.index('region_travel.dm"'), dme.index('region_trails.dm"'))

    def test_approval_is_saved(self):
        saved = re.search(r'map_storage_saved_vars = "([^"]+)"', TRAILS).group(1).split(';')
        for var in ('destination', 'approved', 'requested_destination', 'requester_ckey', 'approved_by'):
            self.assertIn(var, saved)

    def test_unapproved_markers_never_catch_arrivals(self):
        self.assertIn(MARKER + '/accepts_arrivals()\n\treturn approved', TRAILS)
        travel = read('code/modules/persistence/region_travel.dm')
        body = proc(travel, '/proc/region_travel_arrival_turf')
        self.assertLess(body.index('gate.type == /obj/structure/region_gate'), body.index('gate.accepts_arrivals()'))

    def test_players_cannot_dismantle_a_gate_holding_a_traveller(self):
        self.assertNotIn('not_disassemblable = FALSE', TRAILS)
        travel = read('code/modules/persistence/region_travel.dm')
        body = proc(travel, '/obj/structure/region_gate/Destroy')
        self.assertLess(body.index('M.forceMove(T)'), body.index('return ..()'))

    def test_admin_ghosts_follow_a_trail_without_a_character(self):
        travel = read('code/modules/persistence/region_travel.dm')
        ghost = proc(travel, '/obj/structure/region_gate/attack_ghost')
        self.assertLess(ghost.index('check_rights(R_ADMIN, FALSE, user)'), ghost.index('shard_group.send_player(user.client, id)'))
        self.assertIn('return destination || requested_destination', proc(TRAILS, MARKER + '/ghost_passage_destination'))

    def test_travellers_arrive_at_the_trail_leading_back(self):
        travel = read('code/modules/persistence/region_travel.dm')
        payload = proc(travel, '/mob/living/human/proc/region_travel_payload')
        self.assertIn('\tP["from"] = shard_group.region\n', payload)
        back = proc(travel, '/proc/region_travel_return_trail_turf')
        self.assertIn('from == shard_group.region) return null', back)
        self.assertIn('gate.destination == from && gate.accepts_arrivals()', back)
        arrive = proc(travel, '/proc/region_travel_arrive')
        self.assertLess(arrive.index('party_train_arrival_turf(P)'), arrive.index('(incoming ? region_travel_return_trail_turf(P) : null)'))


    def test_nobody_builds_or_places_a_trail(self):
        recipes = read('config/crafting/material_recipes_global.txt')
        self.assertNotRegex(recipes, r'(?m)^RECIPE: [^,]*,[^,]*,' + re.escape(MARKER) + ',')
        # Launch pads are still built: they are trail markers by type.
        self.assertRegex(recipes, r'(?m)^RECIPE: /material/steel/,launch pad,' + re.escape(MARKER) + '/launch_pad,')
        self.assertNotIn('place_region_trail', read('code/modules/admin/admin_verbs.dm'))
        self.assertNotIn('region_trail_pending_html', read('code/modules/persistence/shard_group.dm'))
        for gone in ('/proc/request(', '/Topic(', 'admin_approve', 'admin_reject', 'admin_passage',
                     'region_trail_next_request', 'region_trail_build_refusal', '/datum/craft_guard/region_trail'):
            self.assertNotIn(gone, TRAILS)

    def test_an_old_marker_stays_closed_unless_it_was_approved(self):
        body = proc(TRAILS, MARKER + '/closed_reason')
        self.assertLess(body.index('if(!approved)'), body.index('return ..()'))
        self.assertIn('off the edge of the land', proc(TRAILS, MARKER + '/proc/pending_reason'))
        # Only a launch pad is set by players; a plain marker is never opened.
        self.assertIn('return FALSE', proc(TRAILS, MARKER + '/proc/approve'))
        self.assertIn('return list()', proc(TRAILS, MARKER + '/proc/peer_choices'))


if __name__ == '__main__':
    unittest.main()
