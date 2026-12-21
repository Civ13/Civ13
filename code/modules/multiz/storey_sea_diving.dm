// Diving down the water storeys (phase 2b, slice 2; docs/rock-storeys.md, "Ocean depths").
//
// Under deep water every storey down to the seabed is open water
// (storey_sea_columns.dm). A swimmer dives from the surface one storey at a
// time, swims about on the storey they reached and walks the seabed at the
// bottom; Swim Up takes them up a storey and Surface all the way. Breath,
// scuba sets, diving bells and sealed suits work as free_diving.dm, scuba.dm
// and seabed.dm describe, with the depth zone taken from the
// storey the diver is on: a diver three storeys down over the abyss is only as
// deep as the shelf.
//
// The water is a storey floor laid only where a diver is: a piece of open water
// (or the seabed) under the diver and on the tile they swim to, taken up again
// a little after everyone has left it. Pieces are never saved; a diver who
// logs out comes back up at the surface.

// Seconds a free diver takes to go down or up one storey.
#define SEA_STOREY_DIVE_TIME (2 SECONDS)
#define SEA_STOREY_RISE_TIME (1 SECONDS)
// The shortest swim to the surface, and the time each storey adds to it.
#define SEA_STOREY_SURFACE_MIN (3 SECONDS)
#define SEA_STOREY_SURFACE_EACH (1 SECONDS)
// How long a piece of water stays after everyone left it.
#define SEA_STOREY_PIECE_LINGER (30 SECONDS)
// Breath lost on a breathless kick to the surface, and suit wear per zone too deep.
#define SEA_STOREY_SPENT_OXYLOSS 20
#define SEA_STOREY_CRUSH_WEAR 4

/obj/map_metadata/var/storey_diving = TRUE

/// Returns TRUE when divers on this map go down the water storeys.
/proc/sea_storey_diving_on()
	return map && map.storey_diving

//////// The water ////////

/obj/structure/loft/sea_water
	name = "open water"
	desc = "Cold water all around, with no bottom underfoot. Swim down with Dive, up with Swim Up, or Surface."
	icon = null
	icon_state = null
	wooden = FALSE
	should_save = FALSE
	shows_walkers = FALSE
	step_volume = 0
	step_slowdown = 3
	label_text = "Under the water - Swim Up or Surface to go up"
	climb_text = "You take a breath and dive under."
	leave_text = "You swim up."
	edge_text = "Rock or the bottom closes in here: the water goes no further this way."
	reach_out_text = "You can't reach that from under the water."
	reach_in_text = "You can't reach down into the water from here."

/obj/structure/loft/sea_water/seabed
	name = "seabed"
	desc = "Silt and stones at the bottom of the water."
	label_text = "On the bottom - Swim Up or Surface to go up"
	climb_text = "You reach the bottom."
	step_slowdown = 2

/obj/structure/loft/sea_water/New()
	..()
	hide_level = storey_hide_level(storey)
	invisibility = hide_level

// Nobody above sees the water a diver swims in.
// Water is taken up when nobody swims in it: what lies on the bottom stays there.
/obj/structure/loft/sea_water/drops_items_when_gone()
	return FALSE

/obj/structure/loft/sea_water/loft_ghost_show()
	return

/obj/structure/loft/sea_water/storey_left(mob/living/human/H)
	sea_storey_piece_linger(src)

/// Returns the piece of water (or seabed) of storey on T, laying it if the water reaches there and nothing else holds that storey. Null if none.
/proc/sea_storey_piece(turf/T, storey)
	if (!T || !sea_storey_is_water(T, storey))
		return null
	// The hull of a submarine down the water storeys fills it (hull_sea_storeys.dm), also over water laid before she came.
	if (sea_dived_holds_storey(T, storey))
		return null
	var/obj/structure/loft/here = loft_at(T, storey)
	if (here)
		return istype(here, /obj/structure/loft/sea_water) ? here : null
	// A rock face of a gallery dug beside the water holds it back (storey_sea_columns.dm, sea_face_weeps).
	if (rock_face_at(T, storey))
		return null
	var/path = storey == sea_seabed_storey(T) ? /obj/structure/loft/sea_water/seabed : /obj/structure/loft/sea_water
	var/obj/structure/loft/sea_water/W = new path(T)
	W.storey = storey
	W.hide_level = storey_hide_level(storey)
	W.invisibility = W.hide_level
	W.peek_sight = sea_storey_sight(storey)
	sea_storey_piece_linger(W)
	return W

