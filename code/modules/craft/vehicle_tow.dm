// ============================================================
// Tow lines between modular vehicles (docs/craft-core.md)
// ------------------------------------------------------------
// A rope hitches one vehicle behind another: line the towed vehicle up
// behind the tug, facing the same way, within TOW_REACH tiles, and use a rope
// on it. From then on the towed vehicle repeats what the tug does, as many
// tiles later as it stands behind: it rolls forward when the tug rolls
// forward and turns where the tug turned. It needs no engine, fuel or sound
// tracks of its own, but its weight is added to the tug's.
//
// The line parts when the towed vehicle falls more than TOW_SLACK tiles
// behind, when either vehicle is destroyed, or when the line is cast off.
// Steering or driving a towed vehicle separately casts off its incoming line.
// A tug cannot reverse with a line out. Nothing of it is saved.
//
// A drawbar makes the same hitch rigid (the Space Engineers-style vehicle
// plan, rigid couplings). It never snaps: while the trailer cannot roll, the
// tug cannot pull away either. With the trailer straight behind, the tug may
// reverse in its lowest gear, pushing the trailer back first. The coupling
// is saved on the trailer (hitch_gap) and made again when the world loads,
// so a parked rig stays coupled across saves.
//
// Fuel and power lines (Automobiles) can be run along any hitch. A fuel
// transfer pump on either vehicle then draws from barrels and tanks on the
// other (vehicle_fuel_feed.dm), and the two batteries even out as the
// running one drives (vehicle_electrics.dm). The lines drop when the hitch
// parts, and are saved with a drawbar coupling (hitch_lines).
//
// Everything here hooks the vehicle code by overriding its procs and calling
// on to them, so the vehicle files stay as they are.
// ============================================================

#define TOW_REACH 2
#define TOW_SLACK 3
#define TOW_MOVE "move"

/obj/structure/vehicleparts/axis
	var/tmp/datum/vehicle_tow/tow_out    // the line to what this vehicle tows
	var/tmp/datum/vehicle_tow/tow_in     // the line to what tows this vehicle
	var/hitch_gap = 0                    // a trailer on a drawbar: tiles to its tug, saved; 0 for none
	var/hitch_lines = FALSE              // a trailer on a drawbar: fuel and power lines run along it, saved

/obj/structure/vehicleparts/axis/persistence_runtime_var(key)
	return key == "tow_out" || key == "tow_in" || ..(key)

/datum/vehicle_tow
	var/obj/structure/vehicleparts/axis/tug
	var/obj/structure/vehicleparts/axis/towed
	// Tiles the towed vehicle stands behind the tug.
	var/gap = 1
	// What the towed vehicle has still to do: TOW_MOVE, "left" or "right".
	var/list/queue = list()
	var/last_warning = 0
	var/following = FALSE // The line is moving its own follower.
	var/rigid = FALSE // A drawbar: it never snaps and lets the tug back up slowly.
	var/lines = FALSE // Fuel and power lines run along the hitch.

/datum/vehicle_tow/New(obj/structure/vehicleparts/axis/new_tug, obj/structure/vehicleparts/axis/new_towed, new_gap)
	..()
	tug = new_tug
	towed = new_towed
	gap = max(1, new_gap)
	for (var/i = 1, i <= gap, i++)
		queue += TOW_MOVE
	tug.tow_out = src
	towed.tow_in = src
	for (var/obj/structure/vehicleparts/frame/F in (tug.components | towed.components))
		F.verbs |= /obj/structure/vehicleparts/frame/proc/cast_off_tow_line

/datum/vehicle_tow/Destroy()
	if (rigid && towed && towed.tow_in == src)
		towed.hitch_gap = 0
		towed.hitch_lines = FALSE
	for (var/obj/structure/vehicleparts/axis/A in list(tug, towed))
		var/still = (A.tow_out && A.tow_out != src) || (A.tow_in && A.tow_in != src)
		if (!still)
			for (var/obj/structure/vehicleparts/frame/F in A.components)
				F.verbs -= /obj/structure/vehicleparts/frame/proc/cast_off_tow_line
	if (tug && tug.tow_out == src)
		tug.tow_out = null
	if (towed && towed.tow_in == src)
		towed.tow_in = null
	tug = null
	towed = null
	queue = list()
	return ..()

