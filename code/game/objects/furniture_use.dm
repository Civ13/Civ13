// How people use furniture: which side its front is on, and what they do with
// their hands there. The movements are the core's (core/core/modules/limbs/limb_moves_*.dm).
//
// Something with a front turns its user to face it, and its own movement plays
// only for somebody who stands at the front. From the side or from behind they
// just reach for it. Things without a front (stools, tables, barrels, fires)
// are used the same way from every side. Whoever sits stays the way their seat
// faces: what is ahead of them gets its movement, what is beside them a hand
// out to the side.
//
// New furniture needs one line in the table below, or none when it sits under a
// type that has one. tests/furniture_use checks the names and the fronts.

/obj
	/// The way the front of this faces (FRONT_NONE, FRONT_DIR, FRONT_WALL or a direction), for whoever uses it.
	var/use_front = FRONT_NONE
	/// The movement a person makes when they use a thing in their hand on this, or null for none.
	var/put_act = null
	/// The kind of timed work done at this when no words or tool tell another (limb_work.dm), or null.
	var/work_act = null

/// Returns the direction the front of this faces, or 0 when it has none.
/obj/proc/front_way()
	switch (use_front)
		if (FRONT_DIR)
			return dir
		if (FRONT_WALL)
			if (abs(pixel_x) >= 8 || abs(pixel_y) >= 8)
				if (abs(pixel_x) > abs(pixel_y))
					return pixel_x > 0 ? WEST : EAST
				return pixel_y > 0 ? SOUTH : NORTH
			return dir
	return use_front

/obj/structure/front_way()
	return use_front && wall_mount_dir ? turn(wall_mount_dir, 180) : ..()

/// Returns the way somebody at this faces to use it, or 0 when they are not at its front.
/obj/proc/way_to_use(mob/user)
	var/turf/here = get_turf(src)
	var/turf/there = get_turf(user)
	if (!here || !there)
		return 0
	var/front = front_way()
	if (here == there)
		return front ? turn(front, 180) : user.dir
	var/way = get_dir(there, here)
	if (!front)
		return way
	return (turn(way, 180) & front) ? turn(front, 180) : 0

/// Turns this mob towards something within reach. way is the direction it is in, 0 for its own tile.
/mob/proc/turn_to_use(atom/A, way)
	if (way)
		dir = way

// Furniture is faced squarely. Whoever sits stays the way their seat faces, but
// to build on the ground beside them or to shoot they still turn.
/mob/living/human/turn_to_use(atom/A, way)
	var/obj/O = A
	if (istype(O) && !istype(get_active_hand(), /obj/item/weapon/gun))
		if (buckled && !buckled.buckle_movable && limb_sits())
			return
		if (!istype(O, /obj/item) && !lying && !prone)
			way = O.way_to_use(src) || way
	if (way)
		dir = way

/// Shows a movement at a piece of furniture: its own from the right side, a plain reach from any other. Returns TRUE when one plays.
/mob/living/human/proc/limb_at(obj/thing, act)
	if (!act || !limbs_free())
		return FALSE
	var/way = thing.way_to_use(src)
	if (!way)
		act = "reach"
		way = get_dir(src, thing) || dir
	if (!(way & dir))
		// Somebody seated: beside them at arm's length, behind them out of sight.
		var/out = turn(limb_facing(dir), 90)
		if (way & out)
			return limb_act("reach aside", TRUE)
		if (way & turn(out, 180))
			return limb_act("reach aside", FALSE)
		return FALSE
	return limb_act(act)

/// Moves the hand of a person who has just used a thing in it on something, unless they showed something else for it already. began is when they started.
/mob/living/human/proc/limb_put(atom/target, obj/item/thing, began = world.time)
	var/obj/O = target
	if (!istype(O) || !O.put_act || a_intent == I_HARM || world.time != began || (dance_rig && dance_rig.act_began == world.time) || (dance_rig && dance_rig.mode == LIMBS_WORK && !dance_rig.work_over))
		return FALSE
	var/act = O.put_act
	if (act == "put" && !QDELETED(thing) && thing.put_act)
		act = thing.put_act
	return limb_at(O, act)

/// Uses a thing by hand as a player's click does: turned to it, with its movement. For people who act without a click.
/mob/living/human/proc/use_by_hand(obj/thing, obj/item/tool)
	turn_to_use(thing, get_dir(src, thing))
	if (!tool)
		limb_touch(thing)
		return thing.attack_hand(src)
	var/began = world.time
	. = thing.attackby(tool, src)
	if (!QDELETED(thing))
		limb_put(thing, tool, began)

/// Moves the hands of a person who presses something in the window of a thing they stand or sit at.
/mob/living/human/proc/limb_window(obj/thing)
	if (!istype(thing) || istype(thing, /obj/item) || !isturf(thing.loc) || get_dist(src, thing) > 1 || (dance_rig && dance_rig.acting) || world.time - l_move_time < 5)
		return FALSE
	// Nobody is turned round by a window they still have open.
	var/way = thing.way_to_use(src)
	return way && (way & dir) && limb_at(thing, thing.touch_act)

/// Shows this person using a toilet, urinal or basin on their own tile for a moment: sat on it, or stood before it with their hands in front of them.
/mob/living/human/proc/limb_at_fixture(obj/fixture, seated = FALSE)
	if (!istype(fixture) || buckled || lying || prone || stat || loc != fixture.loc || !isturf(loc))
		return FALSE
	var/front = fixture.front_way()
	if (front)
		set_dir(seated ? front : turn(front, 180))
	return limb_hold(seated ? "sit on" : "stand at", null, FIXTURE_TIME)