/// Returns how far, in tiles, a diver on storey sees through the water.
/proc/sea_storey_sight(storey)
	if (storey >= -2)
		return 5
	if (storey >= -6)
		return 3
	return 2

/// Takes piece W up a while after nobody is on it any more.
/proc/sea_storey_piece_linger(obj/structure/loft/sea_water/W)
	if (!QDELETED(W))
		addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(sea_storey_piece_tidy), W), SEA_STOREY_PIECE_LINGER, TIMER_UNIQUE | TIMER_OVERRIDE)

/// Takes piece W up if nobody is on it; otherwise looks again later.
/proc/sea_storey_piece_tidy(obj/structure/loft/sea_water/W)
	if (QDELETED(W))
		return
	var/turf/T = get_turf(W)
	if (T)
		for (var/mob/living/M in T) // any storey: matched by the loft floor they stand on
			if (M.loft_floor == W)
				sea_storey_piece_linger(W)
				return
	qdel(W)

/// Sinks item I, let go of in the water, to the bottom of its tile.
/proc/sea_storey_item_sink(obj/item/I)
	var/turf/T = get_turf(I)
	var/seabed = sea_seabed_storey(T)
	if (!I.loft_item || !seabed || !sea_storey_is_water(T, storey_from_hide_level(I.invisibility)))
		return FALSE
	I.invisibility = storey_hide_level(seabed)
	return TRUE

/// Returns the piece of water this mob swims on, or null.
/proc/sea_storey_under(mob/M)
	return M && istype(M.loft_floor, /obj/structure/loft/sea_water) && !QDELETED(M.loft_floor) ? M.loft_floor : null

//////// Diving and coming up ////////

/// Returns why this human can't go down from where they are to storey, or null.
/mob/living/human/proc/sea_storey_dive_refusal(turf/T, storey)
	if (!sea_storey_is_water(T, storey))
		return "The bottom is right below you."
	if (!seabed_diving_rating() && sea_zone_for_storey(storey) > free_dive_zone_limit())
		return sea_zone_for_storey(storey) == SEA_ZONE_OPEN ? "You can't go deeper on one breath. Open water needs a strong swimmer, a scuba set or a diving bell." : (sea_zone_for_storey(storey) == SEA_ZONE_DEEP ? "Only a sealed diving suit or a scuba set on helitrox goes this deep." : "Only a sealed diving suit goes this deep.")
	if (!sea_storey_piece(T, storey))
		return "Something blocks the way down."
	return null

/// Dives one storey down: from the surface into the water, or deeper. Returns TRUE once down.
/mob/living/human/proc/sea_storey_dive()
	var/turf/T = get_turf(src)
	if (stat || restrained() || buckled || !T)
		return FALSE
	var/obj/structure/loft/sea_water/on = sea_storey_under(src)
	if (!on)
		if (loft_floor || !can_swim_deep() || T.iscovered() || !sea_seabed_storey(T))
			to_chat(src, SPAN_WARNING("You can only dive from deep water, swimming."))
			return FALSE
		if (swim_under || swim_tiredness >= 80)
			to_chat(src, SPAN_WARNING("You are too tired to dive. Rest first."))
			return FALSE
		if (!scuba_ready() && !seabed_diving_rating() && swim_breath >= 0 && swim_breath < swim_breath_max() / 2)
			to_chat(src, SPAN_WARNING("You are still catching your breath."))
			return FALSE
	var/to_storey = on ? on.storey - 1 : -1
	var/why = sea_storey_dive_refusal(T, to_storey)
	if (why)
		to_chat(src, SPAN_WARNING(why))
		return FALSE
	if (!on)
		visible_message(SPAN_NOTICE("[src] takes a deep breath and dives."))
	if (!do_after(src, SEA_STOREY_DIVE_TIME, src))
		return FALSE
	if (get_turf(src) != T || sea_storey_under(src) != on || stat)
		return FALSE
	// The set may have run dry on the way down.
	why = sea_storey_dive_refusal(T, to_storey)
	if (why)
		to_chat(src, SPAN_WARNING(why))
		return FALSE
	var/obj/structure/loft/sea_water/W = sea_storey_piece(T, to_storey)
	if (!W)
		return FALSE
	if (!on)
		loft_board(W)
		if (!seabed_diving_rating())
			free_diving = TRUE
			if (swim_breath < 0)
				swim_breath = swim_breath_max()
			swim_breath = max(1, swim_breath - SEA_STOREY_DIVE_TIME / 10)
	else
		sea_storey_move(W)
	sea_storey_depth_news()
	return TRUE

