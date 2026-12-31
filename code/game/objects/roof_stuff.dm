/obj/roof
	name = "wood roof"
	desc = "A wooden roof."
	icon = 'icons/turf/roofs.dmi'
	icon_state = "wood_dm"
	var/overlay_state = "wood"
	var/passable = TRUE
	var/origin_density = FALSE
	var/not_movable = TRUE //if it can be removed by wrenches
	var/health = 100
	is_cover = TRUE
	anchored = TRUE
	opacity = FALSE
	density = FALSE
	layer = 10.1
	level = 2
	var/amount = FALSE
	var/wall = FALSE
	var/wood = TRUE
	var/onfire = FALSE
//	invisibility = 101
	flammable = TRUE
	var/current_area_type = /area/caribbean
	var/switch_area = TRUE
	var/image/roof_overlay
	var/tmp/roofs_list_index = 0

/obj/roof/examine(mob/user)
	..()
	storey_roof_examine(src, user) // multiz/storey_exterior.dm
	var/weathering = seasonal_construction_condition()
	if (weathering)
		to_chat(user, weathering)

/// Matching roofing restores a damaged or weathered roof and is used up.
/obj/roof/proc/repair_with(obj/item/weapon/roofbuilder/B, mob/user)
	if (B.target_type != type)
		to_chat(user, SPAN_WARNING("That roofing doesn't match \the [src]."))
		return FALSE
	if (health >= initial(health))
		to_chat(user, "\The [src] doesn't need repairs.")
		return FALSE
	visible_message(SPAN_NOTICE("[user] starts repairing \the [src]."))
	if (!do_after(user, 40, src) || !src || gcDestroyed || !B || B.gcDestroyed || B.loc != user)
		return FALSE
	health = initial(health)
	visible_message(SPAN_NOTICE("[user] repairs \the [src]."))
	B.use_one_roofing(user)
	return TRUE

/obj/roof/attackby(obj/item/weapon/W as obj, mob/user as mob)
	if (istype(W, /obj/item/weapon/roofbuilder))
		repair_with(W, user)
		return
	user.setClickCooldown(DEFAULT_ATTACK_COOLDOWN)
	user.do_attack_animation(src)
	playsound(get_turf(src), 'sound/effects/wood_cutting.ogg', 100)
	if (flammable)
		if (istype(W, /obj/item/flashlight/torch))
			var/obj/item/flashlight/torch/T = W
			if (T.on)
				health -= 15
				if (prob(30))
					new/obj/effect/fire(loc)
					visible_message(SPAN_DANGER("The roof catches fire!"))
			if (health <= 0)
				qdel(src)
			return
	if (is_tool(W, TOOL_HAMMER))
		if (building_slab_face() && !building_slab_removal_confirmed(user, src))
			return
		playsound(loc, 'sound/items/Screwdriver.ogg', 75, TRUE)
		to_chat(user, "You start removing \the [src]...")
		if (do_after(user, 60, src) && src)
			to_chat(user, "You removed \the [src].")
			qdel(src)
			return
	else
		switch(W.damtype)
			if ("fire")
				health -= W.force * TRUE
			if ("brute")
				health -= W.force * 0.20
		if (health <= 0)
			qdel(src)
		return
	..()

/obj/roof/canopy
	name = ""
	icon_state = ""
	overlay_state = ""

/obj/roof/wood
	name = "wood roof"
	icon_state = "wood_dm"
	overlay_state = "wood"

/obj/roof/clay
	name = "clay roof"
	desc = "A clay tile roof."
	flammable = FALSE
	overlay_state = "clay"
	icon_state = "clay_dm"

/obj/roof/clay/blue
	name = "clay roof"
	desc = "A black clay tile roof."
	flammable = FALSE
	overlay_state = "blueclay"
	icon_state = "blueclay_dm"

/obj/roof/clay/black
	name = "black clay roof"
	desc = "A black clay tile roof."
	flammable = FALSE
	overlay_state = "blackclay"
	icon_state = "blackclay_dm"

/obj/roof/clay/kerawa
	name = "kerawa roof"
	desc = "A clay tile roof."
	flammable = FALSE
	overlay_state = "black_slateroof"
	icon_state = "black_slateroof_dm"

/obj/roof/concrete
	name = "concrete roof"
	desc = "A concrete roof."
	flammable = FALSE
	overlay_state = "cement"
	icon_state = "cement_dm"

/obj/roof/glass
	name = "glass roof"
	desc = "A glass panel roof."
	flammable = FALSE
	overlay_state = "glass"
	icon_state = "glass_dm"

