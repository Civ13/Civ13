// ============================================================
// The Kettle: a crewed lander with a hull and systems of its own
// ------------------------------------------------------------
// It flies like the plain lander (lander.dm) and carries six. Where the plain
// lander sets down as an open 3x3 deck, the Kettle keeps a hull round that
// deck: twelve panels, a hatch in the south side and a leg and a bulk tank
// (tank_transfer.dm) at each corner.
//
//   T N N N T      T  bulk tank over a landing leg
//   W . . . E      .  sealed deck
//   W . C . E      C  the core, where the crew strap in
//   W . . . E      H  the hatch, the only way in or out
//   T S H S T
//
// Everything runs off one battery. The oxygen feed, scrubber, heater, lights
// and water cracker draw on it; fold-out solar leaves and a fuel cell charge
// it. The tanks feed the systems: oxygen tops up the core's reserve, water is
// cracked into oxygen, methalox runs the fuel cell and the ascent engine.
// All of it is worked out in the cabin's own settling step, so nothing ticks.
// ============================================================

#define KETTLE_SEATS 6
#define KETTLE_HULL_RADIUS 2
#define KETTLE_LEAF_REACH 3
#define KETTLE_HIDES 5 // tiles behind its middle that it hides on a tilted screen
// Methalox an ascent home burns. The fuel cell never touches it.
#define KETTLE_ASCENT_METHALOX 150
#define KETTLE_START_OXYGEN 400
#define KETTLE_START_WATER 200
// A second in full sun on both leaves charges this many seconds of battery.
#define KETTLE_SOLAR_GAIN 2.5
#define KETTLE_CELL_GAIN 3
#define KETTLE_CELL_METHALOX 0.02
#define KETTLE_CELL_WATER 0.01
#define KETTLE_CRACK_OXYGEN 0.08
#define KETTLE_CRACK_WATER 0.04
#define KETTLE_HATCH_TIME 30
#define KETTLE_HATCH_HAND_TIME 100 // with a flat battery
#define KETTLE_HATCH_OXYGEN 2
#define KETTLE_HATCH_SWING 7 // for its doors to swing open or shut: the four pictures, and the wait until a tilted screen shows them
#define KETTLE_HATCH_STEP 5 // for each of the two steps through it
#define KETTLE_PANEL_CONDITION 100
#define KETTLE_SOCKET_REACH 4
#define KETTLE_SOCKET_CHARGE 150
#define KETTLE_SOCKET_SECONDS 20 // battery seconds a unit of rover charge costs
#define KETTLE_SOCKET_KEEP 1800 // battery seconds the socket leaves for the cabin
#define KETTLE_SUIT_KEEP 600 // battery seconds kept for cabin air when servicing suits
#define KETTLE_DRINK_UNITS 15
#define KETTLE_HATCH_TIMEOUT 180 // failsafe deciseconds to release a jammed lock cycle

/obj/structure/crewed_lander/kettle
	name = "Kettle lander"
	desc = "A squat four-legged lander for a crew of six. It sets down with a sealed hull, a hatch, four tanks and its own power. Fill it with methalox beside a launch pad that is set for a surface world, strap in on its tile and launch."
	icon = 'icons/obj/lander_craft.dmi' // tests/sprites/create_lander_gear.py
	icon_state = "kettle"
	pixel_x = -48
	pixel_y = -24
	tilt_icon = 'icons/obj/lander_craft_tilt.dmi'
	tilt_state = "kettle"
	tilt_foot = 40
	seats = KETTLE_SEATS
	fuels = list("methalox")
	craft = "kettle"

// ---------------------------------------------------------------- landed

/obj/structure/landed_lander/kettle
	name = "Kettle core"
	desc = "The Kettle's flight ring: six seats round the engine housing, with the systems panel on the column. Strap in here to fly home."
	icon = 'icons/obj/lander_gear.dmi'
	icon_state = "core"
	pixel_x = -16
	pixel_y = 0
	tilt_icon = 'icons/obj/lander_gear_tilt.dmi'
	tilt_state = "core"
	tilt_foot = 40
	lift_seats = KETTLE_SEATS
	hull_radius = KETTLE_HULL_RADIUS
	/// The ids of the systems that are switched on.
	var/list/systems_on = list("oxygen", "scrubber", "heater", "lights")
	/// TRUE when the fuel cell is cleared to burn ascent propellant in a power emergency.
	var/cell_emergency = FALSE
	/// Sol Zero crew/squad identifier (e.g. "alpha", "bravo", "charlie") and display name.
	var/crew_id = null
	var/crew_name = null
	/// Cached hull/tank/leaf lookups to avoid scanning turfs on every cabin read.
	var/tmp/list/cached_hull_ring = null
	var/tmp/list/cached_panels = null
	var/tmp/list/cached_tanks = null
	var/tmp/list/cached_leaves = null

/// Returns the Kettle's systems as id = list(name, battery seconds a second of running takes).
/proc/kettle_systems()
	var/static/list/systems
	if (!systems)
		systems = list(
			"oxygen" = list("Oxygen feed", 0.3),
			"scrubber" = list("Scrubber", 0.3),
			"heater" = list("Heater", 0.3),
			"lights" = list("Lights", 0.1),
			"cracker" = list("Water cracker", 0.5),
			"cell" = list("Fuel cell", 0),
			"leaves" = list("Solar leaves", 0))
	return systems

/obj/structure/landed_lander/kettle/Destroy()
	cached_hull_ring = null
	cached_panels = null
	cached_tanks = null
	cached_leaves = null
	return ..()

/obj/structure/landed_lander/kettle/examine(mob/user)
	..()
	if (crew_name)
		to_chat(user, SPAN_NOTICE("Assigned to Crew [crew_name]."))

/obj/structure/landed_lander/kettle/after_load()
	..()
	if (!part_at(0, 0, /obj/structure/lander_dome))
		new /obj/structure/lander_dome(loc) // one that landed before it had a roof
	invalidate_parts()
	update_lights()

