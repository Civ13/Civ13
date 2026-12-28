// ============================================================
// Research Tree - working demonstrations for late capstones (Val, 2026-11-12)
// ------------------------------------------------------------
// On book-research worlds the late era capstones are no longer finished by
// handing a part to the bench (a tool handle for Steam Power, a cable coil for
// Electricity...). The chapter needs a demonstration instead: the machine
// running in the world, watched for a while by someone who knows the
// groundwork and writes down what they see.
// - Record it with "Record a Demonstration" on a sheet of paper or parchment
//   (it becomes demonstration notes; use them on the bench) or straight into
//   an ordinary book.
// - The machine usually needs the very chapter it proves, so once a book holds
//   half of the chapter, whoever carries it can build a crude experimental
//   version. It is unreliable, can fail during a demonstration, and falls
//   apart after a while.
// Bench study is still needed; the demonstration replaces only the prototype.
// - Some demonstrations are trials with an end (docs/1903-to-1943-industrial-bridge.md):
//   a plane must also land intact, a convoy must cover its distance. The
//   recorder rides along, since they must stay within DEMO_RANGE. A solo
//   pilot or driver may record their own trial as a log, with the paper or
//   book in their free hand and a pen anywhere on them.
// ============================================================

#define DEMO_TEXT 1
#define DEMO_SECONDS 2
#define DEMO_KIT 3
#define DEMO_NEEDS 4
// How near the recorder must stay to the machine.
#define DEMO_RANGE 3
// One check of the machine every this many deciseconds.
#define DEMO_STEP 50
// Share of the chapter a carried book needs before experimental builds.
#define DEMO_KIT_SHARE 0.5
// Experimental machines fall apart after this long (deciseconds): real time,
// or for a build that wears by use (a plane) time in use.
#define EXPERIMENTAL_LIFETIME 12000
// How often a build that wears by use counts its use (deciseconds).
#define EXPERIMENTAL_USE_TICK 100
// Chance per check that an experimental machine fails during a demonstration.
#define EXPERIMENTAL_MISHAP_CHANCE 4
// A trial with an end (landing, distance) gets this many more checks to reach it.
#define DEMO_TRIAL_EXTRA_STEPS 60
// Tiles a supply convoy must cover for Mechanized Warfare.
#define DEMO_CONVOY_TILES 100
// Seconds of flight a plane must have fuel for beyond the watching time, to come in and land.
#define DEMO_FLIGHT_LANDING_SECONDS 15
// What a trial's end check says.
#define DEMO_TRIAL_WAIT 0
#define DEMO_TRIAL_DONE 1
#define DEMO_TRIAL_FAILED 2

// node id => list(what to do, seconds to watch, types the experimental kit
// allows, every type the demonstration needs built). A needed type must come
// from an earlier subject or be in the kit list: tests/late_research checks
// no demonstration needs the subject it proves (Val, 2026-11-18).
var/global/list/capstone_demonstrations = capstone_demonstrations_table()
/// Returns the table of capstone demonstrations by research node.
/proc/capstone_demonstrations_table()
	return list(
	"steam_power" = list("Keep a steam engine running for a minute", 60, list(/obj/structure/engine/external/steam), list(/obj/structure/engine/external/steam)),
	"electricity" = list("Keep an electric lamp lit from an engine or generator for a minute", 60, list(/obj/structure/lamp/lamp_small, /obj/structure/lamp/lamppost_small), list(/obj/structure/lamp/lamp_small, /obj/structure/engine/external/steam)),
	"powered_flight" = list("Keep a fueled light plane in the air for a minute, then land it intact; ride in it to record, or keep a log as its pilot", 60, list(/obj/structure/vehicleparts/axis/aircraft/airframe, /obj/structure/vehicleparts/frame/car/aircraft/section, /obj/structure/bed/chair/drivers/aircraft/loose), list(/obj/structure/vehicleparts/axis/aircraft/airframe, /obj/structure/vehicleparts/frame/car/aircraft/section, /obj/structure/bed/chair/drivers/aircraft/loose, /obj/item/weapon/reagent_containers/glass/barrel/fueltank/small, /obj/structure/vehicleparts/movement)),
	"mechanized_war" = list("Drive a fueled motor vehicle carrying a loaded crate [DEMO_CONVOY_TILES] tiles; ride in it to record, or keep a log as its driver", 30, list(), list(/obj/structure/vehicleparts/axis/car, /obj/structure/vehicleparts/frame, /obj/structure/vehicleparts/movement, /obj/structure/bed/chair/drivers/car, /obj/item/weapon/reagent_containers/glass/barrel/fueltank/small, /obj/structure/closet/crate)),
	"nuclear_power" = list("Keep a reactor core making heat, below its scram temperature, for three minutes", 180, list(), list(/obj/structure/reactor_core/graphite_pile, /obj/item/reactor_fuel_element/natural_slug)),
	"digital_computing" = list("Keep a computerized fabricator running for a minute", 60, list(/obj/structure/factory_fabricator/computerized), list(/obj/structure/factory_fabricator/computerized)),
	"digital_networks" = list("Keep a mobile phone call connected through a cell tower for a minute", 60, list(), list(/obj/item/weapon/telephone/mobile, /obj/structure/cell_tower)))

/// Returns the inventory items directly listed for the working demonstrations.
/proc/capstone_demonstration_supplies()
	var/list/supplies = list()
	for (var/node_id in capstone_demonstrations)
		var/list/D = capstone_demonstrations[node_id]
		for (var/typepath in D[DEMO_NEEDS])
			if (ispath(typepath, /obj/item))
				supplies |= typepath
	return supplies