/obj/roof/thatch
	name = "thatch roof"
	desc = "A thatch roof."
	overlay_state = "thatch"
	icon_state = "thatch_dm"

/obj/roof/palm
	name = "palm leaves roof"
	desc = "A roof made of layered palm leaves."
	overlay_state = "palm"
	icon_state = "palm_dm"

/obj/roof/sandstone
	name = "sandstone roof"
	desc = "An egyptian-style sandstone roof."
	overlay_state = "sandstone"
	flammable = FALSE
	icon_state = "sandstone_dm"

/obj/roof/mayan
	name = "mayan roof"
	desc = "A mayan-style stone roof."
	overlay_state = "mayan"
	flammable = FALSE
	icon_state = "mayan_dm"

/// Returns TRUE when structure S is a window or window frame that lets light through the roof.
/obj/roof/proc/is_window_opening(obj/structure/S)
	return istype(S, /obj/structure/window_frame) || (istype(S, /obj/structure/window) && !(istype(S, /obj/structure/window/barrier) || istype(S, /obj/structure/window/barrier/snowwall)))

/// Returns TRUE when a nearby door, curtain or window gives a view through this roof.
/obj/roof/proc/has_visible_opening()
	for (var/obj/structure/S in range(1, src))
		if (istype(S, /obj/structure/simple_door) || istype(S, /obj/structure/curtain) || is_window_opening(S))
			var/turf/T = get_turf(S)
			T.recalc_atom_opacity()
			if (!T.has_opaque_atom)
				return TRUE
	return FALSE

/// Makes the roof see-through when on is set, optionally rechecking nearby openings.
/obj/roof/proc/update_transparency(var/on = TRUE, var/recheck_openings = FALSE) //to see through windows and stuff
	if (!recheck_openings)
		roof_overlay.alpha = 255
		if (!on)
			return
	spawn(1)
		if (on)
			var/turf/T = get_turf(src)
			if (!T)
				return
			T.recalc_atom_opacity()
			if (T.has_opaque_atom || (recheck_openings && !has_visible_opening()))
				roof_overlay.alpha = 255
			else
				roof_overlay.alpha = 127
		else
			roof_overlay.alpha = 255
		/*
		var/area/AA = get_area(get_turf())
		if (AA.
		for(var/turf/T in range(1,src))
			T.recalc_atom_opacity()
			if (!T.has_opaque_atom)
				var/area/A = get_area(T)
				if (A.location == AREA_INSIDE)
					roof_overlay.alpha = 127
					return FALSE
		roof_overlay.alpha = 255
		return TRUE
		*/

/// Computes this roof's initial overlay alpha synchronously after streamed ground finishes a square.
/obj/roof/proc/sync_initial_transparency()
	var/turf/T = loc
	if (!isturf(T))
		return
	T.recalc_atom_opacity()
	if (T.has_opaque_atom)
		roof_overlay.alpha = 255
		return
	var/want_alpha = 255
	for (var/obj/structure/S in range(1, src))
		var/turf/TT = get_turf(S)
		TT.recalc_atom_opacity()
		if (TT.has_opaque_atom)
			want_alpha = 255
		else if (istype(S, /obj/structure/simple_door) || istype(S, /obj/structure/curtain))
			want_alpha = S.opacity ? 255 : 127
		else if (is_window_opening(S))
			var/found = FALSE
			for (var/obj/structure/SS in storey_contents(S.loc, S))
				if (istype(SS, /obj/structure/simple_door) || istype(SS, /obj/structure/curtain))
					want_alpha = SS.opacity ? 255 : 127
					found = TRUE
			if (!found)
				want_alpha = 127
	roof_overlay.alpha = want_alpha

/// Recalculates which edges of this roof border other roof tiles, optionally updating neighbours too.
/obj/roof/proc/recalculate_borders(var/recalculate_others = FALSE)
	var/founddir = 0
	for (var/drr in cardinal)
		if (locate(/obj/roof) in get_step(src, drr))
			founddir |= drr
	roof_overlay.icon_state = "[overlay_state]_[founddir]"
	if (recalculate_others)
		for (var/drr in cardinal)
			for (var/obj/roof/R in get_step(src, drr))
				R.recalculate_borders(FALSE)

