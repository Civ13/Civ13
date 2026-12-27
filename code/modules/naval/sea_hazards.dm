// ============================================================
// Hazards and finds at sea: lightning on masts, flotsam (docs/hull-ledger.md)
// ------------------------------------------------------------
// Life-at-sea phase 4.
//
// - Lightning seeks masts. A bolt that would land within SEA_MAST_REACH of a
//   mast standing under the open sky strikes the mast instead (after any
//   lightning rod in reach, lightning_rod.dm, which still takes it first, so
//   a rod on her deck guards her). The strike burns through a sail that is
//   set, burns and knocks down whoever is aloft or beside the mast, and is
//   seen and heard as any bolt.
// - The sea state (weather_sea_state, weather_forecast.dm) is read out at the
//   tiller while she is under way.
// - Flotsam. Now and then a crewed ship under way passes floating wreckage:
//   a few planks, rope or cloth, rarely a cask. It appears out of sight a
//   little way off, drifts with the sea current and is never saved; anyone
//   beside it (on a deck, a pier, the shore or swimming) hauls it in. Unclaimed
//   and unwatched, it sinks after SEA_FLOTSAM_LIFE.
// ============================================================

#define SEA_MAST_REACH 6
#define SEA_MAST_BURN 25
#define SEA_MAST_SHOCK 10
#define SEA_FLOTSAM_CHANCE 3 // percent a ledger step (30 s) under way
#define SEA_FLOTSAM_MAX 12 // afloat at once on the map
#define SEA_FLOTSAM_LIFE (15 MINUTES)
#define SEA_FLOTSAM_HAUL_TIME 30
#define SEA_FLOTSAM_DRIFT_MIN 0.02

// ---- Lightning on masts ----

// TRUE when mast M stands under the open sky where lightning can find it.
/// Returns TRUE when sail mast M stands outdoors and unsheltered where lightning could reach it.
/proc/sea_mast_exposed(obj/structure/vehicleparts/movement/sail/M)
	var/turf/T = M ? M.loc : null
	if (!istype(T) || QDELETED(M) || M.axis || M.broken)
		return FALSE
	var/area/place = T.loc
	if (!istype(place) || place.location != AREA_OUTSIDE || (locate(/obj/roof) in T))
		return FALSE
	for (var/level = multiz_level_above(T.z), level, level = multiz_level_above(level))
		if (!istype(locate(T.x, T.y, level), /turf/sky))
			return FALSE
	return TRUE

// The exposed ship's mast nearest x,y within reach, or null.
/// Returns the exposed sail mast nearest to the point x, y, or null.
/proc/sea_mast_catching(x, y)
	if (!length(hull_ledgers))
		return null
	var/obj/structure/vehicleparts/movement/sail/best = null
	var/best_dist = INFINITY
	for (var/datum/hull_ledger/L in hull_ledgers)
		var/datum/craft/C = L.craft
		if (!C || !C.body || !C.body.placed())
			continue
		for (var/datum/craft_drive/fitted/sail/D in C.drives)
			var/obj/structure/vehicleparts/movement/sail/M = D.source
			if (!istype(M))
				continue
			var/d = (M.x - x) ** 2 + (M.y - y) ** 2
			if (d > SEA_MAST_REACH * SEA_MAST_REACH || d >= best_dist || !sea_mast_exposed(M))
				continue
			best = M
			best_dist = d
	return best

// The bolt lands on mast M. Returns how many players saw or heard it.
/// Strikes mast M with lightning, tearing its sails and hurting the craft.
/proc/sea_mast_strike(obj/structure/vehicleparts/movement/sail/M)
	. = weather_lightning(M.x, M.y)
	M.visible_message(SPAN_DANGER("Lightning strikes \the [M] with a blinding crack!"))
	var/datum/craft/C = M.craft_owner()
	if (M.sails && !M.torn && M.canvas_name() != "furled")
		M.torn = TRUE
		M.update_icon()
		if (C)
			C.crew_message(SPAN_DANGER("Lightning burns through a sail of the [C.name]! Mend it with cloth used on its mast."))
	var/mob/living/human/aloft = M.mast_aloft()
	if (aloft)
		aloft.apply_damage(SEA_MAST_BURN, BURN)
		aloft.start_climb_down()
		aloft.Weaken(4)
		to_chat(aloft, SPAN_DANGER("The bolt runs down the mast through you!"))
	for (var/mob/living/L in range(1, M))
		if (L == aloft || L.stat == DEAD || storey_out_of_reach(M, L))
			continue
		L.apply_damage(SEA_MAST_SHOCK, BURN)
		L.Weaken(2)
		to_chat(L, SPAN_DANGER("The shock of the strike throws you off your feet!"))

