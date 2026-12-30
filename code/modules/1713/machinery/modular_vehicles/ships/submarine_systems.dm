// A player submarine's submerged systems (ocean phase 3).
//
// - Battery: submerged, the motor, the floodlights and the sonar run on the
//   battery bank; on the surface the diesel charges it. A flat battery
//   stops the boat where it is until it surfaces.
// - Floodlights: a white beam from the bow, switched at the ballast station,
//   that drains the battery while the boat is submerged.
// - Hull depth rating: a steel hull is built for open water. Deeper than its
//   rating the hull groans and springs leaks; each leak vents hull air (the
//   blowers then spend the air bank) until a shoring kit plugs it. Deep hull
//   plating, fitted at the ballast station, rates the hull for the deep.
// - Sonar ping: a loud pulse that reports the rock around the boat and the
//   contacts in range, for a slice of the battery.
//
// All of it is plain numbers on the boat (saved) and is advanced with the
// hull air (submarine_air.dm), so an empty boat costs nothing.

// Battery capacity and costs, in battery units (one unit = one second of floodlights).
#define SUB_BATTERY_MAX 5400
// Battery per tile: code/__defines/_submarine_definitions.dm
#define SUB_BATTERY_FLOODLIGHTS_PER_SECOND 1
#define SUB_BATTERY_PING 30
#define SUB_BATTERY_CHARGE_PER_SECOND 45
#define SUB_FLOODLIGHT_RANGE 7
// Per second and per zone too deep: chance (percent) of a new leak.
#define SUB_LEAK_CHANCE_PER_SECOND 3
#define SUB_LEAKS_MAX 6
#define SUB_SONAR_RANGE 20
#define SUB_SHORING_TIME (5 SECONDS)
#define SUB_PLATING_TIME (10 SECONDS)
#define SUB_EMERGENCY_BLOW_COST 300

/obj/structure/vehicleparts/axis/ship/submarine
	var/battery = SUB_BATTERY_MAX
	var/floodlights = FALSE
	// The deepest sea zone (seabed.dm) the hull stands up to.
	var/hull_rating = SEA_ZONE_OPEN
	var/hull_leaks = 0
	var/tmp/battery_warned = FALSE
	var/tmp/obj/floodlight_source = null

/obj/structure/vehicleparts/axis/ship/submarine/persistence_runtime_var(key)
	return (key in list("battery_warned", "floodlight_source")) || ..(key)

// How many of a fitting stand in her hull sections.
/// Returns how many fittings of fitting_type are on the boat's frames.
/obj/structure/vehicleparts/axis/ship/submarine/proc/fitting_count(fitting_type)
	. = 0
	for (var/obj/structure/vehicleparts/frame/F in frames())
		for (var/obj/O in get_turf(F)) // any storey: a vehicle's parts share its frame's tile
			if (istype(O, fitting_type))
				.++

// The cells under her deck hold half a bank; each battery bank adds a bank.
// So the pen's boats, with one bank each, hold SUB_BATTERY_MAX, and a boat
// drawn with more banks dives longer (sub_draught.dm).
/// Returns the battery capacity, scaling with battery fittings.
/obj/structure/vehicleparts/axis/ship/submarine/proc/battery_capacity()
	return submarine_battery_capacity(fitting_count(/obj/structure/vehicleparts/sub_fitting/battery))

// The boat and her sheet (naval/sub_figures.dm) both reckon with these.
/// Returns the battery units a boat with the given number of battery banks holds.
/proc/submarine_battery_capacity(banks)
	return SUB_BATTERY_MAX * (1 + max(0, banks)) / 2

/// Returns the tiles a charge of battery units drives a submerged boat that takes interval tenths of a second a tile, with or without her floodlights lit.
/proc/submarine_battery_tiles(charge, interval, floodlights = FALSE)
	var/per_tile = SUB_BATTERY_PER_TILE + (floodlights ? SUB_BATTERY_FLOODLIGHTS_PER_SECOND * interval / 10 : 0)
	return round(max(0, charge) / per_tile)

/// Returns the seconds on the surface that charge a flat battery of the given capacity.
/proc/submarine_battery_charge_seconds(capacity)
	return round(max(0, capacity) / SUB_BATTERY_CHARGE_PER_SECOND)

/// Returns the sonar pings a charge of battery units pays for.
/proc/submarine_battery_pings(charge)
	return round(max(0, charge) / SUB_BATTERY_PING)