/// Returns the demonstration needed for node_id, or null if none or book research is off.
/proc/node_demonstration(node_id)
	if (!map || !map.book_research_enabled() || !istext(node_id))
		return null
	return capstone_demonstrations[node_id]

/// Returns TRUE when node_id needs a demonstration.
/proc/node_needs_demonstration(node_id)
	return node_demonstration(node_id) ? TRUE : FALSE

// What a capstone still needs besides study, for the research windows.
/// Returns the label describing the prototype a research node needs.
/proc/prototype_need_label(datum/research_node/N)
	if (!N)
		return "A working prototype"
	if (node_needs_demonstration(N.id))
		// The machine usually needs this very chapter, so say how to get one
		// (Val, 2026-11-18: "Keep a steam engine running" read as circular).
		var/kit = demonstration_kit_name(N.id)
		var/kit_text = kit ? "once the book holds half the chapter, whoever carries it can build a crude experimental [kit] for this; " : ""
		return "A demonstration: [demonstration_text(N.id)] ([kit_text]record it with Record a Demonstration on paper or parchment and use the notes on the bench, or record it straight into the book)"
	if (capstone_bill_replaces_prototype(N.id))
		return "Its bill of materials delivered to the bench, in place of a prototype"
	var/pname = N.prototype_display_name()
	return "A working [pname ? pname : "prototype"] used on the bench"

// The machine an experimental build makes for node_id's demonstration, or null.
/// Returns the name of the kit a demonstration of node_id needs, or null.
/proc/demonstration_kit_name(node_id)
	var/list/D = capstone_demonstrations[node_id]
	if (!D)
		return null
	var/list/kit = D[DEMO_KIT]
	if (!kit.len)
		return null
	if (node_id == "powered_flight")
		return "light plane (airframe controls, airframe sections and a pilot's seat)"
	var/atom/first = kit[1]
	return "[initial(first.name)]"

// Crafting hint for a machine an experimental build allows, while H knows the
// groundwork but carries no book half written: null when it does not apply.
/// Returns a hint to H about the demonstration kit needed to build the result, or null.
/proc/demonstration_kit_hint(mob/living/human/H, result_path_string)
	if (!istype(H) || !map || !map.book_research_enabled())
		return null
	var/path = text2path("[result_path_string]")
	if (!path)
		return null
	for (var/node_id in capstone_demonstrations)
		var/list/D = capstone_demonstrations[node_id]
		if (!(path in D[DEMO_KIT]) || H.knows_recipe_node(node_id) || !H.knows_research_prereqs(node_id))
			continue
		var/datum/research_node/N = get_research_node(node_id)
		return "Carry a book with half the [N.name] chapter written to build an experimental one"
	return null

/// Returns the description of the demonstration for node_id, or null.
/proc/demonstration_text(node_id)
	var/list/D = capstone_demonstrations[node_id]
	return D ? D[DEMO_TEXT] : null

/obj/structure
	var/experimental_node = null // capstone this crude experimental build was made for
	var/experimental_expires = 0 // world.realtime it falls apart at
	var/experimental_use_left = 0 // deciseconds of use left, for a build that wears by use

/obj/item/weapon/paper
	var/demonstration_node = null // capstone these notes record a demonstration of

// ---------- Is the machine running? ----------

// Phones near the recorder, on the ground or in someone's hands.
/// Returns the list of mobile phones in range of H, held or lying about.
/proc/demonstration_nearby_phones(mob/living/human/H)
	var/list/phones = list()
	for (var/obj/item/weapon/telephone/mobile/P in range(DEMO_RANGE, H))
		phones |= P
	for (var/mob/living/human/M in range(DEMO_RANGE, H))
		for (var/obj/item/weapon/telephone/mobile/P in list(M.l_hand, M.r_hand))
			phones |= P
	return phones

/// Returns TRUE when machine A is running as the demonstration of node_id requires.
/proc/demonstration_machine_running(node_id, atom/A)
	if (!A || QDELETED(A))
		return FALSE
	switch (node_id)
		if ("steam_power")
			var/obj/structure/engine/external/steam/E = A
			return istype(E) && E.on && !E.broken
		if ("electricity")
			var/obj/structure/lamp/L = A
			return istype(L) && L.on && L.powerneeded && L.powersource && !L.lamp_broken
		if ("nuclear_power")
			var/obj/structure/reactor_core/R = A
			return istype(R) && !R.melted && R.power > 0 && R.core_temp < 60
		if ("digital_computing")
			var/obj/structure/factory_fabricator/computerized/F = A
			return istype(F) && F.fab_status == "running"
		if ("digital_networks")
			var/obj/item/weapon/telephone/mobile/P = A
			return istype(P) && P.connected && P.wireless
		if ("powered_flight")
			var/obj/structure/vehicleparts/axis/aircraft/plane = A
			return istype(plane) && plane.airborne() && demonstration_engine_fueled(plane)
		if ("mechanized_war")
			var/obj/structure/vehicleparts/axis/V = A
			return demonstration_motor_vehicle(V) && demonstration_engine_fueled(V) && demonstration_loaded_crate(V)
	return FALSE

// The vehicle's engine is a running internal combustion engine with fuel in its tank.
/// Returns TRUE when vehicle V has a running engine with fuel in its tank.
/proc/demonstration_engine_fueled(obj/structure/vehicleparts/axis/V)
	if (!istype(V) || QDELETED(V))
		return FALSE
	var/obj/structure/engine/internal/E = V.engine
	return istype(E) && E.on && E.fueltank && E.fueltank.reagents && E.fueltank.reagents.total_volume > 0

