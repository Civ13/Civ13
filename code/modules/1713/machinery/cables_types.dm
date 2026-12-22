
///////////////////////////////////////////////
// The cable coil object, used for laying cable
///////////////////////////////////////////////

////////////////////////////////
// Definitions
////////////////////////////////

/obj/item/stack/cable_coil
	name = "cable coil"
	gender = NEUTER //That's a cable coil sounds better than that's some cable coils
	icon = 'icons/obj/machines/power.dmi'
	icon_state = "coil"
	item_state = "coil"
	max_amount = 50
	amount = 10
	var/cable_color = "red"
	desc = "A coil of insulated power cable."
	throwforce = 0
	w_class = ITEM_SIZE_SMALL
	throw_speed = 3
	throw_range = 5
	slot_flags = SLOT_BELT
	attack_verb = list("whipped", "lashed", "disciplined", "flogged")
	singular_name = "cable piece"
	w_class = ITEM_SIZE_SMALL
	var/usesound = 'sound/items/deconstruct.ogg'
	value = 0.25
	flags = CONDUCT
/obj/item/stack/cable_coil/New()
	..()
	pixel_x = rand(-2,2)
	pixel_y = rand(-2,2)
	update_icon()

/obj/item/connector
	name = "cable connector"
	desc = "A cable connector. Secure it on a tile (use it in hand there, or wrench it down) to join every cable on that tile, such as crossings, T-junctions and different colours. Corners join by themselves."
	w_class = ITEM_SIZE_TINY
	layer = 3.92
	icon = 'icons/obj/machines/power.dmi'
	icon_state = "connector"
	var/list/connections = list()
	var/list/turflist = list()
	var/list/junction_pairs = list()
	LAZY_VAR(/obj/structure/vehicleparts/frame, wiring_frame)
	var/tilepos = "over"
	flags = CONDUCT

/obj/item/connector/verb/hiding()
	set category = null
	set name = "Under/Over tiles"
	set src in range(1)

	if (!anchored)
		to_chat(usr, "Place it first.")
		return

	if (tilepos == "over")
		tilepos = "under"
		layer = 1.95
		return

	else if (tilepos == "under")
		tilepos = "over"
		layer = 3.92
		return

/obj/item/connector/attack_self(mob/user)
	var/mob/living/human/H = user
	if (!istype(H) || H.stat != CONSCIOUS || !H.can_use_hands() || !H.item_is_in_hands(src) || anchored || !isturf(H.loc))
		return
	var/obj/structure/vehicleparts/frame/mount = modular_wiring_frame(H.loc)
	for (var/obj/item/connector/other in H.loc) // any storey: the storey is checked below
		if (other != src && other.anchored && other.wiring_frame == mount && storey_of(other) == storey_of(H))
			to_chat(H, "There is already a secured connector here.")
			return
	user.drop_from_inventory(src)
	anchored = TRUE
	SET_LAZY(wiring_frame, mount)
	connect_cables()
	to_chat(user, "You connect the cables on this tile.")
	return

/// Detaches the connector from all its cables.
/obj/item/connector/proc/disconnect_cables()
	var/list/previous = turflist.Copy()
	for (var/list/pair in junction_pairs)
		var/obj/structure/cable/A = pair[1]
		var/obj/structure/cable/B = pair[2]
		if (A)
			A.connections -= B
		if (B)
			B.connections -= A
	for (var/obj/structure/cable/C in previous)
		C.connections -= src
	junction_pairs.Cut()
	turflist.Cut()
	connections.Cut()
	for (var/obj/structure/cable/C in previous)
		C.rebuild_supply()

/// Removes cable C from the connector's records.
/obj/item/connector/proc/forget_cable(obj/structure/cable/C)
	for (var/list/pair in junction_pairs.Copy())
		if (C in pair)
			junction_pairs -= list(pair)
	turflist -= C
	connections -= C

/// Reconnects the connector to the cables on its turf.
/obj/item/connector/proc/connect_cables()
	disconnect_cables()
	if (!anchored || !isturf(loc))
		return
	// It joins the cables of its own storey only (storey_fittings.dm).
	var/own_storey = storey_of(src)
	for (var/obj/structure/cable/C in loc)
		if (QDELETED(C) || C.wiring_frame != wiring_frame || storey_of(C) != own_storey)
			continue
		if (turflist.len >= 16)
			return
		turflist |= C
	for (var/i = 1, i <= turflist.len, i++)
		var/obj/structure/cable/A = turflist[i]
		A.connections |= src
		connections |= A
		for (var/j = i + 1, j <= turflist.len, j++)
			var/obj/structure/cable/B = turflist[j]
			A.connections |= B
			B.connections |= A
			junction_pairs += list(list(A,B))
	if (turflist.len)
		var/obj/structure/cable/root = turflist[1]
		root.rebuild_supply()