// Draws from the battery; TRUE when it held enough.
/// Draws amount from the battery. Returns TRUE if there was enough charge.
/obj/structure/vehicleparts/axis/ship/submarine/proc/battery_draw(amount)
	if (amount <= 0)
		return TRUE
	var/paid = battery >= amount
	battery = max(0, battery - amount)
	if (!battery && !battery_warned)
		battery_warned = TRUE
		crew_message(SPAN_DANGER("The battery is flat! The motors, floodlights and sonar are dead until you surface to charge it."))
		update_floodlights()
	return paid

// One systems step of seconds, run with the hull air.
/// Advances battery charge and drain, floodlights and hull pressure by seconds.
/obj/structure/vehicleparts/axis/ship/submarine/proc/systems_step(seconds)
	if (seconds <= 0)
		return
	if (!submerged)
		battery = min(battery_capacity(), battery + SUB_BATTERY_CHARGE_PER_SECOND * seconds)
		battery_warned = FALSE
		var/turf/surf_t = boat_turf()
		if (surf_t && (weather_wind_at(surf_t) >= 3 || sea_murk_at(surf_t) >= 2 || sea_swell_at(surf_t) >= 3))
			var/hatch_flood = 0
			for (var/obj/structure/vehicleparts/frame/F in frames())
				if (istype(F, /obj/structure/vehicleparts/frame/ship/steel/submarine/hatch))
					var/obj/structure/vehicleparts/frame/ship/steel/submarine/hatch/H = F
					if (!H.density || H.doors_open())
						hatch_flood += 1.0 * seconds
				for (var/obj/structure/torpedo_tube/tube in storey_contents(get_turf(F), F))
					if (tube.outer_open)
						hatch_flood += 1.5 * seconds
			if (hatch_flood > 0)
				add_hull_leak(hatch_flood)
		return
	if (floodlights && battery > 0)
		battery_draw(SUB_BATTERY_FLOODLIGHTS_PER_SECOND * seconds)
	hull_pressure_step(seconds)
	if (hull_leaks > 0)
		add_hull_leak(hull_leaks * 0.25 * seconds)
	// Periscope depth (-1) experiences surface swell trim wash and open-hatch flooding;
	// deep storeys (<= -2) ignore surface weather completely.
	if (dive_storey == -1)
		var/turf/surf = periscope_turf()
		if (periscope_heavy_sea(surf))
			if (world.time >= trim_wash_warned_at + 100)
				trim_wash_warned_at = world.time
				crew_message(SPAN_WARNING("Heavy sea swell washes across \the [src] at periscope depth."))
			for (var/mob/M in periscope_watchers)
				if (!QDELETED(M))
					shake_camera(M, 2, 1)
			var/peri_flood = 0
			for (var/obj/structure/vehicleparts/frame/F in frames())
				if (istype(F, /obj/structure/vehicleparts/frame/ship/steel/submarine/hatch))
					var/obj/structure/vehicleparts/frame/ship/steel/submarine/hatch/H = F
					if (!H.density || H.doors_open())
						peri_flood += 1.5 * seconds
				for (var/obj/structure/torpedo_tube/tube in storey_contents(get_turf(F), F))
					if (tube.outer_open)
						peri_flood += 2.0 * seconds
			if (peri_flood > 0)
				add_hull_leak(peri_flood)
	else
		for (var/obj/structure/vehicleparts/frame/F in frames())
			for (var/obj/structure/torpedo_tube/tube in storey_contents(get_turf(F), F))
				if (tube.outer_open)
					add_hull_leak(2.0 * seconds)

// The depth zone the boat lies in now (0 on the surface).
/// Returns the sea depth zone the boat is in, or 0 on the surface.
/obj/structure/vehicleparts/axis/ship/submarine/proc/boat_zone()
	// Down the water storeys (submarine_storeys.dm).
	return (submerged && dive_storey < 0) ? sea_zone_for_storey(dive_storey) : 0

/// Applies hull pressure stress for seconds if the boat is deeper than its hull rating, possibly springing a leak.
/obj/structure/vehicleparts/axis/ship/submarine/proc/hull_pressure_step(seconds)
	var/over = boat_zone() - hull_rating
	if (over <= 0)
		return
	if (prob(min(100, SUB_LEAK_CHANCE_PER_SECOND * over * seconds)) && hull_leaks < SUB_LEAKS_MAX)
		hull_leaks++
		crew_message(SPAN_DANGER("A rivet bursts with a crack and water sprays into the hull! ([hull_leaks] leak\s)"))
	else if (prob(10))
		crew_message(SPAN_WARNING("The hull groans under the weight of the water. It is not built for [sea_zone_name(boat_zone())]."))