// Moves the towed vehicle still owes the tug.
/// Returns how many moves the towed vehicle still owes to catch up with the tug.
/datum/vehicle_tow/proc/owed()
	. = -gap
	for (var/act in queue)
		if (act == TOW_MOVE)
			.++

// Lets the line go. With give_rope the rope lands beside the towed vehicle.
/// Ends the tow, with an optional message and optionally giving the rope back.
/datum/vehicle_tow/proc/part(reason = null, give_rope = FALSE)
	var/obj/structure/vehicleparts/axis/B = towed
	var/turf/T = B ? get_turf(B) : null
	if (reason && T)
		T.visible_message(SPAN_WARNING(reason))
	if (lines && T)
		new /obj/item/coupling_lines(T)
		lines = FALSE
	if (give_rope && T)
		if (rigid)
			new /obj/item/vehicle_drawbar(T)
		else
			new /obj/item/stack/material/rope(T)
	qdel(src)

// Why the towed vehicle cannot roll one tile forward, or null.
/// Returns TRUE when the towed vehicle is blocked ahead.
/datum/vehicle_tow/proc/blocked_ahead()
	var/obj/structure/vehicleparts/axis/B = towed
	B.add_transporting(FALSE)
	var/afloat = istype(B, /obj/structure/vehicleparts/axis/ship)
	for (var/obj/structure/vehicleparts/frame/F in B.components)
		if (QDELETED(F) || F.axis != B || !isturf(F.loc))
			continue
		var/turf/T = get_step(F, B.dir)
		if (!T)
			return "the edge of the world"
		var/own = FALSE
		for (var/obj/structure/vehicleparts/frame/O in T)
			if (O.axis == B)
				own = TRUE
			else
				return "[O.name]"
		if (own)
			continue
		if (T.density)
			return "[T.name]"
		var/wet = is_open_water(T)
		if (afloat && !wet)
			return "[T.name]"
		if (!afloat && istype(T, /turf/floor/beach/water/deep))
			var/bridged = FALSE
			for (var/obj/covers/C in T)
				if (!C.density)
					bridged = TRUE
			if (!bridged)
				return "deep water"
		for (var/atom/movable/M in T) // any storey: vehicle_ground_leaves() checks the storey
			if (M.loc != T || (M in B.transporting))
				continue
			// Her masts and upperworks can't pass under a building's upper storey, towed or not.
			if (afloat && ship_storey_overhead_blocks(M))
				return "[M.name]"
			if (vehicle_ground_leaves(M, T, B))
				continue
			if (isliving(M))
				return "[M.name]"
			if (isobj(M) && M.density)
				return "[M.name]"
	return null

// The towed vehicle does what it has reached in the queue: any turns that
// come first, then one roll forward for each tile it has fallen behind.
/// Makes the towed vehicle follow the tug's queued moves. Returns FALSE when the tow ended.
/datum/vehicle_tow/proc/follow()
	var/obj/structure/vehicleparts/axis/B = towed
	if (!tug || !B || QDELETED(tug) || QDELETED(B))
		qdel(src)
		return FALSE
	var/steps = 0
	while (queue.len && steps < 2)
		var/act = queue[1]
		if (act == TOW_MOVE)
			if (owed() <= 0)
				break
			if (blocked_ahead())
				break
			var/was_reverse = B.reverse
			B.reverse = FALSE
			following = TRUE
			var/rolled = B.do_move()
			following = FALSE
			B.reverse = was_reverse
			if (!rolled)
				break
			queue.Cut(1, 2)
			steps++
			continue
		if (isemptylist(B.corners) || !B.corners[1])
			B.check_corners()
		if (isemptylist(B.matrix))
			B.check_matrix()
		following = TRUE
		var/turned = B.do_matrix(B.dir, turn(B.dir, act == "left" ? 90 : -90), act)
		following = FALSE
		if (!turned)
			break
		queue.Cut(1, 2)
	if (rigid)
		return TRUE
	if (owed() > TOW_SLACK)
		var/why = blocked_ahead()
		part("The tow line to \the [B] snaps[why ? ": [why] is in its way" : ""]!")
		return FALSE
	return TRUE

