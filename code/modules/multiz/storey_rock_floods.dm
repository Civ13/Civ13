// Flooded passages in the rock storeys (phase 2c, slice 3 of the underground
// storeys plan, docs/rock-floods.md).
//
// Part of some natural caverns (storey_rock_caverns.dm) is under water. Which
// tiles, the land's seed says (rock_flood_cell), so the same rock always holds
// the same flooded passages. Before anyone breaks in, the rock faces beside a
// flooded passage weep water through their cracks: that is the sign to look
// for. When the cavern opens, its flooded tiles get standing water
// (/obj/structure/cave_floodwater) that stands at one level across the
// passage, from chest-deep to the ceiling.
//
// The water is bounded: it does not refill. A gallery dug right beside it lets
// it run in until it stands level on both sides (1713/liquids/liquid_feeds.dm);
// passages that were open before that, and buried places, keep theirs.
// Standing in it works like any water on a storey (storey_water.dm): wading
// from knee-deep, no air at the ceiling. No one swings a pick under water, so
// the faces round a flooded passage stay shut until it is drained.
//
// Draining: a cellar pump (flood_pumps.dm) set up on the same storey within its
// reach of the water lifts it out each minute while it works: a hand pump
// while someone works its lever, a steam pump while it has fuel, a sump pump
// on power or its battery. A bucket takes a little at a time too. The level
// falls across the whole passage at once.
//
// tests/storey_rock/probe.dm checks the flooded passages.

#define ROCK_FLOOD_NOISE 0.62     // flood noise above this is under water, in a cavern
#define ROCK_FLOOD_TILE 400       // units of water that fill one tile to the ceiling
#define ROCK_FLOOD_MINUTE (60 SECONDS)
#define ROCK_FLOOD_LIFT_LEVER 300 // units a minute each pump lifts while it works
#define ROCK_FLOOD_LIFT_STEAM 1200
#define ROCK_FLOOD_LIFT_SUMP 600

// Flooded passages by id, each a list of its water tiles; runtime only, built
// as the water is made or loaded. Lazy (no eager globals).
var/global/list/rock_flood_passages
// TRUE while the minute step is scheduled.
var/global/rock_flood_ticking = FALSE

/// TRUE when the cavern tile of storey at T lies under water.
/proc/rock_flood_cell(turf/T, storey)
	if (!T || !rock_storey(storey))
		return FALSE
	return dug_underground_noise("rockflood[storey]", T.x, T.y) > ROCK_FLOOD_NOISE

/// Returns the share (0.6 to 1) a passage first opened at T on storey is filled to.
/proc/rock_flood_start_share(turf/T, storey)
	return 0.6 + 0.4 * rock_cavern_jitter("rockflood", T.x, T.y, storey)

/// Returns the standing water of storey at T, or null.
/proc/rock_flood_at(turf/T, storey)
	if (!T || !rock_flood_passages)
		return null
	for (var/obj/structure/cave_floodwater/W in T) // any storey: the storey is checked below
		if (W.storey_fitting == storey)
			return W
	return null

/// Returns the share (0 dry to 1 full) of water standing in a flooded passage on storey at T.
/proc/rock_flood_share(turf/T, storey)
	var/obj/structure/cave_floodwater/W = rock_flood_at(T, storey)
	return W ? W.volume / ROCK_FLOOD_TILE : 0

/// TRUE when unopened flooded rock or standing water lies beside T on storey: the face there weeps.
/proc/rock_flood_seeps(turf/T, storey)
	if (!T || !rock_storey(storey))
		return FALSE
	for (var/turf/N in orange(1, T))
		if (rock_flood_at(N, storey))
			return TRUE
		if (!loft_at(N, storey) && rock_cavern_cell(N, storey) && rock_flood_cell(N, storey))
			return TRUE
	return FALSE

/// Lays standing water on the flooded cavern tile of storey at T, in passage id, filled to share.
/proc/rock_flood_lay(turf/T, storey, passage, share)
	var/obj/structure/cave_floodwater/W = new(T)
	W.passage = passage
	W.volume = round(ROCK_FLOOD_TILE * share, 1)
	W.storey_fitting_put(storey)
	W.flood_register()
	W.update_icon()
	return W

/// Returns the water tiles of passage id.
/proc/rock_flood_tiles(passage)
	if (!rock_flood_passages || !passage)
		return list()
	var/list/L = rock_flood_passages[passage]
	return L ? L : list()

/// Takes up to amount units out of passage id, the level falling evenly across it. Returns the units taken.
/proc/rock_flood_take(passage, amount)
	var/list/tiles = rock_flood_tiles(passage)
	if (!tiles.len || amount <= 0)
		return 0
	var/total = 0
	for (var/obj/structure/cave_floodwater/W in tiles)
		total += W.volume
	var/taken = min(total, amount)
	var/left = total - taken
	var/each = tiles.len ? left / tiles.len : 0
	for (var/obj/structure/cave_floodwater/W in tiles.Copy())
		if (each < 1)
			qdel(W)
			continue
		W.volume = each
		W.update_icon()
	return taken

/// Starts the minute step if any flooded passage is waiting.
/proc/rock_flood_wake()
	if (rock_flood_ticking || !length(rock_flood_passages))
		return
	rock_flood_ticking = TRUE
	addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(rock_flood_minute)), ROCK_FLOOD_MINUTE)