// ---- What a thing in the hand does when it is used on furniture ----

/obj/structure/put_act = "put"
/obj/machinery/put_act = "put"

/obj/item/weapon/key/put_act = "turn knob"
/obj/item/weapon/storage/belt/keychain/put_act = "turn knob"
/obj/item/weapon/key/card/put_act = "swipe"
/obj/item/weapon/id_badge/put_act = "swipe"
/obj/item/weapon/pen/put_act = "work write"
/obj/item/weapon/reagent_containers/glass/put_act = "tip in"
/obj/item/weapon/reagent_containers/glass/rag/put_act = "work scrub"
/obj/item/weapon/reagent_containers/food/drinks/put_act = "tip in"
/obj/item/weapon/wrench/put_act = "work wrench"
/obj/item/weapon/screwdriver/put_act = "turn knob"
/obj/item/weapon/hammer/put_act = "work hammer"
/obj/item/weapon/flame/put_act = "stoke"

// Built things that are not furniture: walls, doors, floors, fences, tracks, vehicles.
/obj/structure/barbwire/put_act = null
/obj/structure/barricade/put_act = null
/obj/structure/gate/put_act = null
/obj/structure/grille/put_act = null
/obj/structure/loft/put_act = null
/obj/structure/loft_stairs/put_act = null
/obj/structure/mine_support/put_act = null
/obj/structure/multiz/put_act = null
/obj/structure/railing/put_act = null
/obj/structure/rails/put_act = null
/obj/structure/roof_support/put_act = null
/obj/structure/simple_door/put_act = null
/obj/structure/trains/put_act = null
/obj/structure/vehicle/put_act = null
/obj/structure/vehicleparts/put_act = null
/obj/structure/wallframe/put_act = null
/obj/structure/wild/put_act = null
/obj/structure/window/put_act = null
/obj/structure/window_frame/put_act = null

// ---- Timed work at things that are not furniture ----

/obj/structure/anvil/work_act = "hammer"
/obj/structure/molding_box/work_act = "hammer"
/obj/structure/closet/work_act = "search"
/obj/item/weapon/storage/work_act = "search"
/obj/structure/multiz/work_act = "climb"
/obj/structure/wild/work_act = "gather"
/obj/structure/wild/tree/work_act = "climb"
/obj/structure/engine/work_act = "wrench"
/obj/structure/trains/work_act = "wrench"
/obj/structure/vehicle/work_act = "wrench"
/obj/structure/vehicleparts/work_act = "wrench"

// ---- Not touched by hand, or they start a movement of their own ----

/obj/effect/touch_act = null
/obj/covers/touch_act = null
/obj/structure/simple_door/touch_act = null
/obj/structure/window/touch_act = null
/obj/structure/bed/touch_act = null
/obj/structure/multiz/touch_act = null

// ---- Shelves, racks and stores ----

USED_AT(/obj/structure/bookcase, SOUTH, "browse")
USED_AT(/obj/structure/shelf, SOUTH, "browse")
USED_AT(/obj/structure/table/rack, SOUTH, "browse")
USED_AT(/obj/structure/storage_container, FRONT_NONE, "lift lid")
USED_AT(/obj/structure/storage_container/basket, FRONT_NONE, "lean in")
USED_AT(/obj/structure/storage_container/storage_jar, FRONT_NONE, "lean in")
USED_AT(/obj/structure/storage_container/storage_pit, FRONT_NONE, "lean in")
USED_AT(/obj/structure/storage_container/rack, SOUTH, "browse")
USED_AT(/obj/structure/storage_container/parts_cabinet, SOUTH, "pull drawer")
USED_AT(/obj/structure/gateway_room_prop, SOUTH, "browse")
USED_AT(/obj/structure/safehouse_depot, SOUTH, "browse")
USED_AT(/obj/structure/supplier, SOUTH, "browse")
USED_AT(/obj/structure/specialist_trader, SOUTH, "browse")
USED_AT(/obj/structure/transfer_trade_post, SOUTH, "browse")
USED_AT(/obj/structure/practice_stores, SOUTH, "browse")
USED_AT(/obj/structure/recipe_book_cache, SOUTH, "browse")
USED_AT(/obj/structure/shellrack, SOUTH, "take down")
USED_AT(/obj/structure/katana_stand, SOUTH, "take down")
USED_AT(/obj/structure/props/coatrack, FRONT_NONE, "take down")
USED_AT(/obj/structure/torch_stand, FRONT_WALL, "take down")
USED_AT(/obj/structure/painting_frame, FRONT_WALL, "take down")
USED_AT(/obj/structure/poster, FRONT_WALL, "take down")
USED_AT(/obj/structure/display_case, SOUTH, "lean in")
USED_AT(/obj/structure/bedsheetbin, FRONT_NONE, "lean in")
USED_AT(/obj/structure/cargo_hold, FRONT_NONE, "lean in")
USED_AT(/obj/structure/shopping_cart, FRONT_NONE, "lean in")
USED_AT(/obj/structure/wheelbarrow, FRONT_NONE, "lean in")
USED_AT(/obj/structure/table/carboot, FRONT_DIR, "lean in")
USED_AT(/obj/structure/table/nightstand, FRONT_DIR, "pull drawer")
USED_AT(/obj/structure/filingcabinet, SOUTH, "pull drawer")
USED_AT(/obj/structure/morgue, FRONT_DIR, "pull drawer")
USED_AT(/obj/structure/m_tray, FRONT_NONE, "press")
USED_AT(/obj/structure/c_tray, FRONT_NONE, "press")
USED_AT(/obj/structure/cremator, FRONT_DIR, "pull lever")
USED_AT(/obj/structure/safe, SOUTH, "turn knob")
USED_AT(/obj/structure/supply_crate, FRONT_NONE, "lift lid")
USED_AT(/obj/structure/anti_air_crate, FRONT_NONE, "lift lid")

