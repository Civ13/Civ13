// Laying railway track by hand, one tile at a time (docs/track-laying.md).
// Sleepers go on the ground first, then a pair of rails on top, then a hammer
// spikes the rails down and the tile becomes ordinary track that trains use.
// A tile's shape (straight or curved) follows the track around it; nobody picks
// an orientation from a menu. A crowbar takes a tile apart again in reverse.
// Unfinished tiles are /obj/structure/rail_bed, not /obj/structure/rails, so
// trains, stations and the rail network ignore them until they are spiked.

#define TRACK_SLEEPER_TIME 20
#define TRACK_RAIL_TIME 20
#define TRACK_SPIKE_TIME 30
#define TRACK_PRY_TIME 30

/obj/item/stack/rail_sleepers
	name = "railway sleepers"
	singular_name = "set of railway sleepers"
	desc = "Wooden ties for one tile of railway track. Lay them on the ground, then fasten rails on top."
	icon = 'icons/obj/vehicles/trains.dmi'
	icon_state = "rails_background"
	w_class = ITEM_SIZE_LARGE
	max_amount = 10
	force = 5
	throwforce = 5

/obj/item/stack/rail_sleepers/attack_self(mob/user)
	var/turf/T = get_step(user, user.dir)
	if (T)
		track_lay_sleepers(T, user)

/obj/item/stack/rail_sleepers/resolve_attack_turf(atom/A, mob/user, icon_x, icon_y)
	var/turf/T = A
	if (!istype(T) || !user.Adjacent(T))
		return ..()
	var/facing = get_dir(user, T)
	track_lay_sleepers(T, user, (facing in cardinal) ? facing : user.dir)
	return TRUE

/// Lays rail sleepers on turf T for user after a delay. Returns FALSE if it cannot be done.
/obj/item/stack/rail_sleepers/proc/track_lay_sleepers(turf/T, mob/user, facing = user.dir)
	var/floor = storey_of(user)
	var/problem = track_lay_problem(T, floor)
	if (problem)
		to_chat(user, SPAN_WARNING(problem))
		return FALSE
	to_chat(user, SPAN_NOTICE("You start laying \the [src]."))
	if (!do_after(user, TRACK_SLEEPER_TIME, T))
		return FALSE
	// Someone may have laid track here while we worked.
	if (floor != storey_of(user))
		return FALSE
	problem = track_lay_problem(T, floor)
	if (problem)
		to_chat(user, SPAN_WARNING(problem))
		return FALSE
	if (!use(1))
		return FALSE
	track_place_bed(T, facing, floor)
	playsound(T, 'sound/effects/woodhit.ogg', 50, TRUE)
	user.visible_message(SPAN_NOTICE("[user] lays railway sleepers on the ground."), SPAN_NOTICE("You lay the sleepers; they line up with the track beside them."))
	return TRUE

/obj/item/stack/rail_lengths
	name = "rails"
	singular_name = "pair of rails"
	desc = "Two iron rails, enough for one tile of track. Lay them on railway sleepers and spike them down with a hammer."
	icon = 'icons/obj/vehicles/trains.dmi'
	icon_state = "railspair"
	w_class = ITEM_SIZE_LARGE
	max_amount = 10
	force = 10
	throwforce = 8
	flags = CONDUCT

/obj/item/stack/rail_lengths/attack_self(mob/user)
	var/turf/T = get_step(user, user.dir)
	var/obj/structure/rail_bed/B = track_bed_at(T, storey_of(user))
	if (!B)
		B = track_bed_at(get_turf(user), storey_of(user))
	if (B)
		B.lay_rails(src, user)
	else
		to_chat(user, SPAN_WARNING("Lay railway sleepers first, then put the rails on them."))

/obj/item/stack/rail_lengths/resolve_attack_turf(atom/A, mob/user, icon_x, icon_y)
	var/obj/structure/rail_bed/B = track_bed_at(get_turf(A), storey_of(user))
	if (!B || !user.Adjacent(A))
		return ..()
	B.lay_rails(src, user)
	return TRUE

// Lays sleepers on T shaped to the track around them; loose ends they lead to
// turn to meet them.
/// Places a rail bed on turf T shaped to the given facing and reshapes its neighbours.
/proc/track_place_bed(turf/T, facing, floor = 0)
	var/obj/structure/rail_bed/B = new(T)
	if (floor)
		B.storey_fitting_put(floor)
	B.reshape(facing)
	B.reshape_neighbours()
	return B