// A land vehicle with an engine: not a plane, boat or ship.
/// Returns TRUE when V is a motor vehicle with an internal combustion engine.
/proc/demonstration_motor_vehicle(obj/structure/vehicleparts/axis/V)
	if (!istype(V) || QDELETED(V) || istype(V, /obj/structure/vehicleparts/axis/aircraft) || istype(V, /obj/structure/vehicleparts/axis/ship) || istype(V, /obj/structure/vehicleparts/axis/boat))
		return FALSE
	return istype(V.engine, /obj/structure/engine/internal)

// A crate with something in it rides on V.
/// Returns TRUE when vehicle V is carrying a crate that holds something.
/proc/demonstration_loaded_crate(obj/structure/vehicleparts/axis/V)
	if (!istype(V))
		return FALSE
	for (var/obj/structure/closet/crate/C in V.transporting)
		if (!QDELETED(C) && C.contents.len)
			return TRUE
	return FALSE

// Vehicles with a frame within DEMO_RANGE of H.
/// Returns the list of vehicles in range of H.
/proc/demonstration_nearby_vehicles(mob/living/human/H)
	var/list/found = list()
	for (var/obj/structure/vehicleparts/frame/F in range(DEMO_RANGE, get_turf(H)))
		if (F.axis && !QDELETED(F.axis))
			found |= F.axis
	return found

// ---------- Trials with an end ----------

// The recorder of a vehicle trial rides in the vehicle, so moving with it
// must not end the notes (do_reading stops on any move).
/// Returns TRUE when the demonstration for node_id has the observer ride along.
/proc/demonstration_rides_along(node_id)
	return node_id == "powered_flight" || node_id == "mechanized_war"

// A solo pilot or driver records their own trial as a log (Val, 2026-12-02):
// the paper or book in their free hand, the pen anywhere on them.
// The vehicle's driver record can lag behind its pilot (a world reload or a
// crossing restores the seat and the controls without it), so the seat they
// are buckled into and the controls in their hand count too.
/// Returns TRUE when H is at the controls of vehicle machine.
/proc/demonstration_driven_by(atom/machine, mob/living/human/H)
	var/obj/structure/vehicleparts/axis/V = machine
	if (!istype(V) || QDELETED(V) || !istype(H))
		return FALSE
	if (V.driver == H)
		return TRUE
	var/obj/structure/bed/chair/drivers/D = H.buckled
	if (istype(D) && D.buckled_mob == H && D.seat_axis() == V)
		return TRUE
	for (var/obj/item/vehicleparts/wheel/modular/W in list(H.l_hand, H.r_hand))
		if (W.control && W.control.axis == V)
			return TRUE
	return FALSE

/// Returns TRUE when H is at the controls of a vehicle within demonstration range.
/proc/demonstration_log_keeper(mob/living/human/H)
	var/obj/structure/bed/chair/drivers/D = istype(H) ? H.buckled : null
	if (istype(D) && demonstration_driven_by(D.seat_axis(), H))
		return TRUE
	for (var/obj/structure/vehicleparts/axis/V in demonstration_nearby_vehicles(H))
		if (demonstration_driven_by(V, H))
			return TRUE
	return FALSE

/// Returns a pen or pencil anywhere on this mob, held or carried, or null.
/mob/living/human/proc/carried_writing_pen()
	. = held_writing_pen()
	if (.)
		return
	for (var/obj/item/weapon/pen/P in GetAllContents())
		return P
	return null

// A pilot keeping the log flies with the other hand: taking the controls,
// throttling or climbing swaps the active hand, which must not end the
// notes. The log in hand is checked after each step (demonstration_stop_reason()).
/// Waits one demonstration step for H. Returns FALSE when interrupted or too dark to read.
/proc/demonstration_ride_wait(mob/living/human/H)
	if (!istype(H) || H.too_dark_to_read())
		return FALSE
	return do_after(H, DEMO_STEP, null, FALSE, FALSE, INCAPACITATION_DEFAULT, TRUE)

// Called each check while a demonstration is recorded: notes progress.
/// Records one step of a demonstration trial, tracking distance moved by machine.
/proc/demonstration_trial_step(node_id, atom/machine, list/trial)
	// A plane being recorded holds back from flying on over the edge (aircraft_edge.dm).
	var/obj/structure/vehicleparts/axis/aircraft/plane = machine
	if (node_id == "powered_flight" && istype(plane))
		plane.demo_recording_until = world.time + DEMO_STEP * 2
	if (node_id != "mechanized_war" || !islist(trial))
		return
	var/turf/T = get_turf(machine)
	var/turf/last = trial["at"]
	if (T && istype(last) && T.z == last.z)
		trial["tiles"] = (trial["tiles"] || 0) + get_dist(T, last)
	trial["at"] = T

// Once the watching time is up: has the trial ended well, badly, or not yet?
/// Returns the result of a demonstration trial for node_id: success, failure or still going.
/proc/demonstration_trial_result(node_id, atom/machine, list/trial)
	switch (node_id)
		if ("powered_flight")
			var/obj/structure/vehicleparts/axis/aircraft/plane = machine
			if (!istype(plane) || QDELETED(plane))
				return DEMO_TRIAL_FAILED
			if (plane.airborne())
				return DEMO_TRIAL_WAIT
			// crash_land() breaks the wheels; a landing leaves them whole.
			for (var/obj/structure/vehicleparts/movement/W in plane.wheels)
				if (W.broken)
					return DEMO_TRIAL_FAILED
			return DEMO_TRIAL_DONE
		if ("mechanized_war")
			return (trial && trial["tiles"] >= DEMO_CONVOY_TILES) ? DEMO_TRIAL_DONE : DEMO_TRIAL_WAIT
	return DEMO_TRIAL_DONE