/// Returns why the tug cannot pull this rigid hitch forward now (its trailer cannot roll), or null.
/datum/vehicle_tow/proc/pull_refusal()
	if (!rigid || owed() < 0)
		return null
	if (queue.len && queue[1] != TOW_MOVE)
		return null
	var/why = blocked_ahead()
	return why ? "\The [towed] on its drawbar cannot roll: [why] is in its way." : null

/// Returns why the tug cannot back up this rigid hitch now, or null.
/datum/vehicle_tow/proc/reverse_refusal()
	if (!rigid)
		return "\The [tug] cannot reverse with a tow line out. Cast it off first."
	if (tug.currentspeed > 1)
		return "\The [tug] can only back up a trailer in its lowest gear."
	if (owed() != 0)
		return "Pull \the [towed] straight behind \the [tug] before backing up."
	for (var/act in queue)
		if (act != TOW_MOVE)
			return "Pull \the [towed] straight behind \the [tug] before backing up."
	return null

/// Pushes the trailer back one tile ahead of the tug backing up. Returns TRUE when it rolled.
/datum/vehicle_tow/proc/push_back()
	var/obj/structure/vehicleparts/axis/B = towed
	var/was_reverse = B.reverse
	B.reverse = TRUE
	following = TRUE
	. = B.do_move()
	following = FALSE
	B.reverse = was_reverse

/// Queues a move after the tug moved and lets the tow follow.
/datum/vehicle_tow/proc/tug_moved()
	queue += TOW_MOVE
	return follow()

/// Queues a turn to tdir after the tug turned and lets the tow follow.
/datum/vehicle_tow/proc/tug_turned(tdir)
	queue += tdir
	return follow()

// ---- Hooks into the vehicle ----

/obj/structure/vehicleparts/axis/do_move()
	if (tow_out)
		var/why = reverse ? tow_out.reverse_refusal() : tow_out.pull_refusal()
		if (why)
			if (world.time >= tow_out.last_warning + 50)
				tow_out.last_warning = world.time
				visible_message(SPAN_WARNING(why))
			return FALSE
		if (reverse)
			// A drawbar: the trailer goes back first, then the tug; the gap holds.
			if (!tow_out.push_back())
				return FALSE
			. = ..()
			if (!.)
				tow_out.queue += TOW_MOVE // the trailer went back alone and catches up later
			else if (tow_in && !tow_in.following)
				tow_in.part("The tow line comes loose as \the [src] moves on its own.", TRUE)
			return
	. = ..()
	if (.)
		if (tow_in && !tow_in.following)
			tow_in.part("The tow line comes loose as \the [src] moves on its own.", TRUE)
		if (tow_out)
			tow_out.tug_moved()

/obj/structure/vehicleparts/axis/do_matrix(var/olddir = 0, var/newdir = 0, var/tdir = "none", var/mob/user = null)
	. = ..()
	if (.)
		if (tow_in && !tow_in.following)
			tow_in.part("The tow line comes loose as \the [src] turns out of line.", TRUE)
		if (tow_out)
			tow_out.tug_turned(tdir)

// A tug pulls the weight of what it tows.
/obj/structure/vehicleparts/axis/get_weight()
	. = ..()
	if (tow_out && tow_out.towed && !QDELETED(tow_out.towed))
		current_weight += tow_out.towed.get_weight()
		. = current_weight

// What the vehicle on its tow line weighed at the last weighing (get_weight()).
/// Returns the weight of the vehicle this one tows, or 0.
/obj/structure/vehicleparts/axis/proc/towed_weight()
	if (tow_out && tow_out.towed && !QDELETED(tow_out.towed))
		return tow_out.towed.current_weight
	return 0

/obj/structure/vehicleparts/axis/Destroy()
	if (tow_out)
		tow_out.part("The tow line falls slack.")
	if (tow_in)
		tow_in.part("The tow line falls slack.")
	return ..()

// ---- Hitching ----

/// Returns TRUE when A is an aircraft that is airborne.
/proc/vehicle_tow_airborne(obj/structure/vehicleparts/axis/A)
	var/obj/structure/vehicleparts/axis/aircraft/P = A
	return istype(P) && P.airborne()

// The vehicle this one could be hitched behind: list(tug axis, tiles between
// the two axes along their heading), or null with a reason in tow_refusal.
/obj/structure/vehicleparts/axis/var/tmp/tow_refusal = ""