// Cabinets and lockers have a door, crates and chests a lid.
USED_AT(/obj/structure/closet, SOUTH, "open door")
USED_AT(/obj/structure/closet/cabinet/ceiling, SOUTH, "take down")
USED_AT(/obj/structure/closet/cabinet/defibrillator, FRONT_WALL, "open door")
USED_AT(/obj/structure/closet/cabinet/extinguisher_cabinet, FRONT_WALL, "open door")
USED_AT(/obj/structure/closet/cabinet/first_aid, FRONT_WALL, "open door")
USED_AT(/obj/structure/closet/safe, SOUTH, "turn knob")
USED_AT(/obj/structure/closet/fridge/icecreamcooler, FRONT_NONE, "lift lid")
USED_AT(/obj/structure/closet/body_bag, FRONT_NONE, "put low")
USED_AT(/obj/structure/closet/coffin, FRONT_NONE, "lift lid")
USED_AT(/obj/structure/closet/old_coffin, FRONT_NONE, "lift lid")
USED_AT(/obj/structure/closet/hideout, FRONT_NONE, "reach")
USED_AT(/obj/structure/closet/crate, FRONT_NONE, "lift lid")
USED_AT(/obj/structure/closet/crate/bank_counter, SOUTH, "pull drawer")
USED_AT(/obj/structure/closet/crate/cart, FRONT_NONE, "lean in")
USED_AT(/obj/structure/closet/crate/cash_register, FRONT_DIR, "type")
USED_AT(/obj/structure/closet/crate/dumbwaiter, SOUTH, "open door")
USED_AT(/obj/structure/closet/crate/money_changer, FRONT_NONE, "reach")
USED_AT(/obj/structure/closet/crate/shipping_container, FRONT_NONE, "open door")
USED_AT(/obj/structure/closet/crate/travois, FRONT_NONE, "lean in")
USED_AT(/obj/structure/closet/crate/wall_mailbox, FRONT_WALL, "open door")
/obj/structure/closet/crate/put_act = "put low"
/obj/structure/storage_container/put_act = "put low"
/obj/structure/storage_container/rack/put_act = "put"
/obj/structure/storage_container/parts_cabinet/put_act = "put"
/obj/structure/closet/crate/bank_counter/put_act = "put"
/obj/structure/closet/crate/cash_register/put_act = "put"
/obj/structure/closet/crate/money_changer/put_act = "put"
/obj/structure/closet/crate/wall_mailbox/put_act = "post"

// ---- Desks, books and boards ----

USED_AT(/obj/structure/writing_desk, SOUTH, "leaf through")
USED_AT(/obj/structure/researchdesk, SOUTH, "leaf through")
USED_AT(/obj/structure/research_bench, SOUTH, "leaf through")
USED_AT(/obj/structure/practice_workshop_desk, SOUTH, "leaf through")
USED_AT(/obj/structure/yard_office, SOUTH, "leaf through")
USED_AT(/obj/structure/rail_warehouse, SOUTH, "leaf through")
USED_AT(/obj/structure/seabed_works, FRONT_DIR, "leaf through")
USED_AT(/obj/structure/exportbook, FRONT_NONE, "leaf through")
USED_AT(/obj/structure/camp_exportbook, FRONT_NONE, "leaf through")
USED_AT(/obj/structure/supplybook, FRONT_NONE, "leaf through")
USED_AT(/obj/structure/warehouse_book, FRONT_NONE, "leaf through")
USED_AT(/obj/structure/gladiator_ledger, FRONT_DIR, "leaf through")
USED_AT(/obj/structure/colony_charter, FRONT_NONE, "leaf through")
USED_AT(/obj/structure/voyage/boatswain_book, FRONT_NONE, "leaf through")
USED_AT(/obj/structure/voyage/quartermaster_book, FRONT_NONE, "leaf through")
USED_AT(/obj/structure/voyage/tablemap, FRONT_NONE, "lean in")
USED_AT(/obj/structure/noticeboard, FRONT_WALL, "read board")
USED_AT(/obj/structure/practice_lesson_board, FRONT_WALL, "read board")
USED_AT(/obj/structure/sea_bounty_board, FRONT_WALL, "read board")
USED_AT(/obj/structure/sea_office, FRONT_WALL, "read board")
USED_AT(/obj/structure/deep_crew_board, FRONT_WALL, "read board")
USED_AT(/obj/structure/station_console/rooms, FRONT_WALL, "read board")
USED_AT(/obj/structure/station_prop/map_display, FRONT_WALL, "read board")
USED_AT(/obj/structure/stockmarket, SOUTH, "read board")
USED_AT(/obj/structure/sign, FRONT_WALL, "read board")
USED_AT(/obj/structure/power_meter, FRONT_WALL, "read board")
USED_AT(/obj/structure/boundary_stone, FRONT_NONE, "lean in")
USED_AT(/obj/structure/easel, SOUTH, "work write")
/obj/structure/writing_desk/work_act = "write"
/obj/structure/researchdesk/work_act = "write"
/obj/structure/research_bench/work_act = "write"
/obj/structure/easel/work_act = "write"
USED_AT(/obj/structure/recruitment_station, SOUTH, "leaf through")
USED_AT(/obj/structure/freight_dispatcher, SOUTH, "leaf through")
/obj/structure/noticeboard/put_act = "press"