/obj/roof/New()
	..()
	register_seasonal_construction()
	icon_state = "roof"
	roof_overlay = image(icon='icons/turf/roofs.dmi', loc = src, icon_state=overlay_state,layer=11.1)

	// Import has already reconstructed and validated this roof's area before
	// graph fields decode. Do not replace that shared area during construction.
	if (src.switch_area)
		var/area/caribbean/CURRENTAREA = get_area(src)
		var/oldclimate = CURRENTAREA.climate
		var/restored_area = map_storage && map_storage.restore_validated_roof(src)
		if (!restored_area && CURRENTAREA.type)
			current_area_type = CURRENTAREA.type
			switch(oldclimate)
				if ("tundra")
					area_take_turf(/area/caribbean/roofed/tundra, get_turf(src))
				if ("taiga")
					area_take_turf(/area/caribbean/roofed/taiga, get_turf(src))
				if ("temperate")
					area_take_turf(/area/caribbean/roofed/temperate, get_turf(src))
				if ("sea")
					area_take_turf(/area/caribbean/roofed/sea, get_turf(src))
				if ("semiarid")
					area_take_turf(/area/caribbean/roofed/semiarid, get_turf(src))
				if ("desert")
					area_take_turf(/area/caribbean/roofed/desert, get_turf(src))
				if ("savanna")
					area_take_turf(/area/caribbean/roofed/savanna, get_turf(src))
				if ("jungle")
					area_take_turf(/area/caribbean/roofed/jungle, get_turf(src))

	var/turf/T = loc
	if (!ground_placing)
		recalculate_borders(TRUE)
		for (var/atom/movable/lighting_overlay/LO in get_turf(src))
			LO.update_overlay()
		collapse_check()
		T.recalc_atom_opacity()
		if (T.has_opaque_atom)
			update_transparency(0)
		else
			var/want_transparent = FALSE
			for (var/obj/structure/S in range(1, src))
				if (!istype(S, /obj/structure/simple_door) && !istype(S, /obj/structure/curtain) && !is_window_opening(S))
					continue
				var/turf/TT = get_turf(S)
				if (!TT)
					continue
				TT.recalc_atom_opacity()
				if (TT.has_opaque_atom)
					continue
				if (istype(S, /obj/structure/simple_door) || istype(S, /obj/structure/curtain))
					if (!S.opacity)
						want_transparent = TRUE
						break
				else if (is_window_opening(S))
					var/opaque_cover = FALSE
					for (var/obj/structure/SS in storey_contents(S.loc, S))
						if ((istype(SS, /obj/structure/simple_door) || istype(SS, /obj/structure/curtain)) && SS.opacity)
							opaque_cover = TRUE
							break
					if (!opaque_cover)
						want_transparent = TRUE
						break
			update_transparency(want_transparent)

	roofs_list += roof_overlay
	roofs_list_index = roofs_list.len
	// Viewers already holding roof images get this one too, unless it joins
	// the building they stand in, whose roof they have hidden.
	for (var/client/C as anything in clients)
		var/mob/living/human/H = C.mob
		if (!istype(H) || C != H.roofs_client || H.roofs_removed)
			continue
		if ((H.roofs_hidden || H.roofs_hidden_cover) && roof_joins_hidden(src, H.roofs_hidden, H.roofs_hidden_cover))
			if (!H.roofs_hidden)
				H.roofs_hidden = list()
			H.roofs_hidden[roof_overlay] = TRUE
		else
			C.images += roof_overlay
	if (!ground_placing)
		if (T.compartment_needs_roof())
			compartment_barrier_changed(T, 0) // compartments.dm: the floor under it holds air now
		sun_wall_geometry_changed(T)
		storey_shadow_refresh_around(T) // multiz/storey_exterior.dm: a house of storeys shades the ground south of it

/obj/roof/Destroy()
	var/turf/site = loc
	unregister_seasonal_construction()
	if (!ground_placing && isturf(site))
		building_remove_floor()
		if (switch_area)
			area_take_turf(current_area_type, get_turf(src))
		for (var/atom/movable/lighting_overlay/LO in site)
			LO.update_overlay()
		for (var/drr in cardinal)
			for (var/obj/roof/R in get_step(site, drr))
				R.recalculate_borders(FALSE)
	if (roofs_list_index)
		var/last_idx = roofs_list.len
		if (roofs_list_index <= last_idx && roofs_list[roofs_list_index] == roof_overlay)
			var/image/last_img = roofs_list[last_idx]
			roofs_list[roofs_list_index] = last_img
			if (istype(last_img?.loc, /obj/roof))
				var/obj/roof/last_roof = last_img.loc
				last_roof.roofs_list_index = roofs_list_index
			roofs_list.len = last_idx - 1
		else
			roofs_list -= roof_overlay
		roofs_list_index = 0
	else if (roof_overlay)
		roofs_list -= roof_overlay
	for (var/mob/living/human/H as anything in human_mob_list)
		if (H.roofs_hidden)
			H.roofs_hidden -= roof_overlay
		if (H.client && H.client == H.roofs_client)
			H.client.images -= roof_overlay
	..()
	if (!ground_placing && isturf(site))
		if (!(locate(/obj/roof) in site))
			storey_roof_top_drop(site) // multiz/storey_levels_retired.dm: its rooftop comes down with it
			hull_storey_roof_drop(site) // naval/hull_storeys.dm: her upper deck comes down with it
		if (site.compartment_needs_roof())
			compartment_barrier_changed(site, 0) // compartments.dm: the floor is open to the sky again
		sun_wall_geometry_changed(site)
		storey_shadow_refresh_around(site) // multiz/storey_exterior.dm