/// Looks ahead for a vehicle to tow. Returns a plan list, or null and sets the refusal reason.
/obj/structure/vehicleparts/axis/proc/tow_plan()
	tow_refusal = "no vehicle stands within [TOW_REACH] tiles ahead of it"
	var/obj/structure/vehicleparts/axis/found = null
	for (var/obj/structure/vehicleparts/frame/F in components)
		if (QDELETED(F) || F.axis != src || !isturf(F.loc))
			continue
		var/turf/T = F.loc
		for (var/n = 0, n <= TOW_REACH, n++)
			T = get_step(T, dir)
			if (!T || T.density)
				break
			var/obj/structure/vehicleparts/axis/other = null
			var/own = FALSE
			for (var/obj/structure/vehicleparts/frame/O in T)
				if (O.axis == src)
					own = TRUE
				else if (O.axis && !QDELETED(O.axis))
					other = O.axis
			if (own)
				break
			if (other)
				found = other
				break
		if (found)
			break
	if (!found)
		return null
	if (found.dir != dir)
		tow_refusal = "it must face the same way as \the [found]"
		return null
	// Planes are towed on the ground like any vehicle (a tug pulling one out
	// of its hangar), and can tow on the ground too; never in the air.
	if (vehicle_tow_airborne(src) || vehicle_tow_airborne(found))
		tow_refusal = "an aircraft in the air cannot take a tow line"
		return null
	if (istype(src, /obj/structure/vehicleparts/axis/ship) != istype(found, /obj/structure/vehicleparts/axis/ship))
		tow_refusal = "a boat tows a boat and a vehicle tows a vehicle"
		return null
	if (found.tow_out)
		tow_refusal = "\the [found] already tows something"
		return null
	if (moving || currentspeed > 0 || found.moving || found.currentspeed > 0)
		tow_refusal = "both must stand still"
		return null
	// Never a ring of tows.
	var/obj/structure/vehicleparts/axis/up = found
	while (up)
		if (up == src)
			tow_refusal = "\the [found] is towed by this one"
			return null
		up = up.tow_in ? up.tow_in.tug : null
	var/turf/mine = get_turf(src)
	var/turf/theirs = get_turf(found)
	var/between = (dir & (NORTH | SOUTH)) ? abs(theirs.y - mine.y) : abs(theirs.x - mine.x)
	return list(found, max(1, between))

// Hitches this vehicle behind the one ahead. Returns the line, or null with
// tow_refusal set.
/// Hitches a tow line (or with rigid a drawbar) to the vehicle ahead, requiring expected_tug if given. Returns the line or null.
/obj/structure/vehicleparts/axis/proc/hitch_tow(obj/structure/vehicleparts/axis/expected_tug = null, rigid = FALSE)
	if (tow_in)
		tow_refusal = "it is already on a tow line"
		return null
	var/list/plan = tow_plan()
	if (!plan)
		return null
	if (expected_tug && plan[1] != expected_tug)
		tow_refusal = "the towing vehicle ahead has changed"
		return null
	if (rigid && istype(src, /obj/structure/vehicleparts/axis/ship))
		tow_refusal = "a drawbar couples vehicles on land"
		return null
	var/datum/vehicle_tow/line = new /datum/vehicle_tow(plan[1], src, plan[2])
	if (rigid)
		line.rigid = TRUE
		hitch_gap = line.gap
	return line

/// Makes a saved drawbar coupling again after the world loads; a trailer no longer in place behind its tug is left uncoupled.
/obj/structure/vehicleparts/axis/proc/hitch_restore()
	if (hitch_gap <= 0 || tow_in || QDELETED(src))
		return
	var/gap = hitch_gap
	var/had_lines = hitch_lines
	hitch_gap = 0
	hitch_lines = FALSE
	var/list/plan = tow_plan()
	if (!plan || plan[2] != gap)
		return
	var/datum/vehicle_tow/line = hitch_tow(plan[1], TRUE)
	if (line && had_lines)
		line.lines = TRUE
		hitch_lines = TRUE

/// Schedules hitch_restore() once every vehicle of the save is in place (called from after_load()).
/obj/structure/vehicleparts/axis/proc/hitch_restore_later()
	if (hitch_gap > 0)
		addtimer(CALLBACK(src, PROC_REF(hitch_restore)), 10)