/// Once a minute: each working cellar pump on a rock storey lifts water out of the passages within its reach.
/proc/rock_flood_minute()
	rock_flood_ticking = FALSE
	if (!length(rock_flood_passages))
		return
	for (var/obj/structure/cellar_pump/P in cellar_pumps)
		if (QDELETED(P) || !isturf(P.loc) || !rock_storey(P.storey_fitting))
			continue
		var/list/near = rock_flood_passages_near(P)
		if (!near.len)
			continue
		var/lift = P.rock_flood_lift()
		if (lift <= 0)
			continue
		for (var/passage in near)
			rock_flood_take(passage, lift / near.len)
	rock_flood_wake()

/// Returns the ids of the flooded passages within reach of cellar pump P on its storey.
/proc/rock_flood_passages_near(obj/structure/cellar_pump/P)
	. = list()
	for (var/turf/T in range(P.cellar_reach, P))
		var/obj/structure/cave_floodwater/W = rock_flood_at(T, P.storey_fitting)
		if (W && W.passage)
			. |= W.passage

// What this pump lifts out of a flooded passage this minute, having burned
// what that costs it. Called only for pumps beside the water.
/// Returns the units of passage water this pump lifts this minute.
/obj/structure/cellar_pump/proc/rock_flood_lift()
	return 0

/obj/structure/cellar_pump/lever/rock_flood_lift()
	return cellar_pumping() ? ROCK_FLOOD_LIFT_LEVER : 0

/obj/structure/cellar_pump/steam/rock_flood_lift()
	if (!on || fuel <= 0)
		return 0
	fuel = max(0, fuel - 1)
	if (fuel <= 0)
		on = FALSE
		set_running(FALSE)
		visible_message(SPAN_WARNING("\The [src]'s fire burns out and the beam stops."))
	return ROCK_FLOOD_LIFT_STEAM

/obj/structure/cellar_pump/sump/rock_flood_lift()
	if (!on)
		return 0
	if (draw_cable_power())
		return ROCK_FLOOD_LIFT_SUMP
	if (battery > 0)
		battery--
		return ROCK_FLOOD_LIFT_SUMP
	release_power()
	return 0

//////// Standing water ////////

/obj/structure/cave_floodwater
	name = "flooded passage"
	desc = "Cold, still water fills this part of the cavern. Pump it out, or bail it with a bucket, to get through."
	icon = 'icons/effects/floodwater.dmi'
	icon_state = "flood2"
	anchored = TRUE
	density = FALSE
	opacity = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	mouse_opacity = 1
	// Which passage this tile belongs to: its level is shared across them all.
	var/passage = null
	// Units of water standing on this tile; ROCK_FLOOD_TILE fills it to the ceiling.
	var/volume = ROCK_FLOOD_TILE

/obj/structure/cave_floodwater/New()
	..()
	if (passage)
		flood_register()

/obj/structure/cave_floodwater/after_load()
	..()
	flood_register()
	update_icon()

/obj/structure/cave_floodwater/Destroy()
	flood_unregister()
	return ..()

/// Adds this tile to its passage's list and wakes the minute step.
/obj/structure/cave_floodwater/proc/flood_register()
	if (!passage)
		return
	LAZYINITLIST(rock_flood_passages)
	var/list/L = rock_flood_passages[passage]
	if (!L)
		L = list()
		rock_flood_passages[passage] = L
	L |= src
	rock_flood_wake()

/// Takes this tile off its passage's list.
/obj/structure/cave_floodwater/proc/flood_unregister()
	if (!passage || !rock_flood_passages)
		return
	var/list/L = rock_flood_passages[passage]
	if (L)
		L -= src
		if (!L.len)
			rock_flood_passages -= passage

/obj/structure/cave_floodwater/update_icon()
	var/share = volume / ROCK_FLOOD_TILE
	var/band = 1
	if (share >= STOREY_WATER_FULL)
		band = 4
	else if (share >= 0.6)
		band = 3
	else if (share >= STOREY_WATER_WET)
		band = 2
	icon_state = "flood[band]"

/obj/structure/cave_floodwater/examine(mob/user, distance = -1)
	. = ..()
	if (.)
		var/text = storey_water_text(volume / ROCK_FLOOD_TILE)
		if (text)
			to_chat(user, SPAN_NOTICE(text))
		to_chat(user, SPAN_NOTICE("The passage holds about [round(volume * rock_flood_tiles(passage).len / 10, 1) * 10] units of water. A cellar pump set up on this storey beside it lifts it out."))

/obj/structure/cave_floodwater/attackby(obj/item/O, mob/user)
	var/obj/item/weapon/reagent_containers/RG = O
	if (!istype(RG) || !RG.is_open_container() || !RG.reagents)
		return ..()
	var/room = RG.reagents.get_free_space()
	if (room <= 0)
		to_chat(user, SPAN_WARNING("\The [RG] is full."))
		return TRUE
	if (!do_after(user, 15, src, check_for_repeats = FALSE) || QDELETED(src) || QDELETED(RG))
		return TRUE
	var/taken = rock_flood_take(passage, min(room, RG.amount_per_transfer_from_this))
	if (taken > 0)
		RG.reagents.add_reagent("water", taken)
		playsound(get_turf(user), 'sound/effects/watersplash.ogg', 50, TRUE)
		to_chat(user, SPAN_NOTICE("You bail [taken] units of cold cave water into \the [RG]."))
	return TRUE

/obj/structure/cave_floodwater/ex_act(severity)
	return

#undef ROCK_FLOOD_NOISE
#undef ROCK_FLOOD_TILE
#undef ROCK_FLOOD_MINUTE
#undef ROCK_FLOOD_LIFT_LEVER
#undef ROCK_FLOOD_LIFT_STEAM
#undef ROCK_FLOOD_LIFT_SUMP