/// Clears cached part references so the next lookup refreshes them.
/obj/structure/landed_lander/kettle/proc/invalidate_parts()
	cached_panels = null
	cached_tanks = null
	cached_leaves = null

/obj/structure/landed_lander/kettle/system_on(id)
	return id in systems_on

/obj/structure/landed_lander/kettle/power_draw()
	. = 0
	var/list/systems = kettle_systems()
	for (var/id in systems_on)
		if (id == "cracker" && !cracker_ready())
			continue
		var/cost = systems[id][2]
		if (id == "heater" && barren_cold_active())
			cost *= 1.5
		. += cost

// ---- its parts

/// Returns the first thing of type path at dx, dy tiles from the core, or null.
/obj/structure/landed_lander/kettle/proc/part_at(dx, dy, path)
	var/turf/T = locate(x + dx, y + dy, z)
	for (var/obj/O in T) // any storey: the hull stands on the ground
		if (istype(O, path) && !QDELETED(O))
			return O
	return null

/// Returns the bulk tanks still bolted on at its corners.
/obj/structure/landed_lander/kettle/proc/tanks()
	if (islist(cached_tanks))
		var/valid = TRUE
		for (var/obj/structure/bulk_tank/T in cached_tanks)
			if (QDELETED(T) || !T.anchored || T.z != z || abs(T.x - x) != KETTLE_HULL_RADIUS || abs(T.y - y) != KETTLE_HULL_RADIUS)
				valid = FALSE
				break
		if (valid)
			return cached_tanks
	. = list()
	for (var/dx in list(-KETTLE_HULL_RADIUS, KETTLE_HULL_RADIUS))
		for (var/dy in list(-KETTLE_HULL_RADIUS, KETTLE_HULL_RADIUS))
			var/obj/structure/bulk_tank/T = part_at(dx, dy, /obj/structure/bulk_tank)
			if (T && T.anchored)
				. += T
	cached_tanks = .

/// Returns how much of fluid id its tanks hold.
/obj/structure/landed_lander/kettle/proc/tank_level(id)
	. = 0
	for (var/obj/structure/bulk_tank/T in tanks())
		. += T.hose_level(id)

/// Returns how much more of fluid id its tanks labelled for it would hold.
/obj/structure/landed_lander/kettle/proc/tank_room(id)
	. = 0
	for (var/obj/structure/bulk_tank/T in tanks())
		if (T.holds == id)
			. += T.hose_room(id)

/// Takes up to amount of fluid id out of its tanks. Returns how much came out.
/obj/structure/landed_lander/kettle/proc/tank_draw(id, amount)
	. = 0
	for (var/obj/structure/bulk_tank/T in tanks())
		if (amount - . <= 0)
			break
		if (T.holds == id)
			. += T.draw(amount - .)

/// Puts up to amount of fluid id in its tanks labelled for it. Returns how much went in.
/obj/structure/landed_lander/kettle/proc/tank_fill(id, amount)
	. = 0
	for (var/obj/structure/bulk_tank/T in tanks())
		if (amount - . <= 0)
			break
		if (T.holds == id)
			. += T.fill(id, amount - .)

/// Returns the turfs its hull panels and hatch stand on, as turf = the way each faces.
/obj/structure/landed_lander/kettle/proc/hull_ring()
	if (islist(cached_hull_ring) && cached_hull_ring.len == 12)
		return cached_hull_ring
	. = list()
	var/r = KETTLE_HULL_RADIUS
	for (var/i in 1 - r to r - 1)
		.[locate(x + i, y + r, z)] = NORTH
		.[locate(x + i, y - r, z)] = SOUTH
		.[locate(x + r, y + i, z)] = EAST
		.[locate(x - r, y + i, z)] = WEST
	cached_hull_ring = .

/// Returns the hull panel or hatch on T, or null.
/obj/structure/landed_lander/kettle/proc/panel_on(turf/T)
	for (var/obj/structure/lander_hull/P in T) // any storey: the hull stands on the ground
		if (!QDELETED(P))
			return P
	return null

/obj/structure/landed_lander/kettle/hull_panels()
	if (islist(cached_panels) && cached_panels.len == 12)
		var/valid = TRUE
		for (var/obj/structure/lander_hull/P in cached_panels)
			if (QDELETED(P) || !isturf(P.loc))
				valid = FALSE
				break
		if (valid)
			return cached_panels
	. = list()
	for (var/turf/T in hull_ring())
		var/obj/structure/lander_hull/P = panel_on(T)
		if (P)
			. += P
	cached_panels = .

/// Returns what is left out on a tilted screen for a player on T: its roof when they are in it or right behind it, and then the wall at their back too.
/obj/structure/landed_lander/kettle/tilt_cut(turf/T, bearing)
	var/dx = T.x - x
	var/dy = T.y - y
	var/inside = max(abs(dx), abs(dy)) <= KETTLE_HULL_RADIUS
	var/behind = dx * sin(bearing) + dy * cos(bearing)
	if (!inside && (behind <= 0 || behind > KETTLE_HIDES || abs(dx * cos(bearing) - dy * sin(bearing)) > KETTLE_HULL_RADIUS + 0.7))
		return null
	. = list()
	var/obj/structure/lander_dome/D = part_at(0, 0, /obj/structure/lander_dome)
	if (D)
		. += D
	if (!inside)
		for (var/obj/structure/lander_hull/P as anything in hull_panels())
			if ((P.x - x) * sin(bearing) + (P.y - y) * cos(bearing) > 1)
				. += P

/obj/structure/landed_lander/kettle/hull_breaches()
	var/list/panels = hull_panels()
	. = max(0, 12 - panels.len)
	for (var/obj/structure/lander_hull/P in panels)
		if (P.condition <= 0)
			.++