// While a trial runs past its watching time: is it still going? A plane may
// be coming in to land; a convoy must keep its engine, fuel and cargo.
/// Returns TRUE when the demonstration trial of node_id is still going on machine.
/proc/demonstration_trial_going(node_id, atom/machine)
	if (!machine || QDELETED(machine))
		return FALSE
	if (node_id == "powered_flight")
		var/obj/structure/vehicleparts/axis/aircraft/plane = machine
		return istype(plane) && (!plane.airborne() || demonstration_engine_fueled(plane))
	return demonstration_machine_running(node_id, machine)

// Vehicle trials: the controls (the axis) can sit anywhere in the airframe or
// hull, so how far the recorder is counts to the nearest part of the vehicle.
/// Returns the distance in tiles from H to machine, or to the nearest frame of a vehicle.
/proc/demonstration_distance(mob/living/human/H, atom/machine)
	var/turf/here = get_turf(H)
	var/turf/there = get_turf(machine)
	if (!here || !there)
		return INFINITY
	. = get_dist(here, there)
	var/obj/structure/vehicleparts/axis/V = machine
	if (istype(V))
		for (var/obj/structure/vehicleparts/frame/F in V.components)
			var/turf/T = get_turf(F)
			if (T && T.z == here.z)
				. = min(., get_dist(here, T))

// Why the recording of node_id has to stop now, or null while it can go on.
// running_check is the trial's own test: running for the watching time, still
// going while it runs on to its end.
/// Returns the warning that ends H's recording of node_id on machine with carrier, or null when it may go on.
/proc/demonstration_stop_reason(mob/living/human/H, obj/item/carrier, node_id, atom/machine, past_watching = FALSE)
	if (!(carrier in list(H.l_hand, H.r_hand)))
		return "You no longer hold \the [carrier]. The notes are no use unfinished."
	if (!machine || QDELETED(machine))
		return node_id == "powered_flight" ? "The plane is gone, and the trial with it." : "The demonstration stopped before you could finish your notes."
	if (demonstration_distance(H, machine) > DEMO_RANGE)
		return "You are too far from \the [machine] to keep taking notes."
	if (past_watching ? demonstration_trial_going(node_id, machine) : demonstration_machine_running(node_id, machine))
		return null
	if (node_id == "powered_flight" || node_id == "mechanized_war")
		var/obj/structure/vehicleparts/axis/V = machine
		var/obj/structure/engine/internal/E = istype(V) ? V.engine : null
		if (istype(E) && (!E.fueltank || !E.fueltank.reagents || E.fueltank.reagents.total_volume <= 0))
			return "\The [machine]'s tank has run dry, and the trial with it."
		if (!istype(E) || !E.on)
			return "\The [machine]'s engine has stopped, and the trial with it."
		if (node_id == "powered_flight")
			return "\The [machine] came down before a full minute in the air."
		if (!demonstration_loaded_crate(V))
			return "\The [machine] no longer carries a loaded crate."
	return "The demonstration stopped before you could finish your notes."

// The pen and the controls are checked after every step too, since the
// wait lets the active hand change: a log keeper keeps a pen on them and stays
// at the controls, anyone else keeps the pen in hand.
/// Returns why H can no longer take notes on machine for want of a pen or the controls, or null.
/proc/demonstration_pen_stop(mob/living/human/H, atom/machine, log_keeper)
	if (log_keeper)
		if (!H.carried_writing_pen())
			return "You no longer have a pen or pencil on you. The notes are no use unfinished."
		if (!demonstration_driven_by(machine, H))
			return "You are no longer at the controls of \the [machine]. The notes are no use unfinished."
		return null
	if (!H.held_writing_pen())
		return "You no longer hold a pen or pencil. The notes are no use unfinished."
	return null

// A flight trial needs fuel for its minute aloft and the landing after it.
/// Returns why plane cannot finish a flight trial of seconds on the fuel aboard, or null when it can.
/proc/demonstration_flight_fuel_refusal(obj/structure/vehicleparts/axis/aircraft/plane, seconds)
	if (!istype(plane) || !plane.airborne())
		return null
	var/left = plane.flight_endurance()
	var/need = seconds + DEMO_FLIGHT_LANDING_SECONDS
	if (left >= need)
		return null
	return "\The [plane] has fuel for about [left] second\s of flight at this throttle, and the trial needs a minute in the air and a landing (about [need] seconds). Land, then refuel or fit a bigger fuel tank before you try again."

// A machine near H that is demonstrating node_id right now, or null.
/// Returns the machine near H that can serve as the demonstration of node_id, or null.
/proc/find_demonstration_machine(mob/living/human/H, node_id)
	if (!istype(H) || !capstone_demonstrations[node_id])
		return null
	var/list/candidates
	switch (node_id)
		if ("steam_power")
			candidates = typesof_in_range(H, /obj/structure/engine/external/steam)
		if ("electricity")
			candidates = typesof_in_range(H, /obj/structure/lamp)
		if ("nuclear_power")
			candidates = typesof_in_range(H, /obj/structure/reactor_core)
		if ("digital_computing")
			candidates = typesof_in_range(H, /obj/structure/factory_fabricator/computerized)
		if ("digital_networks")
			candidates = demonstration_nearby_phones(H)
		if ("powered_flight", "mechanized_war")
			candidates = demonstration_nearby_vehicles(H)
	for (var/atom/A in candidates)
		if (demonstration_machine_running(node_id, A))
			return A
	return null