/// Parks a clean unmodified zombie_city roof off-map for reuse by streamed ground without qdel/image churn.
/obj/roof/proc/ground_park()
	unregister_seasonal_construction()
	if (roofs_list_index)
		var/last_idx = roofs_list.len
		if (roofs_list_index <= last_idx && roofs_list[roofs_list_index] == roof_overlay)
			var/image/last_img = roofs_list[last_idx]
			roofs_list[roofs_list_index] = last_img
			if (istype(last_img?.loc, /obj/roof))
				var/obj/roof/last_roof = last_img.loc
				last_roof.roofs_list_index = roofs_list_index
			roofs_list.len = last_idx - 1
		else
			roofs_list -= roof_overlay
		roofs_list_index = 0
	else if (roof_overlay)
		roofs_list -= roof_overlay
	for (var/mob/living/human/H as anything in human_mob_list)
		if (H.roofs_hidden)
			H.roofs_hidden -= roof_overlay
		if (H.client && H.client == H.roofs_client)
			H.client.images -= roof_overlay
	if (roof_overlay)
		roof_overlay.alpha = 255
	loc = null
	ground_mark = 0

/// Re-places a parked zombie_city roof onto turf T during streamed ground placement.
/obj/roof/proc/ground_unpark(turf/T)
	loc = T
	register_seasonal_construction()
	if (!roof_overlay)
		roof_overlay = image(icon = 'icons/turf/roofs.dmi', loc = src, icon_state = overlay_state, layer = 11.1)
	roofs_list += roof_overlay
	roofs_list_index = roofs_list.len
	if (clients.len)
		for (var/client/C as anything in clients)
			var/mob/living/human/H = C.mob
			if (!istype(H) || C != H.roofs_client || H.roofs_removed)
				continue
			if ((H.roofs_hidden || H.roofs_hidden_cover) && roof_joins_hidden(src, H.roofs_hidden, H.roofs_hidden_cover))
				if (!H.roofs_hidden)
					H.roofs_hidden = list()
				H.roofs_hidden[roof_overlay] = TRUE
			else
				C.images += roof_overlay

// Natural cover (a cave or mountain area the map made indoors) is not built
// over, so it has no /obj/roof to join through. A room dug into a mountain
// with roofs built around its mouth is still one building: the flood crosses
// open naturally covered tiles within ROOF_COVER_REACH of where it started.
#define ROOF_COVER_REACH 10

/// Returns TRUE when T is an open tile under natural cover: an indoor area with no built roof.
/proc/roof_natural_cover(turf/T)
	if (!T || T.density || (locate(/obj/roof) in T))
		return FALSE
	for (var/obj/covers/C in T) // a built wall in the cave closes it off
		if (C.density)
			return FALSE
	var/area/A = T.loc
	return A && A.location == AREA_INSIDE

// The roof images of one building: every roof joined to the one over start
// (or, with none there, over a neighbouring tile) through roofed cardinal
// neighbours and open naturally covered tiles near start. Associative,
// image = TRUE. Bounded by limit turfs. cover_out, when given, gets the
// naturally covered turfs crossed (turf = TRUE).
/// Returns the roof overlay images of the connected building roof starting at start, up to limit tiles.
/proc/roof_building_images(turf/start, limit = 4096, list/cover_out = null)
	. = list()
	if (!start)
		return
	var/list/queue = list()
	var/list/seen = list()
	if ((locate(/obj/roof) in start) || roof_natural_cover(start))
		queue += start
		seen[start] = TRUE
	else
		for (var/d in cardinal)
			var/turf/N = get_step(start, d)
			if (N && !seen[N] && (locate(/obj/roof) in N))
				queue += N
				seen[N] = TRUE
	var/i = 1
	while (i <= queue.len)
		var/turf/T = queue[i++]
		var/roofed = FALSE
		for (var/obj/roof/R in T)
			roofed = TRUE
			if (R.roof_overlay)
				.[R.roof_overlay] = TRUE
		if (!roofed && cover_out)
			cover_out[T] = TRUE
		if (queue.len >= limit)
			continue
		for (var/d in cardinal)
			var/turf/N = get_step(T, d)
			if (!N || seen[N])
				continue
			if (locate(/obj/roof) in N)
				queue += N
				seen[N] = TRUE
			else if (abs(N.x - start.x) <= ROOF_COVER_REACH && abs(N.y - start.y) <= ROOF_COVER_REACH && roof_natural_cover(N))
				queue += N
				seen[N] = TRUE

