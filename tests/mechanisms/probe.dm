// Full-source probe: mechanisms (mechanisms.dm).
// Rope on a trigger ties a cord to a door, castle trapdoor, bell or rock drop
// within seven tiles (at most four), or cuts one; a lever opens what it is
// tied to when thrown and shuts it when thrown back; a pull cord toggles; a
// pressure plate pulls for strangers and large animals but not the setter's
// people; a tripwire alarm pulls its cords; a rock drop hurts whoever stands
// under it once and is hung up again by hand; a locked door holds.
/world
	hub = ""
	visibility = 0
	maxx = 16
	maxy = 16
	maxz = 2
	fps = 20
	turf = /turf/floor/plating/mechanisms_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/mechanisms_probe/New()
	map = src

/turf/floor/plating/mechanisms_probe

var/mechanisms_probe_checks = 0
var/mechanisms_runtime = null

/world/Error(exception/e)
	if (!mechanisms_runtime)
		mechanisms_runtime = "runtime [e] ([e.file]:[e.line])"

/proc/mechanisms_assert(ok, label)
	mechanisms_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/proc/mechanisms_actor(tx, ty, name)
	var/mob/living/human/H = new(locate(tx, ty, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.real_name = name
	H.name = name
	H.hand = 0
	H.a_intent = I_HELP
	return H

/proc/mechanisms_hands(mob/living/human/H, obj/item/active)
	H.drop_l_hand()
	H.drop_r_hand()
	if (active)
		H.put_in_r_hand(active)

// An agent character answers the next prompt with answer.
/proc/mechanisms_answer(mob/living/human/H, answer)
	var/datum/agent_character/C = agent_characters[H]
	if (!C)
		C = new /datum/agent_character
		agent_characters[H] = C
	C.pending_choice = answer
	C.pending_choice_until = world.time + 600

/proc/mechanisms_door(tx, ty)
	var/turf/N = locate(tx, ty + 1, 1)
	var/turf/S = locate(tx, ty - 1, 1)
	N.density = TRUE
	S.density = TRUE
	var/obj/structure/simple_door/D = new /obj/structure/simple_door/key_door/anyone/wood(locate(tx, ty, 1))
	sleep(10)
	return D

// Paper checks run without touching the adjacent real lever and bell.
/proc/mechanisms_contraption_plan_probe(obj/structure/mechanism/lever/lever, obj/structure/bell/bell)
	var/datum/contraption_plan/D = contraption_plan_from_code("C13MECH/1/Winch_test/2,2,L;4,2,W;5,2,G;3,2,B/2,2,4,2;2,2,3,2")
	mechanisms_assert(D && D.cells.len == 4 && D.cords.len == 2, "contraption_parse")
	var/datum/contraption_plan/again = contraption_plan_from_code(D.to_code())
	mechanisms_assert(again && again.to_code() == D.to_code(), "contraption_round_trip")
	qdel(again)
	mechanisms_assert(!contraption_plan_from_code("C13MECH/1/x/1.5,1,L/"), "contraption_bad_coordinate")
	mechanisms_assert(!contraption_plan_from_code("C13MECH/1/x/1,1,L;2,1,G/1,1,2,1"), "contraption_wrong_target")
	mechanisms_assert(!contraption_plan_from_code("C13MECH/1/x/1,1,L;1,1,B/"), "contraption_duplicate_tile")
	mechanisms_assert(!contraption_plan_from_code("C13MECH/2/x/1,1,L/"), "contraption_wrong_version")
	mechanisms_assert(!contraption_plan_from_code("C13MECH/1/<x>/1,1,L/"), "contraption_invalid_label")
	var/before_ring = bell.next_ring
	var/before_links = lever.links
	var/before_throw = lever.thrown
	var/list/over = D.forecast("2,2")
	var/list/back = D.forecast("2,2", TRUE)
	mechanisms_assert(over.len == 2 && findtext(jointext(over, " "), "raises") && findtext(jointext(back, " "), "no ring"), "contraption_forecast")
	mechanisms_assert(bell.next_ring == before_ring && lever.links == before_links && lever.thrown == before_throw, "contraption_forecast_inert")
	D.place("9,2", "B")
	D.tie("2,2", "9,2")
	var/datum/design_report/report = D.check_design()
	mechanisms_assert(!report.blocked(), "contraption_seventh_tile")
	qdel(report)
	D.place("10,2", "B")
	D.tie("2,2", "10,2")
	report = D.check_design()
	mechanisms_assert(report.count(DESIGN_ERROR) == 1, "contraption_eighth_tile")
	qdel(report)
	D.place("2,3", "B")
	D.tie("2,2", "2,3")
	report = D.check_design()
	mechanisms_assert(report.count(DESIGN_ERROR) == 2, "contraption_fifth_cord")
	qdel(report)
	D.erase("2,2")
	mechanisms_assert(!D.cords.len, "contraption_erase_cords")
	qdel(D)

/proc/mechanisms_same_bell_tie()
	var/mob/living/human/first = mechanisms_actor(5, 12, "First rigger")
	var/mob/living/human/second = mechanisms_actor(5, 14, "Second rigger")
	var/obj/structure/mechanism/lever/L = new(locate(5, 13, 1))
	var/obj/structure/bell/B = new(locate(8, 13, 1))
	var/obj/item/stack/material/rope/R1 = new(null, 3)
	var/obj/item/stack/material/rope/R2 = new(null, 3)
	mechanisms_hands(first, R1)
	mechanisms_hands(second, R2)
	mechanisms_answer(first, "Tie a cord to [B.name] (3 east)")
	mechanisms_answer(second, "Tie a cord to [B.name] (3 east)")
	var/list/receipt = list()
	spawn(1)
		receipt["started_before_link"] = !length(L.links)
		mechanism_rope_on_trigger(L, R2, second)
		receipt["done"] = TRUE
	mechanism_rope_on_trigger(L, R1, first)
	var/deadline = world.time + 100
	while (!receipt["done"] && world.time < deadline)
		sleep(1)
	mechanisms_assert(receipt["started_before_link"] && receipt["done"], "two_riggers_selected_unlinked_bell")
	mechanisms_assert(L.links == "3,0" && R1.amount == 2, "first_rigger_ties_one_bell_cord")
	mechanisms_assert(R2.amount == 3, "second_rigger_keeps_rope_when_bell_is_already_linked")

/proc/mechanisms_probe_run()
	config = new
	config.webhook_can_fire = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.global_listen_count = list()
	GLOB.event_sources_count = list()
	GLOB.event_listen_count = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.stat_set_event = new
	GLOB.name_set_event = new
	movementMachine = new
	map = new /obj/map_metadata/mechanisms_probe

	var/mob/living/human/builder = mechanisms_actor(4, 4, "Builder")
	builder.civilization = "Riverfolk"
	var/obj/structure/simple_door/door = mechanisms_door(8, 4)
	var/obj/structure/bell/bell = new(locate(4, 9, 1))
	var/obj/structure/rock_drop/drop = new(locate(10, 10, 1))
	var/obj/structure/castle_trapdoor/trap = new(locate(12, 4, 1))
	var/obj/structure/mechanism/lever/lever = new(locate(5, 4, 1))
	mechanisms_contraption_plan_probe(lever, bell)

	// What a cord can work.
	mechanisms_assert(mechanism_actuatable(door) && mechanism_actuatable(bell) && mechanism_actuatable(drop) && mechanism_actuatable(trap), "actuatable_kinds")
	mechanisms_assert(!mechanism_actuatable(lever) && !mechanism_actuatable(builder), "triggers_not_actuators")
	mechanisms_assert(mechanism_actuator_on(get_turf(door)) == door, "found_on_tile")
	mechanisms_assert(mechanism_offset_words(lever, get_turf(bell)) == "5 north, 1 west", "offset_words")

	// Tying a cord with rope, as an agent answering the prompt.
	var/obj/item/stack/material/rope/rope = new(null, 10)
	mechanisms_hands(builder, rope)
	mechanisms_answer(builder, "Tie a cord to [door.name] (3 east)")
	mechanism_rope_on_trigger(lever, rope, builder)
	mechanisms_assert(lever.links == "3,0" && rope.amount == 9, "tied_door")
	mechanisms_answer(builder, "Tie a cord to [trap.name] (7 east)")
	mechanism_rope_on_trigger(lever, rope, builder)
	mechanisms_assert(lever.links == "3,0;7,0" && rope.amount == 8, "tied_trapdoor")

	// Thrown, the lever opens the door and drops the trapdoor; thrown back, it shuts them.
	lever.attack_hand(builder)
	sleep(15)
	mechanisms_assert(lever.thrown && door.state && !door.density && trap.open, "lever_thrown_opens")
	lever.next_pull = 0
	lever.attack_hand(builder)
	sleep(15)
	mechanisms_assert(!lever.thrown && !door.state && door.density && !trap.open, "lever_back_shuts")

	// A locked door holds against the cord.
	door.locked = TRUE
	lever.next_pull = 0
	lever.attack_hand(builder)
	sleep(15)
	mechanisms_assert(!door.state && trap.open, "locked_door_holds")
	door.locked = FALSE
	lever.next_pull = 0
	lever.attack_hand(builder)
	sleep(15)

	// Cutting a cord gives the rope back.
	mechanisms_answer(builder, "Cut the cord to [trap.name] (7 east)")
	mechanism_rope_on_trigger(lever, rope, builder)
	mechanisms_assert(lever.links == "3,0", "cut_trapdoor")
	var/obj/item/stack/material/rope/back = locate() in get_turf(builder)
	mechanisms_assert(back && back.amount == 1, "rope_back")

	// Out of reach and the cord limit.
	mechanisms_assert(!length(mechanism_link_turfs(lever, "")), "no_links_empty")
	lever.links = "1,1;1,2;1,3;1,4"
	mechanisms_answer(builder, "Tie a cord to [bell.name] (5 north, 1 west)")
	mechanism_rope_on_trigger(lever, rope, builder)
	mechanisms_assert(lever.links == "1,1;1,2;1,3;1,4", "four_cords_at_most")
	lever.links = "3,0"

	// A pull cord toggles the door, rings the bell and lets the rock drop go.
	var/obj/structure/mechanism/pull_cord/cord = new(locate(4, 5, 1))
	cord.links = "4,-1;0,4;6,5"
	var/mob/living/human/victim = mechanisms_actor(10, 10, "Victim")
	var/before = victim.getBruteLoss()
	cord.attack_hand(builder)
	sleep(15)
	mechanisms_assert(door.state, "cord_opens")
	mechanisms_assert(bell.next_ring > world.time, "cord_rings")
	mechanisms_assert(!drop.loaded && drop.icon_state == "rock_drop_empty", "cord_drops")
	mechanisms_assert(victim.getBruteLoss() > before, "drop_hurts")
	var/after_first = victim.getBruteLoss()
	cord.attack_hand(builder)
	sleep(5)
	mechanisms_assert(door.state, "cord_waits_between_pulls")
	cord.next_pull = 0
	bell.next_ring = 0
	cord.attack_hand(builder)
	sleep(15)
	mechanisms_assert(!door.state && victim.getBruteLoss() == after_first, "cord_shuts_empty_drop_harmless")

	// Hung up again by hand.
	var/mob/living/human/hauler = mechanisms_actor(10, 9, "Hauler")
	drop.attack_hand(hauler)
	mechanisms_assert(drop.loaded && drop.icon_state == "rock_drop", "drop_rehung")

	// A pressure plate set from the hand knows its setter's people.
	var/obj/item/mechanism_kit/pressure_plate/kit = new
	var/mob/living/human/setter = mechanisms_actor(6, 8, "Setter")
	setter.civilization = "Riverfolk"
	mechanisms_hands(setter, kit)
	kit.attack_self(setter)
	var/obj/structure/mechanism/pressure_plate/plate = locate() in locate(6, 8, 1)
	mechanisms_assert(istype(plate) && QDELETED(kit) && plate.owner_civilization == "Riverfolk", "plate_set")
	plate.links = "-2,1"
	mechanisms_assert(plate.is_friend(builder) && !plate.presses(builder), "friend_safe")
	var/mob/living/human/stranger = mechanisms_actor(7, 8, "Stranger")
	stranger.civilization = "Hillfolk"
	mechanisms_assert(plate.presses(stranger), "stranger_presses")
	bell.next_ring = 0
	plate.Crossed(builder)
	mechanisms_assert(bell.next_ring == 0, "friend_no_pull")
	plate.Crossed(stranger)
	mechanisms_assert(bell.next_ring > world.time, "stranger_pulls")
	var/obj/item/weapon/storage/box/small_thing = new(locate(6, 8, 1))
	mechanisms_assert(!plate.presses(small_thing), "items_dont_press")

	// A tripwire alarm pulls its cords too.
	var/obj/structure/tripwire_alarm/wire = new(locate(2, 9, 1))
	wire.set_owner(setter)
	wire.links = "2,0"
	bell.next_ring = 0
	wire.trip(stranger)
	mechanisms_assert(bell.next_ring > world.time, "tripwire_pulls")

	// A cord never opens a trapdoor under someone; it does once they step off.
	var/obj/structure/simple_door/key_door/anyone/trapdoor/hatch = new(locate(14, 14, 1))
	sleep(10)
	var/mob/living/human/stander = mechanisms_actor(14, 14, "Stander")
	mechanisms_assert(!mechanism_actuate(hatch, null) && !hatch.state, "trapdoor_not_under_someone")
	qdel(stander)
	mechanisms_assert(mechanism_actuate(hatch, null), "trapdoor_opens_when_clear")
	sleep(12)
	mechanisms_assert(hatch.state, "trapdoor_open")

	// A pulley block carries cords one level up; without it the cord hangs slack.
	var/obj/structure/bell/upper_bell = new(locate(5, 6, 2))
	var/obj/structure/mechanism/lever/upper_lever = new(locate(2, 2, 1))
	var/mob/living/human/rigger = mechanisms_actor(2, 3, "Rigger")
	mechanisms_assert(!(upper_bell in mechanism_reachable_actuators(upper_lever)), "no_pulley_no_upstairs")
	var/obj/structure/mechanism_pulley/pulley = new(locate(3, 2, 1))
	mechanisms_assert(upper_bell in mechanism_reachable_actuators(upper_lever), "pulley_reaches_upstairs")
	mechanisms_assert(mechanism_offset_words(upper_lever, get_turf(upper_bell)) == "4 north, 3 east, one level up", "upstairs_words")
	var/obj/item/stack/material/rope/rope2 = new(null, 5)
	mechanisms_hands(rigger, rope2)
	mechanisms_answer(rigger, "Tie a cord to [upper_bell.name] (4 north, 3 east, one level up)")
	mechanism_rope_on_trigger(upper_lever, rope2, rigger)
	mechanisms_assert(upper_lever.links == "3,4,1", "upstairs_entry")
	upper_bell.next_ring = 0
	upper_lever.attack_hand(rigger)
	mechanisms_assert(upper_bell.next_ring > world.time, "rings_upstairs")
	qdel(pulley)
	upper_bell.next_ring = 0
	upper_lever.thrown = FALSE
	upper_lever.next_pull = 0
	upper_lever.attack_hand(rigger)
	mechanisms_assert(upper_bell.next_ring == 0, "slack_without_pulley")

	// Clock alarms: a water clock pulls at its hour, a tower clock every hour.
	var/obj/structure/water_clock/wclock = new(locate(3, 12, 1))
	wclock.water = 60
	wclock.links = "1,0"
	var/obj/structure/bell/clock_bell = new(locate(4, 12, 1))
	var/h = mechanism_hour24()
	wclock.alarm_hour = (h + 5) % 24
	wclock.last_hour = (h + 23) % 24
	clock_bell.next_ring = 0
	wclock.process_interval(2)
	mechanisms_assert(clock_bell.next_ring == 0 && wclock.last_hour == h, "water_clock_waits_for_its_hour")
	wclock.alarm_hour = h
	wclock.last_hour = (h + 23) % 24
	wclock.process_interval(2)
	mechanisms_assert(clock_bell.next_ring > world.time, "water_clock_alarm_pulls")
	clock_bell.next_ring = 0
	wclock.process_interval(2)
	mechanisms_assert(clock_bell.next_ring == 0, "water_clock_once_an_hour")
	mechanisms_assert(mechanism_alarm_name(-1) == "off" && mechanism_alarm_name(24) == "every hour" && mechanism_alarm_name(0) == "at 12 AM" && mechanism_alarm_name(13) == "at 1 PM", "alarm_names")
	var/obj/structure/tower_clock/tclock = new(locate(3, 16, 1))
	tclock.wound = 60
	tclock.links = "1,-4"
	tclock.alarm_hour = 24
	tclock.last_hour = (clock_hour() % 12) + 1
	clock_bell.next_ring = 0
	tclock.process_interval(2)
	mechanisms_assert(clock_bell.next_ring > world.time, "tower_clock_hourly_pulls")

	// Transmission (transmission.dm): line shafts carry a mover's drive,
	// machines share its strength, a long wooden run binds, a clutch throws
	// out, a gear box carries drive down a level and a rope drive across.
	var/mob/living/human/treader = mechanisms_actor(2, 12, "Treader")
	var/obj/structure/workshop_machine/mover/treadwheel/tread = new(locate(2, 12, 2))
	treader.forceMove(locate(2, 12, 2))
	var/obj/structure/workshop_machine/potters_wheel/wheel = new(locate(2, 13, 2))
	mechanisms_assert(abs(mechanical_drive_factor(wheel) - 0.65) < 0.001, "mover_drives_beside_it")
	var/list/shafts = list()
	for (var/sx = 3, sx <= 10, sx++)
		shafts += new /obj/structure/workshop_machine/transmission/line_shaft(locate(sx, 12, 2))
	var/obj/structure/workshop_machine/masons_saw/saw = new(locate(10, 13, 2))
	mechanisms_assert(abs(mechanical_drive_factor(saw) - 0.825) < 0.001, "shaft_carries_shared_drive")
	mechanisms_assert(abs(mechanical_drive_factor(wheel) - 0.825) < 0.001, "draw_slows_every_machine")
	var/obj/structure/workshop_machine/transmission/line_shaft/extra = new(locate(11, 12, 2))
	var/list/load = mechanical_drive_load(saw)
	mechanisms_assert(load[4] && mechanical_drive_factor(saw) == 1, "wooden_run_binds_past_eight")
	mechanisms_assert(abs(mechanical_drive_factor(wheel) - 0.65) < 0.001, "bound_run_leaves_mover_beside")
	qdel(extra)
	var/obj/structure/workshop_machine/transmission/line_shaft/middle = shafts[4]
	qdel(middle)
	var/obj/structure/workshop_machine/transmission/line_shaft/clutch/clutch = new(locate(6, 12, 2))
	clutch.set_engaged(FALSE)
	mechanisms_assert(mechanical_drive_factor(saw) == 1 && abs(mechanical_drive_factor(wheel) - 0.65) < 0.001, "clutch_out_stops_the_rest")
	mechanisms_assert(mechanism_actuatable(clutch) && mechanism_actuate(clutch, TRUE) && clutch.engaged, "cord_throws_clutch_in")
	mechanisms_assert(abs(mechanical_drive_factor(saw) - 0.825) < 0.001, "clutch_in_carries")
	new /obj/structure/workshop_machine/transmission/gear_box(locate(10, 11, 2))
	new /obj/structure/workshop_machine/transmission/gear_box(locate(10, 11, 1))
	var/obj/structure/workshop_machine/masons_saw/low_saw = new(locate(11, 11, 1))
	mechanisms_assert(abs(mechanical_drive_factor(low_saw) - (1 - 0.35 / 3)) < 0.001, "gear_box_carries_down")
	qdel(low_saw)
	// Torque: a rolling mill needs 1,500 Nm and the treadwheel gives 600, so
	// it stalls while the lighter machines keep turning.
	var/obj/structure/workshop_machine/rolling_mill/heavy = new(locate(3, 13, 2))
	var/list/heavy_load = mechanical_drive_load(heavy, FALSE)
	mechanisms_assert(heavy_load[DRIVE_LOAD_STALLED] && heavy_load[DRIVE_LOAD_TORQUE] == 600 && heavy_load[DRIVE_LOAD_TORQUE_USED] == 300 && mechanical_drive_factor(heavy) == 1, "too_little_torque_stalls")
	mechanisms_assert(abs(mechanical_drive_factor(saw) - 0.825) < 0.001 && heavy_load[DRIVE_LOAD_STALL_COUNT] == 1, "stalled_machine_draws_nothing")
	qdel(heavy)
	var/obj/structure/workshop_machine/transmission/rope_drive/near_wheel = new(locate(11, 13, 2))
	var/obj/structure/workshop_machine/transmission/rope_drive/far_wheel = new(locate(15, 15, 2))
	var/obj/structure/workshop_machine/masons_saw/far_saw = new(locate(15, 16, 2))
	mechanisms_assert(mechanical_drive_factor(far_saw) == 1, "rope_drive_needs_its_rope")
	near_wheel.tie_to(far_wheel)
	mechanisms_assert(far_wheel.partner() == near_wheel && mechanical_drive_factor(far_saw) < 1, "rope_drive_carries")
	treader.forceMove(locate(1, 16, 2))
	mechanisms_assert(mechanical_drive_factor(far_saw) == 1 && tread.current_capacity() == 0, "still_mover_drives_nothing")
	for (var/state in list("line_shaft", "line_shaft_iron", "gear_box", "clutch", "clutch_engaged", "rope_drive"))
		mechanisms_assert(state in icon_states('icons/obj/transmission.dmi'), "icon_[state]")

	// Hopper machines (hopper_machines.dm): they work their hopper on their
	// own while driven, a batch a step, and stop at an empty hopper or a full
	// output pile.
	var/mob/living/human/miller = mechanisms_actor(2, 4, "Miller")
	var/obj/structure/workshop_machine/mover/treadwheel/mill_tread = new(locate(2, 4, 2))
	var/obj/structure/workshop_machine/hopper/millstones/stones = new(locate(3, 4, 2))
	var/turf/stone_turf = get_turf(stones)
	for (var/i = 1 to 3)
		var/obj/item/grain = new /obj/item/weapon/reagent_containers/food/snacks/grown/wheat(locate(3, 3, 2))
		stones.load_item(grain, miller)
	mechanisms_assert(stones.hopper_count() == 3 && stones.hopper["wheat"] == 3, "millstones_take_grain")
	mechanisms_assert(!stones.feed_kind(new /obj/item/stack/material/woodplank(locate(3, 3, 2), 1)), "millstones_refuse_planks")
	mechanisms_assert(stones.work_step() && !(locate(/obj/item/weapon/reagent_containers/food/condiment/flour) in stone_turf), "millstones_wait_for_drive")
	miller.forceMove(locate(2, 4, 2))
	mechanisms_assert(stones.work_step() && stones.hopper_count() == 1 && stones.output_count(stone_turf) == 2, "millstones_grind_a_batch")
	mechanisms_assert(stones.next_step == world.time + 990, "step_time_follows_the_drive")
	mechanisms_assert(!stones.work_step() && stones.hopper_count() == 0 && stones.output_count(stone_turf) == 3, "millstones_stop_when_empty")
	for (var/i = 1 to 17)
		new /obj/item/weapon/reagent_containers/food/condiment/flour(stone_turf)
	stones.load_item(new /obj/item/weapon/reagent_containers/food/snacks/grown/oat(locate(3, 3, 2)), miller)
	mechanisms_assert(stones.work_step() && stones.hopper_count() == 1 && stones.output_count(stone_turf) == 20, "output_pile_stops_it")
	stones.dismantled()
	mechanisms_assert(locate(/obj/item/weapon/reagent_containers/food/snacks/grown/oat) in stone_turf, "dismantling_returns_feed")
	qdel(stones)
	var/obj/structure/workshop_machine/hopper/sash_saw/saw_mill = new(locate(3, 4, 2))
	var/obj/item/stack/material/wood/logs = new(locate(3, 3, 2), 3)
	saw_mill.load_item(logs, miller)
	mechanisms_assert(saw_mill.hopper_count() == 3 && QDELETED(logs), "sash_saw_takes_logs")
	var/turf/saw_turf = get_turf(saw_mill)
	for (var/obj/item/stack/material/woodplank/old in saw_turf)
		qdel(old)
	saw_mill.work_step()
	var/obj/item/stack/material/woodplank/planks = locate() in saw_turf
	mechanisms_assert(planks && planks.amount == 2 && (locate(/obj/item/stack/bark) in saw_turf) && saw_mill.hopper_count() == 2, "sash_saw_cuts_two_planks")
	mechanisms_assert(saw_mill.drive_draw == 2 && mill_tread.drive_capacity == 1, "hopper_draw")
	// Fulling stocks and bark stamps; a cord works the hopper gate, belts feed
	// the hopper and carry the products off.
	qdel(saw_mill)
	for (var/obj/item/old_item in saw_turf)
		qdel(old_item)
	var/obj/structure/workshop_machine/hopper/fulling_stocks/stocks = new(locate(3, 4, 2))
	var/obj/item/stack/material/wool/fleece = new(locate(3, 3, 2), 3)
	stocks.load_item(fleece, miller)
	mechanisms_assert(stocks.hopper_count() == 3 && stocks.work_step() && stocks.output_count(saw_turf) == 2 && stocks.hopper_count() == 1, "fulling_stocks_felt_wool")
	mechanisms_assert(mechanism_actuatable(stocks) && mechanism_actuate(stocks, FALSE) && stocks.gate_shut, "cord_shuts_hopper_gate")
	mechanisms_assert(stocks.work_step() && stocks.hopper_count() == 1, "shut_gate_holds_the_feed")
	mechanisms_assert(mechanism_actuate(stocks, TRUE) && !stocks.gate_shut, "cord_opens_hopper_gate")
	var/obj/item/stack/material/wool/belt_wool = new(locate(3, 5, 2), 4)
	mechanisms_assert(stocks.factory_insert(belt_wool) == 4 && stocks.hopper_count() == 5 && QDELETED(belt_wool), "belt_fills_the_hopper")
	var/obj/item/stack/material/woolcloth/offered = stocks.factory_offer()
	mechanisms_assert(istype(offered) && offered.loc == saw_turf, "arm_unloads_the_product")
	qdel(offered)
	var/obj/structure/factory_belt/out_belt = new(locate(3, 5, 2))
	out_belt.set_dir(NORTH)
	stocks.work_step()
	mechanisms_assert((locate(/obj/item/stack/material/woolcloth) in get_turf(out_belt)) && !(locate(/obj/item/stack/material/woolcloth) in saw_turf), "products_go_onto_outgoing_belt")
	out_belt.set_dir(SOUTH)
	mechanisms_assert(!stocks.outgoing_belt(), "inward_belt_is_not_an_outlet")
	qdel(out_belt)
	stocks.dismantled()
	qdel(stocks)
	for (var/obj/item/old_item in saw_turf)
		qdel(old_item)
	var/obj/structure/workshop_machine/hopper/bark_stamps/stamps = new(locate(3, 4, 2))
	stamps.load_item(new /obj/item/stack/bark(locate(3, 3, 2), 1), miller)
	mechanisms_assert(!stamps.feed_kind(new /obj/item/stack/bark/crushed(locate(3, 3, 2), 1)), "stamps_refuse_tanbark")
	stamps.work_step()
	var/obj/item/stack/bark/crushed/tanbark = locate() in saw_turf
	mechanisms_assert(tanbark && tanbark.amount == 2 && !stamps.hopper_count(), "bark_stamps_crush_bark")
	// Driven bellows keep a furnace beside them blowing; a power loom weaves.
	var/obj/structure/furnace/bloomery = new(locate(1, 6, 2))
	var/obj/structure/workshop_machine/bellows/blower = new(locate(1, 5, 2))
	blower.anchored = FALSE
	mechanisms_assert(!bloomery.bellows_blowing(), "loose_bellows_do_not_blow")
	blower.anchored = TRUE
	mechanisms_assert(blower.driven() && bloomery.bellows_blowing(), "driven_bellows_blow")
	// Same map coordinates at different building heights are not neighbours.
	bloomery.storey_fitting_put(1)
	mechanisms_assert(!(bloomery in blower.furnaces_in_reach()) && !bloomery.bellows_blowing(), "bellows_cannot_blow_through_loft_floor")
	blower.storey_fitting_put(1)
	mechanisms_assert(bloomery in blower.furnaces_in_reach(), "bellows_can_reach_furnace_on_same_loft")
	bloomery.storey_fitting_put(0)
	blower.storey_fitting_put(0)
	mechanisms_assert(bloomery.bellows_blowing(), "driven_bellows_still_blow_at_ground_level")
	// The craft is above the map, but each deck is still a separate work site.
	var/datum/craft_body/built/air/workshop_body = new
	workshop_body.z = blower.z
	workshop_body.px = blower.x
	workshop_body.py = blower.y
	workshop_body.set_offsets(list(list(0, 0), list(0, 1), list(1, -1)))
	workshop_body.sky = TRUE
	var/datum/craft/air/workshop_airship = new(workshop_body)
	aloft_mark(bloomery, workshop_airship)
	aloft_mark(blower, workshop_airship)
	aloft_mark(mill_tread, workshop_airship)
	aloft_mark(miller, workshop_airship)
	mechanisms_assert(storey_of(blower) == AIRCRAFT_SKY_STOREY && storey_of(bloomery) == AIRCRAFT_SKY_STOREY && storey_of(mill_tread) == AIRCRAFT_SKY_STOREY, "forge_and_drive_are_aboard")
	bloomery.storey_fitting_put(1)
	var/cross_deck_bellows = (bloomery in blower.furnaces_in_reach()) || bloomery.bellows_blowing()
	mill_tread.storey_fitting_put(1)
	miller.loft_floor = new /obj/structure/loft/built(miller.loc) // the wheel turns only with someone on its own deck
	var/cross_deck_drive = blower.driven()
	mechanisms_assert(!cross_deck_bellows && !cross_deck_drive, "airborne_decks_do_not_share_bellows_or_drive")
	blower.storey_fitting_put(1)
	mechanisms_assert(blower.driven() && bloomery.bellows_blowing() && (bloomery in blower.furnaces_in_reach()), "same_airborne_deck_can_drive_and_blow")
	aloft_unmark(bloomery)
	aloft_unmark(blower)
	aloft_unmark(mill_tread)
	aloft_unmark(miller)
	QDEL_NULL(miller.loft_floor)
	for (var/obj/F in list(bloomery, blower, mill_tread))
		F.storey_fitting_put(0)
	workshop_body.sky = FALSE
	qdel(workshop_airship)

	var/turf/pier_water = locate(14, 14, 2)
	var/obj/structure/workshop_machine/pile_driver/pier_driver = new(locate(14, 13, 2))
	pier_driver.anchored = TRUE
	pier_driver.storey_fitting_put(1)
	mechanisms_assert(!pile_driver_for(pier_water), "loft_pile_driver_cannot_drive_ground_piles")
	pier_driver.storey_fitting_put(0)
	mechanisms_assert(pile_driver_for(pier_water) == pier_driver, "ground_pile_driver_supports_pier")
	qdel(pier_driver)
	qdel(stamps)
	// The bellows (300 Nm) and the loom (500 Nm) together want more than the
	// treadwheel's 600 Nm, so take the bellows away before weaving.
	qdel(blower)
	for (var/obj/item/old_item in saw_turf)
		qdel(old_item)
	var/obj/structure/workshop_machine/hopper/power_loom/power_loom = new(locate(3, 4, 2))
	power_loom.load_item(new /obj/item/stack/material/cotton(locate(3, 3, 2), 3), miller)
	power_loom.load_item(new /obj/item/stack/silk_thread(locate(3, 3, 2), 2), miller)
	power_loom.work_step()
	var/obj/item/stack/material/cloth/woven = locate() in saw_turf
	var/obj/item/stack/material/silk/silk_cloth = locate() in saw_turf
	mechanisms_assert(woven && woven.amount == 3 && silk_cloth && silk_cloth.amount == 1 && power_loom.hopper_count() == 1, "power_loom_weaves_four")
	var/obj/structure/water_lift/archimedes_screw/screw = new(locate(12, 11, 2))
	mechanisms_assert(object_wake_filed(screw) && !screw.driven_lift() && screw.next_lift == world.time + 300, "dry_screw_waits")
	var/obj/structure/sluice_gate/sluice = new(locate(12, 9, 2))
	mechanisms_assert(mechanism_actuatable(sluice) && mechanism_actuate(sluice, TRUE) && sluice.open && !sluice.density, "cord_draws_up_sluice")
	mechanisms_assert(mechanism_actuate(sluice, FALSE) && !sluice.open && !mechanism_actuate(sluice, FALSE), "cord_lowers_sluice")
	mechanisms_assert("bark_crushed" in icon_states('icons/obj/bark.dmi'), "icon_bark_crushed")
	for (var/state in list("millstones", "millstones_on", "sash_saw", "sash_saw_on", "fulling_stocks", "fulling_stocks_on", "bark_stamps", "bark_stamps_on", "power_loom", "power_loom_on"))
		mechanisms_assert(state in icon_states('icons/obj/hopper_machines.dmi'), "icon_[state]")

	// Contraptions (contraptions.dm): a counterweight drum drives while its
	// weight falls and a cord can brake it; a stationary steam engine runs on
	// its fuel; a driven cam drum pulls its cords in turn.
	var/obj/structure/workshop_machine/mover/counterweight/weight = new(locate(10, 3, 2))
	var/obj/structure/workshop_machine/potters_wheel/weight_wheel = new(locate(11, 3, 2))
	mechanisms_assert(mechanical_drive_factor(weight_wheel) == 1, "unwound_weight_drives_nothing")
	weight.add_fall(3000)
	mechanisms_assert(abs(mechanical_drive_factor(weight_wheel) - 0.6) < 0.001, "falling_weight_drives")
	mechanisms_assert(mechanism_actuatable(weight) && mechanism_actuate(weight, FALSE) && !weight.released, "cord_brakes_weight")
	mechanisms_assert(mechanical_drive_factor(weight_wheel) == 1 && weight.fall_left() == 3000, "brake_holds_the_fall")
	mechanism_actuate(weight, TRUE)
	var/obj/structure/mechanism/cam_drum/cam = new(locate(9, 3, 2))
	var/obj/structure/bell/cam_bell1 = new(locate(9, 6, 2))
	var/obj/structure/bell/cam_bell2 = new(locate(7, 3, 2))
	cam.links = "0,3;-2,0"
	cam_bell1.next_ring = 0
	cam_bell2.next_ring = 0
	mechanisms_assert(cam.cam_step() && cam_bell1.next_ring > world.time && cam_bell2.next_ring == 0, "cam_pulls_first_cord")
	mechanisms_assert(cam.next_cam == world.time + 160, "cam_pace_follows_the_drive")
	mechanisms_assert(cam.cam_step() && cam_bell2.next_ring > world.time, "cam_pulls_next_cord")
	weight.released_at = world.time - 3001
	cam_bell1.next_ring = 0
	mechanisms_assert(!cam.cam_step() && cam_bell1.next_ring == 0 && mechanical_drive_factor(weight_wheel) == 1, "weight_down_stops_all")
	var/obj/structure/workshop_machine/mover/steam_engine/engine = new(locate(13, 5, 2))
	var/obj/structure/workshop_machine/potters_wheel/engine_wheel = new(locate(14, 5, 2))
	mechanisms_assert(mechanical_drive_factor(engine_wheel) == 1, "cold_engine_drives_nothing")
	var/mob/living/human/stoker = mechanisms_actor(13, 4, "Stoker")
	stoker.forceMove(locate(13, 4, 2))
	var/obj/item/stack/material/wood/fuel_logs = new(locate(13, 4, 2), 5)
	mechanisms_hands(stoker, fuel_logs)
	engine.attackby(fuel_logs, stoker)
	mechanisms_assert(engine.fuel == 5 && abs(mechanical_drive_factor(engine_wheel) - 0.35) < 0.001, "stoked_engine_drives")
	var/obj/structure/workshop_machine/rolling_mill/engine_mill = new(locate(12, 5, 2))
	mechanisms_assert(mechanical_drive_factor(engine_mill) < 1, "steam_torque_turns_a_rolling_mill")
	var/obj/structure/workshop_machine/transmission/line_shaft/engine_shaft = new(locate(13, 6, 2))
	var/list/slip_load = mechanical_drive_load(engine_wheel, FALSE)
	mechanisms_assert(slip_load[DRIVE_LOAD_TORQUE] == MECHANICAL_WOOD_TORQUE && slip_load[DRIVE_LOAD_SHAFT_LIMIT] == MECHANICAL_WOOD_TORQUE, "wooden_shaft_slips")
	qdel(engine_shaft)
	qdel(engine_mill)
	var/obj/structure/workshop_machine/mover/mill_wheel/race_wheel = new(locate(16, 8, 2))
	race_wheel.race_fed_until = world.time + 600
	mechanisms_assert(race_wheel.current_torque() == 2800 && race_wheel.current_capacity() == 4, "mill_race_adds_torque")
	qdel(race_wheel)
	var/obj/structure/workshop_machine/mover/windmill/braked_mill = new(locate(16, 10, 2))
	mechanisms_assert(braked_mill.set_braked(TRUE) && findtext(braked_mill.idle_reason(), "brake") && braked_mill.current_torque() == 0, "windmill_brake_holds")
	mechanisms_assert(mechanism_actuatable(braked_mill) && mechanism_actuate(braked_mill, FALSE) && !braked_mill.braked, "cord_releases_windmill_brake")
	qdel(braked_mill)
	engine.last_burn = world.time - 1200
	engine.burn()
	mechanisms_assert(abs(engine.fuel - 3) < 0.01, "engine_burns_a_minute_a_minute")
	// Shaft and cable (shaft_electric.dm): a switched-on dynamo beside the
	// engine draws its field from the drive and makes four fifths of it; a
	// driven printing press prints faster; an electric motor's figures.
	var/obj/structure/civ_generator/dynamo/dyn = new(locate(12, 4, 2))
	mechanisms_assert(dyn.drive_draw == 0 && dyn.rated_output() == 0, "dynamo_off_draws_nothing")
	dyn.enabled = TRUE
	dyn.sync_draw()
	mechanisms_assert(dyn.drive_draw == 4 && dyn.drive_min_torque() == 400 && dyn.rated_output() == 1.6, "dynamo_turns_shaft_power_to_cable")
	dyn.field = 50
	dyn.sync_draw()
	var/big_output = dyn.rated_output()
	mechanisms_assert(big_output > 0 && big_output < 20, "big_field_shares_the_drive")
	dyn.enabled = FALSE
	dyn.sync_draw()
	qdel(dyn)
	var/obj/structure/printingpress/press = new(locate(14, 4, 2))
	mechanisms_assert(machine_work_time(press, 100) < 100, "driven_press_prints_faster")
	qdel(press)
	var/obj/structure/workshop_machine/mover/electric_motor/motor = new(locate(16, 12, 2))
	mechanisms_assert(findtext(motor.idle_reason(), "switched off") && motor.current_torque() == 0, "motor_off_turns_nothing")
	motor.on = TRUE
	mechanisms_assert(findtext(motor.idle_reason(), "No cable"), "motor_needs_a_cable")
	qdel(motor)
	var/obj/structure/workshop_machine/mover/electric_motor/probe_live/live_motor = new(locate(16, 12, 2))
	mechanisms_assert(live_motor.current_torque() == round(9549 * 5 * 2 * 0.9 / LINE_SHAFT_RPM) && live_motor.current_capacity() == 9, "motor_figures")
	qdel(live_motor)
	for (var/state in list("dynamo", "dynamo_on", "electric_motor", "electric_motor_on"))
		mechanisms_assert(state in icon_states('icons/obj/transmission.dmi'), "icon_[state]")
	// Stoking with wood must not runtime on a machine with no ash account.
	var/obj/structure/workshop_machine/trip_hammer/steam/hammer = new(locate(15, 3, 2))
	var/obj/item/stack/material/wood/hammer_logs = new(locate(13, 4, 2), 2)
	mechanisms_hands(stoker, hammer_logs)
	hammer.attackby(hammer_logs, stoker)
	mechanisms_assert(hammer.fuel == 2 && !mechanisms_runtime, "steam_hammer_takes_wood")
	// Bridges: a relay cuts the electric device on its tile while open, and a
	// mechanism port joins an integrated circuit to the cords.
	var/obj/structure/mechanism_relay/relay = new(locate(3, 8, 2))
	mechanisms_assert(!mechanism_relay_open_on(get_turf(relay)), "closed_relay_passes_power")
	mechanisms_assert(mechanism_actuatable(relay) && mechanism_actuate(relay, FALSE) && !relay.closed && mechanism_relay_open_on(get_turf(relay)), "cord_opens_relay")
	mechanisms_assert(mechanism_actuate(relay, null) && relay.closed, "pull_cord_toggles_relay")
	var/obj/item/circuit_shell/mechanism_port/port = new(locate(6, 8, 2))
	var/obj/structure/bell/port_bell = new(locate(6, 10, 2))
	port.links = "0,2"
	port_bell.next_ring = 0
	mechanisms_assert(port.circuit_pull(TRUE) && port_bell.next_ring > world.time, "port_pulls_its_cords")
	port_bell.next_ring = 0
	mechanisms_assert(!port.circuit_pull(TRUE) && port_bell.next_ring == 0, "port_waits_between_pulls")
	mechanisms_assert(mechanism_actuatable(port) && !mechanism_actuate(port, TRUE), "port_without_circuit_senses_nothing")
	var/obj/item/integrated_circuit/port_circuit = new(port)
	port.circuit = port_circuit
	mechanisms_assert(port.circuit_installed(port_circuit, null) && port.port_component.parent == port_circuit, "port_component_joins_circuit")
	mechanisms_assert(mechanism_actuate(port, FALSE) && port.port_component.thrown_output.value == FALSE, "cord_signals_into_circuit")
	var/obj/item/circuit_shell/mechanism_port/carried_port = new(locate(6, 8, 2))
	carried_port.links = "0,2"
	carried_port.forceMove(stoker)
	port_bell.next_ring = 0
	mechanisms_assert(!carried_port.circuit_pull(TRUE) && port_bell.next_ring == 0, "carried_port_pulls_nothing")
	for (var/state in list("counterweight", "counterweight_on", "cam_drum", "cam_drum_on", "steam_engine", "steam_engine_on", "relay_closed", "relay_open"))
		mechanisms_assert(state in icon_states('icons/obj/contraptions.dmi'), "icon_[state]")

	// Engine torque and the belt pulley (engines.dm, transmission.dm): the
	// curve's peak and full-power points, an engine driving a rolling mill
	// through a pulley, the belt billing the engine, and shaft ratings.
	var/obj/structure/engine/internal/diesel/belt_diesel = new(locate(2, 1, 2))
	var/diesel_rated = 9549 * belt_diesel.maxpower / 2200
	mechanisms_assert(belt_diesel.engine_peak_torque() == round(diesel_rated * 1.35) && belt_diesel.engine_torque(2200) == round(diesel_rated) && belt_diesel.engine_torque(2750) == 0, "diesel_torque_curve")
	var/obj/structure/engine/external/steam/curve_steam = new(locate(16, 16, 2))
	mechanisms_assert(curve_steam.engine_torque(0) == curve_steam.engine_peak_torque() && curve_steam.engine_peak_torque() == round(9549 * 45 / 150 * 2), "steam_peak_torque_from_standstill")
	qdel(curve_steam)
	var/obj/structure/workshop_machine/mover/belt_pulley/belt_wheel = new(locate(3, 1, 2))
	var/obj/structure/workshop_machine/rolling_mill/belt_mill = new(locate(4, 1, 2))
	mechanisms_assert(mechanical_drive_factor(belt_mill) == 1 && findtext(belt_wheel.idle_reason(), "not running"), "cold_engine_turns_no_pulley")
	belt_diesel.on = TRUE
	mechanisms_assert(belt_wheel.current_torque() == belt_diesel.engine_shaft_torque(belt_diesel.maxpower) && belt_wheel.current_torque() > 6000, "pulley_passes_engine_torque")
	mechanisms_assert(abs(mechanical_drive_factor(belt_mill) - 0.3) < 0.001 && belt_diesel.shaft_draw > 0 && belt_diesel.shaft_draw_until > world.time, "engine_drives_mill_and_pays")
	var/obj/structure/workshop_machine/transmission/line_shaft/steel/steel_shaft = new(locate(3, 2, 2))
	var/list/steel_load = mechanical_drive_load(belt_mill, FALSE)
	mechanisms_assert(steel_load[DRIVE_LOAD_SHAFT_LIMIT] == MECHANICAL_STEEL_TORQUE && steel_load[DRIVE_LOAD_TORQUE] == min(belt_wheel.current_torque(), MECHANICAL_STEEL_TORQUE), "steel_shaft_carries_engine_torque")
	qdel(steel_shaft)
	belt_diesel.on = FALSE
	qdel(belt_mill)
	qdel(belt_wheel)
	qdel(belt_diesel)
	for (var/state in list("line_shaft_steel", "belt_pulley", "belt_pulley_on"))
		mechanisms_assert(state in icon_states('icons/obj/transmission.dmi'), "icon_[state]")

	mechanisms_same_bell_tie()

	// The new art is in the icon file.
	var/list/states = icon_states('icons/obj/mechanisms.dmi')
	for (var/state in list("lever", "lever_pulled", "pull_cord", "pull_cord_pulled", "pressure_plate", "pressure_plate_pressed", "rock_drop", "rock_drop_empty", "pulley"))
		mechanisms_assert(state in states, "icon_[state]")

// A motor the probe treats as fed, to read its figures without a cable grid.
/obj/structure/workshop_machine/mover/electric_motor/probe_live/idle_reason()
	return null

/world/New()
	OpenPort("none")
	var/error = null
	try
		mechanisms_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] ([probe_error.file]:[probe_error.line])"
	if (!error && mechanisms_runtime)
		error = mechanisms_runtime
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = mechanisms_probe_checks, "error" = error, "byond_build" = byond_build)), "receipt.json")
	del(world)