/// Returns the vehicles joined to this one by fuel and power lines.
/obj/structure/vehicleparts/axis/proc/line_partners()
	. = list()
	if (tow_in && tow_in.lines && tow_in.tug && !QDELETED(tow_in.tug))
		. += tow_in.tug
	if (tow_out && tow_out.lines && tow_out.towed && !QDELETED(tow_out.towed))
		. += tow_out.towed

/// Runs fuel and power lines along this frame's vehicle's hitch, with L in H's hand.
/obj/structure/vehicleparts/frame/proc/run_coupling_lines(obj/item/coupling_lines/L, mob/living/human/H)
	var/datum/vehicle_tow/line = axis.tow_in || axis.tow_out
	if (!line)
		to_chat(H, SPAN_WARNING("\The [axis] is not hitched to anything. Couple it first, then run the lines along the hitch."))
		return
	if (line.lines)
		to_chat(H, SPAN_WARNING("Fuel and power lines already run between \the [line.tug] and \the [line.towed]."))
		return
	H.visible_message(SPAN_NOTICE("[H] starts running fuel and power lines between \the [line.tug] and \the [line.towed]..."))
	if (!do_after(H, 40, src) || QDELETED(line) || QDELETED(L) || L.loc != H || line.lines)
		return
	qdel(L)
	line.lines = TRUE
	if (line.rigid && line.towed)
		line.towed.hitch_lines = TRUE
	H.visible_message(SPAN_NOTICE("[H] runs fuel and power lines between \the [line.tug] and \the [line.towed]."))

/obj/item/coupling_lines
	name = "fuel and power lines"
	desc = "A coiled fuel hose and a battery lead with clamps. Use it on two hitched vehicles to join them: a fuel transfer pump on either one draws from the barrels and tanks on the other, and their batteries even out while the running one drives. The lines drop when the hitch is cast off."
	icon = 'icons/obj/machines/power.dmi'
	icon_state = "coil"
	w_class = ITEM_SIZE_NORMAL

/// Returns text describing any tow line to or from this vehicle.
/obj/structure/vehicleparts/axis/proc/tow_text()
	var/list/lines = list()
	if (tow_in && tow_in.tug)
		lines += tow_in.rigid ? "A drawbar couples it to \the [tow_in.tug] ahead." : "A tow line runs from it to \the [tow_in.tug] ahead."
	if (tow_out && tow_out.towed)
		lines += "It tows \the [tow_out.towed]."
	if (length(line_partners()))
		lines += "Fuel and power lines run along the hitch."
	return jointext(lines, " ")

/obj/structure/vehicleparts/frame/examine(mob/user)
	..()
	if (axis && (axis.tow_in || axis.tow_out))
		to_chat(user, SPAN_NOTICE("[axis.tow_text()] Right-click it and choose Cast Off Tow Line to let go."))
	if (axis && axis.lashed)
		to_chat(user, SPAN_NOTICE("It is lashed down. Right-click it and choose Cast Off Lashings to free it."))
	if (axis && axis.tipped)
		to_chat(user, SPAN_WARNING("It lies on its side. Right-click it and choose Right vehicle, with enough people beside it or another vehicle on a tow line.")) // vehicle_tipping.dm
	var/wreck_text = wreck_words() // vehicle_wrecks.dm
	if (wreck_text)
		to_chat(user, SPAN_NOTICE(wreck_text))