#undef ROOF_COVER_REACH

// Whether the body at T is still under (or beside) the hidden building.
/// Returns TRUE when turf T has a roof whose overlay is in the hidden list, or is naturally covered ground in cover.
/proc/roof_building_holds(list/hidden, turf/T, list/cover = null)
	var/found = FALSE
	for (var/obj/roof/R in T)
		found = TRUE
		if (hidden && hidden[R.roof_overlay])
			return TRUE
	if (found)
		return FALSE
	if (cover && cover[T])
		return TRUE
	if (!hidden)
		return FALSE
	for (var/d in cardinal)
		for (var/obj/roof/R in get_step(T, d))
			if (hidden[R.roof_overlay])
				return TRUE
	return FALSE

// Whether a new roof touches a building whose roof a viewer has hidden.
/// Returns TRUE when roof R touches a neighbouring roof whose overlay is in the hidden list, or naturally covered ground in cover.
/proc/roof_joins_hidden(obj/roof/R, list/hidden, list/cover = null)
	if (cover && cover[R.loc])
		return TRUE
	for (var/d in cardinal)
		var/turf/N = get_step(R, d)
		if (cover && cover[N])
			return TRUE
		if (!hidden)
			continue
		for (var/obj/roof/NR in N)
			if (hidden[NR.roof_overlay])
				return TRUE
	return FALSE

/// Read-only: whether something holds this roof up. collapse_check and agent
/// characters' observations share it.
/obj/roof/proc/is_supported()
	if (building_pair_id)
		return building_supported_height(get_turf(src)) > 0
	if (istype(src, /obj/roof/canopy))
		for (var/obj/structure/tent/TT in loc)
			return TRUE
	for (var/obj/structure/roof_support/RS in range(3, src))
		return TRUE
	for (var/obj/structure/mine_support/stone/SS in range(2, src))
		return TRUE
	for (var/turf/wall/W in range(2, src))
		return TRUE
	for (var/obj/structure/simple_door/SD in loc)
		return TRUE
	for (var/obj/covers/C in range(1, src))
		if (C.wall == TRUE && !C.seasonal_construction_ruined())
			return TRUE
	// Whatever the roof builder accepted (braced walls, windows, vaults) holds it.
	return building_supported_height(get_turf(src)) > 0

/// How long a sagging roof gives people to prop it up or get out.
#define ROOF_SAG_TIME 600

/obj/roof
	var/tmp/sagging = FALSE

/// slow is for supports that wore out: the roof sags and warns first. Supports
/// that were knocked down, burnt or taken away creak and fall within seconds.
/// Checks wait in one shared queue (building_collapse.dm).
/obj/roof/proc/collapse_check(slow = FALSE)
	building_collapse_queue(src, slow)

/// Starts the roof sagging visual state.
/obj/roof/proc/sag()
	if (sagging)
		return
	sagging = TRUE
	visible_message(SPAN_DANGER("\The [src] sags and creaks as dust trickles down. It will fall within a minute unless a wall or support is put under it!"))
	addtimer(CALLBACK(src, PROC_REF(sag_end)), ROOF_SAG_TIME)

/// Ends the roof sagging visual state.
/obj/roof/proc/sag_end()
	if (gcDestroyed || gc_destroyed)
		return
	sagging = FALSE
	if (is_supported())
		visible_message("<span class='notice'>\The [src] settles onto its support.</span>")
		return
	visible_message(SPAN_DANGER("\The [src] cracks loudly. It is coming down!"))
	collapse_check()

/obj/item/weapon/roofbuilder
	name = "roof builder"
	desc = "Use this to build roofs."
	icon = 'icons/turf/roofs.dmi'
	icon_state = "roof_builder"
	w_class = ITEM_SIZE_SMALL
	flammable = TRUE
	var/done = FALSE
	var/target_type = /obj/roof/wood
	amount = 1 // roofing piles up: one pile is one inventory item and one menu entry
	loose_pile_max = LOOSE_PILE_MAX