// The craft a mast belongs to, or null.
/// Returns the craft that this sail drives, or null.
/obj/structure/vehicleparts/movement/sail/proc/craft_owner()
	for (var/datum/hull_ledger/L in hull_ledgers)
		var/datum/craft/C = L.craft
		if (!C)
			continue
		for (var/datum/craft_drive/fitted/sail/D in C.drives)
			if (D.source == src)
				return C
	return null

// ---- Sea state at the tiller ----

/// Returns a sentence about the sea state while under way on open sea, or empty text.
/datum/hull_ledger/proc/sea_text()
	if (!craft || !craft.body || !under_way())
		return ""
	var/turf/at = craft.body.origin()
	if (!at || !is_open_sea(at))
		return ""
	return " The sea is [weather_sea_state(at)]."

// ---- Flotsam ----

// Flotsam afloat on this map now (never saved).
/obj/map_metadata/var/tmp/sea_flotsam_afloat = 0
var/global/list/sea_flotsam = null

/obj/structure/flotsam
	name = "flotsam"
	desc = "Wreckage afloat: broken planks and a tangle of line. Stand beside it and haul it in."
	icon = 'icons/mob/sea_surface.dmi'
	icon_state = "flotsam"
	anchored = TRUE
	density = FALSE
	flammable = TRUE
	not_movable = TRUE
	not_disassemblable = TRUE
	should_save = FALSE
	sinkable = FALSE
	var/tmp/hauling = FALSE

/obj/structure/flotsam/New()
	..()
	if (!sea_flotsam)
		sea_flotsam = list()
	sea_flotsam |= src
	if (map)
		map.sea_flotsam_afloat++
	addtimer(CALLBACK(src, PROC_REF(sink_unwatched)), SEA_FLOTSAM_LIFE)

/obj/structure/flotsam/after_load()
	. = ..()
	if (!sea_flotsam)
		sea_flotsam = list()
	sea_flotsam |= src

/obj/structure/flotsam/Destroy()
	if (sea_flotsam)
		sea_flotsam -= src
	if (map)
		map.sea_flotsam_afloat = max(0, map.sea_flotsam_afloat - 1)
	return ..()

/// Drifts active flotsam across open salt water along the local sea current.
/proc/sea_flotsam_drift_step()
	if (!length(sea_flotsam) || !sea_motion_on())
		return
	for (var/i = sea_flotsam.len, i >= 1, i--)
		var/obj/structure/flotsam/F = sea_flotsam[i]
		if (QDELETED(F) || !istype(F))
			sea_flotsam.Cut(i, i + 1)
			continue
		if (F.hauling)
			continue
		var/turf/T = F.loc
		if (!istype(T) || !sea_water_at(T) || !is_liquid_water(T))
			continue
		var/list/c = sea_current_at(T)
		if (!islist(c) || c.len < 2)
			continue
		var/speed = sqrt(c[1] * c[1] + c[2] * c[2])
		if (speed < SEA_FLOTSAM_DRIFT_MIN)
			continue
		if (!prob(clamp(round(speed * 500), 1, 100)))
			continue
		var/d = water_vector_dir(c[1], c[2])
		if (!d)
			continue
		var/turf/dest = get_step(T, d)
		if (!dest || !is_open_sea(dest) || dest.iscovered() || dest.density || craft_at(dest))
			continue
		if (storey_locate_at(/obj/structure/flotsam, dest, 0))
			continue
		F.forceMove(dest)

/obj/structure/flotsam/persistence_runtime_var(key)
	return key == "hauling" || ..()