/obj/structure/landed_lander/kettle/deploy()
	if (!..())
		return FALSE
	// A second fold-down bunk on the east side keeps the center core and south hatch entry clear.
	var/turf/east_bunk = locate(min(world.maxx, x + 1), y, z)
	if (east_bunk && east_bunk != loc && !(storey_locate(/obj/structure/bed/lander_bunk, east_bunk, src)))
		var/obj/structure/bed/lander_bunk/B = new(east_bunk)
		B.anchored = TRUE
	cached_hull_ring = null
	var/list/ring = hull_ring()
	for (var/turf/T in ring)
		if (T.density)
			T.ChangeTurf(spent_turf(), FALSE, FALSE)
		var/hatch = T.x == x && ring[T] == SOUTH
		var/obj/structure/lander_hull/P = hatch ? new /obj/structure/lander_hull/hatch(T) : new /obj/structure/lander_hull(T)
		P.dir = ring[T]
		if (!hatch && (T.x == x || T.y == y))
			P.icon_state = "port"
	// Corner = the tank there. The leg's way is its corner, counted round from the southeast.
	var/r = KETTLE_HULL_RADIUS
	for (var/list/corner in list(
		list(-r, r, NORTH, /obj/structure/bulk_tank/oxygen, "oxygen", KETTLE_START_OXYGEN),
		list(r, r, EAST, /obj/structure/bulk_tank/water, "water", KETTLE_START_WATER),
		list(-r, -r, WEST, /obj/structure/bulk_tank/methalox, "methalox", ascent_ready ? KETTLE_ASCENT_METHALOX / 2 : 0),
		list(r, -r, SOUTH, /obj/structure/bulk_tank/methalox, "methalox", ascent_ready ? KETTLE_ASCENT_METHALOX / 2 : 0)))
		var/turf/T = locate(x + corner[1], y + corner[2], z)
		if (!T)
			continue
		if (T.density)
			T.ChangeTurf(spent_turf(), FALSE, FALSE)
		var/obj/structure/lander_leg/leg = new(T)
		leg.dir = corner[3]
		var/path = corner[4]
		var/obj/structure/bulk_tank/tank = new path(T)
		tank.fill(corner[5], corner[6])
	new /obj/structure/lander_dome(loc)
	invalidate_parts()
	update_lights()
	return TRUE

/// Sets the SW/SE methalox tanks from remaining descent fuel (0..400) for a flown Sol Zero landing.
/obj/structure/landed_lander/kettle/proc/apply_descent_fuel(remaining_fuel)
	var/total = clamp(round(remaining_fuel * 0.45), 40, 180)
	var/list/mtanks = list()
	for (var/obj/structure/bulk_tank/T in tanks())
		if (T.holds == "methalox")
			T.draw(T.level())
			mtanks += T
	if (mtanks.len)
		var/each = total / mtanks.len
		for (var/obj/structure/bulk_tank/T in mtanks)
			T.fill("methalox", each)
	ascent_ready = tank_level("methalox") >= KETTLE_ASCENT_METHALOX ? 1 : 0
	return tank_level("methalox")

/obj/structure/landed_lander/kettle/reserve_cap()
	return KETTLE_SEATS * HABITAT_BREATH_PER_SECOND * 3600

/// Lights the cabin while its lights are on and the battery holds.
/obj/structure/landed_lander/kettle/proc/update_lights()
	if (system_on("lights") && power_seconds > 0)
		set_light(5, 0.8, "#fff1d6")
	else
		set_light(0)

// ---- the systems, run a step at a time by the cabin

/obj/structure/landed_lander/kettle/life_support(seconds, occupants)
	var/lit = power_seconds > 0
	var/dt = habitat_clamp(seconds, 0, HABITAT_MAX_STEP_SECONDS)
	run_charge(dt)
	var/draw = dt * power_draw()
	var/active_share = power_seconds > 0 ? (draw > 0 ? min(1, power_seconds / draw) : 1) : 0
	run_work(dt * active_share)
	. = ..()
	power_seconds = min(power_seconds, LANDER_POWER_SECONDS)
	if (lit != (power_seconds > 0))
		update_lights()

/// Returns TRUE when the water cracker has water to split and room for the oxygen.
/obj/structure/landed_lander/kettle/proc/cracker_ready()
	return tank_level("water") > 0 && tank_room("oxygen") > 0

/// Adds solar leaf and fuel cell charge for dt seconds without prematurely capping before cabin draw.
/obj/structure/landed_lander/kettle/proc/run_charge(dt)
	if (dt <= 0)
		return
	if (system_on("leaves"))
		power_seconds += dt * KETTLE_SOLAR_GAIN * sun_share() * length(leaves()) / 2
	if (system_on("cell") && power_seconds < LANDER_POWER_SECONDS)
		var/spare = cell_emergency ? tank_level("methalox") : (tank_level("methalox") - KETTLE_ASCENT_METHALOX)
		var/burned = tank_draw("methalox", min(spare, KETTLE_CELL_METHALOX * dt))
		if (burned > 0)
			power_seconds += burned / KETTLE_CELL_METHALOX * KETTLE_CELL_GAIN
			tank_fill("water", burned / KETTLE_CELL_METHALOX * KETTLE_CELL_WATER)

/// Runs the water cracker, oxygen feed top-up and scrubber refresh for active_dt powered seconds.
/obj/structure/landed_lander/kettle/proc/run_work(active_dt)
	if (active_dt <= 0)
		return
	if (system_on("cracker") && cracker_ready())
		var/water = tank_draw("water", KETTLE_CRACK_WATER * active_dt)
		tank_fill("oxygen", water / KETTLE_CRACK_WATER * KETTLE_CRACK_OXYGEN)
	if (system_on("oxygen"))
		oxygen_reserve += tank_draw("oxygen", max(0, reserve_cap() - oxygen_reserve))
	// Its scrubber bakes itself clean and blows the waste overboard.
	if (system_on("scrubber"))
		scrubber_reserve = reserve_cap()

/// Charges the battery, cracks water and tops up the core's oxygen reserve for dt seconds.
/obj/structure/landed_lander/kettle/proc/run_systems(dt)
	if (dt <= 0)
		return
	run_charge(dt)
	power_seconds = min(power_seconds, LANDER_POWER_SECONDS)
	if (power_seconds <= 0)
		return
	run_work(dt)

