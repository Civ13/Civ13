"""Source checks: mine heads and the trips down into a small mine and back up
(docs/multi-depth-mining.md, phase 3). The coordinator's side is tested in
tests/transfer_storage/test_mine_service.py, the host's in
tests/gaia_host/test_mine_slots.py."""
import pathlib
import re
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
HEADS = 'code/modules/persistence/mine_heads.dm'
WORLD = 'code/modules/persistence/mine_world.dm'
TRAVEL = 'code/modules/persistence/region_travel.dm'


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


def proc(text, header):
    start = text.index(header)
    nxt = re.search(r'^/', text[start + len(header):], re.M)
    return text[start:start + len(header) + (nxt.start() if nxt else len(text))]


class MineHeads(unittest.TestCase):
    def setUp(self):
        self.heads = read(HEADS)
        self.world = read(WORLD)
        self.travel = read(TRAVEL)

    def test_included_with_the_mine_world(self):
        dme = read('civ13.dme')
        self.assertIn('#include "code\\modules\\persistence\\mine_heads.dm"\n#include "code\\modules\\persistence\\mine_world.dm"', dme)

    def test_nothing_runs_until_the_host_turns_mines_on(self):
        self.assertIn('shard_group.mines', proc(self.heads, '/proc/mines_enabled()'))
        self.assertIn('if(!mines_enabled())\n\t\treturn FALSE', proc(self.heads, '/proc/mine_head_dig_offer('))
        self.assertIn('if(!mines_enabled())', proc(self.heads, '/obj/structure/region_gate/mine_head/closed_reason()'))
        group = read('code/modules/persistence/shard_group.dm')
        self.assertIn('var/mines = FALSE', group)
        self.assertIn('mines = settings["mines"] == TRUE', group)
        host = read('scripts/shard-group/shard_group.py')
        self.assertIn("group.setdefault('mines', False)", host)
        self.assertIn("'mines': group['mines']", host)

    def test_a_head_is_offered_before_a_tunnel_where_its_flavor_allows(self):
        tunnel = proc(read('code/modules/multiz/dug_underground.dm'), '/proc/dug_underground_tunnel(')
        self.assertLess(tunnel.index('mine_head_dig_offer(user)'), tunnel.index('underground_depth_of(here.z)'))
        # A land has no underground levels (depth limit 0), yet its open ground
        # takes a pit head, so the offer comes before that early return.
        self.assertNotIn('!underground_depth_limit())\n\t\treturn FALSE', tunnel)
        self.assertLess(tunnel.index('mine_head_dig_offer(user)'), tunnel.index('if (!limit)\n\t\treturn FALSE'))
        tools = read('code/modules/1713/tools.dm')
        self.assertNotIn('the bedrock is right below.', tools)
        self.assertEqual(tools.count('dug_underground_no_level_below_text()'), 2)
        # On a persistent land the shovel digs down by cellar steps, with a
        # Mine Head option in place of the tunnel.
        dug = read('code/modules/multiz/dug_underground.dm')
        self.assertIn('map.persistence && !underground_depth_limit() && !multiz_level_below(T.z)', proc(dug, '/proc/dug_underground_steps_instead('))
        self.assertIn('steps_instead ? "Cellar Steps" : null', tools)
        self.assertIn('mine_head_dig_offer(user, null)', tools)
        self.assertIn('if(instead)\n\t\tchoice = WWinput(', proc(self.heads, '/proc/mine_head_dig_offer('))
        flavor = proc(self.heads, '/proc/mine_head_flavor_at(')
        self.assertIn('return "drift"', flavor)
        self.assertIn('T.z == underground_surface_z() ? "pit" : null', flavor)
        self.assertIn('depth == underground_depth_limit() && depth + 4 <= 8 ? "deep" : null', flavor)
        # Lands across the sea hold no mine heads: the coordinator refuses them as origins.
        self.assertIn('shard_group.kind == "EXPEDITION"', flavor)

    def test_digging_takes_time_timber_and_room(self):
        dig = proc(self.heads, '/proc/mine_head_dig_offer(')
        self.assertIn('do_after(user, dug_underground_dig_time(user, MINE_HEAD_DIG_TIME), here)', dig)
        # Checked again after the wait, then the timber is used.
        self.assertLess(dig.index('do_after('), dig.rindex('mine_head_site_problem(here, flavor, storey)'))
        self.assertLess(dig.rindex('mine_head_site_problem(here, flavor, storey)'), dig.index('W.use(MINE_HEAD_TIMBER)'))
        # Timber is planks: /obj/item/stack/material/wood is logs.
        timber = proc(self.heads, '/proc/mine_head_timber(')
        self.assertIn('obj/item/stack/material/woodplank/W in list(user.l_hand, user.r_hand)', timber)
        site = proc(self.heads, '/proc/mine_head_site_problem(')
        self.assertIn('flavor == "pit" ? MINE_HEAD_SPACING_PIT : MINE_HEAD_SPACING', site)
        self.assertIn('#define MINE_HEAD_SPACING_PIT 15', self.heads)
        self.assertIn('#define MINE_HEAD_SPACING 30', self.heads)

    def test_the_first_descent_digs_the_mine_and_later_ones_open_it(self):
        ask = proc(self.heads, '/obj/structure/region_gate/mine_head/proc/open_mine(')
        self.assertIn('body = dig_request(user, T)', ask)
        self.assertIn('"op" = "open"', ask)
        dig = proc(self.heads, '/obj/structure/region_gate/mine_head/proc/dig_request(')
        self.assertIn('"op" = "dig"', dig)
        self.assertIn('.["origin_map"] = map.ID', dig)
        self.assertIn('.["parent"] = info ? info["mine"] : null', dig)
        self.assertIn('"top_depth" = flavor == "deep" ? depth + 1 : max(depth, 1)', dig)
        hand = proc(self.heads, '/obj/structure/region_gate/mine_head/attack_hand(')
        self.assertLess(hand.index('needs_opening()'), hand.index('travel(user)'))
        reason = proc(self.heads, '/obj/structure/region_gate/mine_head/closed_reason()')
        # Down only while the coordinator says its world is up; a full store says so.
        self.assertLess(reason.index('islist(store)'), reason.index('trip["state"] != "READY"'))
        self.assertIn('destination = trip["region"]\n\treturn ..()', reason)

    def test_outcomes_are_waited_for_and_dropped_once_told(self):
        ask = proc(self.heads, '/proc/mine_heads_ask(')
        self.assertIn('transfer_bridge.request("/mine/request", body)', ask)
        self.assertIn('transfer_bridge.request("/mine/seen", list("ids" = list(id)))', ask)
        self.assertIn('transfer_bridge.request("/mines", list())', proc(self.heads, '/proc/mine_heads_read()'))

    def test_mine_trips_reach_expedition_slots_and_carry_the_mine(self):
        closed = proc(self.travel, '/obj/structure/region_gate/proc/closed_reason()')
        self.assertIn('peer["kind"] == "EXPEDITION" && !expedition_trip()', closed)
        self.assertIn('return ship_crossing()', proc(self.travel, '/obj/structure/region_gate/proc/expedition_trip()'))
        for path in ('/obj/structure/region_gate/mine_head/expedition_trip()', ):
            self.assertIn('return TRUE', proc(self.heads, path))
        self.assertIn('return TRUE', proc(self.world, '/obj/structure/region_gate/mine_way_up/expedition_trip()'))
        self.assertIn('else if(key == "mine")\n\t\t\tP[key] = extra[key]', self.travel)
        self.assertIn('list("mine" = list(mine_id, "down"))', self.heads)

    def test_the_way_up_is_the_way_out(self):
        self.assertIn('/obj/structure/region_gate/mine_way_up,/turf/floor/dirt', read('tools/procedural_maps/mine.py'))
        self.assertIn('return FALSE', proc(self.world, '/obj/structure/region_gate/mine_way_up/travel_needs_health()'))
        self.assertIn('H.health < H.maxHealth && travel_needs_health()', self.travel)
        self.assertIn('return', proc(self.world, '/obj/structure/region_gate/mine_way_up/ex_act('))
        up = proc(self.world, '/obj/structure/region_gate/mine_way_up/closed_reason()')
        self.assertIn('destination = info["origin"]', up)
        self.assertIn('trip["state"] == "READY"', up)

    def test_coming_up_arrives_at_the_head_or_near_it(self):
        arrive = proc(self.travel, '/proc/region_travel_arrive(')
        self.assertIn('var/turf/at = mine_trip_arrival_turf(P, incoming) ||', arrive)
        self.assertIn('return spot ? spot[1] : null', proc(self.heads, '/proc/mine_trip_arrival_turf('))
        turf = proc(self.heads, '/proc/mine_trip_arrival(')
        self.assertIn('M[2] != "up"', turf)
        self.assertIn('return mine_head_arrival_spot(head.loc, head.storey_fitting)', turf)
        self.assertIn('ids += M[3]', turf)
        self.assertIn('list(region_admin_send_near(T), 0)', proc(self.heads, '/proc/mine_head_arrival_spot('))
        # Arrivals in general never come out at a mine head.
        self.assertIn('return FALSE', proc(self.heads, '/obj/structure/region_gate/mine_head/accepts_arrivals()'))

    def test_a_deep_shaft_is_sunk_from_the_deepest_rock(self):
        # Storey -25 and deeper (rock depth band 4), as a fitting of that storey;
        # the round trip is probed in tests/storey_mine_shaft.
        flavor = proc(self.heads, '/proc/mine_head_flavor_at(')
        self.assertIn('return !depth && rock_storey_depth(storey) == 4 ? "deep" : null', flavor)
        site = proc(self.heads, '/proc/mine_head_site_problem(')
        self.assertIn('istype(loft_at(T, storey), /obj/structure/loft/cellar/rock)', site)
        self.assertIn('head.storey_fitting_put(storey)', proc(self.heads, '/proc/mine_head_sink('))
        self.assertIn('mine_head_dig_offer(user, "Cut steps")', read('code/modules/multiz/storey_rock.dm'))
        self.assertIn('mine_trip_arrived(H, P, incoming)', proc(self.travel, '/proc/region_travel_arrive('))
        self.assertIn('keep_on_storey(user)', proc(self.heads, '/obj/structure/region_gate/mine_head/attack_hand('))

    def test_a_death_in_a_mine_sends_the_home_back_to_its_land(self):
        home = proc(read('code/modules/persistence/region_home.dm'), '/proc/region_home_death(')
        self.assertIn('region_raid_death_origin(H) || mine_world_death_origin()', home)
        self.assertIn('return info ? info["origin"] : null', proc(self.world, '/proc/mine_world_death_origin()'))

    def test_heads_keep_their_mine_through_a_save(self):
        self.assertIn('map_storage_saved_vars = "icon_state;dir;name;pixel_x;pixel_y;destination;flavor;mine_id;store_json"', self.heads)
        self.assertIn('/obj/structure/region_gate/mine_head/ex_act(severity)\n\treturn', self.heads)


    def test_the_entrance_store_comes_first_and_only_gives_things_out(self):
        touch = proc(self.heads, '/obj/structure/region_gate/mine_head/attack_hand(')
        self.assertLess(touch.index('store_menu(user)'), touch.index('open_mine(user)'))
        self.assertIn('flavor != "drift"', touch)
        # Nothing is ever put into it from the world: only the coordinator fills it.
        self.assertNotRegex(self.heads, r'region_travel_worn_entry\(')
        refresh = proc(self.heads, '/obj/structure/region_gate/mine_head/proc/refresh_store()')
        self.assertIn('transfer_bridge.request("/mine/store"', refresh)
        self.assertIn('mine["generation"] == store["generation"]', refresh)
        # Leftovers of an earlier generation stay.
        self.assertIn('mine["items"] : list()', refresh)
        self.assertIn('store_belongs(id, mines)', refresh)

    def test_a_take_is_checked_again_after_the_menu(self):
        take = proc(self.heads, '/obj/structure/region_gate/mine_head/proc/take_one(')
        self.assertLess(take.index('WWinput('), take.rindex('held = held_stores()'))
        self.assertLess(take.index('json_encode(items[pick[2]]) != json_encode(pick[3])'), take.index('items.Cut('))
        self.assertLess(take.index('items.Cut('), take.index('mine_store_make('))
        self.assertIn('empty_stores(user)', take)
        everything = proc(self.heads, '/obj/structure/region_gate/mine_head/proc/take_everything(')
        self.assertLess(everything.index('keep_stores(list())'), everything.index('mine_store_make('))
        self.assertIn('empty_stores(user)', everything)

    def test_an_empty_store_is_forgotten_only_once_the_coordinator_answers(self):
        empty = proc(self.heads, '/obj/structure/region_gate/mine_head/proc/empty_stores(')
        self.assertIn('"op" = "emptied"', empty)
        self.assertLess(empty.index('if(!islist(outcome))'), empty.index('held -= id'))
        self.assertIn('mine_heads_read()', empty)
        made = proc(self.heads, '/proc/mine_store_make(')
        self.assertIn('region_travel_worn_valid(item["kind"], item["amount"])', made)


    def test_a_fallen_mine_never_opens_again_and_its_head_goes_once_emptied(self):
        head = '/obj/structure/region_gate/mine_head/'
        fallen = proc(self.heads, head + 'proc/fallen_in()')
        self.assertNotIn('flavor', fallen)  # pits, deep shafts and drifts alike
        # A mine that never formed has no trip either: only one seen up has fallen in.
        self.assertIn('islist(entry["store"]) || (!islist(entry["trip"]) && !!destination)', fallen)
        self.assertIn('|| fallen_in())\n\t\treturn FALSE', proc(self.heads, head + 'proc/needs_opening()'))
        spent = proc(self.heads, head + 'proc/fall_in_if_spent()')
        self.assertLess(spent.index('mine_heads_read()'), spent.index('qdel(src)'))
        self.assertLess(spent.index('store_count()'), spent.index('qdel(src)'))
        # A drift's store is at the surface head, so it does not hold the mouth.
        self.assertIn('flavor == "drift" ? list() : mine_heads_mines()', spent)
        self.assertLess(spent.index('store_belongs(id, mines)'), spent.index('qdel(src)'))
        self.assertIn('fall_in_if_spent()', proc(self.heads, head + 'proc/empty_stores('))
        touch = proc(self.heads, head + 'attack_hand(')
        # An emptied store nobody answered for is told again on the next touch.
        self.assertLess(touch.index('empty_stores(user)'), touch.index('fall_in_if_spent()'))
        self.assertLess(touch.index('fall_in_if_spent()'), touch.index('open_mine(user)'))

    def test_nobody_is_left_in_a_mine_that_falls_in(self):
        character = proc(self.world, '/proc/mine_world_character(')
        # An arrival never taken counts as somebody inside, so it is never spilled or lost;
        # a guest's body cannot travel, so it holds nothing open and its gear is spilled.
        self.assertIn('if(H.persistence_owner_ckey)\n\t\treturn TRUE', character)
        self.assertIn('!IsGuestKey(key)', character)
        self.assertIn('(!ishuman(L) || mine_world_character(L))', proc(self.world, '/proc/mine_world_spill_add('))
        # The host also waits for no clients: a guest is shown out before the spill,
        # and a connection after the spill cancels it, so later changes are gathered again.
        check = proc(self.world, '/proc/mine_world_check()')
        self.assertLess(check.index('if(clients.len)'), check.index('mine_world_spill()'))
        self.assertIn('if(clients.len)\n\t\treturn', check)
        # Admission voids a gathered spill before the client can change anything,
        # and a spill gathered while somebody came in is dropped.
        login = read('code/modules/client/client_procs.dm')
        self.assertLess(login.index('mine_world_admit_client(src)'), login.index('clients += src'))
        admit = proc(self.world, '/proc/mine_world_admit_client(')
        self.assertLess(admit.index('mine_world_admissions++'), admit.index('fdel(MINE_SPILL_FILE)'))
        self.assertIn('if(mine_world_spilled)\n\t\tmine_world_spilled = FALSE\n\t\tfdel(MINE_SPILL_FILE)', admit)
        spill = proc(self.world, '/proc/mine_world_spill()')
        self.assertLess(spill.index('var/admissions = mine_world_admissions'), spill.index('CHECK_TICK'))
        self.assertLess(spill.index('admissions != mine_world_admissions || clients.len'), spill.index('text2file('))
        self.assertIn('mine_world_refuses_guests()) && IsGuestKey(key)', read('code/modules/client/client_procs.dm'))
        self.assertIn("not world.get('clients')", read('scripts/shard-group/expedition_slots.py'))
        self.assertIn('mine_world_character(H)', proc(self.world, '/proc/mine_world_occupied()'))
        sleepers = proc(self.world, '/proc/mine_world_carry_sleepers()')
        self.assertIn('MINE_SLEEPER_WAIT', sleepers)
        self.assertIn('if(mine_world_closing)\n\t\t\tcarry += H', sleepers)
        self.assertIn('#define MINE_SLEEPER_WAIT (30 MINUTES)', self.world)
        check = proc(self.world, '/proc/mine_world_check()')
        self.assertLess(check.index('mine_world_carry_sleepers()'), check.index('mine_world_occupied()'))

    def test_carrying_up_keeps_everything(self):
        carry = proc(self.world, '/proc/mine_world_carry_up(')
        # A refused carry moves and drops nothing: what cannot travel stays on
        # the tile, for the entrance store, only once the trip is recorded.
        self.assertNotIn('region_admin_send_leave_behind', carry)
        self.assertNotIn('stop_pulling', carry)
        self.assertIn('/obj/structure/region_gate/mine_way_up/carried/gate = new(get_turf(H))', carry)
        self.assertIn('return TRUE', proc(self.world, '/obj/structure/region_gate/mine_way_up/carried/departure_in_place()'))
        self.assertIn('region_admin_send_left_behind(H)', proc(self.world, '/obj/structure/region_gate/mine_way_up/carried/departure_leave_behind('))
        settle = proc(self.world, '/obj/structure/region_gate/mine_way_up/carried/departure_before_finish(')
        self.assertIn('H.drop_from_inventory(A, origin)', settle)
        self.assertIn('S.remove_from_storage(A, origin)', settle)
        self.assertIn('H.region_arrival_pending = pending', carry)
        # Ownership is only borrowed for the trip: a refusal (a busy escrow too) puts it back.
        self.assertNotIn('record_persistence_owner', carry)
        self.assertLess(carry.index('gate.depart(H)'), carry.index('H.persistence_owner_ckey = recorded'))
        self.assertIn('if(. != "departed" && !QDELETED(H))\n\t\tH.persistence_owner_ckey = recorded', carry)
        carried = proc(self.world, '/obj/structure/region_gate/mine_way_up/carried\n')
        self.assertIn('should_save = FALSE', carried)
        self.assertIn('invisibility = 101', carried)

    def test_a_mine_open_too_long_warns_then_falls_in(self):
        self.assertIn('#define MINE_OPEN_LIMIT (6 HOURS)', self.world)
        timing = proc(self.world, '/proc/mine_world_timing()')
        self.assertIn('list(15, 5, 1)', timing)
        self.assertIn('mine_world_closing = TRUE', timing)
        # The opening time survives a reload, per generation.
        opened = proc(self.world, '/proc/mine_world_opened()')
        self.assertIn('opened["generation"] == info["generation"]', opened)
        self.assertIn('MINE_OPENED_FILE', opened)

    def test_the_last_one_up_may_let_it_fall_in(self):
        last = proc(self.world, '/obj/structure/region_gate/mine_way_up/travel_confirmed(')
        self.assertIn('mine_world_others_inside(H) == 0', last)
        # Only once they are up.
        self.assertLess(last.index('. = ..()'), last.index('mine_world_called_at = world.time'))
        self.assertIn('QDELETED(H) || !H.loc', last)
        check = proc(self.world, '/proc/mine_world_check()')
        self.assertIn('!mine_world_closing && !called && world.time - mine_world_empty_since < MINE_EMPTY_WAIT', check)


if __name__ == '__main__':
    unittest.main()