// ---- Slots and tills ----

USED_AT(/obj/structure/voting, FRONT_NONE, "post")
USED_AT(/obj/structure/betting_box, FRONT_NONE, "post")
USED_AT(/obj/structure/faith_offering_box, FRONT_NONE, "post")
USED_AT(/obj/structure/mailbox, FRONT_NONE, "lean in")
USED_AT(/obj/structure/redmailbox, SOUTH, "post")
USED_AT(/obj/structure/chute_inlet, SOUTH, "post")
USED_AT(/obj/structure/vending, SOUTH, "press")
USED_AT(/obj/machinery/slotmachine, SOUTH, "pull lever")
USED_AT(/obj/structure/props/slot_machine, SOUTH, "pull lever")
USED_AT(/obj/structure/roulette, FRONT_NONE, "dice")
/obj/structure/voting/put_act = "post"
/obj/structure/betting_box/put_act = "post"
/obj/structure/faith_offering_box/put_act = "post"
/obj/structure/mailbox/put_act = "post"
/obj/structure/redmailbox/put_act = "post"
/obj/structure/chute_inlet/put_act = "post"
/obj/structure/vending/put_act = "post"
/obj/machinery/slotmachine/put_act = "post"

// ---- Keyboards and consoles ----

USED_AT(/obj/structure/computer, FRONT_DIR, "type")
USED_AT(/obj/structure/modular_computer, FRONT_DIR, "type")
USED_AT(/obj/structure/props/computerprops, FRONT_DIR, "type")
USED_AT(/obj/structure/camera_console, FRONT_DIR, "type")
USED_AT(/obj/structure/cargo_console, SOUTH, "type")
USED_AT(/obj/structure/comms_console, FRONT_DIR, "type")
USED_AT(/obj/structure/department_console, FRONT_DIR, "type")
USED_AT(/obj/structure/id_console, SOUTH, "type")
USED_AT(/obj/structure/orbit_console, FRONT_DIR, "type")
USED_AT(/obj/structure/security_records, FRONT_DIR, "type")
USED_AT(/obj/structure/station_console, FRONT_DIR, "type")
USED_AT(/obj/structure/station_prop, FRONT_DIR, "type")
USED_AT(/obj/structure/survey_console, FRONT_DIR, "type")
USED_AT(/obj/structure/traffic_console, FRONT_DIR, "type")
USED_AT(/obj/structure/gladiator_control, FRONT_DIR, "type")
USED_AT(/obj/structure/submitter, FRONT_DIR, "type")
USED_AT(/obj/structure/control_tower, SOUTH, "type")
USED_AT(/obj/structure/chart_helm, SOUTH, "type")
USED_AT(/obj/structure/factory_monitor, SOUTH, "type")
USED_AT(/obj/structure/radar_station, SOUTH, "type")
USED_AT(/obj/structure/satellite_station, SOUTH, "type")
USED_AT(/obj/structure/vessel_radar, FRONT_DIR, "type")
USED_AT(/obj/structure/naval_cannon_control, SOUTH, "type")
USED_AT(/obj/structure/hull_sonar_station, FRONT_DIR, "type")
USED_AT(/obj/structure/orbital_battery, FRONT_DIR, "type")
USED_AT(/obj/structure/magic/wand_registration, FRONT_DIR, "type")
USED_AT(/obj/structure/telecom/terminal, FRONT_DIR, "type")
USED_AT(/obj/structure/teleprinter, SOUTH, "type")
USED_AT(/obj/structure/telex, SOUTH, "type")
USED_AT(/obj/structure/cipher_machine, SOUTH, "type")
USED_AT(/obj/structure/punch_assembler, FRONT_DIR, "type")
USED_AT(/obj/structure/research_analyser, SOUTH, "type")
USED_AT(/obj/structure/props/keyboard, SOUTH, "type")
USED_AT(/obj/structure/telegraph, FRONT_NONE, "tap key")
/obj/machinery/dnaforensics/work_act = "type"
/obj/structure/computer/work_act = "type"
/obj/structure/modular_computer/work_act = "type"

// ---- Buttons and switches ----