/// Returns the share of full sun (0 to 1) that reaches the solar leaves now.
/obj/structure/landed_lander/kettle/proc/sun_share()
	return sun_share_at(src) // landing_party/loom.dm

/// Returns its unfolded solar leaves.
/obj/structure/landed_lander/kettle/proc/leaves()
	if (islist(cached_leaves))
		var/valid = TRUE
		for (var/obj/structure/lander_leaf/L in cached_leaves)
			if (QDELETED(L) || L.z != z || L.y != y || abs(L.x - x) != KETTLE_LEAF_REACH)
				valid = FALSE
				break
		if (valid)
			return cached_leaves
	. = list()
	for (var/dx in list(-KETTLE_LEAF_REACH, KETTLE_LEAF_REACH))
		var/obj/structure/lander_leaf/L = part_at(dx, 0, /obj/structure/lander_leaf)
		if (L)
			. += L
	cached_leaves = .

/// Folds the solar leaves out where there is clear ground beside the hull. Returns how many it unfolded.
/obj/structure/landed_lander/kettle/proc/unfold_leaves()
	. = 0
	for (var/dx in list(-KETTLE_LEAF_REACH, KETTLE_LEAF_REACH))
		var/turf/T = locate(x + dx, y, z)
		if (!T || T.density || part_at(dx, 0, /obj/structure/lander_leaf))
			continue
		var/blocked = FALSE
		for (var/atom/movable/A in storey_contents_at(T, 0))
			if (A.density)
				blocked = TRUE
		if (blocked)
			continue
		var/obj/structure/lander_leaf/L = new(T)
		L.dir = dx > 0 ? EAST : WEST
		.++
	cached_leaves = null

/// Switches system id on or off for user.
/obj/structure/landed_lander/kettle/proc/toggle_system(id, mob/user)
	var/list/systems = kettle_systems()
	if (!(id in systems))
		return
	cabin() // the time so far ran as it was
	if (id in systems_on)
		systems_on -= id
		if (id == "leaves")
			for (var/obj/L in leaves().Copy())
				qdel(L)
			cached_leaves = null
	else
		if (id == "leaves" && !unfold_leaves())
			to_chat(user, SPAN_WARNING("There is no clear ground beside the hull to unfold them on."))
			return
		systems_on += id
	to_chat(user, SPAN_NOTICE("You switch the [lowertext(systems[id][1])] [system_on(id) ? "on" : "off"]."))
	update_lights()

// ---- the rover socket

/// Returns the battery of an electric rover parked within reach of the socket, or null.
/obj/structure/landed_lander/kettle/proc/rover_battery()
	for (var/obj/structure/vehicleparts/frame/F in range(KETTLE_SOCKET_REACH, src))
		var/obj/structure/vehicleparts/axis/A = F.axis
		if (A && !QDELETED(A) && istype(A.engine, /obj/structure/engine/internal/electric_drive) && A.engine.fueltank)
			return A.engine.fueltank
	return null

/// Charges the rover parked beside the hull from the battery. Returns the units of charge it gave.
/obj/structure/landed_lander/kettle/proc/charge_rover()
	var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/B = rover_battery()
	if (!B || !B.reagents)
		return 0
	cabin()
	var/amount = min(KETTLE_SOCKET_CHARGE, B.reagents.get_free_space(), (power_seconds - KETTLE_SOCKET_KEEP) / KETTLE_SOCKET_SECONDS)
	if (amount <= 0)
		return 0
	// A sealed cabin works out the time so far on the charge it had.
	for (var/obj/structure/vehicleparts/frame/F in range(KETTLE_SOCKET_REACH, src))
		var/obj/structure/vehicleparts/axis/car/rover_sealed/R = F.axis
		if (istype(R))
			R.cabin()
	power_seconds -= amount * KETTLE_SOCKET_SECONDS
	B.reagents.add_reagent("rover_charge", amount)
	return amount

// ---- flying home

/obj/structure/landed_lander/kettle/can_lift_off()
	return tank_level("methalox") >= KETTLE_ASCENT_METHALOX

/obj/structure/landed_lander/kettle/deorbit_refusal(mob/living/human/H)
	. = ..()
	if (!. && hull_breaches())
		return "The hull is open. Patch every panel before lifting off."

/obj/structure/landed_lander/kettle/attack_hand(mob/user as mob)
	if (!ishuman(user) || user.incapacitated())
		return
	ui_interact(user)

/// Refills H's worn or held pressure suit tank and heater battery from the Kettle's reserves. Returns the service result list.
/obj/structure/landed_lander/kettle/proc/service_suit(mob/living/human/H)
	cabin()
	var/avail_o2 = oxygen_reserve + tank_level("oxygen")
	var/avail_power = max(0, power_seconds - KETTLE_SUIT_KEEP)
	var/list/res = pressure_suit_service(H, src, avail_o2, avail_power)
	var/o2_spent = res["o2"]
	if (o2_spent > 0)
		var/from_core = min(oxygen_reserve, o2_spent)
		oxygen_reserve -= from_core
		if (o2_spent - from_core > 0)
			tank_draw("oxygen", o2_spent - from_core)
	var/power_spent = res["power"]
	if (power_spent > 0)
		power_seconds = max(0, power_seconds - power_spent)
	return res

/// Lets H drink water from a bolted Kettle water tank. Returns the units drunk.
/obj/structure/landed_lander/kettle/proc/drink_water(mob/living/human/H)
	if (!istype(H))
		return 0
	if (H.check_mouth_coverage())
		to_chat(H, SPAN_WARNING("Take off your helmet before drinking."))
		return 0
	for (var/obj/structure/bulk_tank/T in tanks())
		if (T.holds == "water" && T.level() > 0 && T.reagents)
			var/amount = min(KETTLE_DRINK_UNITS, T.level())
			if (H.ingested && H.species)
				T.reagents.trans_to_mob(H, amount, CHEM_INGEST)
			else
				T.draw(amount)
			T.not_disassemblable = T.level() > 0
			playsound(H.loc, "drink", rand(10, 50), TRUE)
			to_chat(H, SPAN_NOTICE("You drink from the Kettle's water tap."))
			return amount
	to_chat(H, SPAN_WARNING("The water tank is empty."))
	return 0