/obj/item/weapon/roofbuilder/clay
	name = "clay roofing"
	desc = "Use this to build roofs."
	icon_state = "clay_roof_builder"
	flammable = FALSE
	target_type = /obj/roof/clay

/obj/item/weapon/roofbuilder/clay/blue
	name = "blue clay roofing"
	icon_state = "blueclay_roof_builder"
	target_type = /obj/roof/clay/blue

/obj/item/weapon/roofbuilder/clay/black
	name = "black clay roofing"
	icon_state = "blackclay_roof_builder"
	target_type = /obj/roof/clay/black

/obj/item/weapon/roofbuilder/clay/kerawa
	name = "black clay roofing"
	desc = "Use this to build roofs."
	icon_state = "black_slateroof_builder"
	flammable = FALSE
	target_type = /obj/roof/clay/kerawa

/obj/item/weapon/roofbuilder/leaves
	name = "thatch roofing"
	desc = "Use this to build roofs."
	icon_state = "thatch_roof_builder"
	flammable = TRUE
	target_type = /obj/roof/thatch

/obj/item/weapon/roofbuilder/palm
	name = "palm roofing"
	desc = "Use this to build roofs."
	icon_state = "palm_roof_builder"
	flammable = TRUE
	target_type = /obj/roof/palm

/obj/item/weapon/roofbuilder/concrete
	name = "concrete roofing"
	desc = "Use this to build roofs."
	icon_state = "concrete_roof_builder"
	flammable = FALSE
	target_type = /obj/roof/concrete

/obj/item/weapon/roofbuilder/glass
	name = "glass panel roofing"
	icon_state = "glass_roof_builder"
	target_type = /obj/roof/glass

/obj/item/weapon/roofbuilder/sandstone
	name = "sandstone roofing"
	desc = "Use this to build roofs."
	icon_state = "sandstone_roof_builder"
	flammable = FALSE
	target_type = /obj/roof/sandstone

/obj/item/weapon/roofbuilder/mayan
	name = "mayan roofing"
	desc = "Use this to build roofs."
	icon_state = "mayan_roof_builder"
	flammable = FALSE
	target_type = /obj/roof/mayan

/////////////////////////////// Roofing piles ///////////////////////////////
// Fired roof tiles and bundled roofing pile up instead of littering a tile
// with dozens of separate items (loose piles, item_piles.dm).

/obj/item/weapon/roofbuilder/New()
	..()
	loose_pile_update()

/obj/item/weapon/roofbuilder/loose_pile_can_join(obj/item/weapon/roofbuilder/other)
	return ..() && !done && !other.done

/// Uses one piece of roofing; the rest of the pile stays usable.
/obj/item/weapon/roofbuilder/proc/use_one_roofing(mob/user)
	if (amount > 1)
		done = FALSE
	loose_pile_use(1)

/obj/item/weapon/roofbuilder/dropped(mob/user)
	..()
	loose_pile_dropped()

/obj/item/weapon/roofbuilder/attackby(obj/item/W, mob/user)
	if (loose_pile_gather(W, user))
		return
	..()

/obj/item/weapon/roofbuilder/attack_hand(mob/user)
	if (loose_pile_take_one(user))
		return
	..()

/obj/item/weapon/roofbuilder/examine(mob/user)
	..()
	loose_pile_examine(user)

/// Asks user to confirm building a roof in direction. Returns TRUE when they continue.
/obj/item/weapon/roofbuilder/proc/building_confirm(mob/user, direction)
	if (user.away_worked()) // nobody is there to ask: they chose the roof from its peg (faction_away_building.dm)
		return TRUE
	var/turf/target = get_step(user, direction)
	var/no_floor = hull_storey_roof_level(target, user) ? null : building_floor_above_error(target)
	var/floor_note = no_floor ? no_floor : "A walkable floor for the next storey is added above it."
	return WWinput(user, "Build a roof [dir2text(direction)] of you? [floor_note]", "Roof Construction", "Continue", list("Continue", "Stop")) == "Continue"

/// Returns TRUE if user completes the build delay of duration at start.
/obj/item/weapon/roofbuilder/proc/building_wait(mob/user, duration, turf/start)
	return do_after(user, duration, start)