USED_AT(/obj/structure/button, FRONT_WALL, "press")
USED_AT(/obj/structure/elevator_button, FRONT_WALL, "press")
USED_AT(/obj/structure/lift_call, FRONT_WALL, "press")
USED_AT(/obj/structure/light_switch, FRONT_WALL, "press")
USED_AT(/obj/structure/airlock_panel, FRONT_WALL, "press")
USED_AT(/obj/structure/grid_panel, FRONT_WALL, "press")
USED_AT(/obj/structure/brig_timer, FRONT_WALL, "press")
USED_AT(/obj/structure/air_alarm, FRONT_WALL, "press")
USED_AT(/obj/structure/smart_sensor, FRONT_WALL, "press")
USED_AT(/obj/structure/smart_hub, SOUTH, "press")
USED_AT(/obj/structure/smart_hub/steward, FRONT_DIR, "press")
USED_AT(/obj/structure/emergency_lights, FRONT_NONE, "press")
USED_AT(/obj/structure/fax_machine, SOUTH, "press")
USED_AT(/obj/structure/radiorecorder, SOUTH, "press")
USED_AT(/obj/structure/patient_monitor, SOUTH, "press")
USED_AT(/obj/structure/late_medicine, FRONT_DIR, "press")
USED_AT(/obj/structure/chem_master, SOUTH, "press")
USED_AT(/obj/structure/chemical_dispenser, FRONT_DIR, "press")
USED_AT(/obj/structure/centrifuge, SOUTH, "press")
USED_AT(/obj/structure/grinder, SOUTH, "press")
USED_AT(/obj/structure/factory_fabricator, SOUTH, "press")
USED_AT(/obj/structure/fuelpump, SOUTH, "press")
USED_AT(/obj/structure/data_access_point, FRONT_NONE, "press")
USED_AT(/obj/structure/data_modem, SOUTH, "press")
USED_AT(/obj/structure/data_router, FRONT_DIR, "press")
USED_AT(/obj/structure/data_switch, SOUTH, "press")
USED_AT(/obj/structure/data_uplink, SOUTH, "press")
USED_AT(/obj/structure/rover_charger, SOUTH, "press")
USED_AT(/obj/structure/metal_detector, FRONT_NONE, "press")
USED_AT(/obj/structure/approach_beacon, FRONT_DIR, "press")
USED_AT(/obj/structure/battery, FRONT_NONE, "press")
USED_AT(/obj/structure/degaussing_coil, FRONT_NONE, "press")
USED_AT(/obj/structure/factory_arm, FRONT_NONE, "press")
USED_AT(/obj/structure/factory_drive, FRONT_NONE, "press")
USED_AT(/obj/structure/fluid_bottler, FRONT_NONE, "press")
USED_AT(/obj/structure/fluid_pump, FRONT_NONE, "press")
USED_AT(/obj/structure/ground_heat_pump, FRONT_NONE, "press")
USED_AT(/obj/structure/inductive_pad, FRONT_NONE, "press")
USED_AT(/obj/structure/power_point, FRONT_WALL, "press")
USED_AT(/obj/structure/sewer_pump, FRONT_NONE, "press")
USED_AT(/obj/structure/zero_g_lab, FRONT_NONE, "press")
USED_AT(/obj/machinery/cell_charger, SOUTH, "press")
USED_AT(/obj/structure/power_protection, FRONT_WALL, "open door")
USED_AT(/obj/structure/power_protection/breaker, FRONT_WALL, "press")

// ---- Knobs and dials ----

USED_AT(/obj/structure/TV, SOUTH, "turn knob")
USED_AT(/obj/structure/radio, FRONT_DIR, "turn knob")
USED_AT(/obj/structure/radio_jammer, SOUTH, "turn knob")
USED_AT(/obj/structure/pepelsibirsk_radio, SOUTH, "turn knob")
USED_AT(/obj/structure/telecom, SOUTH, "turn knob")
USED_AT(/obj/structure/hydrophone, SOUTH, "turn knob")
USED_AT(/obj/structure/synchroscope, SOUTH, "turn knob")
USED_AT(/obj/structure/train_token_instrument, SOUTH, "turn knob")
USED_AT(/obj/structure/train_catenary, FRONT_NONE, "turn knob")
USED_AT(/obj/structure/postwar_appliance, FRONT_DIR, "turn knob")
USED_AT(/obj/structure/postwar_appliance/dishwasher, FRONT_DIR, "open door")
USED_AT(/obj/structure/coolingfan, SOUTH, "turn knob")
USED_AT(/obj/structure/air_filter, FRONT_DIR, "turn knob")
USED_AT(/obj/structure/room_climate, FRONT_DIR, "turn knob")
USED_AT(/obj/structure/room_thermostat, FRONT_WALL, "turn knob")
USED_AT(/obj/structure/smart_thermostat, FRONT_WALL, "turn knob")
USED_AT(/obj/structure/smart_heater, SOUTH, "turn knob")
USED_AT(/obj/structure/smart_speaker, FRONT_NONE, "press")
USED_AT(/obj/structure/life_support, SOUTH, "turn knob")
USED_AT(/obj/structure/reactor_desk, FRONT_DIR, "turn knob")
USED_AT(/obj/structure/floodlight, FRONT_NONE, "turn knob")
USED_AT(/obj/structure/searchlight, FRONT_NONE, "turn knob")
USED_AT(/obj/structure/wallclock, SOUTH, "turn knob")
USED_AT(/obj/structure/tower_clock, SOUTH, "turn knob")
USED_AT(/obj/structure/gas_lamp, FRONT_NONE, "turn knob")
USED_AT(/obj/structure/lamp, FRONT_NONE, "turn knob")
USED_AT(/obj/structure/light_fixture, FRONT_NONE, "turn knob")
USED_AT(/obj/structure/iv_drip, FRONT_NONE, "turn knob")
USED_AT(/obj/structure/distillery, FRONT_NONE, "turn knob")
USED_AT(/obj/structure/lab_distillery, FRONT_NONE, "turn knob")

// ---- Wheels, cranks, pumps, ropes and levers ----