/obj/structure/landed_lander/kettle/spend()
	for (var/obj/L in leaves().Copy())
		qdel(L)
	for (var/obj/T in tanks().Copy())
		qdel(T)
	for (var/turf/T in hull_ring().Copy())
		var/obj/P = panel_on(T)
		if (P)
			qdel(P)
	for (var/obj/structure/lander_leg/leg in range(KETTLE_HULL_RADIUS, src))
		qdel(leg)
	var/obj/D = part_at(0, 0, /obj/structure/lander_dome)
	if (D)
		qdel(D)
	invalidate_parts()
	..()

// ---- its window

/obj/structure/landed_lander/kettle/lander_rows()
	. = ..()
	var/holes = hull_breaches()
	. += list(list("Hull", holes ? "[holes] open panel\s" : "Sealed", holes ? "bad" : "good", null))

/obj/structure/landed_lander/kettle/lander_sections(mob/user)
	. = ..()
	var/mob/living/human/H = ishuman(user) ? user : null
	// Add flight controls and Sol Zero expedition status into the first Condition section.
	if (islist(.) && length(.) >= 1)
		var/list/cond = .[1]
		var/list/cond_rows = cond["rows"]
		var/list/cond_buttons = cond["buttons"]
		var/list/cond_notes = cond["notes"]
		if (istype(map, /obj/map_metadata/nomads/barren/landing_party))
			var/obj/map_metadata/nomads/barren/landing_party/M = map
			for (var/line in M.sol_zero_status_lines())
				cond_notes += line
		var/haz = barren_hazard_status()
		if (haz && haz != "Clear")
			cond_rows += list(panel_row("Surface weather", haz, "warn"))
		var/strapped_in = H && H.client && (H.client.ckey in strapped) && get_turf(H) == get_turf(src)
		cond_rows += list(panel_row("Crew strapped in", "[length(crew())]/[lift_seats]", length(crew()) ? "good" : "muted"))
		cond_buttons += list(panel_button(strapped_in ? "Unstrap" : "Strap in", "strap"))
		cond_buttons += list(panel_button(capitalize(lift_word), "liftoff", disabled = !can_lift_off() || hull_breaches() || !!upkeep_lift_refusal()))
	var/datum/habitat_ledger/L = cabin()
	var/list/rows = list(
		panel_row("Cabin air", "[round(L.pressure_kpa())] kPa, [round(L.oxygen_kpa(), 0.1)] kPa oxygen, [round(L.temperature)] C", L.breathable() ? "good" : "bad"),
		panel_row("Battery", "[round(100 * power_seconds / LANDER_POWER_SECONDS)]%", power_seconds <= 0 ? "bad" : (power_seconds < LANDER_POWER_SECONDS / 4 ? "warn" : "good")))
	var/list/systems = kettle_systems()
	for (var/id in systems)
		var/on = system_on(id)
		rows += list(panel_row(systems[id][1], system_state(id), on ? "good" : "muted", list(panel_button(on ? "Switch off" : "Switch on", "system", id, selected = on))))
	var/list/sys_buttons = list(
		panel_button(cell_emergency ? "Cell: Emergency burn" : "Cell: Reserve only", "cell_mode", selected = cell_emergency),
		panel_button("Service worn suit", "suit_service"),
		panel_button("Drink water", "drink", disabled = tank_level("water") <= 0),
		panel_button("Charge a parked rover", "charge", disabled = !rover_battery()))
	if (system_on("leaves") && length(leaves()) < 2)
		sys_buttons += list(panel_button("Unfold second leaf", "unfold_leaf"))
	. += list(panel_section("Systems", rows = rows, buttons = sys_buttons))
	rows = list()
	for (var/obj/structure/bulk_tank/T in tanks())
		rows += list(panel_row(capitalize(T.name), "[round(T.level())] of [T.capacity][T.condition <= 0 ? ": punctured" : ""]", T.condition <= 0 ? "bad" : (T.level() > 0 ? "good" : "warn")))
	. += list(panel_section("Tanks", notes = list("The tanks stand outside at the corners. Fill them with a transfer hose, a pipe or a container."), rows = rows, empty = "Every tank has been unbolted."))

/// Returns the words the window shows for system id.
/obj/structure/landed_lander/kettle/proc/system_state(id)
	if (!system_on(id))
		return "Off"
	switch (id)
		if ("leaves")
			return "[length(leaves())] unfolded, [round(100 * sun_share())]% sun"
		if ("cell")
			if (cell_emergency)
				return tank_level("methalox") > 0 ? "Emergency burn (using ascent propellant)" : "Waiting: methalox tanks empty"
			return tank_level("methalox") > KETTLE_ASCENT_METHALOX ? "Burning methalox" : "Waiting: only the ascent propellant is left"
		if ("cracker")
			return cracker_ready() ? "Making oxygen" : "Waiting for water or tank room"
	return power_seconds > 0 ? "On" : "No power"

/obj/structure/landed_lander/kettle/ui_actions(ui_key)
	return ..() + list("system", "charge", "cell_mode", "suit_service", "drink", "strap", "liftoff", "unfold_leaf")