// Gone under when nobody is watching; otherwise it waits a little longer.
/// Deletes the flotsam once no player can see it, retrying every minute.
/obj/structure/flotsam/proc/sink_unwatched()
	if (QDELETED(src))
		return
	if (isturf(loc) && ecology_visible_to_players(loc, 0))
		addtimer(CALLBACK(src, PROC_REF(sink_unwatched)), 1 MINUTES)
		return
	qdel(src)

/obj/structure/flotsam/attack_hand(mob/living/human/H)
	if (!istype(H))
		return ..()
	sea_flotsam_haul(src, H)

// What the wreckage gives up at T when it is hauled in.
/// Spawns the flotsam's contents on turf T.
/obj/structure/flotsam/proc/haul_out(turf/T)
	var/list/got = sea_flotsam_contents()
	for (var/path in got)
		if (ispath(path, /obj/item/stack))
			new path(T, got[path])
		else
			for (var/i = 1 to got[path])
				new path(T)
	// Now and then a corked bottle with a map in it (treasure.dm).
	sea_treasure_bottle(T)

// What floats up: a list of item paths and amounts.
/proc/sea_flotsam_contents()
	. = list()
	.[/obj/item/stack/material/wood] = rand(2, 5)
	if (prob(50))
		.[/obj/item/stack/material/rope] = rand(1, 3)
	if (prob(30))
		.[/obj/item/stack/material/cloth] = rand(1, 3)
	if (prob(10))
		.[/obj/item/weapon/reagent_containers/glass/barrel] = 1

/// Has H haul in flotsam F after a delay. Returns TRUE when hauled.
/proc/sea_flotsam_haul(obj/structure/flotsam/F, mob/living/human/H)
	if (F.hauling || !isturf(H.loc) || !within_reach(H, F) || H.incapacitated())
		return FALSE
	F.hauling = TRUE
	H.visible_message(SPAN_NOTICE("[H] reaches for \the [F] and starts hauling it in."), SPAN_NOTICE("You start hauling in \the [F]..."))
	if (!hull_wait(H, SEA_FLOTSAM_HAUL_TIME, F) || QDELETED(F) || !within_reach(H, F))
		if (!QDELETED(F))
			F.hauling = FALSE
		return FALSE
	F.haul_out(get_turf(H))
	to_chat(H, SPAN_NOTICE("You haul the wreckage in and pick out what is still good."))
	qdel(F)
	return TRUE

// An open sea tile some way off the ship, out of every player's sight, or null.
/// Returns a random open sea turf near the hull to float flotsam on, or null.
/datum/hull_ledger/proc/flotsam_site()
	var/turf/at = craft.body.origin()
	if (!at)
		return null
	for (var/i = 1 to 12)
		var/r = rand(10, 14)
		var/turf/T = locate(at.x + rand(-r, r), at.y + pick(-r, r), at.z)
		if (prob(50))
			T = locate(at.x + pick(-r, r), at.y + rand(-r, r), at.z)
		if (!T || !is_open_sea(T) || T.iscovered() || craft_at(T) || (storey_locate_at(/obj/structure/flotsam, T, 0)))
			continue
		if (ecology_visible_to_players(T, 0))
			continue
		return T
	return null

// One ledger step: a crewed ship under way may pass some flotsam.
/// Maybe floats flotsam near the hull for the given seconds. Returns the flotsam or null.
/datum/hull_ledger/proc/step_flotsam(seconds, chance = SEA_FLOTSAM_CHANCE, need_crew = TRUE)
	if (!craft || !craft.body || !under_way() || dived || (map && map.sea_flotsam_afloat >= SEA_FLOTSAM_MAX))
		return null
	if (!prob(chance * seconds / 30))
		return null
	var/crewed = !need_crew
	for (var/mob/living/human/H in craft.body.aboard())
		if (H.client && H.stat != DEAD)
			crewed = TRUE
			break
	if (!crewed)
		return null
	var/turf/T = flotsam_site()
	return T ? new /obj/structure/flotsam(T) : null

#undef SEA_MAST_REACH
#undef SEA_MAST_BURN
#undef SEA_MAST_SHOCK
#undef SEA_FLOTSAM_CHANCE
#undef SEA_FLOTSAM_MAX
#undef SEA_FLOTSAM_LIFE
#undef SEA_FLOTSAM_HAUL_TIME
#undef SEA_FLOTSAM_DRIFT_MIN