/// Returns the list of things of type path within demonstration range of H.
/proc/typesof_in_range(mob/living/human/H, path)
	var/list/found = list()
	for (var/atom/movable/A in range(DEMO_RANGE, H))
		if (istype(A, path))
			found += A
	return found

// ---------- Experimental builds ----------

// A book on H (hands or worn) holding at least half of node_id, unfinished.
/// Returns the book H carries that can hold the demonstration of node_id, or null.
/mob/living/human/proc/demonstration_book(node_id)
	var/datum/research_node/N = get_research_node(node_id)
	if (!N)
		return null
	for (var/obj/item/weapon/book/B in get_demonstration_carried())
		if (istype(B, /obj/item/weapon/book/research/tree_book) || B.has_research_chapter(node_id))
			continue
		if (B.research_ticks(node_id) >= max(1, chapter_points_needed(node_id)) * DEMO_KIT_SHARE)
			return B
	return null

/// Returns the list of items held or carried by this mob.
/mob/living/human/proc/get_demonstration_carried()
	var/list/items = list(l_hand, r_hand)
	for (var/obj/item/I in contents)
		items |= I
	return items

// The capstone an experimental build of result_path_string would be for, if
// H may make one (they know the groundwork and carry a half-written chapter).
/// Returns the research node whose experimental kit H may build for result_path_string, or null.
/proc/demonstration_kit_node(mob/living/human/H, result_path_string)
	if (!istype(H) || !istext(result_path_string) || !map || !map.book_research_enabled())
		return null
	var/path = text2path(result_path_string)
	if (!path)
		return null
	for (var/node_id in capstone_demonstrations)
		var/list/D = capstone_demonstrations[node_id]
		if (!(path in D[DEMO_KIT]))
			continue
		if (H.knows_recipe_node(node_id) || !H.knows_research_prereqs(node_id))
			continue
		if (H.demonstration_book(node_id))
			return node_id
	return null

/// Returns TRUE when H may build the result as an experimental kit.
/proc/demonstration_kit_allowed(mob/living/human/H, result_path_string)
	return demonstration_kit_node(H, result_path_string) ? TRUE : FALSE

// Called when something is built: a build only the kit allowed is experimental.
/// Marks O as an experimental build by H when they lack the needed research. Returns TRUE when marked.
/proc/mark_experimental_build(mob/living/human/H, obj/structure/O, result_path_string)
	if (!istype(O) || !istype(H))
		return FALSE
	var/node_id = get_recipe_node_req(result_path_string)
	if (istext(node_id) && crafting_node_allowed(H, node_id))
		return FALSE
	var/kit_node = demonstration_kit_node(H, result_path_string)
	if (!kit_node)
		return FALSE
	O.make_experimental(kit_node)
	return TRUE

/// Marks this structure as a crude experimental build for node_id that will fall apart after a limited time of use.
/obj/structure/proc/make_experimental(node_id)
	experimental_node = node_id
	experimental_expires = 0
	experimental_use_left = EXPERIMENTAL_LIFETIME
	name = "experimental [initial(name)]"
	desc = "[initial(desc)] It is a crude experimental build, held together for a demonstration. It won't last."
	// Generators wait for their age; an experimental one runs now.
	var/obj/structure/civ_generator/G = src
	if (istype(G))
		G.min_age = 0
	schedule_experimental_decay()

// An experimental build lasts for EXPERIMENTAL_LIFETIME of use, not of real
// time (Val, 2026-12-02): it waits while it is built, fuelled and wired, and
// wears only while it runs.
/// Schedules the use count that makes an experimental structure fall apart once its use runs out.
/obj/structure/proc/schedule_experimental_decay()
	experimental_use_watch()

/obj/structure
	var/tmp/experimental_use_watching = FALSE

/// Returns TRUE while this experimental build is in use. Overridden by each kind of experimental machine.
/obj/structure/proc/experimental_in_use()
	return FALSE

/obj/structure/engine/experimental_in_use()
	return on

/obj/structure/lamp/experimental_in_use()
	return on

/obj/structure/civ_generator/experimental_in_use()
	return enabled

/obj/structure/reactor_fuel_processor/experimental_in_use()
	return fuel_processing

/obj/structure/factory_fabricator/experimental_in_use()
	return fab_status == "running"

/// Returns TRUE while the plane is operating outside a crossing hold.
/obj/structure/vehicleparts/axis/aircraft/experimental_in_use()
	if (air_departure_hold?.active() || air_crossing_hold > world.time)
		return FALSE
	return (engine && engine.on) || airborne()

/// Starts counting use for an experimental build, every EXPERIMENTAL_USE_TICK.
/obj/structure/proc/experimental_use_watch()
	if (experimental_use_watching || !experimental_node)
		return
	// Built while experimental builds wore with time: give it a full lifetime of use.
	if (experimental_use_left <= 0)
		experimental_use_left = EXPERIMENTAL_LIFETIME
		experimental_expires = 0
	experimental_use_watching = TRUE
	addtimer(CALLBACK(src, PROC_REF(experimental_use_tick)), EXPERIMENTAL_USE_TICK)

// A plane's experimental airframe parts are never used on their own: they wait
// loose, and the assembled plane counts their use (absorb_experimental_parts()).
/obj/structure/vehicleparts/frame/car/aircraft/experimental_use_watch()
	return

/obj/structure/bed/chair/drivers/aircraft/experimental_use_watch()
	return