USED_AT(/obj/structure/fluid_pipe/valve, FRONT_NONE, "turn wheel")
USED_AT(/obj/structure/train_tank_valve, FRONT_NONE, "turn wheel")
USED_AT(/obj/structure/train_brake_wheel, FRONT_NONE, "turn wheel")
USED_AT(/obj/structure/station_prop/valve, FRONT_NONE, "turn wheel")
USED_AT(/obj/structure/steam_boiler, SOUTH, "turn wheel")
USED_AT(/obj/structure/sluice_gate, FRONT_NONE, "turn wheel")
USED_AT(/obj/structure/gas_blending_panel, SOUTH, "turn wheel")
USED_AT(/obj/structure/recompression_chamber, SOUTH, "turn wheel")
USED_AT(/obj/structure/saturation_chamber, SOUTH, "turn wheel")
USED_AT(/obj/structure/hull_dive_station, FRONT_DIR, "turn wheel")
USED_AT(/obj/structure/hull_gunnery_station, FRONT_DIR, "turn wheel")
USED_AT(/obj/structure/hull_tiller, FRONT_NONE, "turn wheel")
USED_AT(/obj/structure/raider_helm, FRONT_DIR, "turn wheel")
USED_AT(/obj/structure/train_raid_helm, FRONT_DIR, "turn wheel")
USED_AT(/obj/structure/deck_hatch, FRONT_NONE, "turn wheel")
USED_AT(/obj/structure/airship_helm, FRONT_NONE, "turn wheel")
USED_AT(/obj/structure/vessel_helm, FRONT_NONE, "turn wheel")
USED_AT(/obj/structure/hydraulic_monitor, FRONT_NONE, "turn wheel")
USED_AT(/obj/structure/refinery, FRONT_NONE, "turn wheel")
USED_AT(/obj/structure/heavy_water_plant, FRONT_NONE, "turn wheel")
USED_AT(/obj/structure/coal_liquefaction, FRONT_NONE, "turn wheel")
USED_AT(/obj/structure/gas_compressor, FRONT_NONE, "turn wheel")
USED_AT(/obj/structure/train_turntable, FRONT_NONE, "work crank")
USED_AT(/obj/structure/fire_hydrant, FRONT_NONE, "turn wheel")
USED_AT(/obj/structure/air_raid_siren, FRONT_NONE, "work crank")
USED_AT(/obj/structure/castle_winch, FRONT_NONE, "work crank")
USED_AT(/obj/structure/strait_winch, FRONT_NONE, "work crank")
USED_AT(/obj/structure/hull_capstan, FRONT_NONE, "work crank")
USED_AT(/obj/structure/voyage/anchor_capstan, FRONT_NONE, "work crank")
USED_AT(/obj/structure/lifeboat_davit, FRONT_NONE, "work crank")
USED_AT(/obj/structure/well_fitting/windlass, FRONT_NONE, "work crank")
USED_AT(/obj/structure/water_lift, FRONT_NONE, "work crank")
USED_AT(/obj/structure/water_lift/shaduf, FRONT_NONE, "pull rope")
USED_AT(/obj/structure/turnspit, FRONT_NONE, "work crank")
USED_AT(/obj/structure/mill, FRONT_NONE, "work crank")
USED_AT(/obj/structure/meat_grinder, FRONT_NONE, "work crank")
USED_AT(/obj/structure/honey_extractor, FRONT_NONE, "work crank")
USED_AT(/obj/structure/tanning_drum, FRONT_NONE, "work crank")
USED_AT(/obj/structure/civ_generator/portable_crank, FRONT_NONE, "work crank")
USED_AT(/obj/structure/cellar_pump, FRONT_NONE, "pump handle")
USED_AT(/obj/structure/fire_pump, FRONT_NONE, "pump handle")
USED_AT(/obj/structure/diving_air_pump, FRONT_NONE, "pump handle")
USED_AT(/obj/structure/well_fitting/pump, FRONT_NONE, "pump handle")
USED_AT(/obj/structure/bell, FRONT_NONE, "pull rope")
USED_AT(/obj/structure/bell_stand, FRONT_NONE, "pull rope")
USED_AT(/obj/structure/voyage/shipbell, FRONT_NONE, "pull rope")
USED_AT(/obj/structure/mechanism/pull_cord, FRONT_NONE, "pull rope")
USED_AT(/obj/structure/semaphore_tower, FRONT_NONE, "pull rope")
USED_AT(/obj/structure/rail_water, FRONT_NONE, "pull rope")
USED_AT(/obj/structure/train_lever_frame, SOUTH, "pull lever")
USED_AT(/obj/structure/container_crane, FRONT_NONE, "pull lever")
USED_AT(/obj/structure/drill, FRONT_NONE, "pull lever")
USED_AT(/obj/structure/oil_derrick, FRONT_NONE, "pull lever")
USED_AT(/obj/structure/railway_gun_brace, FRONT_NONE, "pull lever")
USED_AT(/obj/structure/transport_lever, FRONT_NONE, "pull lever")
USED_AT(/obj/structure/civ_generator, FRONT_NONE, "pull lever")
USED_AT(/obj/machinery/conveyor_switch, FRONT_NONE, "pull lever")
/obj/structure/boat_spawn_lever/touch_act = "pull lever"
/obj/structure/castle_trap_lever/touch_act = "pull lever"
/obj/structure/gem_lever/touch_act = "pull lever"
/obj/structure/mechanism/lever/touch_act = "pull lever"
/obj/structure/moldymen_lever/touch_act = "pull lever"
/obj/structure/train_lever/touch_act = "pull lever"
/obj/structure/train_hopper_lever/touch_act = "pull lever"
/obj/structure/vessel_lever/touch_act = "pull lever"
/obj/structure/voyage/lever/touch_act = "pull lever"
/obj/structure/vehicle_lever_board/touch_act = "pull lever"
/obj/structure/gatecontrol/touch_act = "pull lever"
/obj/structure/power_protection/line_switch/touch_act = "pull lever"
/obj/structure/gong/put_act = "beat"
/obj/structure/bell/work_act = "pull rope"
/obj/structure/mill/work_act = "crank"
/obj/structure/turnspit/work_act = "crank"
/obj/structure/cellar_pump/work_act = "pump handle"
/obj/structure/fire_pump/work_act = "pump handle"
/obj/structure/well_fitting/pump/work_act = "pump handle"
/obj/structure/diving_air_pump/work_act = "pump handle"
/obj/structure/well_fitting/windlass/work_act = "crank"

