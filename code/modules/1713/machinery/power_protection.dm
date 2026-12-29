// Line ratings and protection (docs/power-grid-service.md, "Ratings and
// protection").
//
// Every cable carries a rating by its tier and metal; a grid is rated by its
// weakest cable. When the served demand on a grid passes a protective
// device's setting, the lowest-set device on it trips: a fuse blows and a
// circuit breaker opens. An open device's cable carries nothing, so the grid
// splits there. When demand passes the grid's rating and nothing trips, the
// weakest cable sparks; after five seconds it burns out, and may start a fire.
// An isolator switch only opens and closes by hand.

#define POWER_BURNOUT_FIRE_CHANCE 25
#define POWER_PROTECTION_WALL_OFFSET 24 // pixels onto the wall tile
#define POWER_PROTECTION_WALL_LAYER 4.15

// Published on every cable of the grid by rebuild_supply(). Runtime only.
/obj/structure/cable/var/tmp/grid_rating = 0
/obj/structure/cable/var/tmp/grid_overload_since = 0
// Set by an open protective device on this cable's tile.
/obj/structure/cable/var/tmp/protection_open = FALSE

/// Returns what this cable carries before it overheats, in kW.
/obj/structure/cable/proc/cable_rating()
	var/base = POWER_LV_RATING
	switch (voltage_tier)
		if (POWER_TIER_MV)
			base = POWER_MV_RATING
		if (POWER_TIER_HV)
			base = POWER_HV_RATING
	var/material_name = cable_wire_materials[cable_color]
	if (material_name)
		var/material/M = get_material_by_name(material_name)
		if (M && M.conductivity > 0)
			base *= clamp(M.conductivity / 100, 0.1, 1.1)
	return round(base)

/// Tells user the grid's rating and loading.
/obj/structure/cable/proc/grid_rating_examine(mob/user)
	if (grid_rating <= 0)
		return
	to_chat(user, "This cable carries up to [power_text(cable_rating())]; the grid's weakest cable, [power_text(grid_rating)]. Loading: [round(currentflow * 100 / grid_rating)]%.")
	if (grid_overload_since)
		to_chat(user, SPAN_DANGER("The grid is overloaded: its weakest cable is overheating."))

// Checks the published grid after a rebuild: trips the lowest-set protective
// device the demand passes, or sparks and then burns the weakest cable.
/// Applies protection and overload rules to a grid of cables with this demand.
/proc/power_grid_protect(list/cables, list/devices, demand, rating, obj/structure/cable/weakest)
	var/obj/structure/power_protection/trip = null
	for (var/obj/structure/power_protection/D in devices)
		if (D.open || !D.auto_trip || demand <= D.trip_rating)
			continue
		if (!trip || D.trip_rating < trip.trip_rating)
			trip = D
	if (trip)
		for (var/obj/structure/cable/C in cables)
			C.grid_overload_since = 0
		trip.trip()
		return
	if (rating <= 0 || demand <= rating || !weakest)
		for (var/obj/structure/cable/C in cables)
			C.grid_overload_since = 0
		return
	var/since = weakest.grid_overload_since
	if (!since)
		since = world.time
		weakest.visible_message(SPAN_WARNING("\The [weakest] crackles and smokes: it is carrying more than it can."))
		if (isturf(weakest.loc))
			new /obj/effect/sparks(weakest.loc)
	for (var/obj/structure/cable/C in cables)
		C.grid_overload_since = since
	if (world.time - since >= POWER_OVERLOAD_BURN_TIME)
		weakest.burn_out()

/// Burns this cable out from overload: it breaks, and may start a fire.
/obj/structure/cable/proc/burn_out()
	var/turf/T = get_turf(src)
	if (!T || QDELETED(src))
		return
	visible_message(SPAN_DANGER("\The [src] burns through in a shower of sparks!"))
	new /obj/effect/sparks(T)
	if (prob(POWER_BURNOUT_FIRE_CHANCE) && !(storey_locate(/obj/effect/fire, T, src)))
		new /obj/effect/fire(T)
	qdel(src)

//////////////////////////////////////////////////////////////////////////////
// Protective devices

/obj/structure/power_protection
	name = "fuse box"
	desc = "A box holding a fuse in the cable under it. When the grid draws more than the fuse is rated for, the fuse wire melts and cuts the cable there. Secure it on a cable with a wrench, or fix it to a wall beside the cable with a hammer. Alt-click to choose the fuse's rating; use a cable coil on a blown fuse to rewire it."
	icon = 'icons/obj/power_grid.dmi'
	icon_state = "fuse_box"
	anchored = FALSE
	density = FALSE
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	var/base_state = "fuse_box"
	var/open = FALSE // saved: a blown fuse, an open breaker or switch
	var/tripped = FALSE // saved: opened by an overload rather than by hand
	var/auto_trip = TRUE
	var/hand_switch = FALSE // opens and closes by hand
	var/trip_rating = 50
	var/list/settings = list(10, 25, 50, 100, 250, 500)
	wall_mountable = TRUE