/// Timer callback: counts a tick of use and makes the build fall apart once its use runs out.
/obj/structure/proc/experimental_use_tick()
	experimental_use_watching = FALSE
	if (QDELETED(src) || !experimental_node)
		return
	if (experimental_count_use(EXPERIMENTAL_USE_TICK))
		return
	experimental_use_watch()

// Counts amount of use while the build is in use. TRUE when it fell apart.
/// Spends amount deciseconds of use if the build is in use; makes it fall apart when none is left. Returns TRUE when it fell apart.
/obj/structure/proc/experimental_count_use(amount)
	if (!experimental_node || !experimental_in_use())
		return FALSE
	experimental_use_left = max(0, experimental_use_left - amount)
	if (experimental_use_left > 0)
		return FALSE
	experimental_fall_apart("falls apart")
	return TRUE

/// Shows a message about how the experimental structure fails, then deletes it.
/obj/structure/proc/experimental_fall_apart(how)
	visible_message(SPAN_WARNING("\The [src] [how]."))
	qdel(src)

/obj/structure/after_load()
	..()
	if (hidden_run)
		hidden_run_loaded() // hidden_runs.dm
	if (storey_fitting)
		storey_fitting_loaded() // storey_fittings.dm
	if (firm_hold_time)
		offer_set_in_place() // firm_hold.dm
	if (experimental_node)
		schedule_experimental_decay()

// ---------- Experimental planes ----------
// The experimental airframe controls, sections and pilot's seat assemble into
// one plane, which is experimental as a whole: assembling hands the parts'
// time left to the controls, and when that runs out the plane comes down if it
// is flying and its airframe falls apart. The engine, tank and wheels were
// never experimental and are left loose.

// Called by the aircraft's assemble() once the plane is whole.
/// Takes over the earliest-expiring experimental marking from parts attached to this aircraft frame.
/obj/structure/vehicleparts/axis/aircraft/proc/absorb_experimental_parts()
	var/node = experimental_node
	var/use_left = experimental_node ? experimental_use_left : EXPERIMENTAL_LIFETIME
	for (var/obj/structure/vehicleparts/frame/F in components)
		for (var/obj/structure/O in get_turf(F)) // any storey: vehicle_ground_leaves() checks the storey
			if (O == src || !O.experimental_node || vehicle_ground_leaves(O, get_turf(F), src))
				continue
			node = node || O.experimental_node
			// A part from an older build (real-time decay) brings a full lifetime.
			if (O.experimental_use_left > 0)
				use_left = min(use_left, O.experimental_use_left)
			O.experimental_node = null
			O.experimental_expires = 0
			O.experimental_use_left = 0
			if (!istype(O, /obj/structure/vehicleparts/frame))
				O.name = initial(O.name)
			O.desc = initial(O.desc)
	if (!node)
		return FALSE
	if (!experimental_node)
		make_experimental(node)
	experimental_use_left = use_left
	experimental_use_watch()
	return TRUE

/obj/structure/vehicleparts/axis/aircraft/experimental_fall_apart(how)
	if (airborne())
		visible_message(SPAN_WARNING("\The [src]'s experimental airframe shakes itself loose in the air."))
		crash_land("a crash landing")
		if (QDELETED(src))
			return
	var/list/airframe = list()
	for (var/obj/structure/vehicleparts/frame/F in components)
		airframe += F
		for (var/obj/structure/bed/chair/drivers/aircraft/seat in get_turf(F)) // any storey: vehicle_ground_leaves() checks the storey
			if (!vehicle_ground_leaves(seat, get_turf(F), src))
				airframe += seat
	visible_message(SPAN_WARNING("\The [src] [how]."))
	if (components.len)
		take_apart()
	for (var/obj/O in airframe)
		qdel(O)
	qdel(src)

// One check during a demonstration: an experimental machine may fail. Returns
// TRUE when it did, which ends the demonstration.
/// Possibly causes a mishap on an experimental machine. Returns TRUE when one happened.
/proc/demonstration_mishap(atom/machine, node_id)
	var/obj/structure/O = machine
	if (!istype(O) || !O.experimental_node || !prob(EXPERIMENTAL_MISHAP_CHANCE))
		return FALSE
	switch (node_id)
		if ("steam_power")
			for (var/mob/living/human/M in range(1, O))
				if (storey_out_of_reach(O, M))
					continue
				M.take_overall_damage(0, 8)
			O.experimental_fall_apart("bursts in a cloud of scalding steam")
		if ("electricity")
			var/obj/structure/lamp/L = O
			L.lamp_broken = TRUE
			L.visible_message(SPAN_WARNING("\The [L] flashes and shorts out."))
		if ("nuclear_power")
			var/obj/structure/civ_generator/nuclear/R = O
			R.heat = min(100, R.heat + 30)
			R.visible_message(SPAN_WARNING("\The [R] lurches hot. Its heat is climbing fast."))
		if ("digital_computing")
			O.experimental_fall_apart("sparks, smokes and dies")
		if ("powered_flight")
			var/obj/structure/vehicleparts/axis/aircraft/plane = O
			if (!istype(plane) || !plane.airborne())
				return FALSE
			plane.visible_message(SPAN_WARNING("\The [plane]'s experimental engine coughs and dies."))
			plane.crash_land("a crash landing")
		else
			return FALSE
	return TRUE

// ---------- Recording ----------

// Demonstrations H could record right now, node id => machine.
/// Returns the list of demonstrations H can currently see being carried out.
/proc/demonstrations_in_view(mob/living/human/H)
	var/list/found = list()
	if (!istype(H) || !map || !map.book_research_enabled())
		return found
	for (var/node_id in capstone_demonstrations)
		if (!H.knows_research_prereqs(node_id))
			continue
		var/atom/A = find_demonstration_machine(H, node_id)
		if (A)
			found[node_id] = A
	return found