// ---- Fire and cooking ----

USED_AT(/obj/structure/oven, SOUTH, "open door")
USED_AT(/obj/structure/oven/fireplace, FRONT_NONE, "stoke")
USED_AT(/obj/structure/oven/grill, FRONT_NONE, "stoke")
USED_AT(/obj/structure/oven/fryer, SOUTH, "turn knob")
USED_AT(/obj/structure/oven/griddle, SOUTH, "turn knob")
USED_AT(/obj/structure/oven/stove, SOUTH, "turn knob")
USED_AT(/obj/structure/oven/microwave, FRONT_DIR, "press")
USED_AT(/obj/structure/brazier, FRONT_NONE, "stoke")
USED_AT(/obj/structure/brazier/potbellystove, SOUTH, "stoke")
USED_AT(/obj/structure/fireplace_portal, SOUTH, "stoke")
USED_AT(/obj/structure/furnace, SOUTH, "stoke")
USED_AT(/obj/structure/heatsource, SOUTH, "stoke")
USED_AT(/obj/structure/charcoal_clamp, FRONT_NONE, "stoke")
USED_AT(/obj/structure/steel_works, SOUTH, "stoke")
USED_AT(/obj/structure/molding_box, FRONT_NONE, "lean in")
USED_AT(/obj/structure/tatara, FRONT_NONE, "stoke")
USED_AT(/obj/structure/props/stove, SOUTH, "turn knob")
USED_AT(/obj/structure/pot, FRONT_NONE, "work stir")
USED_AT(/obj/structure/cutting_board, FRONT_NONE, "lean in")
USED_AT(/obj/structure/feast_mat, FRONT_NONE, "put low")
USED_AT(/obj/structure/reagent_dispensers/rendering_kettle, FRONT_NONE, "work stir")
USED_AT(/obj/structure/boiling_oil, FRONT_NONE, "work stir")
USED_AT(/obj/structure/dehydrator, SOUTH, "open door")
USED_AT(/obj/structure/kitchenspike, FRONT_NONE, "take down")
USED_AT(/obj/structure/station_prop/galley, FRONT_DIR, "open door")
/obj/structure/furnace/work_act = "stoke"
/obj/structure/heatsource/work_act = "stoke"
/obj/structure/steel_works/work_act = "stoke"
/obj/structure/pot/work_act = "stir"
/obj/structure/oven/work_act = "stir"
/obj/structure/cutting_board/work_act = "slice"
/obj/structure/kitchenspike/work_act = "slice"
/obj/structure/canner/work_act = "press down"

// ---- Water ----

USED_AT(/obj/structure/sink, FRONT_WALL, "wash")
USED_AT(/obj/structure/sink/puddle, FRONT_NONE, "cup hands")
USED_AT(/obj/structure/sink/well, FRONT_NONE, "lean in")
USED_AT(/obj/structure/sink/aqueduct_fountain, FRONT_NONE, "cup hands")
USED_AT(/obj/structure/washbasin, FRONT_NONE, "wash")
USED_AT(/obj/structure/fountain, FRONT_NONE, "cup hands")
USED_AT(/obj/structure/aqueduct_bath, FRONT_NONE, "cup hands")
USED_AT(/obj/structure/reagent_dispensers, FRONT_NONE, "lean in")
USED_AT(/obj/structure/reagent_dispensers/fountain, SOUTH, "cup hands")
USED_AT(/obj/structure/water_tap, FRONT_DIR, "turn knob")
USED_AT(/obj/structure/water_tap/trough, FRONT_NONE, "cup hands")
USED_AT(/obj/structure/shower, FRONT_DIR, "turn knob")
USED_AT(/obj/structure/shower/bathtub, FRONT_NONE, "lean in")
USED_AT(/obj/structure/props/bathtub, FRONT_NONE, "lean in")
USED_AT(/obj/structure/toilet, FRONT_DIR, "lift seat")
USED_AT(/obj/structure/toilet/pit_latrine, FRONT_NONE, "lean in")
USED_AT(/obj/structure/toilet/outhouse, SOUTH, "open door")
USED_AT(/obj/structure/urinal, FRONT_WALL, "press")
USED_AT(/obj/structure/mirror, FRONT_WALL, "preen")
USED_AT(/obj/machinery/washing_machine, SOUTH, "open door")
/obj/structure/sink/work_act = "scrub"
/obj/structure/washbasin/work_act = "scrub"
/obj/structure/kanna_channel/work_act = "scrub"

// ---- Benches ----