// ---- Floodlights ----

/// Returns the ship wheel that carries the floodlights, or null.
/obj/structure/vehicleparts/axis/ship/submarine/proc/floodlight_holder()
	for (var/obj/structure/vehicleparts/shipwheel/W in transporting)
		if (W.ship == src)
			return W
	return null

/// Returns TRUE when the floodlights are on, submerged and powered.
/obj/structure/vehicleparts/axis/ship/submarine/proc/floodlights_lit()
	return floodlights && submerged && battery > 0

/// Updates the floodlight light source on its holder.
/obj/structure/vehicleparts/axis/ship/submarine/proc/update_floodlights()
	var/obj/O = floodlight_holder()
	if (floodlight_source && floodlight_source != O)
		floodlight_source.set_light(0)
		SET_WEAK(floodlight_source, null)
	if (!O)
		return
	if (floodlights_lit())
		O.set_light(SUB_FLOODLIGHT_RANGE, 1, "#e8f4ff")
		SET_WEAK(floodlight_source, O)
	else
		O.set_light(0)
		SET_WEAK(floodlight_source, null)

/// Switches the floodlights on or off, telling user.
/obj/structure/vehicleparts/axis/ship/submarine/proc/set_floodlights(on, mob/user)
	floodlights = on
	update_floodlights()
	if (user)
		to_chat(user, SPAN_NOTICE(on ? "You throw the floodlight switch.[submerged ? "" : " They light once the boat dives."]" : "You switch the floodlights off."))

// ---- Sonar ----

// Tiles of open sea from T in direction d before rock, up to range.
/// Returns how many clear tiles a sonar ping travels from T in direction d, up to range.
/proc/sonar_clear_run(turf/T, d, range, storey = 0)
	. = 0
	var/turf/at = T
	while (. < range)
		at = get_step(at, d)
		// Open water at that storey down the water storeys (storey_sea_columns.dm).
		if (storey >= 0 || !sea_storey_is_water(at, storey))
			return
		.++

/// Returns the sonar report as a list of text lines.
/obj/structure/vehicleparts/axis/ship/submarine/proc/sonar_lines()
	. = list()
	var/turf/here = boat_turf()
	. += "Depth: [sea_zone_name(boat_zone())]. Hull rated for [sea_zone_name(hull_rating)]."
	var/list/rock = list()
	for (var/d in alldirs)
		var/run = sonar_clear_run(here, d, SUB_SONAR_RANGE, min(dive_storey, 0))
		if (run < SUB_SONAR_RANGE)
			rock += "[dir2text(d)] [run + 1]"
	. += rock.len ? "Rock: [jointext(rock, ", ")] tiles." : "Open water all around."
	var/fish = fish_finder_line(periscope_turf()) // fishing_grounds.dm
	if (fish)
		. += fish
	. += contacts()

/// Sends a sonar ping for user, using battery. Returns FALSE if not submerged or too low on power.
/obj/structure/vehicleparts/axis/ship/submarine/proc/sonar_ping(mob/user)
	if (!submerged)
		to_chat(user, SPAN_WARNING("The sonar only works submerged."))
		return FALSE
	if (battery < SUB_BATTERY_PING)
		to_chat(user, SPAN_WARNING("The battery is too low for a ping."))
		return FALSE
	battery_draw(SUB_BATTERY_PING)
	crew_message(SPAN_NOTICE("<b>PING.</b> [user] sends a sonar pulse:"))
	for (var/line in sonar_lines())
		crew_message(line)
	// Sea animals hear it (storey_sea_life.dm).
	if (storey_dived())
		sea_noise(boat_turf(), SUB_SONAR_RANGE, dive_storey)
	return TRUE

// A blow to the hull (a mine, naval/naval_mines.dm) springs this many leaks.
/// Adds count leaks to the hull, up to the maximum, and warns the crew.
/obj/structure/vehicleparts/axis/ship/submarine/proc/spring_leaks(count)
	var/was = hull_leaks
	hull_leaks = min(SUB_LEAKS_MAX, hull_leaks + count)
	if (hull_leaks > was)
		crew_message(SPAN_DANGER("Plates buckle and water sprays into the hull! ([hull_leaks] leak\s)"))

// ---- Reports and repairs ----

/// Returns a text report of battery, floodlights and hull rating.
/obj/structure/vehicleparts/axis/ship/submarine/proc/systems_report()
	return "Battery [round(100 * battery / battery_capacity())]%[submerged ? "" : ", charging"]. Floodlights [floodlights ? "on" : "off"]. Hull rated for [sea_zone_name(hull_rating)]; [hull_leaks ? "[hull_leaks] leak\s" : "no leaks"]. [craft_of_axis(src).magnetic_text()]"