// Whether carrier can take a demonstration of node_id.
/// Returns TRUE when carrier is a paper or book that can record the demonstration of node_id.
/proc/demonstration_carrier_ok(obj/item/carrier, node_id)
	if (istype(carrier, /obj/item/weapon/paper))
		var/obj/item/weapon/paper/P = carrier
		return !istype(P, /obj/item/weapon/paper/research_page) && !P.demonstration_node && !P.find_kind
	if (istype(carrier, /obj/item/weapon/book) && !istype(carrier, /obj/item/weapon/book/research/tree_book))
		var/obj/item/weapon/book/B = carrier
		var/datum/research_node/N = get_research_node(node_id)
		return N && !B.has_research_chapter(node_id) && !B.research_prototype_installed(node_id)
	return FALSE

// Writes a finished demonstration down. No waiting here.
/// Records the demonstration of node_id onto carrier for H. Returns FALSE when it cannot.
/proc/commit_demonstration(mob/living/human/H, obj/item/carrier, node_id)
	var/datum/research_node/N = get_research_node(node_id)
	if (!istype(H) || !N || !demonstration_carrier_ok(carrier, node_id))
		return FALSE
	if (istype(carrier, /obj/item/weapon/paper))
		var/obj/item/weapon/paper/P = carrier
		P.demonstration_node = node_id
		P.name = "demonstration notes ([N.name])"
		P.desc = "Notes taken by [H.real_name] while watching a working demonstration of [N.name]. Use them on a research bench working on [N.name], with its book on the bench."
		P.update_icon()
		return TRUE
	var/obj/item/weapon/book/B = carrier
	B.add_research_work(node_id, 0, TRUE, H)
	H.gain_active_scholarship(node_id, demonstration_lesson_points(N), "demonstration:[node_id]")
	return TRUE

/// Has this mob record a demonstration onto the held carrier. Returns FALSE when it cannot.
/mob/living/human/proc/record_demonstration(obj/item/carrier)
	if (!map || !map.book_research_enabled())
		to_chat(src, SPAN_WARNING("There is nothing here to record."))
		return FALSE
	if (!(carrier in list(l_hand, r_hand)))
		to_chat(src, SPAN_WARNING("Hold \the [carrier] in your hand first."))
		return FALSE
	// A pilot or driver at the controls keeps a log: the pen may be anywhere on them.
	var/log_keeper = !held_writing_pen() && demonstration_log_keeper(src) && carried_writing_pen()
	if (!held_writing_pen() && !log_keeper)
		to_chat(src, SPAN_WARNING("You need a pen or pencil in your other hand to take notes."))
		return FALSE
	var/list/found = demonstrations_in_view(src)
	if (!found.len)
		var/list/lines = list()
		for (var/node_id in capstone_demonstrations)
			var/datum/research_node/N = get_research_node(node_id)
			if (N && knows_research_prereqs(node_id) && !knows_recipe_node(node_id))
				lines += "<b>[N.name]</b>: [demonstration_text(node_id)]"
		if (lines.len)
			to_chat(src, SPAN_WARNING("Nothing running nearby demonstrates anything you could record. Within [DEMO_RANGE] tiles of you:<br>[jointext(lines, "<br>")]"))
		else
			to_chat(src, SPAN_WARNING("You don't know enough to make sense of any demonstration yet."))
		return FALSE
	// A book takes only some chapters: a lamp lit by a steam engine asks nothing in a book on Electricity.
	var/list/fitting = list()
	for (var/id in found)
		if (demonstration_carrier_ok(carrier, id))
			fitting[id] = found[id]
	if (fitting.len)
		found = fitting
	var/node_id = found[1]
	if (found.len > 1)
		var/list/names = list()
		for (var/id in found)
			var/datum/research_node/FN = get_research_node(id)
			names[FN.name] = id
		var/choice = player_input(src, "Which demonstration do you record?", "Record a Demonstration", null, "anything", names, TRUE)
		if (!choice)
			return FALSE
		node_id = names[choice]
	var/datum/research_node/N = get_research_node(node_id)
	if (!demonstration_carrier_ok(carrier, node_id))
		to_chat(src, SPAN_WARNING("\The [carrier] can't take a demonstration of [N.name]."))
		return FALSE
	var/atom/machine = found[node_id]
	if (log_keeper && !demonstration_driven_by(machine, src))
		to_chat(src, SPAN_WARNING("You need a pen or pencil in your other hand to take notes."))
		return FALSE
	var/list/D = capstone_demonstrations[node_id]
	if (node_id == "powered_flight")
		var/fuel_refusal = demonstration_flight_fuel_refusal(machine, D[DEMO_SECONDS])
		if (fuel_refusal)
			to_chat(src, SPAN_WARNING(fuel_refusal))
			return FALSE
	var/steps = max(1, round(D[DEMO_SECONDS] * 10 / DEMO_STEP))
	visible_message(SPAN_NOTICE("[src] starts watching \the [machine] and taking notes."), SPAN_NOTICE("You start recording the demonstration of <b>[N.name]</b>. Stay within [DEMO_RANGE] tiles and keep it running for [D[DEMO_SECONDS]] seconds."))
	var/list/trial = list()
	demonstration_trial_step(node_id, machine, trial)
	for (var/i = 1 to steps)
		if (!(demonstration_rides_along(node_id) ? demonstration_ride_wait(src) : do_reading(src, DEMO_STEP, src)))
			to_chat(src, SPAN_WARNING("You stop recording. The notes are no use unfinished."))
			return FALSE
		var/stop = demonstration_stop_reason(src, carrier, node_id, machine) || demonstration_pen_stop(src, machine, log_keeper)
		if (stop)
			to_chat(src, SPAN_WARNING(stop))
			return FALSE
		demonstration_trial_step(node_id, machine, trial)
		if (demonstration_mishap(machine, node_id))
			to_chat(src, SPAN_WARNING("The experiment failed. You'll have to try again."))
			return FALSE
	// A trial with an end keeps going until it is reached: the landing, the distance.
	var/extra = 0
	while (TRUE)
		var/result = demonstration_trial_result(node_id, machine, trial)
		if (result == DEMO_TRIAL_DONE)
			break
		if (result == DEMO_TRIAL_FAILED)
			to_chat(src, SPAN_WARNING("The trial failed. You'll have to try again."))
			return FALSE
		if (++extra == 1)
			to_chat(src, SPAN_NOTICE(node_id == "powered_flight" ? "That is a minute in the air. Now land it intact." : "Keep going: the trial is [DEMO_CONVOY_TILES] tiles with the cargo aboard."))
		if (extra > DEMO_TRIAL_EXTRA_STEPS)
			to_chat(src, SPAN_WARNING("The trial ran out of time before it finished."))
			return FALSE
		if (!(demonstration_rides_along(node_id) ? demonstration_ride_wait(src) : do_reading(src, DEMO_STEP, src)))
			to_chat(src, SPAN_WARNING("You stop recording. The notes are no use unfinished."))
			return FALSE
		var/stop_late = demonstration_stop_reason(src, carrier, node_id, machine, TRUE) || demonstration_pen_stop(src, machine, log_keeper)
		if (stop_late)
			to_chat(src, SPAN_WARNING(stop_late))
			return FALSE
		demonstration_trial_step(node_id, machine, trial)
		if (demonstration_mishap(machine, node_id))
			to_chat(src, SPAN_WARNING("The experiment failed. You'll have to try again."))
			return FALSE
	if (!commit_demonstration(src, carrier, node_id))
		return FALSE
	if (istype(carrier, /obj/item/weapon/paper))
		to_chat(src, SPAN_NOTICE("You finish your notes on the demonstration of <b>[N.name]</b>. Use them on a research bench working on it."))
	else
		var/obj/item/weapon/book/B = carrier
		if (B.has_research_chapter(node_id))
			to_chat(src, SPAN_NOTICE("The demonstration is written into [B]. The chapter on <b>[N.name]</b> is finished."))
		else
			to_chat(src, SPAN_NOTICE("The demonstration is written into [B]. The chapter on <b>[N.name]</b> is finished once the study[node_has_bill(N.id) ? " and its bill are" : " is"] done."))
	return TRUE