/obj/structure/power_protection/breaker
	name = "circuit breaker"
	desc = "A breaker cabinet in the cable under it. When the grid draws more than its setting it trips open and cuts the cable there; click it to close it again, or to open it by hand. Secure it on a cable with a wrench. Alt-click to change its setting."
	icon_state = "breaker"
	base_state = "breaker"
	hand_switch = TRUE
	trip_rating = 500
	settings = list(50, 100, 250, 500, 1000, 2500, 5000, 10000, 50000, 250000)

/obj/structure/power_protection/isolator
	name = "isolator switch"
	desc = "A knife-blade disconnect in the cable under it. Click it to open or close the line by hand, for work on a dead section or to split a grid. It never trips by itself. Secure it on a cable with a wrench."
	icon_state = "isolator"
	base_state = "isolator"
	auto_trip = FALSE
	hand_switch = TRUE
	trip_rating = 0
	settings = null

/obj/structure/power_protection/New()
	..()
	var/list/registry = power_protection_devices()
	registry |= src
	update_icon()

/obj/structure/power_protection/update_icon()
	// Fixed to a wall with its feed out of sight, the device hangs flush with
	// no conduit running down to the floor (Val 2026-12-14).
	var/state = wall_flush() ? "[base_state]_flush" : base_state
	icon_state = open ? "[state][open_state_suffix()]" : state

/// What the user is told after switching the device by hand.
/obj/structure/power_protection/proc/hand_switch_message()
	return "You [open ? "open" : "close"] \the [src]."

/// Hook: called after the device is opened or closed by hand.
/obj/structure/power_protection/proc/hand_switched()
	return

/// The icon state suffix for the device while it is open.
/obj/structure/power_protection/proc/open_state_suffix()
	return "_blown"

/obj/structure/power_protection/breaker/open_state_suffix()
	return tripped ? "_tripped" : "_open"

/obj/structure/power_protection/isolator/open_state_suffix()
	return "_open"

/// TRUE when the device is fixed to a wall and its feed cable is hidden: under the floor, along the ceiling, or in a chase in that wall.
/obj/structure/power_protection/proc/wall_flush()
	if (!wall_mount_dir || !isturf(loc))
		return FALSE
	var/obj/structure/cable/C = powersource
	if (C && !QDELETED(C) && C.hidden_run)
		return TRUE
	var/turf/W = get_step(loc, wall_mount_dir)
	if (!W)
		return FALSE
	var/atom/K = service_wall_at(W, storey_of(src)) // multiz/storey_plan_fish.dm
	return K && service_wall_chased(K) && service_wall_cable(K) ? TRUE : FALSE

/obj/structure/cable/hidden_run_changed()
	for (var/obj/structure/power_protection/P in storey_contents(loc, src))
		P.update_icon()

/// Returns TRUE when the device is secured on the cable on its tile.
/obj/structure/power_protection/proc/in_service()
	return anchored && isturf(loc) && powersource && !QDELETED(powersource) && powersource.loc == loc && (src in powersource.connections)

/// Joins the cable on this tile. Returns TRUE on success.
/obj/structure/power_protection/proc/attach_cable()
	if (!anchored || !isturf(loc))
		return FALSE
	if (!powersource)
		var/obj/structure/cable/C = restored_port_cable(src, TRUE)
		if (!C)
			return FALSE
		SET_LAZY(powersource, C)
	powersource.connections |= src
	apply_state()
	return TRUE

/// Leaves the cable on this tile, closing the gap it made.
/obj/structure/power_protection/proc/detach_cable()
	var/obj/structure/cable/C = powersource
	SET_LAZY(powersource, null)
	if (C && !QDELETED(C))
		C.connections -= src
		C.protection_open = FALSE
		C.rebuild_supply()
		C.rebuild_neighbor_grids()

/// Pushes the device's open state onto its cable and rebuilds both sides.
/obj/structure/power_protection/proc/apply_state()
	update_icon()
	var/obj/structure/cable/C = powersource
	if (!C || QDELETED(C))
		return
	C.protection_open = open
	C.rebuild_supply()
	C.rebuild_neighbor_grids()