/obj/item/sub_hull_plating
	name = "deep hull plating"
	desc = "Curved steel plates and stiffening ribs that rate a submarine's hull for the deep. Use it on the boat's ballast and periscope station."
	icon = 'icons/obj/materials.dmi'
	icon_state = "sheet-plasteel"
	w_class = ITEM_SIZE_LARGE

/obj/structure/vehicleparts/sub_station/attackby(obj/item/W, mob/user)
	var/obj/structure/vehicleparts/axis/ship/submarine/B = boat()
	if (B && istype(W, /obj/item/weapon/shoring_kit))
		if (!B.hull_leaks)
			to_chat(user, SPAN_NOTICE("The hull has no leaks to shore up."))
			return
		to_chat(user, SPAN_NOTICE("You wedge timbers against the worst leak..."))
		if (!do_after(user, trade_time(user, SUB_SHORING_TIME, "mechanic"), src) || QDELETED(W) || QDELETED(B) || !B.hull_leaks)
			return
		B.hull_leaks--
		qdel(W)
		B.crew_message(SPAN_NOTICE("[user] shores up a leak. [B.hull_leaks ? "[B.hull_leaks] leak\s left." : "The hull is tight again."]"))
		return
	if (B && istype(W, /obj/item/sub_hull_plating))
		if (B.hull_rating >= SEA_ZONE_DEEP)
			to_chat(user, SPAN_NOTICE("\The [B] already has deep hull plating."))
			return
		if (B.submerged)
			to_chat(user, SPAN_WARNING("Fit the plating on the surface."))
			return
		to_chat(user, SPAN_NOTICE("You start riveting the plating over the hull..."))
		if (!do_after(user, trade_time(user, SUB_PLATING_TIME, "mechanic"), src) || QDELETED(W) || QDELETED(B) || B.submerged)
			return
		B.hull_rating = SEA_ZONE_DEEP
		B.hull_leaks = 0
		qdel(W)
		to_chat(user, SPAN_NOTICE("\The [B] is now rated for the deep."))
		return
	return ..()

// ---- Hard dive suit ----

/obj/item/clothing/suit/pressure_suit/diving/hard
	name = "hard dive suit"
	desc = "A jointed steel suit with a hard torso, built to walk the seabed down to the deep. Sealed with a hard dive helmet and an air bottle. It is heavy and slow."
	icon_state = "hard_dive_suit"
	item_state = "hard_dive_suit"
	depth_rating = SEA_ZONE_DEEP
	slowdown = 3
	armor = list(melee = 30, arrow = 20, gun = 10, energy = 5, bomb = 30, bio = 100, rad = 40)

/obj/item/clothing/head/pressure_helmet/diving/hard
	name = "hard dive helmet"
	desc = "A heavy steel helmet with thick ports and a bright lamp. It locks onto a diving dress or a hard dive suit. Use it in hand to switch the lamp."
	icon_state = "hard_dive_helmet"
	item_state = "hard_dive_helmet"
	brightness_on = 6
	armor = list(melee = 30, arrow = 20, gun = 10, energy = 5, bomb = 30, bio = 100, rad = 40)

/// Returns a plain-English reason if surfacing or ascending to target_storey is blocked by an overhead obstacle, or null if clear.
/obj/structure/vehicleparts/axis/ship/submarine/proc/surface_blocked(target_storey = 0)
	if (target_storey < 0)
		var/why = storey_room(target_storey)
		if (why)
			return why
		for (var/obj/structure/vehicleparts/frame/F in frames())
			var/turf/T = get_turf(F)
			if (T && habitat_storey_in_way(T, target_storey, target_storey))
				return "A seabed structure lies overhead at [T.x],[T.y]."
		return null
	for (var/obj/structure/vehicleparts/frame/F in frames())
		var/turf/T = get_turf(F)
		if (!T)
			return "The boat lies at the edge of the world."
		if (T.density || !istype(T, /turf/floor/beach/water))
			return "Land or an island blocks the surface above."
		if (istype(T, /turf/floor/beach/water/ice) && !(storey_locate_at(/obj/structure/ice_hole, T, 0)))
			return "Ice covers the water above."
		if (vessel_at(T) || craft_holding(T))
			return "A vessel or carrier hull lies directly overhead."
		for (var/atom/movable/A in T) // any storey: !storey_of(A) checks surface storey
			if (A.loc == T && A.density && A.aloft_in != src && !storey_of(A) && !istype(A, /atom/movable/lighting_overlay))
				return "\The [A] blocks the surface above."
	return null