/obj/structure/landed_lander/kettle/ui_act(action, list/params, mob/viewer, datum/nanoui/ui)
	if (!(action in list("system", "charge", "cell_mode", "suit_service", "drink", "strap", "liftoff", "unfold_leaf")))
		return ..()
	if (!ishuman(viewer) || viewer.incapacitated() || !within_reach(viewer, src, KETTLE_HULL_RADIUS))
		return TRUE
	var/mob/living/human/H = viewer
	switch (action)
		if ("system")
			toggle_system(params ? params["value"] : null, H)
		if ("charge")
			var/given = charge_rover()
			to_chat(H, given ? SPAN_NOTICE("The socket gives the rover [round(given)] units of charge.") : SPAN_WARNING("No rover beside the hull needs charge, or the battery is too low to share."))
		if ("cell_mode")
			cabin()
			cell_emergency = !cell_emergency
			to_chat(H, cell_emergency ? SPAN_WARNING("Fuel cell set to emergency burn. It will draw on the ascent propellant.") : SPAN_NOTICE("Fuel cell set to reserve only. It keeps [KETTLE_ASCENT_METHALOX] methalox for ascent."))
		if ("unfold_leaf")
			var/added = unfold_leaves()
			to_chat(H, added ? SPAN_NOTICE("The second solar leaf unfolds.") : SPAN_WARNING("There is no clear ground beside the hull for the other leaf."))
		if ("suit_service")
			var/list/res = service_suit(H)
			to_chat(H, (res["o2_added"] > 0 || res["heat_added"] > 0) ? SPAN_NOTICE(res["msg"]) : SPAN_WARNING(res["msg"]))
		if ("drink")
			drink_water(H)
		if ("strap")
			if (!H.client)
				return TRUE
			if ((H.client.ckey in strapped) && get_turf(H) == get_turf(src))
				strapped -= H.client.ckey
				to_chat(H, SPAN_NOTICE("You unstrap from \the [src]."))
			else if (get_turf(H) != get_turf(src))
				to_chat(H, SPAN_WARNING("Stand on \the [src] to strap in."))
			else if (length(crew()) >= lift_seats)
				to_chat(H, SPAN_WARNING("Every seat is taken."))
			else
				strapped |= H.client.ckey
				to_chat(H, SPAN_NOTICE("You strap into \the [src]."))
		if ("liftoff")
			deorbit_prompt(H)
	if (GLOB.nanomanager)
		GLOB.nanomanager.update_uis(src)
	return TRUE

// ---------------------------------------------------------------- the hull

/obj/structure/lander_hull
	name = "lander hull"
	desc = "A pressure panel of a lander's hull, with a teal band and hand-painted labels."
	icon = 'icons/obj/lander_gear.dmi'
	icon_state = "panel"
	pixel_x = -16
	tilt_icon = 'icons/obj/lander_gear_tilt.dmi'
	tilt_state = "*"
	tilt_foot = 40
	tilt_low = "panel_low"
	anchored = TRUE
	density = TRUE
	flammable = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	var/condition = KETTLE_PANEL_CONDITION

/obj/structure/lander_hull/tilt_look()
	return icon_state

/// Returns the Kettle this panel belongs to, or null.
/obj/structure/lander_hull/proc/kettle()
	for (var/obj/structure/landed_lander/kettle/K in range(KETTLE_HULL_RADIUS, src))
		if (!QDELETED(K))
			return K
	return null

/obj/structure/lander_hull/examine(mob/user)
	..()
	if (condition <= 0)
		to_chat(user, SPAN_WARNING("It is holed. A hull patch kit seals it."))
	else if (condition < KETTLE_PANEL_CONDITION)
		to_chat(user, SPAN_WARNING("It is dented."))

/// Damages the panel. One worn through lets the cabin's air out.
/obj/structure/lander_hull/proc/take_hit(amount)
	if (amount <= 0 || condition <= 0)
		return
	var/obj/structure/landed_lander/kettle/K = kettle()
	if (K)
		K.cabin() // the time so far ran on a sound hull
	condition = max(0, condition - amount)
	if (condition <= 0)
		visible_message(SPAN_DANGER("\The [src] is holed!"))

/obj/structure/lander_hull/Destroy()
	var/obj/structure/landed_lander/kettle/K = kettle()
	if (K)
		K.invalidate_parts()
	return ..()

/obj/structure/lander_hull/attackby(obj/item/W as obj, mob/user as mob)
	if (istype(W, /obj/item/habitat_sealant))
		if (condition >= KETTLE_PANEL_CONDITION)
			to_chat(user, SPAN_NOTICE("\The [src] is sound."))
			return
		if (condition > KETTLE_PANEL_CONDITION / 2)
			to_chat(user, SPAN_NOTICE("\The [src] is only scratched and still seals."))
			return
		to_chat(user, SPAN_NOTICE("You start patching \the [src]..."))
		if (!do_after(user, 50, src) || QDELETED(src) || QDELETED(user) || !Adjacent(user) || QDELETED(W) || user.get_active_hand() != W || condition >= KETTLE_PANEL_CONDITION)
			return
		var/obj/structure/landed_lander/kettle/K = kettle()
		if (K)
			K.cabin() // the time so far ran on the holed hull
		condition = KETTLE_PANEL_CONDITION
		qdel(W)
		to_chat(user, SPAN_NOTICE("You seal \the [src]."))
		return
	if (istype(W) && W.force > 0 && user.a_intent == I_HARM)
		user.do_attack_animation(src)
		user.visible_message(SPAN_DANGER("[user] hits \the [src] with \the [W]!"))
		take_hit(W.force)
		return
	return ..()

/obj/structure/lander_hull/CanPass(atom/movable/mover, turf/target, height = 0, air_group = 0)
	return istype(mover, /obj/effect/effect/smoke) ? FALSE : !density

/obj/structure/lander_hull/bullet_act(obj/item/projectile/P, def_zone)
	take_hit(P.damage)
	return ..()

/obj/structure/lander_hull/ex_act(severity)
	take_hit(severity <= 2 ? KETTLE_PANEL_CONDITION : KETTLE_PANEL_CONDITION / 4)

/obj/structure/lander_hull/hatch
	name = "lander hatch"
	desc = "A one-person airlock with a hatch on each side. Use it to pass through."
	icon_state = "hatch"
	tilt_low = "hatch_low"
	tilt_doorway = TRUE
	/// Whether someone is in the lock now.
	var/tmp/cycling = FALSE
	/// Incremented per cycle so a failsafe timer only releases the cycle that armed it.
	var/tmp/cycle_token = 0