/// Puts this diver onto piece W on another storey of the same tile.
/mob/living/human/proc/sea_storey_move(obj/structure/loft/sea_water/W)
	var/obj/structure/loft/was_on = loft_floor
	loft_let_go()
	if (was_on)
		was_on.storey_left(src)
	loft_floor = W
	invisibility = W.hide_level
	loft_moved_at = world.time
	loft_cues_show()
	loft_refresh_sight()
	W.storey_stepped(src)

/// Tells this diver how deep they are and what lies below.
/mob/living/human/proc/sea_storey_depth_news()
	var/obj/structure/loft/sea_water/on = sea_storey_under(src)
	if (!on)
		return
	var/turf/T = get_turf(src)
	var/seabed = sea_seabed_storey(T)
	if (istype(on, /obj/structure/loft/sea_water/seabed))
		to_chat(src, SPAN_NOTICE("You reach the bottom, [-on.storey] storey\s down."))
	else
		to_chat(src, SPAN_NOTICE("You are [-on.storey] storey\s down. The bottom lies [on.storey - seabed] storey\s further."))
	if (free_diving && !scuba_ready())
		to_chat(src, SPAN_NOTICE("Breath left: [round(swim_breath)] seconds."))

/// Swims up one storey, or out at the surface from the top one. Returns TRUE once up.
/mob/living/human/proc/sea_storey_rise()
	var/obj/structure/loft/sea_water/on = sea_storey_under(src)
	if (!on)
		return FALSE
	// Up through a submarine's moon pool over them (naval/hull_moon_pool.dm).
	var/obj/structure/hull_sub_bay/moon_pool/pool = sea_moon_pool_over(get_turf(src), on.storey)
	if (pool)
		return pool.diver_in(src)
	if (on.storey >= -1)
		return sea_storey_surface()
	var/turf/T = get_turf(src)
	if (!do_after(src, SEA_STOREY_RISE_TIME, src))
		return FALSE
	if (sea_storey_under(src) != on || get_turf(src) != T)
		return FALSE
	var/obj/structure/loft/sea_water/W = sea_storey_piece(T, on.storey + 1)
	if (!W)
		to_chat(src, SPAN_WARNING("Something blocks the way up."))
		return FALSE
	sea_storey_move(W)
	to_chat(src, SPAN_NOTICE("You swim up to [-W.storey] storey\s down."))
	return TRUE

/// Returns TRUE when ice closes the water's surface over T: no hole cut in it.
/proc/sea_storey_iced_over(turf/T)
	return istype(T, /turf/floor/beach/water/ice) && !(storey_locate_at(/obj/structure/ice_hole, T, 0))