// Why track cannot be laid on T, or null.
/// Returns a message explaining why track cannot be laid on turf T, or null when it can.
/proc/track_lay_problem(turf/T, floor = 0)
	var/obj/structure/loft/L = floor ? loft_at(T, floor) : null
	if (floor ? (!L || L.blocks || !L.room_for_fittings || istype(L, /obj/structure/loft/sea_water)) : (!istype(T, /turf/floor) || T.density))
		return "You can't lay track there."
	if (!floor && ((istype(T, /turf/floor/beach/water) && !bridge_deck_at(T)) || istype(T, /turf/floor/trench)))
		return "Track needs firm, dry ground."
	if (lift_platform_on_storey(T, floor))
		return "The lift car already carries its own rails."
	if (rail_at(T, floor))
		return "There is already track there."
	if (track_bed_at(T, floor))
		return "There are already sleepers there."
	for (var/obj/O in T) // any storey: the storey is checked below
		if (O.density && storey_of(O) == floor)
			return "\The [O] is in the way."
	return null

// The piece of track on T: finished rails first, then an unfinished bed.
/// Returns the rail or rail bed on turf T, or null if there is none.
/proc/track_piece_at(turf/T, floor = 0)
	return rail_at(T, floor) || track_bed_at(T, floor)

/// Returns unfinished sleepers only on the requested floor.
/proc/track_bed_at(turf/T, floor)
	if (!T)
		return null
	for (var/obj/structure/rail_bed/B in T) // any storey: the storey is checked below
		if (!QDELETED(B) && B.storey_fitting == floor)
			return B

// The directions a piece of track leads to (rails answer for their own
// shape: /obj/structure/rails/proc/exits() in trains.dm).
/// Returns the directions the given rail piece connects to.
/proc/track_piece_dirs(atom/piece)
	if (istype(piece, /obj/structure/rail_bed))
		var/obj/structure/rail_bed/B = piece
		return B.shape_dirs()
	if (istype(piece, /obj/structure/rails))
		var/obj/structure/rails/R = piece
		return R.exits()
	return list()

// The directions from piece's tile whose neighbouring track leads back to it.
/// Returns the directions in which the rail piece is linked to neighbouring track.
/proc/track_linked_dirs(atom/piece)
	. = list()
	var/turf/T = get_turf(piece)
	var/floor = storey_of(piece)
	for (var/d in track_piece_dirs(piece))
		var/atom/N = track_piece_at(get_step(T, d), floor)
		if (N && (OPPOSITE_DIR(d) in track_piece_dirs(N)))
			. += d

/// Returns TRUE when a wagon actually occupies this floor of the track tile.
/proc/track_occupied(turf/T, floor)
	if (!T)
		return FALSE
	for (var/obj/structure/trains/C in T) // any storey: the storey is checked below
		if (!QDELETED(C) && C.storey_fitting == floor)
			return TRUE
	return FALSE

// Whether a piece may still turn to meet new track: an unfinished bed, or a
// finished plain tile at the loose end of a line with no wagon on it.
/// Returns TRUE when the rail piece can still be bent, because it has fewer than two links.
/proc/track_piece_bendable(atom/piece)
	if (istype(piece, /obj/structure/rail_bed))
		var/list/linked = track_linked_dirs(piece)
		return linked.len < 2
	if (!track_plain_rail(piece))
		return FALSE
	if (track_occupied(get_turf(piece), storey_of(piece)))
		return FALSE
	var/list/linked = track_linked_dirs(piece)
	return linked.len < 2

// Plain straight or curved track, the kind laid by hand. Switches, rotators and
// buffer ends are left alone.
/// Returns TRUE when the piece is a regular or turn rail.
/proc/track_plain_rail(atom/piece)
	return istype(piece, /obj/structure/rails/regular) || istype(piece, /obj/structure/rails/turn)