/// Returns TRUE when the connector joins the cables on its tile. An open bus tie does not (cable_risers.dm).
/obj/item/connector/proc/joins_tile_cables()
	return TRUE

/obj/item/connector/after_load()
	..()
	if (!anchored || !isturf(loc) || !joins_tile_cables())
		return
	// Join this tile's cables again from what lies on it, as connect_cables()
	// does, without rebuilding the grid mid-load: saved links can come back
	// empty, and older native saves have no ownership pairs at all.
	var/own_storey = storey_of(src)
	turflist = list()
	connections = list()
	for (var/obj/structure/cable/C in loc)
		if (turflist.len >= 16)
			break
		if (!QDELETED(C) && C.wiring_frame == wiring_frame && storey_of(C) == own_storey)
			turflist |= C
	junction_pairs.Cut()
	for (var/i = 1, i <= turflist.len, i++)
		var/obj/structure/cable/A = turflist[i]
		A.connections |= src
		connections |= A
		for (var/j = i + 1, j <= turflist.len, j++)
			var/obj/structure/cable/B = turflist[j]
			A.connections |= B
			B.connections |= A
			junction_pairs += list(list(A,B))

/obj/item/connector/Destroy()
	disconnect_cables()
	return ..()
/obj/item/connector/Del()
	disconnect_cables()
	..()
/obj/item/connector/Move()
	var/atom/previous = loc
	. = ..()
	if (. && loc != previous)
		disconnect_cables()
		anchored = FALSE
		SET_LAZY(wiring_frame, null)
/obj/item/connector/forceMove(atom/destination, special_event)
	var/atom/previous = loc
	. = ..()
	// A craft carries its wiring whole (craft/rigid_move.dm).
	if (. && loc != previous && !craft_carrying())
		disconnect_cables()
		anchored = FALSE
		SET_LAZY(wiring_frame, null)
/obj/item/connector/attackby(obj/item/weapon/W as obj, mob/user as mob)
	if (is_tool(W, TOOL_WRENCH))
		var/mob/living/human/H = user
		if (!istype(H) || H.stat != CONSCIOUS || !H.can_use_hands() || !H.item_is_in_hands(W) || H.z != z || !within_reach(H, src) || !isturf(loc))
			return
		var/obj/structure/vehicleparts/frame/mount = modular_wiring_frame(loc)
		if (!anchored)
			for (var/obj/item/connector/other in loc)
				if (other != src && other.anchored && other.wiring_frame == mount && storey_of(other) == storey_of(src))
					return
		toggle_anchor(user)
		if (anchored)
			SET_LAZY(wiring_frame, mount)
			connect_cables()
		else
			disconnect_cables()
			SET_LAZY(wiring_frame, null)
		return

///////////////////////////////////
// General procedures
///////////////////////////////////


/obj/item/stack/cable_coil/update_icon()
	icon_state = "[initial(item_state)][amount < 3 ? amount : ""]"
	name = "cable [amount < 3 ? "piece" : "coil"]"

/obj/item/stack/cable_coil/attack_hand(mob/user)
	. = ..()
	if(.)
		return
	var/obj/item/stack/cable_coil/new_cable = ..()
	if(istype(new_cable))
		new_cable.cable_color = cable_color
		new_cable.update_icon()

/obj/item/stack/cable_coil/attack_self(mob/user)
	place_turf(get_turf(user),user,get_dir(get_turf(user), user))

///////////////////////////////////////////////
// Cable laying procedures
//////////////////////////////////////////////