/// Swims all the way up to the surface. forced: the breath ran out. Returns TRUE once there.
/mob/living/human/proc/sea_storey_surface(forced = FALSE, after_safety_stop = FALSE)
	var/obj/structure/loft/sea_water/on = sea_storey_under(src)
	if (!on)
		return FALSE
	var/turf/T = get_turf(src)
	if (sea_storey_iced_over(T))
		if (!forced)
			to_chat(src, SPAN_WARNING("Ice covers the water above you. Find a hole in it or open water."))
		return FALSE
	if (T.iscovered())
		if (!forced)
			to_chat(src, SPAN_WARNING("Something floats on the water above you. Swim clear of it first."))
		return FALSE
	if (!forced)
		visible_message(SPAN_NOTICE("[src] kicks for the surface."))
		if (!do_after(src, max(SEA_STOREY_SURFACE_MIN, -on.storey * SEA_STOREY_SURFACE_EACH), src))
			return FALSE
		if (!sea_storey_under(src))
			return FALSE // the breath ran out on the way and forced it
		T = get_turf(src)
		if (T.iscovered() || sea_storey_iced_over(T))
			return FALSE
	loft_leave(null, "moved")
	free_diving = FALSE
	if (after_safety_stop)
		scuba_stops_made()
	scuba_surfaced()
	if (forced)
		adjustOxyLoss(SEA_STOREY_SPENT_OXYLOSS)
		to_chat(src, SPAN_DANGER("Your lungs burn and you claw for the surface, gasping and choking!"))
	else
		to_chat(src, SPAN_NOTICE("You break the surface and gulp air."))
	return TRUE

/// What the HUD up and down buttons offer a swimmer over a water column, or null.
/mob/living/human/proc/sea_storey_updown_offer(direction)
	if (!sea_storey_diving_on())
		return null
	var/obj/structure/loft/sea_water/on = sea_storey_under(src)
	var/turf/T = get_turf(src)
	if (direction == UP)
		return on ? (on.storey >= -1 ? "Surface" : "Swim up") : null
	if (direction == DOWN)
		if (on)
			return istype(on, /obj/structure/loft/sea_water/seabed) ? null : "Dive"
		if (!loft_floor && T && sea_seabed_storey(T) && can_swim_deep() && !T.iscovered())
			return "Dive"
	return null

/// Verb that swims up one storey.
/mob/living/human/verb/swim_up_verb()
	set name = "Swim Up"
	set desc = "Swim up one storey through the water."
	set category = "IC"
	if (!sea_storey_under(src))
		to_chat(src, SPAN_WARNING("You are not under the water."))
		return
	sea_storey_rise()

//////// Out there ////////

/// One life tick for a diver on the water storeys: depth news and the squeeze on a suit not built for this deep.
/mob/living/human/proc/sea_storey_exposure_step()
	var/obj/structure/loft/sea_water/on = sea_storey_under(src)
	if (!on || stat == DEAD)
		seabed_last_zone = 0
		return
	var/zone = sea_zone_for_storey(on.storey)
	if (zone != seabed_last_zone)
		if (seabed_last_zone && zone > seabed_last_zone)
			to_chat(src, SPAN_WARNING("The water presses harder: you are as deep as [sea_zone_name(zone)] now."))
		seabed_last_zone = zone
	dive_gas_step(zone) // narcosis and oxygen fits (dive_gas_mixes.dm)
	var/obj/item/clothing/suit/pressure_suit/S = wear_suit
	if (!istype(S) || !pressure_suit_sealed() || S.integrity <= 0)
		return
	var/over = zone - seabed_diving_rating()
	if (over <= 0)
		return
	if (S.wear_down(SEA_STOREY_CRUSH_WEAR * over))
		to_chat(src, SPAN_DANGER("The water crushes \the [S] in and floods your helmet!"))
	else if (prob(30))
		to_chat(src, SPAN_WARNING("\The [S] groans under the weight of the water. It is not built for [sea_zone_name(zone)]."))

/// Returns the temperature of the water at storey under T, in Celsius.
/proc/sea_storey_water_c(turf/T, storey)
	if (!sea_column_salt(T))
		return storey <= -2 ? 6 : 10
	return sea_zone_temperature_c(sea_zone_for_storey(storey))