// The shape a tile of track on T should take: list(dir, curved).
// Track already leading to T wins; otherwise a loose end in line with the
// layer joins it; a lone tile follows fallback_dir (the way the layer faces).
/// Works out the track shape for turf T from neighbouring track, using fallback_dir when none links.
/proc/track_shape_for(turf/T, fallback_dir, floor = 0)
	var/list/linked = list()
	var/list/loose = list()
	for (var/d in cardinal)
		var/atom/N = track_piece_at(get_step(T, d), floor)
		if (!N)
			continue
		if (OPPOSITE_DIR(d) in track_piece_dirs(N))
			linked += d
		else if (track_piece_bendable(N))
			loose += d
	var/list/ends = linked.Copy()
	if (ends.len == 1)
		// A line leading here carries straight on; a loose end beside it is
		// only joined straight ahead, so a parallel line is never pulled in.
		// Corners form when the next tile is laid and bends this one.
		if (OPPOSITE_DIR(ends[1]) in loose)
			ends += OPPOSITE_DIR(ends[1])
	var/fallback = (fallback_dir in cardinal) ? fallback_dir : NORTH
	if (!ends.len)
		// A new tile joins a loose end ahead of or behind the layer, and then
		// may curve to one more; a loose end off to the side alone is ignored,
		// so a new line can start beside the tip of another.
		for (var/d in loose)
			if (d == fallback || d == OPPOSITE_DIR(fallback))
				ends += d
				break
		if (ends.len)
			for (var/d in loose)
				if (ends.len >= 2)
					break
				if (!(d in ends))
					ends += d
	// Straight through when both ends of one axis are track.
	var/vertical = (NORTH in ends) && (SOUTH in ends)
	var/horizontal = (EAST in ends) && (WEST in ends)
	if (vertical && horizontal)
		return list((fallback == EAST || fallback == WEST) ? EAST : NORTH, FALSE)
	if (vertical)
		return list(NORTH, FALSE)
	if (horizontal)
		return list(EAST, FALSE)
	if (ends.len >= 2)
		return list(track_curve_dir(ends[1], ends[2]), TRUE)
	if (ends.len == 1)
		return list((ends[1] == EAST || ends[1] == WEST) ? EAST : NORTH, FALSE)
	return list((fallback == EAST || fallback == WEST) ? EAST : NORTH, FALSE)

// The dir of a /obj/structure/rails/turn joining perpendicular sides a and b.
// A turn faces dir and leads to OPPOSITE_DIR(dir) and turn(dir, 90).
/// Returns the direction of the curve joining directions a and b.
/proc/track_curve_dir(a, b)
	var/d = OPPOSITE_DIR(a)
	if (turn(d, 90) == b)
		return d
	return OPPOSITE_DIR(b)

// Re-bends finished plain rail into the shape its neighbours now ask for.
/// Bends rail R to fit the shape its surroundings call for.
/proc/track_bend_rail(obj/structure/rails/R)
	var/turf/T = get_turf(R)
	var/list/shape = track_shape_for(T, R.dir, R.storey_fitting)
	var/curved = shape[2]
	if (curved == istype(R, /obj/structure/rails/turn) && (curved ? R.dir == shape[1] : (shape[1] in list(R.dir, OPPOSITE_DIR(R.dir)))))
		return R
	var/was_wooden = R.wooden
	var/was_worn = R.wear
	var/floor = R.storey_fitting
	qdel(R)
	var/obj/structure/rails/bent = track_make_rail(T, shape[1], curved, floor)
	bent.wear = was_worn
	bent.set_wooden(was_wooden)
	bent.show_wear()
	return bent

/// Creates a rail on turf T facing d, curved or straight.
/proc/track_make_rail(turf/T, d, curved, floor = 0)
	var/obj/structure/rails/R
	if (curved)
		R = new /obj/structure/rails/turn(T)
	else
		R = new /obj/structure/rails/regular(T)
	R.set_dir(d)
	if (floor)
		R.storey_fitting_put(floor)
	return R

/obj/structure/rail_bed
	name = "railway sleepers"
	desc = "Sleepers laid for a tile of railway track."
	icon = 'icons/obj/vehicles/trains.dmi'
	icon_state = "rails_background"
	anchored = TRUE
	density = FALSE
	opacity = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	crushable = FALSE
	layer = 2.5
	dir = NORTH
	var/railed = FALSE // rails sit on the sleepers, not yet spiked down
	var/wooden = FALSE // and they are wooden rails (train_early.dm)
	var/curved = FALSE // a /obj/structure/rails/turn facing dir once spiked
	var/wear = 0 // the sleepers' wear, kept while the spikes are out (train_trackwear.dm)

/obj/structure/rail_bed/after_load()
	..()
	update_icon()

/obj/structure/rail_bed/update_icon()
	if (railed)
		icon_state = curved ? "rails_turn_left" : "rails"
		color = wooden ? WOODEN_RAIL_COLOR : "#c8c8c8"
	else
		icon_state = "rails_background"
		color = null

/obj/structure/rail_bed/examine(mob/user)
	..()
	if (railed)
		to_chat(user, SPAN_NOTICE("The rails are not spiked down yet. Use a hammer to finish the track, or a crowbar to lift the rails off."))
	else
		to_chat(user, SPAN_NOTICE("Put rails on the sleepers next, or pry the sleepers up with a crowbar."))

/// Returns the two directions this rail bed connects, depending on whether it is curved.
/obj/structure/rail_bed/proc/shape_dirs()
	if (curved)
		return list(OPPOSITE_DIR(dir), turn(dir, 90))
	return list(dir, OPPOSITE_DIR(dir))