/obj/structure/lander_hull/hatch/after_load()
	..()
	cycling = FALSE
	show_doors(FALSE) // nobody was left halfway through it

/// Releases a lock cycle if a sleep aborted unexpectedly.
/obj/structure/lander_hull/hatch/proc/cycle_timeout(token)
	if (QDELETED(src) || !cycling || cycle_token != token)
		return
	show_doors(FALSE)
	cycling = FALSE

/// Draws both doors open or shut; moving plays the swing instead.
/obj/structure/lander_hull/hatch/proc/show_doors(open, moving = FALSE)
	icon_state = moving ? (open ? "hatch_opening" : "hatch_closing") : (open ? "hatch_open" : "hatch")
	tilt_low = open ? "hatch_open_low" : "hatch_low"
	layer = open || moving ? MOB_LAYER + 0.9 : initial(layer) // whoever walks through is seen in the opening

/// Shuts the doors behind whoever went through, and frees the lock once they are shut.
/obj/structure/lander_hull/hatch/proc/shut_doors()
	set waitfor = FALSE
	var/token = ++cycle_token
	addtimer(CALLBACK(src, PROC_REF(cycle_timeout), token), KETTLE_HATCH_SWING + 20)
	show_doors(FALSE, TRUE)
	sleep(KETTLE_HATCH_SWING)
	if (QDELETED(src))
		return
	show_doors(FALSE)
	cycling = FALSE

/// Puts A on T, next to where it is, and draws it going there at H's walk through the hatch.
/obj/structure/lander_hull/hatch/proc/step_over(mob/living/human/H, atom/movable/A, turf/T)
	if (QDELETED(H) || QDELETED(A) || !isturf(T))
		return
	var/turf/from = A.loc
	if (!isturf(from) || from == T)
		return
	var/mob/living/human/walker = ishuman(A) ? A : null
	var/dx = clamp((T.x - from.x) * 32 - A.step_x, -32, 32) // a longer slide would be drawn as a jump
	var/dy = clamp((T.y - from.y) * 32 - A.step_y, -32, 32)
	if (walker)
		walker.human_tile_slide_claim()
		if (walker == H)
			walker.set_dir(get_dir(from, T))
	A.forceMove(T)
	if (QDELETED(A) || A.loc != T)
		return
	if (!walker)
		H.human_tile_drag_slide(A, from, KETTLE_HATCH_STEP)
	else if (walker.client)
		walker.human_subtile_smooth_pulse(dx, dy, KETTLE_HATCH_STEP)
	else
		walker.human_tile_step_slide(dx, dy, KETTLE_HATCH_STEP)

/// Walks H through the open hatch to T, with what they pull behind them.
/obj/structure/lander_hull/hatch/proc/walk_through(mob/living/human/H, turf/T)
	if (QDELETED(src) || QDELETED(H) || !isturf(T))
		return
	var/turf/lock = loc
	var/turf/near = H.loc
	var/atom/movable/pulled = H.pulling
	if (pulled && (QDELETED(pulled) || pulled.anchored || get_dist(pulled, src) > 2))
		pulled = null
	step_over(H, H, lock)
	if (pulled && !QDELETED(pulled) && isturf(pulled.loc))
		step_over(H, pulled, near)
	if (QDELETED(src) || QDELETED(H))
		return
	var/mob/pulled_mob = ismob(pulled) ? pulled : null
	var/extra = (H.client || (pulled_mob && !QDELETED(pulled_mob) && pulled_mob.client)) ? world.tick_lag : 0
	sleep(KETTLE_HATCH_STEP + extra) // a player's last slide has to end first
	if (QDELETED(src) || QDELETED(H) || H.loc != lock) // taken out of the lock some other way
		return
	if (!way_clear(T)) // blocked while they were in the lock
		to_chat(H, SPAN_WARNING("Something blocks the far side of \the [src]."))
		if (isturf(near) && way_clear(near))
			step_over(H, H, near)
		return // else they stand in the lock, and can step out either way
	step_over(H, H, T)
	if (!still_pulls(H, pulled, near))
		return
	step_over(H, pulled, lock)
	if (QDELETED(src) || QDELETED(pulled))
		return
	extra = ((!QDELETED(H) && H.client) || (pulled_mob && !QDELETED(pulled_mob) && pulled_mob.client)) ? world.tick_lag : 0
	sleep(KETTLE_HATCH_STEP + extra) // a player's last slide has to end first
	if (QDELETED(src) || !still_pulls(H, pulled, lock) || H.loc != T)
		return
	if (!way_clear(T))
		if (isturf(near) && way_clear(near))
			step_over(H, pulled, near)
		return
	step_over(H, pulled, T)
	H.start_pulling(pulled)

/// Returns TRUE while H still pulls A, which stands on T and can be moved.
/obj/structure/lander_hull/hatch/proc/still_pulls(mob/living/human/H, atom/movable/A, turf/T)
	return A && !QDELETED(H) && !QDELETED(A) && H.pulling == A && !A.anchored && A.loc == T

/// Returns the turf on the far side of the hatch from user, or null when they stand beside it.
/obj/structure/lander_hull/hatch/proc/far_side(mob/user)
	var/turf/inside = get_step(src, turn(dir, 180))
	var/turf/outside = get_step(src, dir)
	var/turf/T = get_turf(user)
	if (T == inside)
		return outside
	if (T == outside)
		return inside
	return null

/// Returns TRUE when nothing solid stands on T.
/obj/structure/lander_hull/hatch/proc/way_clear(turf/T)
	if (!T || T.density)
		return FALSE
	for (var/atom/movable/A in storey_contents_at(T, 0))
		if (A.density && !isliving(A))
			return FALSE
	return TRUE