// Under the water there is nothing to breathe, and the cold is the water's
// (open deep water, or the ice that froze over it).
/turf/floor/beach/water/outside_air_breathable(mob/breather = null)
	// On the floor of a habitat module down the water storeys: its air (storey_sea_habitats.dm).
	var/obj/structure/habitat_core/module = habitat_storey_core_under(breather)
	if (module)
		return module.air().breathable() && !module.flooded()
	var/obj/structure/loft/sea_water/on = sea_storey_under(breather)
	if (on && get_turf(on) == src)
		return FALSE
	// Aboard a frame-built submarine down the water storeys: her hull air (ships/submarine_storeys.dm).
	if (length(sea_dived_hulls) && breather && breather.aloft_in)
		var/obj/structure/vehicleparts/axis/ship/submarine/B = sea_frame_sub_at(src)
		if (B && breather.aloft_in == B)
			return B.air_breathable()
	// The deck of a submarine down the water storeys: her rooms' air (hull_sea_storeys.dm).
	if (length(sea_dived_hulls) && iscovered() && submerged_built_hull_deck(src))
		return sunken_hull_pressure_breath(src, FALSE, breather ? storey_of_own(breather) : 0)
	return ..()

/turf/floor/beach/water/outside_ambient_c(mob/breather = null)
	var/obj/structure/habitat_core/module = habitat_storey_core_under(breather)
	if (module)
		return module.flooded() ? module.outside_c() : module.air().temperature
	var/obj/structure/loft/sea_water/on = sea_storey_under(breather)
	if (on && get_turf(on) == src)
		return sea_storey_water_c(src, on.storey)
	if (length(sea_dived_hulls) && breather && breather.aloft_in && breather.aloft_in == sea_frame_sub_at(src))
		return null // inside her hull (ships/submarine_storeys.dm)
	if (length(sea_dived_hulls) && iscovered())
		var/datum/hull_ledger/L = sea_dived_ledger_at(src)
		if (L)
			return sunken_hull_pressure_sheltered(src, breather ? storey_of_own(breather) : 0) ? null : sea_storey_water_c(src, L.dive_storey)
	return ..()

#undef SEA_STOREY_DIVE_TIME
#undef SEA_STOREY_RISE_TIME
#undef SEA_STOREY_SURFACE_MIN
#undef SEA_STOREY_SURFACE_EACH
#undef SEA_STOREY_PIECE_LINGER
#undef SEA_STOREY_SPENT_OXYLOSS
#undef SEA_STOREY_CRUSH_WEAR

//////// Diving bells down the water storeys (diving_bell.dm) ////////

/// Returns why bell B can't be lowered down the water storeys from where it floats, or null.
/proc/sea_storey_bell_lower_refusal(obj/structure/diving_bell/B)
	var/turf/T = get_turf(B)
	var/seabed = sea_seabed_storey(T)
	if (!seabed || !istype(T, /turf/floor/beach/water/deep) || T.iscovered() || !sea_storey_is_water(T, seabed))
		return "it must float on open deep water"
	if (sea_zone_for_storey(seabed) > SEA_ZONE_OPEN)
		return "the seabed here is too deep for a bell's line"
	return null

/// Lowers bell B to the bottom storey of its tile, carrying down the conscious, unbuckled, unsuited swimmers on its tile. Returns TRUE once down.
/proc/sea_storey_bell_lower(obj/structure/diving_bell/B)
	var/turf/T = get_turf(B)
	var/seabed = sea_seabed_storey(T)
	if (sea_storey_bell_lower_refusal(B))
		return FALSE
	// The bottom water must be open: a rock face dug beside it closes it.
	var/obj/structure/loft/sea_water/W = sea_storey_piece(T, seabed)
	if (!W)
		return FALSE
	B.storey_fitting_put(seabed)
	for (var/mob/living/human/H in T) // any storey: the loop checks loft_floor itself
		if (H.stat || H.buckled || H.loft_floor || H.seabed_diving_rating())
			continue
		H.loft_board(W)
		H.free_diving = TRUE
		H.swim_breath = H.swim_breath_max()
		to_chat(H, SPAN_NOTICE("You ride the bell down to the seabed. Breathe in it; work near it."))
	return TRUE