USED_AT(/obj/structure/component_workbench, SOUTH, "lean in")
USED_AT(/obj/structure/gunbench, SOUTH, "lean in")
USED_AT(/obj/structure/reaction_bench, SOUTH, "lean in")
USED_AT(/obj/structure/magic/wand_assembly_bench, SOUTH, "lean in")
USED_AT(/obj/structure/hemp_dressing_bench, FRONT_NONE, "scrape hide")
USED_AT(/obj/structure/flax_comb, FRONT_NONE, "scrape hide")
USED_AT(/obj/structure/bakelizer, SOUTH, "press down")
USED_AT(/obj/structure/printingpress, FRONT_NONE, "press down")
USED_AT(/obj/structure/money_printer, SOUTH, "press down")
USED_AT(/obj/structure/plating_bath, FRONT_NONE, "lean in")
USED_AT(/obj/structure/quench_tub, FRONT_NONE, "lean in")
USED_AT(/obj/structure/gilding_dish, FRONT_NONE, "lean in")
USED_AT(/obj/structure/silkworm_tray, FRONT_NONE, "lean in")
USED_AT(/obj/structure/hydroponics_tray, FRONT_NONE, "lean in")
USED_AT(/obj/structure/plant_pot, FRONT_NONE, "lean in")
USED_AT(/obj/structure/frog_terrarium, FRONT_NONE, "lean in")
USED_AT(/obj/structure/fishing_cage, FRONT_NONE, "lean in")
USED_AT(/obj/structure/beehive, FRONT_NONE, "lift lid")
USED_AT(/obj/structure/kept_hive, FRONT_NONE, "lift lid")
USED_AT(/obj/structure/snake_box, FRONT_NONE, "lift lid")
USED_AT(/obj/machinery/microscope, SOUTH, "peer")
USED_AT(/obj/machinery/dnaforensics, SOUTH, "type")
USED_AT(/obj/structure/loom, SOUTH, "lean in")
USED_AT(/obj/structure/spinning, SOUTH, "lean in")
USED_AT(/obj/structure/hot_press, SOUTH, "lean in")
USED_AT(/obj/structure/workshop_machine, FRONT_NONE, "lean in")
USED_AT(/obj/structure/workshop_machine/hopper/power_loom, SOUTH, "press")
USED_AT(/obj/structure/workshop_machine/sewing_machine, FRONT_DIR, "lean in")
/obj/structure/loom/work_act = "weave"
/obj/structure/spinning/work_act = "spin thread"
/obj/structure/cotton_gin/work_act = "crank"
/obj/structure/flax_comb/work_act = "scrape hide"
/obj/structure/hemp_dressing_bench/work_act = "scrape hide"
/obj/structure/converter/tanning/work_act = "scrape hide"
/obj/structure/ropewalk/work_act = "haul"
/obj/structure/printingpress/work_act = "press down"
/obj/structure/money_printer/work_act = "press down"
/obj/structure/bakelizer/work_act = "press down"
/obj/structure/hot_press/work_act = "press down"
/obj/structure/repair/grindstone/work_act = "grind"
/obj/structure/lapping_wheel/work_act = "grind"
/obj/structure/sawmill/work_act = "saw"
/obj/structure/compost/work_act = "dig"
/obj/structure/repair/workbench/work_act = "hammer"
/obj/structure/repair/gun/work_act = "wrench"
/obj/structure/converter/retting_trough/work_act = "stir"
/obj/structure/converter/acid_bath/work_act = "stir"
/obj/structure/workshop_machine/bellows/work_act = "pump handle"
/obj/structure/workshop_machine/cement_mixer/work_act = "crank"
/obj/structure/workshop_machine/fitting/work_act = "press down"
/obj/structure/workshop_machine/hopper/power_loom/work_act = "weave"
/obj/structure/workshop_machine/masons_saw/work_act = "saw"
/obj/structure/workshop_machine/potters_wheel/work_act = "stir"
/obj/structure/workshop_machine/rolling_mill/work_act = "crank"
/obj/structure/workshop_machine/shear_legs/work_act = "haul"
/obj/structure/workshop_machine/trip_hammer/work_act = "hammer"
/obj/structure/workshop_machine/sewing_machine/work_act = "sew"
/obj/structure/workshop_machine/lathe/work_act = "turn wheel"
/obj/structure/workshop_machine/wire_bench/work_act = "haul"
/obj/structure/workshop_machine/brick_bench/work_act = "press down"
/obj/structure/workshop_machine/amalgam_press/work_act = "press down"
/obj/machinery/microscope/work_act = "peer"

// ---- Altars, graves and things to look at ----

USED_AT(/obj/structure/altar, FRONT_NONE, "bow head")
USED_AT(/obj/structure/religious, FRONT_NONE, "bow head")
USED_AT(/obj/structure/cross, FRONT_NONE, "bow head")
USED_AT(/obj/structure/sundial, FRONT_NONE, "lean in")
USED_AT(/obj/structure/water_clock, FRONT_NONE, "lean in")
USED_AT(/obj/structure/fluid_meter, FRONT_NONE, "lean in")
USED_AT(/obj/structure/river_gauge, FRONT_NONE, "lean in")
USED_AT(/obj/structure/weather_instrument, FRONT_NONE, "lean in")
USED_AT(/obj/structure/hull_periscope, FRONT_NONE, "peer")
USED_AT(/obj/structure/gun_director, FRONT_NONE, "peer")
USED_AT(/obj/structure/voyage/sextant, FRONT_NONE, "peer")
USED_AT(/obj/structure/voyage/voicepipe, FRONT_NONE, "lean in")
USED_AT(/obj/structure/curtain, FRONT_NONE, "draw curtain")
USED_AT(/obj/structure/npc_vendor, FRONT_NONE, "give")
/obj/structure/altar/work_act = "pray"
/obj/structure/curtain/put_act = null
/obj/structure/npc_vendor/put_act = "give"

// Somebody who stands about before a fire holds their hands out to it (limb_idle() in limb_use.dm).

/// Returns TRUE while this is a fire people warm their hands at.
/obj/proc/warms_hands()
	return FALSE

/obj/structure/oven/fireplace/warms_hands()
	return on

/obj/structure/oven/woodstove/warms_hands()
	return on

/obj/structure/brazier/warms_hands()
	return on