/obj/item/weapon/roofbuilder/attack_self(mob/user)
	if (!building_item_usable(src, user))
		return
	var/turf/target = get_step(user, user.dir)
	var/turf/start = get_turf(user)
	var/obj/roof/damaged = locate(target_type) in target // any storey: a roof covers the whole tile
	if (damaged && damaged.health < initial(damaged.health))
		damaged.repair_with(src, user)
		return
	var/error = building_roof_error(target, user)
	if (error)
		to_chat(user, SPAN_WARNING(error))
		return
	var/covers_time = 80
	if (ishuman(user))
		var/mob/living/human/H = user
		covers_time /= H.getStatCoeff("strength")
		covers_time /= H.getStatCoeff("crafting") ** 2
	if (!building_confirm(user, user.dir))
		return
	if (get_turf(user) != start || done)
		return
	visible_message(SPAN_NOTICE("[user] starts building the roof."))
	if (!building_wait(user, covers_time, start) || !building_item_usable(src, user) || done || get_turf(user) != start)
		return
	done = TRUE
	var/obj/roof/R = building_construct_roof(target, target_type, user, src)
	if (!R)
		done = FALSE
		return
	if (R.building_floor() || loft_at(target, 1))
		visible_message(SPAN_NOTICE("[user] finishes building the roof and the deck on it."))
	else
		visible_message(SPAN_NOTICE("[user] finishes building the roof."))
		to_chat(user, SPAN_NOTICE(building_floor_above_error(target) || "There was no room for another level just now, so this roof has no floor above it."))
	if (ishuman(user))
		var/mob/living/human/H = user
		H.adaptStat("crafting", 1)
	use_one_roofing(user)

/obj/structure/roof_support
	name = "roof support"
	desc = "A thick wood beam, used to support roofs in large buildings."
	icon_state = "support_h"
	flammable = TRUE
	anchored = TRUE
	opacity = FALSE
	density = TRUE
	health = 100
	not_movable = TRUE
	not_disassemblable = FALSE

/obj/structure/roof_support/admin
	name = "roof support"
	desc = ""
	icon = 'icons/turf/roofs.dmi'
	icon_state = "roof2"
	flammable = FALSE
	anchored = TRUE
	opacity = FALSE
	density = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE

	New()
		..()
		icon_state = "roof"

/obj/structure/roof_support/nordic
	name = "nordic pillar"
	desc = "A thick wood beam, in nordic style. Used to support roofs in large buildings."
	icon_state = "nordic_pillar"

/obj/structure/roof_support/bamboo
	name = "bamboo pillar"
	desc = "A thick bamboo beam, in nordic style. Used to support roofs in large buildings."
	icon_state = "bamboo_support"

/obj/structure/mine_support
	name = "mine support"
	desc = "A set of wood beams placed to support the mine shaft. Prevents cave-ins."
	icon_state = "support_v"
	flammable = TRUE
	anchored = TRUE
	opacity = FALSE
	density = FALSE
	health = 100
	not_movable = TRUE
	not_disassemblable = FALSE

/obj/structure/mine_support/stone
	name = "stone pillar"
	desc = "A stone pillar that can support roofs and mine shafts."
	icon_state = "support_st1"
	flammable = FALSE
	anchored = TRUE
	opacity = FALSE
	density = TRUE
	health = 180
	not_movable = TRUE
	not_disassemblable = TRUE

/obj/structure/mine_support/stone/concrete
	name = "concrete pillar"
	desc = "A concrete pillar that can support roofs and mine shafts."
	icon_state = "concrete_pillar"
	flammable = FALSE
	anchored = TRUE
	opacity = FALSE
	density = TRUE
	health = 220
	not_movable = TRUE
	not_disassemblable = TRUE

/* Stone Pillar Subtypes*/

/obj/structure/mine_support/stone/marble
	name = "marble pillar"
	desc = "A marble pillar that can support roofs and mine shafts."
	icon_state = "marble_support_st1"

/obj/structure/mine_support/stone/sandstone
	name = "sandstone pillar"
	desc = "A sandstone pillar that can support roofs and mine shafts."
	icon_state = "sandstone_support_st1"

/obj/structure/mine_support/stone/obsidian
	name = "obsidian pillar"
	desc = "An obsidian pillar that can support roofs and mine shafts."
	icon_state = "obsidian_support_st1"

/* Ionic Pillars*/

/obj/structure/mine_support/stone/ionic
	name = "ionic column"
	desc = "A marble ionic-style column that can support roofs and mine shafts."
	icon_state = "column_ionic"

/obj/structure/mine_support/stone/ionic/rock
	name = "stone ionic column"
	desc = "A stone ionic-style column that can support roofs and mine shafts."
	icon_state = "stone_column_ionic"