/obj/structure/lander_hull/hatch/attack_hand(mob/user as mob)
	var/mob/living/human/H = user
	if (!istype(H) || H.incapacitated())
		return
	var/turf/T = far_side(H)
	if (!T)
		to_chat(H, SPAN_WARNING("Stand right in front of \the [src] to go through it."))
		return
	if (cycling)
		to_chat(H, SPAN_WARNING("\The [src] is in use."))
		return
	if (!way_clear(T))
		to_chat(H, SPAN_WARNING("Something blocks the far side of \the [src]."))
		return
	var/obj/structure/landed_lander/kettle/K = kettle()
	var/leaving = !istype(T, /turf/floor/lander_deck)
	if (leaving && !T.outside_air_breathable() && !H.pressure_suit_sealed())
		if (WWinput(H, "There is no air to breathe outside and your suit is not sealed. Go out?", "Lander hatch", "Stay inside", list("Go out", "Stay inside")) != "Go out")
			return
		if (cycling || QDELETED(src) || QDELETED(H) || H.incapacitated() || far_side(H) != T || !way_clear(T))
			return
	var/holed = condition <= 0
	cycling = TRUE
	var/token = ++cycle_token
	addtimer(CALLBACK(src, PROC_REF(cycle_timeout), token), KETTLE_HATCH_TIMEOUT)
	var/shutting = FALSE
	try
		if (holed)
			to_chat(H, SPAN_WARNING("The hatch is holed and swings freely."))
		else
			var/powered = K && !QDELETED(K) && K.power_seconds > 0
			to_chat(H, SPAN_NOTICE(powered ? "The lock hisses as it cycles..." : "The lock has no power. You start cranking it round by hand..."))
			if (!do_after(H, powered ? KETTLE_HATCH_TIME : KETTLE_HATCH_HAND_TIME, src) || QDELETED(src) || QDELETED(H) || far_side(H) != T || !way_clear(T))
				cycling = FALSE
				return
		playsound(loc, 'sound/machines/steam_ending.ogg', 40, TRUE)
		show_doors(TRUE, TRUE)
		sleep(KETTLE_HATCH_SWING)
		if (QDELETED(src))
			return
		show_doors(TRUE)
		if (!QDELETED(H) && !H.incapacitated() && far_side(H) == T && way_clear(T))
			if (!holed && K && !QDELETED(K))
				K.cabin()
				K.oxygen_reserve = max(0, K.oxygen_reserve - KETTLE_HATCH_OXYGEN)
			walk_through(H, T)
			sleep(KETTLE_HATCH_STEP)
		if (!QDELETED(src))
			shutting = TRUE
			shut_doors()
	catch(var/exception/e)
		if (!QDELETED(src))
			show_doors(FALSE)
			cycling = FALSE
		throw e
	if (!shutting && !QDELETED(src))
		show_doors(FALSE)
		cycling = FALSE

// ---------------------------------------------------------------- legs and leaves

/obj/structure/lander_leg
	name = "landing leg"
	desc = "A sprung leg with a wide foot."
	icon = 'icons/obj/lander_craft.dmi'
	icon_state = "leg"
	pixel_x = -48
	pixel_y = -24
	tilt_icon = 'icons/obj/lander_gear_tilt.dmi'
	tilt_state = "*" // each corner's leg is turned its own way
	tilt_foot = 40
	tilt_reaches = 45 // out to the right of its front
	anchored = TRUE
	density = FALSE
	layer = 2.9
	flammable = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE

/obj/structure/lander_leg/tilt_look()
	return icon_state

// Seen on a tilted screen alone: the flat view looks straight down into the cabin, and its own picture is empty.
/obj/structure/lander_dome
	name = "lander dome"
	desc = "The rounded roof of a landed Kettle."
	icon = 'icons/obj/lander_dome_tilt.dmi'
	icon_state = "dome_off-0"
	tilt_icon = 'icons/obj/lander_dome_tilt.dmi'
	tilt_state = "dome"
	tilt_foot = 8
	tilt_low = "dome_off"
	tilt_roof = TRUE
	anchored = TRUE
	density = FALSE
	mouse_opacity = 0
	flammable = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE

/obj/structure/lander_leaf
	name = "solar leaf"
	desc = "A fan of solar cells folded out from a lander's hull. The lander's systems panel folds it away."
	icon = 'icons/obj/lander_gear.dmi'
	icon_state = "leaf"
	pixel_x = -16
	tilt_icon = 'icons/obj/lander_gear_tilt.dmi'
	tilt_state = "*" // it leans away from the hull
	tilt_foot = 40
	anchored = TRUE
	density = TRUE
	flammable = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE

/obj/structure/lander_leaf/Destroy()
	for (var/obj/structure/landed_lander/kettle/K in landed_landers)
		if (!QDELETED(K) && K.z == z && abs(K.x - x) <= KETTLE_LEAF_REACH && abs(K.y - y) <= KETTLE_LEAF_REACH)
			K.invalidate_parts()
	return ..()

/obj/structure/lander_leaf/tilt_look()
	return icon_state

#undef KETTLE_SEATS
#undef KETTLE_HULL_RADIUS
#undef KETTLE_LEAF_REACH
#undef KETTLE_HIDES
#undef KETTLE_ASCENT_METHALOX
#undef KETTLE_START_OXYGEN
#undef KETTLE_START_WATER
#undef KETTLE_SOLAR_GAIN
#undef KETTLE_CELL_GAIN
#undef KETTLE_CELL_METHALOX
#undef KETTLE_CELL_WATER
#undef KETTLE_CRACK_OXYGEN
#undef KETTLE_CRACK_WATER
#undef KETTLE_HATCH_TIME
#undef KETTLE_HATCH_HAND_TIME
#undef KETTLE_HATCH_OXYGEN
#undef KETTLE_HATCH_SWING
#undef KETTLE_HATCH_STEP
#undef KETTLE_PANEL_CONDITION
#undef KETTLE_SOCKET_REACH
#undef KETTLE_SOCKET_CHARGE
#undef KETTLE_SOCKET_SECONDS
#undef KETTLE_SOCKET_KEEP
#undef KETTLE_SUIT_KEEP
#undef KETTLE_DRINK_UNITS
#undef KETTLE_HATCH_TIMEOUT