/// Rapidly spends compressed air_bank to ascend storey by storey, checking overhead clearance and lock-out safety. Returns null on surface, or refusal/halt text.
/obj/structure/vehicleparts/axis/ship/submarine/proc/emergency_blow(mob/user = null)
	if (!submerged)
		var/already = "The boat is already on the surface."
		if (user)
			to_chat(user, SPAN_WARNING(already))
		return already
	if (air_bank <= 0)
		var/no_air = "Cannot emergency blow: the compressed air bank is empty."
		if (user)
			to_chat(user, SPAN_WARNING(no_air))
		return no_air
	for (var/obj/structure/vehicleparts/frame/F in frames())
		var/turf/FT = get_turf(F)
		if (!FT)
			continue
		for (var/obj/structure/torpedo_tube/tube in storey_contents(FT, F))
			if (tube.diver_in_tube)
				var/tube_msg = tube.outer_open ? "Cannot emergency blow: a diver is inside a flooded torpedo tube with its outer door open." : "Cannot emergency blow: a diver is inside a torpedo tube."
				if (user)
					to_chat(user, SPAN_WARNING(tube_msg))
				return tube_msg
		if (istype(F, /obj/structure/vehicleparts/frame/ship/steel/submarine/hatch))
			var/obj/structure/vehicleparts/frame/ship/steel/submarine/hatch/H = F
			var/inner_open = H.doors_open()
			var/improper_state = !H.outer_dogged || inner_open || !H.density
			if (improper_state)
				for (var/mob/living/M in storey_contents(FT, F))
					if (M.loc == FT && M.can_walk_seabed())
						var/lock_msg = "Cannot emergency blow: a diver occupies an unsealed lock-out chamber. Dog the outer hatch and clear the chamber first."
						if (user)
							to_chat(user, SPAN_WARNING(lock_msg))
						return lock_msg
	if (moving)
		moving = FALSE
		stopmovementloop()
	vehicle_offset_settle()
	if (dive_storey >= 0)
		var/flat_block = surface_blocked(0)
		if (flat_block)
			var/halt_flat = "Emergency blow halted beneath an overhead obstacle: [flat_block]"
			if (user)
				to_chat(user, SPAN_DANGER(halt_flat))
			crew_message(SPAN_DANGER(halt_flat))
			return halt_flat
		air_bank = max(0, air_bank - SUB_EMERGENCY_BLOW_COST)
		storey_change_depth(FALSE)
		submerged = FALSE
		update_boat_lights()
		end_all_periscopes()
		crew_message(SPAN_NOTICE("Compressed air blows the ballast tanks dry and [src] rockets to the surface!"))
		return null
	while (dive_storey < 0)
		if (air_bank <= 0)
			var/dry_msg = "Emergency blow halted at [-dive_storey] storey\s down: the compressed air bank ran dry."
			if (user)
				to_chat(user, SPAN_DANGER(dry_msg))
			crew_message(SPAN_DANGER(dry_msg))
			return dry_msg
		var/next_storey = dive_storey + 1
		var/blocked = surface_blocked(next_storey)
		if (blocked)
			var/halt_msg = "Emergency blow halted beneath an overhead obstacle: [blocked]"
			if (user)
				to_chat(user, SPAN_DANGER(halt_msg))
			crew_message(SPAN_DANGER(halt_msg))
			return halt_msg
		air_bank = max(0, air_bank - SUB_EMERGENCY_BLOW_COST)
		if (next_storey < 0)
			dive_storey = next_storey
			storey_redraw()
			crew_message(SPAN_NOTICE("Compressed air roars into the ballast tanks: [src] shoots up to [-dive_storey] storey\s under the surface."))
		else
			storey_change_depth(FALSE)
			submerged = FALSE
			update_boat_lights()
			end_all_periscopes()
			crew_message(SPAN_NOTICE("Compressed air blows the ballast tanks dry and [src] rockets to the surface!"))
			return null
	return null

#undef SUB_BATTERY_FLOODLIGHTS_PER_SECOND
#undef SUB_BATTERY_CHARGE_PER_SECOND
#undef SUB_FLOODLIGHT_RANGE
#undef SUB_LEAK_CHANCE_PER_SECOND
#undef SUB_LEAKS_MAX
#undef SUB_SONAR_RANGE
#undef SUB_SHORING_TIME
#undef SUB_PLATING_TIME
#undef SUB_EMERGENCY_BLOW_COST