/// Recomputes the rail bed's shape and direction from its neighbours.
/obj/structure/rail_bed/proc/reshape(fallback_dir = dir)
	var/list/shape = track_shape_for(get_turf(src), fallback_dir, storey_fitting)
	curved = shape[2]
	set_dir(shape[1])
	update_icon()

// After this tile is laid, loose ends it leads to turn to meet it.
/// Reshapes the neighbouring track pieces so they connect to this rail bed.
/obj/structure/rail_bed/proc/reshape_neighbours()
	var/turf/T = get_turf(src)
	var/floor = storey_fitting
	for (var/d in shape_dirs())
		var/atom/N = track_piece_at(get_step(T, d), floor)
		if (!N || (OPPOSITE_DIR(d) in track_piece_dirs(N)) || !track_piece_bendable(N))
			continue
		if (istype(N, /obj/structure/rail_bed))
			var/obj/structure/rail_bed/B = N
			B.reshape(B.dir)
		else
			track_bend_rail(N)

/// Marks the bed as railed, reshaping it to fit the surrounding track.
/obj/structure/rail_bed/proc/place_rails()
	// The track around may have grown while the rails were carried over.
	if (track_piece_bendable(src))
		reshape(dir)
	railed = TRUE
	update_icon()

/// Lays rail lengths R on the bed for user after a delay. Returns FALSE if it cannot be done.
/obj/structure/rail_bed/proc/lay_rails(obj/item/stack/rail_lengths/R, mob/user)
	if (!storey_same_actual_floor(src, user))
		return FALSE
	if (railed)
		to_chat(user, SPAN_WARNING("There are already rails on \the [src]. Spike them down with a hammer."))
		return FALSE
	to_chat(user, SPAN_NOTICE("You start setting the rails on \the [src]."))
	if (!do_after(user, TRACK_RAIL_TIME, src))
		return FALSE
	var/wood = istype(R, /obj/item/stack/rail_lengths/wooden)
	if (railed || QDELETED(src) || !storey_same_actual_floor(src, user) || !R.use(1))
		return FALSE
	wooden = wood
	place_rails()
	playsound(loc, 'sound/effects/clang.ogg', 50, TRUE)
	user.visible_message(SPAN_NOTICE("[user] sets rails on the sleepers."), SPAN_NOTICE("You set the rails on the sleepers. Spike them down with a hammer."))
	return TRUE

// Spikes the rails down: the tile becomes finished track. Returns the rails.
/// Spikes the rails down, turning the bed into finished rails and returning them. Returns null if there are no rails on it.
/obj/structure/rail_bed/proc/spike()
	if (!railed)
		return null
	var/turf/T = get_turf(src)
	var/d = dir
	var/c = curved
	var/w = wooden
	var/worn = wear
	var/floor = storey_fitting
	qdel(src)
	var/obj/structure/rails/R = track_make_rail(T, d, c, floor)
	R.set_wooden(w)
	// Pulling the spikes and driving them again does not mend the sleepers.
	R.wear = worn
	R.show_wear()
	return R

// Lifts loose rails off the sleepers, or pries up bare sleepers; returns the item.
/// Pries the rails or the sleepers off the bed and returns the item recovered.
/obj/structure/rail_bed/proc/pry()
	var/turf/T = get_turf(src)
	if (railed)
		var/kind = wooden ? /obj/item/stack/rail_lengths/wooden : /obj/item/stack/rail_lengths
		railed = FALSE
		wooden = FALSE
		update_icon()
		var/obj/item/I = new kind(T, 1)
		if (storey_fitting)
			I.loft_item_put_up(storey_fitting)
		return I
	var/floor = storey_fitting
	qdel(src)
	var/obj/item/I = new /obj/item/stack/rail_sleepers(T, 1)
	if (floor)
		I.loft_item_put_up(floor)
	return I