/obj/structure/mine_support/stone/ionic/sandstone
	name = "sandstone ionic column"
	desc = "A sandstone ionic-style column that can support roofs and mine shafts."
	icon_state = "sandstone_column_ionic"

/obj/structure/mine_support/stone/ionic/obsidian
	name = "obsidian ionic column"
	desc = "An obsidian ionic-style column that can support roofs and mine shafts."
	icon_state = "obsidian_column_ionic"

/* Solomonic Pillars*/

/obj/structure/mine_support/stone/solomonic
	name = "solomonic column"
	desc = "A solomonic-style column that can support roofs and mine shafts."
	icon_state = "column_solomonic1"

/obj/structure/mine_support/stone/solomonic/rock
	name = "stone solomonic column"
	desc = "A stone solomonic-style column that can support roofs and mine shafts."
	icon_state = "stone_column_solomonic1"

/obj/structure/mine_support/stone/solomonic/sandstone
	name = "sandstone solomonic column"
	desc = "A sandstone solomonic-style column that can support roofs and mine shafts."
	icon_state = "sandstone_column_solomonic1"

/obj/structure/mine_support/stone/solomonic/obsidian
	name = "obsidian solomonic column"
	desc = "An obsidian solomonic-style column that can support roofs and mine shafts."
	icon_state = "obsidian_column_solomonic1"

/obj/structure/mine_support/stone/solomonic/thick
	name = "solomonic column"
	desc = "A solomonic-style column that can support roofs and mine shafts."
	icon_state = "column_solomonic2"

/obj/structure/mine_support/stone/solomonic/thick/rock
	name = "stone solomonic column"
	desc = "A stone solomonic-style column that can support roofs and mine shafts."
	icon_state = "stone_column_solomonic2"

/obj/structure/mine_support/stone/solomonic/thick/sandstone
	name = "sandstone solomonic column"
	desc = "A sandstone solomonic-style column that can support roofs and mine shafts."
	icon_state = "sandstone_column_solomonic2"

/obj/structure/mine_support/stone/solomonic/thick/obsidian
	name = "obsidian solomonic column"
	desc = "An obsidian solomonic-style column that can support roofs and mine shafts."
	icon_state = "obsidian_column_solomonic2"

/* Cultural Pillars*/

/obj/structure/mine_support/stone/aztec
	name = "aztec column"
	desc = "An aztec-style column that can support roofs and mine shafts."
	icon_state = "aztec_pillar"

/obj/structure/mine_support/stone/aztec/marble
	name = "marble aztec column"
	desc = "A marble aztec-style column that can support roofs and mine shafts."
	icon_state = "marble_aztec_pillar"

/obj/structure/mine_support/stone/aztec/sandstone
	name = "sandstone aztec column"
	desc = "A sandstone aztec-style column that can support roofs and mine shafts."
	icon_state = "sandstone_aztec_pillar"

/obj/structure/mine_support/stone/aztec/obsidian
	name = "obsidian aztec column"
	desc = "An obsidian aztec-style column that can support roofs and mine shafts."
	icon_state = "obsidian_aztec_pillar"

/obj/structure/mine_support/stone/egyptian
	name = "egyptian column"
	desc = "An egyptian-style column that can support roofs and mine shafts."
	icon_state = "egyptian_pillar"

/obj/structure/mine_support/attackby(obj/item/weapon/W as obj, mob/user as mob)
	if (pillar_dismantle_tool(src, W, user))
		pillar_dismantle(user)
		return
	if (istype(W, /obj/item/weapon))
		weapon_structure_damage(W, user, 1, 0.2, 'sound/effects/wood_cutting.ogg')
	..()

/obj/structure/roof_support/attackby(obj/item/weapon/W as obj, mob/user as mob)
	if (pillar_dismantle_tool(src, W, user))
		pillar_dismantle(user)
		return
	if (istype(W, /obj/item/weapon))
		weapon_structure_damage(W, user, 1, 0.2, 'sound/effects/wood_cutting.ogg')
	..()

/obj/structure/roof_support/Destroy()
	for(var/obj/roof/R in range(3,get_turf(src)))
		R.collapse_check()
	building_recheck_storeys_above(src)
	..()

/obj/structure/mine_support/Destroy()
	for (var/obj/roof/R in range(3, src))
		R.collapse_check()
	if (istype(get_turf(src), /turf/floor))
		for(var/turf/floor/T in range(3,get_turf(src)))
			T.collapse_check()
	..()