// called when cable_coil is placed on a turf
/// Lays cable from the coil on turf T for user in direction dirnew.
/obj/item/stack/cable_coil/proc/place_turf(turf/T, mob/user, dirnew)
	var/mob/living/human/H = user
	if(!istype(H) || H.stat != CONSCIOUS || !H.can_use_hands() || !H.item_is_in_hands(src) || !isturf(H.loc))
		return

	if(!isturf(T))
		to_chat(user, "<span class='warning'>You can't lay a cable here!")
		return

	if(amount < 1) // Out of cable
		to_chat(user, "<span class='warning'>There is no cable left!</span>")
		user.remove_from_mob(src)
		qdel(src)
		return

	if(T.z != user.z || !within_reach(T, user)) // Too far
		to_chat(user, "<span class='warning'>You can't lay cable at a place that far away!</span>")
		return

	var/dirn
	if(!dirnew) //If we weren't given a direction, come up with one!
		if(user.loc == T)
			dirn = user.dir //If laying on the tile we're on, lay in the direction we're facing
		else
			dirn = get_dir(T, user)
	else
		dirn = dirnew
	var/vertical = dirn == NORTH || dirn == SOUTH
	var/obj/structure/vehicleparts/frame/mount = modular_wiring_frame(T)
	// Laid by someone up on a storey with a floor on T, it is a fitting of
	// that storey (storey_fittings.dm) and joins only cables there.
	var/lay_storey = (H.loft_floor && loft_at(T, H.loft_floor.storey)) ? H.loft_floor.storey : 0
	// Under the water it goes only on the bottom (storey_sea_works.dm).
	var/obj/structure/loft/sea_water/swim = sea_storey_under(H)
	if (swim)
		var/why = sea_storey_cable_refusal(T, swim.storey)
		if (why)
			to_chat(user, SPAN_WARNING(why))
			return
		lay_storey = swim.storey
	// Check the actual final endpoints, including the straight fallback.
	var/list/corner = cable_corner_for(T, dirn, mount, lay_storey)
	var/end_a = corner ? corner[1] : (vertical ? NORTH : EAST)
	var/end_b = corner ? corner[2] : (vertical ? SOUTH : WEST)
	if (!cable_endpoints_available(T, end_a, end_b, mount, lay_storey))
		to_chat(user, SPAN_WARNING("There's already a cable using one of those ends!"))
		return

	var/obj/structure/cable/C = new cable_type(T)
	if (lay_storey && C.storey_fitting != lay_storey)
		C.storey_fitting_put(lay_storey)
	SET_LAZY_ON(C, wiring_frame, mount)
	C.color = color
	C.cable_color = cable_color
	amount -= 1
	C.set_cable_shape(end_a, end_b)
	if (!corner)
		C.d2 = dirn
	C.add_fingerprint(user)
	C.link_end_neighbors(user)
	// Crossing directions join only through a secured connector.
	for (var/obj/item/connector/junction in T) // any storey: the storey is checked below
		if (junction.anchored)
			if (junction.wiring_frame != mount || storey_of(junction) != lay_storey)
				continue
			junction.connect_cables()
			break
	C.rebuild_supply()
	C.cable_laid(user)
	if (amount <= 0)
		user.remove_from_mob(src)
		qdel(src)
	else
		update_icon()
	return C

//////////////////////////////
// Misc.
/////////////////////////////

/obj/item/stack/cable_coil/red
	cable_color = "red"
	color = "#ff0000"

/obj/item/stack/cable_coil/yellow
	cable_color = "yellow"
	color = "#ffff00"

/obj/item/stack/cable_coil/blue
	cable_color = "blue"
	color = "#1919c8"

/obj/item/stack/cable_coil/green
	cable_color = "green"
	color = "#00aa00"

/obj/item/stack/cable_coil/pink
	cable_color = "pink"
	color = "#ff3ccd"

/obj/item/stack/cable_coil/orange
	cable_color = "orange"
	color = "#ff8000"

/obj/item/stack/cable_coil/cyan
	cable_color = "cyan"
	color = "#00ffff"

/obj/item/stack/cable_coil/white
	cable_color = "white"

/obj/item/stack/cable_coil/random
	cable_color = null
	color = "#ffffff"
/obj/item/stack/cable_coil/random/New()
	..()
	cable_color = pick(cable_colors)
	for(var/i in cable_colors)
		if (i == cable_color)
			color = cable_colors[2]

/obj/item/stack/cable_coil/random/five
	amount = 5

/obj/item/stack/cable_coil/cut
	amount = null
	icon_state = "coil2"

/obj/item/stack/cable_coil/cut/New()
	..()
	if(restoring) // a load restores the saved length and offsets
		return
	if(!amount)
		amount = rand(1,2)
	pixel_x = rand(-2,2)
	pixel_y = rand(-2,2)
	update_icon()

/obj/item/stack/cable_coil/cut/red
	cable_color = "red"
	color = "#ff0000"

/obj/item/stack/cable_coil/cut/yellow
	cable_color = "yellow"
	color = "#ffff00"

/obj/item/stack/cable_coil/cut/blue
	cable_color = "blue"
	color = "#1919c8"

/obj/item/stack/cable_coil/cut/green
	cable_color = "green"
	color = "#00aa00"

/obj/item/stack/cable_coil/cut/pink
	cable_color = "pink"
	color = "#ff3ccd"

/obj/item/stack/cable_coil/cut/orange
	cable_color = "orange"
	color = "#ff8000"

/obj/item/stack/cable_coil/cut/cyan
	cable_color = "cyan"
	color = "#00ffff"

/obj/item/stack/cable_coil/cut/white
	cable_color = "white"

/obj/item/stack/cable_coil/cut/random
	cable_color = null
	color = "#ffffff"

/obj/item/stack/cable_coil/cut/random/New()
	..()
	cable_color = pick(cable_colors)
	for(var/i in cable_colors)
		if (i == cable_color)
			color = cable_colors[2]