/obj/structure/rail_bed/attackby(obj/item/W, mob/user)
	if (!storey_same_actual_floor(src, user))
		return TRUE
	if (istype(W, /obj/item/stack/rail_lengths))
		lay_rails(W, user)
		return TRUE
	if (is_tool(W, TOOL_HAMMER))
		if (!railed)
			to_chat(user, SPAN_WARNING("Put rails on the sleepers before spiking them."))
			return TRUE
		// Bends need room between them for a car to turn (train_bends.dm).
		var/bend_problem = storey_fitting ? null : track_bend_problem(get_turf(src))
		if (bend_problem)
			to_chat(user, SPAN_WARNING(bend_problem))
			return TRUE
		to_chat(user, SPAN_NOTICE("You start driving spikes into \the [src]."))
		playsound(loc, 'sound/effects/clang.ogg', 50, TRUE)
		if (!do_after(user, TRACK_SPIKE_TIME, src) || QDELETED(src) || !railed || !storey_same_actual_floor(src, user))
			return TRUE
		var/turf/T = get_turf(src)
		if (!storey_fitting && track_bend_problem(T))
			return TRUE
		spike()
		playsound(T, 'sound/effects/clang.ogg', 50, TRUE)
		user.visible_message(SPAN_NOTICE("[user] spikes the rails down."), SPAN_NOTICE("You spike the rails down. The track is ready for trains."))
		var/bend_warning = storey_of(user) ? null : track_bend_warning(T)
		if (bend_warning)
			to_chat(user, SPAN_NOTICE(bend_warning))
		return TRUE
	if (is_tool(W, TOOL_CROWBAR))
		var/had_rails = railed
		to_chat(user, SPAN_NOTICE(had_rails ? "You start lifting the rails off \the [src]." : "You start prying up \the [src]."))
		if (!do_after(user, TRACK_PRY_TIME, src) || QDELETED(src) || railed != had_rails || !storey_same_actual_floor(src, user))
			return TRUE
		pry()
		if (had_rails)
			user.visible_message(SPAN_NOTICE("[user] lifts the rails off the sleepers."), SPAN_NOTICE("You lift the rails off the sleepers."))
		else
			user.visible_message(SPAN_NOTICE("[user] pries up the railway sleepers."), SPAN_NOTICE("You pry up the sleepers."))
		return TRUE
	return ..()

// Takes finished track apart: plain track loses its spikes and becomes loose
// rails on sleepers (returned); switches, rotators and buffer ends give their
// iron back. Refused while a wagon stands on the tile.
/// Pries finished rails apart back into a rail bed. Returns null if a train is on them or they cannot be split.
/obj/structure/rails/proc/pry_apart()
	var/turf/T = get_turf(src)
	if (!T || track_occupied(T, storey_fitting))
		return null
	. = null
	if (track_plain_rail(src))
		var/obj/structure/rail_bed/B = new(T)
		B.curved = istype(src, /obj/structure/rails/turn)
		B.set_dir(dir)
		B.railed = TRUE
		B.wooden = wooden
		B.wear = wear
		if (storey_fitting)
			B.storey_fitting_put(storey_fitting)
		B.update_icon()
		. = B
	else
		var/iron = istype(src, /obj/structure/rails/rotate) ? 3 : (istype(src, /obj/structure/rails/split) ? 2 : 1)
		. = new /obj/item/stack/material/iron(T, iron)
	qdel(src)

// A crowbar takes finished track apart; a hammer no longer turns rails into wood.
/obj/structure/rails/attackby(obj/item/W, mob/user)
	if (!storey_same_actual_floor(src, user))
		return TRUE
	// Packing and resleepering worn track (train_trackwear.dm).
	if (track_maintain(W, user))
		return TRUE
	if (is_tool(W, TOOL_HAMMER))
		to_chat(user, SPAN_NOTICE("This track is already spiked down. Pry it up with a crowbar to take it apart."))
		return TRUE
	if (!is_tool(W, TOOL_CROWBAR))
		return ..()
	if (track_occupied(get_turf(src), storey_fitting))
		to_chat(user, SPAN_WARNING("Move the wagon off this track first."))
		return TRUE
	var/plain = track_plain_rail(src)
	to_chat(user, SPAN_NOTICE(plain ? "You start pulling the spikes from \the [src]." : "You start dismantling \the [src]."))
	if (!do_after(user, TRACK_PRY_TIME, src) || QDELETED(src) || !storey_same_actual_floor(src, user))
		return TRUE
	var/turf/T = get_turf(src)
	if (!pry_apart())
		to_chat(user, SPAN_WARNING("Move the wagon off this track first."))
		return TRUE
	playsound(T, 'sound/items/Crowbar.ogg', 50, TRUE)
	if (plain)
		user.visible_message(SPAN_NOTICE("[user] pulls the spikes from the track."), SPAN_NOTICE("You pull the spikes. The rails now sit loose on their sleepers."))
	else
		user.visible_message(SPAN_NOTICE("[user] dismantles the track."), SPAN_NOTICE("You dismantle the track."))
	return TRUE

#undef TRACK_SLEEPER_TIME
#undef TRACK_RAIL_TIME
#undef TRACK_SPIKE_TIME
#undef TRACK_PRY_TIME