// A rope on a vehicle hitches it behind the vehicle ahead; a drawbar couples it.
/obj/structure/vehicleparts/frame/attackby(var/obj/item/I, var/mob/living/human/H)
	if (istype(I, /obj/item/vehicle_drawbar) && axis && istype(H))
		drawbar_hitch(I, H)
		return
	if (istype(I, /obj/item/coupling_lines) && axis && istype(H))
		run_coupling_lines(I, H)
		return
	if (istype(I, /obj/item/vehicle_lashing) && axis && istype(H))
		lash_down(I, H)
		return
	if (!istype(I, /obj/item/stack/material/rope) || !axis || !istype(H))
		return ..()
	var/obj/item/stack/material/rope/R = I
	if (axis.tow_in)
		to_chat(H, SPAN_WARNING("[axis.tow_text()] Right-click it and choose Cast Off Tow Line to let go."))
		return
	var/obj/structure/vehicleparts/axis/A = axis
	var/list/plan = A.tow_plan()
	if (!plan)
		to_chat(H, SPAN_WARNING("You cannot hitch \the [A] to a tow: [A.tow_refusal]. Line it up behind the towing vehicle, facing the same way, within [TOW_REACH] tiles."))
		return
	var/obj/structure/vehicleparts/axis/tug = plan[1]
	H.visible_message(SPAN_NOTICE("[H] starts making a tow line fast between \the [tug] and \the [A]..."))
	if (!do_after(H, 50, src) || QDELETED(A) || QDELETED(R) || R.loc != H)
		return
	if (!R.can_use(1))
		return
	if (QDELETED(tug))
		to_chat(H, SPAN_WARNING("The towing vehicle is gone. Start again to make a new tow line."))
		return
	if (!A.hitch_tow(tug))
		to_chat(H, SPAN_WARNING("You cannot hitch \the [A] to a tow: [A.tow_refusal]."))
		return
	R.use(1)
	log_game("[key_name(H)] hitched [A] behind [tug] at [x],[y],[z].")
	H.visible_message(SPAN_NOTICE("[H] hitches \the [A] behind \the [tug]. It follows wherever the [tug.name] drives, and comes loose if it is left more than [TOW_SLACK] tiles behind."))

/// Couples this frame's vehicle behind the one ahead with drawbar D in H's hand.
/obj/structure/vehicleparts/frame/proc/drawbar_hitch(obj/item/vehicle_drawbar/D, mob/living/human/H)
	var/obj/structure/vehicleparts/axis/A = axis
	if (A.tow_in)
		to_chat(H, SPAN_WARNING("[A.tow_text()] Right-click it and choose Cast Off Tow Line to let go."))
		return
	var/list/plan = A.tow_plan()
	if (!plan)
		to_chat(H, SPAN_WARNING("You cannot couple \the [A]: [A.tow_refusal]. Line it up behind the towing vehicle, facing the same way, within [TOW_REACH] tiles."))
		return
	var/obj/structure/vehicleparts/axis/tug = plan[1]
	H.visible_message(SPAN_NOTICE("[H] starts pinning a drawbar between \the [tug] and \the [A]..."))
	if (!do_after(H, 50, src) || QDELETED(A) || QDELETED(D) || D.loc != H || QDELETED(tug))
		return
	if (!A.hitch_tow(tug, TRUE))
		to_chat(H, SPAN_WARNING("You cannot couple \the [A]: [A.tow_refusal]."))
		return
	qdel(D)
	log_game("[key_name(H)] coupled [A] behind [tug] with a drawbar at [x],[y],[z].")
	H.visible_message(SPAN_NOTICE("[H] couples \the [A] behind \the [tug] with a drawbar. It follows the [tug.name] and is pushed back when it reverses in its lowest gear."))

/obj/item/vehicle_drawbar
	name = "drawbar"
	desc = "A stout bar with a pin at each end. Use it on a wagon, cart, trailer or car lined up behind another vehicle to couple them: the one behind follows, never breaks loose, and can be pushed back when the front one reverses slowly."
	icon = 'icons/obj/machine_parts.dmi'
	icon_state = "shaft"
	w_class = ITEM_SIZE_LARGE

// Added to the frames of both vehicles while a line joins them.
/// Verb letting the user cast off the tow line attached to this vehicle part.
/obj/structure/vehicleparts/frame/proc/cast_off_tow_line()
	set name = "Cast Off Tow Line"
	set category = null
	set src in view(1)
	var/mob/living/human/H = usr
	if (!istype(H) || H.incapacitated() || !in_range(src, H) || !axis)
		return
	var/datum/vehicle_tow/line = axis.tow_in || axis.tow_out
	if (!line)
		verbs -= /obj/structure/vehicleparts/frame/proc/cast_off_tow_line
		return
	var/obj/structure/vehicleparts/axis/tug = line.tug
	var/obj/structure/vehicleparts/axis/towed = line.towed
	if (tug.moving && tug.currentspeed > 0)
		to_chat(H, SPAN_WARNING("Stop \the [tug] before casting off the tow line."))
		return
	log_game("[key_name(H)] cast off the tow line between [tug] and [towed] at [x],[y],[z].")
	H.visible_message(SPAN_NOTICE("[H] casts off the tow line between \the [tug] and \the [towed]."))
	line.part(null, TRUE)