/// Opens the device because of an overload.
/obj/structure/power_protection/proc/trip()
	if (open)
		return
	open = TRUE
	tripped = TRUE
	visible_message(SPAN_WARNING(istype(src, /obj/structure/power_protection/breaker) ? "\The [src] trips open with a clack." : "\The [src] blows with a bang and a puff of smoke."))
	playsound(loc, 'sound/items/Wirecutter.ogg', 50, TRUE)
	apply_state()

/obj/structure/power_protection/persistence_runtime_var(key)
	return key == "powersource_ref" || ..()

/obj/structure/power_protection/after_load()
	..()
	SET_LAZY(powersource, null)
	if (wall_mount_dir)
		layer = POWER_PROTECTION_WALL_LAYER
	attach_cable()
	update_icon()

/obj/structure/power_protection/Destroy()
	var/list/registry = power_protection_devices()
	registry -= src
	detach_cable()
	return ..()

/obj/structure/power_protection/Move()
	var/atom/previous = loc
	. = ..()
	if (. && loc != previous)
		detach_cable()
		anchored = FALSE
		if (wall_mount_dir)
			wall_mount_release()

/obj/structure/power_protection/examine(mob/user)
	..()
	if (!in_service())
		to_chat(user, "It is not connected. Secure it on a cable with a wrench.")
	if (auto_trip)
		to_chat(user, "Rated for [power_text(trip_rating)] of grid demand.")
	to_chat(user, open ? SPAN_WARNING("It is open: the cable under it carries nothing[tripped ? " (it tripped on an overload)" : ""].") : "It is closed.")

/obj/structure/power_protection/attack_hand(mob/user)
	var/mob/living/human/H = user
	if (!istype(H) || H.incapacitated() || !within_reach(H, src))
		return
	if (!hand_switch)
		to_chat(H, open ? "The fuse has blown. Rewire it with a piece of cable." : "A fuse cannot be switched. Unfasten it, or let it blow.")
		return
	if (!in_service())
		to_chat(H, "Secure it on a cable first.")
		return
	if (open && !close_in_sync(H))
		return
	open = !open
	tripped = FALSE
	to_chat(H, hand_switch_message())
	hand_switched()
	apply_state()

/obj/structure/power_protection/AltClick(mob/user)
	var/mob/living/human/H = user
	if (!istype(H) || H.incapacitated() || !within_reach(H, src) || !length(settings))
		return
	var/next = settings.Find(trip_rating) + 1
	if (next > settings.len)
		next = 1
	trip_rating = settings[next]
	to_chat(H, "You set \the [src] to [power_text(trip_rating)].")

/obj/structure/power_protection/attackby(obj/item/W, mob/user)
	var/mob/living/human/H = user
	if (!istype(H) || H.incapacitated() || !within_reach(H, src))
		return
	if (is_tool(W, TOOL_WRENCH))
		if (wall_mount_holds(H))
			return
		if (anchored)
			detach_cable()
			anchored = FALSE
			to_chat(H, "You unfasten \the [src].")
			return
		anchored = TRUE
		if (!attach_cable())
			anchored = FALSE
			to_chat(H, "It needs a cable under it.")
			return
		to_chat(H, "You secure \the [src] on the cable.")
		return
	if (istype(W, /obj/item/stack/cable_coil) && open && !hand_switch)
		var/obj/item/stack/cable_coil/CC = W
		if (!CC.use(1))
			return
		open = FALSE
		tripped = FALSE
		to_chat(H, "You rewire the fuse.")
		apply_state()
		return
	return ..()

// Fixed to a wall (wall_mount.dm), a device hangs over the wall tile beside
// its cable. It stays on the room's tile, so only someone who can see into the
// room sees it: from outside, the wall hides it.
/obj/structure/power_protection/verb/fix_to_wall()
	set name = "Fix to Wall"
	set category = null
	set src in view(1)
	wall_mount_toggle(usr)

/obj/structure/power_protection/wall_mount_pixels()
	return POWER_PROTECTION_WALL_OFFSET

/obj/structure/power_protection/wall_mount_apply(side)
	..()
	layer = POWER_PROTECTION_WALL_LAYER
	attach_cable()

/obj/structure/power_protection/wall_mount_release()
	..()
	layer = initial(layer)
	update_icon()

/// Rebuilds the grids of the cables joined to this one: after this cable stops or starts carrying, each side is its own grid.
/obj/structure/cable/proc/rebuild_neighbor_grids()
	for (var/obj/structure/cable/N in connections)
		if (!QDELETED(N))
			N.rebuild_supply()
	for (var/obj/structure/cable/N in riser_links)
		if (!QDELETED(N))
			N.rebuild_supply()

#undef POWER_BURNOUT_FIRE_CHANCE
#undef POWER_PROTECTION_WALL_OFFSET
#undef POWER_PROTECTION_WALL_LAYER