/obj/item/weapon/paper/verb/record_demonstration_paper()
	set name = "Record a Demonstration"
	set category = "Object"
	set src in usr
	var/mob/living/human/H = usr
	if (istype(H) && !H.incapacitated())
		H.record_demonstration(src)

/obj/item/weapon/book/verb/record_demonstration_book()
	set name = "Record a Demonstration"
	set category = "Object"
	set src in usr
	var/mob/living/human/H = usr
	if (istype(H) && !H.incapacitated())
		H.record_demonstration(src)

// Demonstration notes used on a bench working on the same subject.
/// Takes demonstration notes P into the placed book for user when they match the assigned research. Returns TRUE when handled.
/obj/structure/research_bench/proc/take_demonstration_notes(obj/item/weapon/paper/P, mob/living/human/user)
	var/obj/item/weapon/book/B = placed_book()
	if (!istype(P) || !P.demonstration_node)
		return FALSE
	var/datum/research_node/N = get_research_node(P.demonstration_node)
	if (!B || assigned_node != P.demonstration_node || !N)
		to_chat(user, SPAN_WARNING("These notes are about [N ? N.name : "something else"]. Put a book on the bench and research that subject first."))
		return TRUE
	if (B.has_research_chapter(N.id) || B.research_prototype_installed(N.id))
		to_chat(user, SPAN_WARNING("[B] already holds a demonstration of <b>[N.name]</b>."))
		return TRUE
	if (!user.remove_from_mob(P))
		return TRUE
	qdel(P)
	user.gain_active_scholarship(N.id, demonstration_lesson_points(N), "demonstration:[N.id]")
	if (B.add_research_work(N.id, 0, TRUE, user))
		to_chat(user, SPAN_NOTICE("You copy the demonstration notes into [B]. The chapter on <b>[N.name]</b> is finished."))
	else
		to_chat(user, SPAN_NOTICE("You copy the demonstration notes into [B]. The chapter on <b>[N.name]</b> is finished once the study[node_has_bill(N.id) ? " and its bill are" : " is"] done."))
	book_refresh_ui()
	return TRUE

#undef DEMO_TEXT
#undef DEMO_SECONDS
#undef DEMO_KIT
#undef DEMO_RANGE
#undef DEMO_STEP
#undef DEMO_KIT_SHARE
#undef DEMO_NEEDS
#undef EXPERIMENTAL_LIFETIME
#undef EXPERIMENTAL_USE_TICK
#undef EXPERIMENTAL_MISHAP_CHANCE
#undef DEMO_TRIAL_EXTRA_STEPS
#undef DEMO_CONVOY_TILES
#undef DEMO_FLIGHT_LANDING_SECONDS
#undef DEMO_TRIAL_WAIT
#undef DEMO_TRIAL_DONE
#undef DEMO_TRIAL_FAILED
