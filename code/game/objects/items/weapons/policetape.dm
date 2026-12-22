//Define all tape types in policetape.dm
/obj/item/taperoll
	name = "tape roll"
	icon = 'icons/obj/policetape.dmi'
	icon_state = "tape"
	w_class = ITEM_SIZE_SMALL
	var/can_be_used = TRUE
	var/turf/start
	var/turf/end
	var/tape_type = /obj/item/tape
	var/icon_base = "tape"

var/list/image/hazard_overlays

/obj/item/taperoll/no_tape
	name = "tape roll"
	can_be_used = FALSE

/obj/item/tape
	name = "tape"
	icon = 'icons/obj/policetape.dmi'
	icon_state = "tape"
	anchored = 1
	var/lifted = 0
	var/crumpled = 0
	var/tape_dir = 0
	var/icon_base = "tape"

/obj/item/tape/update_icon()
	//Possible directional bitflags: 0 (AIRLOCK), 1 (NORTH), 2 (SOUTH), 4 (EAST), 8 (WEST), 3 (VERTICAL), 12 (HORIZONTAL)
	switch (tape_dir)
		if(0)  // AIRLOCK
			icon_state = "[icon_base]_door_[crumpled]"
		if(3)  // VERTICAL
			icon_state = "[icon_base]_v_[crumpled]"
		if(12) // HORIZONTAL
			icon_state = "[icon_base]_h_[crumpled]"
		else   // END POINT (1|2|4|8)
			icon_state = "[icon_base]_dir_[crumpled]"
			dir = tape_dir

/obj/item/tape/New()
	..()
	initialize_hazard_overlays()

/// Creates the cached warning stripe overlays for tape, one per direction, on first use.
/proc/initialize_hazard_overlays()
	if(!hazard_overlays)
		hazard_overlays = list()
		hazard_overlays["[NORTH]"]	= new/image('icons/effects/warning_stripes.dmi', icon_state = "N")
		hazard_overlays["[EAST]"]	= new/image('icons/effects/warning_stripes.dmi', icon_state = "E")
		hazard_overlays["[SOUTH]"]	= new/image('icons/effects/warning_stripes.dmi', icon_state = "S")
		hazard_overlays["[WEST]"]	= new/image('icons/effects/warning_stripes.dmi', icon_state = "W")

/obj/item/taperoll/police
	name = "police tape"
	desc = "A roll of police tape used to block off crime scenes from the public."
	tape_type = /obj/item/tape/police
	color = COLOR_YELLOW

/obj/item/tape/police
	name = "police tape"
	desc = "A length of police tape.  Do not cross."
	color = COLOR_YELLOW

/obj/item/taperoll/update_icon()
	overlays.Cut()
	var/image/overlay = image(icon = src.icon)
	overlay.appearance_flags = RESET_COLOR
	if(ismob(loc))
		if(!start)
			overlay.icon_state = "start"
		else
			overlay.icon_state = "stop"
		overlays += overlay

/obj/item/taperoll/dropped(mob/user)
	update_icon()
	return ..()

/obj/item/taperoll/pickup(mob/user)
	update_icon()
	return ..()

/obj/item/taperoll/attack_hand()
	update_icon()
	return ..()

/obj/item/taperoll/attack_self(mob/user as mob)
	if(!can_be_used)
		return
	if(!start)
		start = get_turf(src)
		to_chat(usr, "<span class='notice'>You place the first end of \the [src].</span>")
		update_icon()
	else
		end = get_turf(src)
		if(start.y != end.y && start.x != end.x || start.z != end.z)
			start = null
			update_icon()
			to_chat(usr, "<span class='notice'>\The [src] can only be laid horizontally or vertically.</span>")
			return

		if(start == end)
			// spread tape in all directions, provided there is a wall/window
			var/turf/T
			var/possible_dirs = 0
			for(var/dir in cardinal)
				T = get_step(start, dir)
				if(T && T.density)
					possible_dirs += dir
				else
					for(var/obj/structure/window/W in storey_contents(T, src))
						if(W.is_fulltile() || W.dir == reverse_dir[dir])
							possible_dirs += dir
			if(!possible_dirs)
				start = null
				update_icon()
				to_chat(usr, "<span class='notice'>You can't place \the [src] here.</span>")
				return
			if(possible_dirs & (NORTH|SOUTH))
				var/obj/item/tape/TP = new tape_type(start)
				for(var/dir in list(NORTH, SOUTH))
					if (possible_dirs & dir)
						TP.tape_dir += dir
				TP.update_icon()
			if(possible_dirs & (EAST|WEST))
				var/obj/item/tape/TP = new tape_type(start)
				for(var/dir in list(EAST, WEST))
					if (possible_dirs & dir)
						TP.tape_dir += dir
				TP.update_icon()
			start = null
			update_icon()
			to_chat(usr, "<span class='notice'>You finish placing \the [src].</span>")
			return

		var/turf/cur = start
		var/orientation = get_dir(start, end)
		var/dir = 0
		switch(orientation)
			if(NORTH, SOUTH)	dir = NORTH|SOUTH	// North-South taping
			if(EAST,   WEST)	dir =  EAST|WEST	// East-West taping

		var/can_place = 1
		while (can_place)
			if(cur.density == 1)
				can_place = 0
			else
				for(var/obj/O in storey_contents(cur, src))
					if(O.density)
						can_place = 0
						break
			if(cur == end)
				break
			cur = get_step_towards(cur,end)
		if (!can_place)
			start = null
			update_icon()
			to_chat(usr, "<span class='warning'>You can't run \the [src] through that!</span>")
			return

		cur = start
		var/tapetest
		var/tape_dir
		while (1)
			tapetest = 0
			tape_dir = dir
			if(cur == start)
				var/turf/T = get_step(start, reverse_dir[orientation])
				if(T && !T.density)
					tape_dir = orientation
					for(var/obj/structure/window/W in storey_contents(T, src))
						if(W.is_fulltile() || W.dir == orientation)
							tape_dir = dir
			else if(cur == end)
				var/turf/T = get_step(end, orientation)
				if(T && !T.density)
					tape_dir = reverse_dir[orientation]
					for(var/obj/structure/window/W in storey_contents(T, src))
						if(W.is_fulltile() || W.dir == reverse_dir[orientation])
							tape_dir = dir
			for(var/obj/item/tape/T in storey_contents(cur, src))
				if((T.tape_dir == tape_dir) && (T.icon_base == icon_base))
					tapetest = 1
					break
			if(!tapetest)
				var/obj/item/tape/T = new tape_type(cur)
				T.tape_dir = tape_dir
				T.update_icon()
				if(tape_dir & SOUTH)
					T.layer += 0.1 // Must always show above other tapes
			if(cur == end)
				break
			cur = get_step_towards(cur,end)
		start = null
		update_icon()
		to_chat(usr, "<span class='notice'>You finish placing \the [src].</span>")
		return

/obj/item/taperoll/afterattack(var/atom/A, mob/user as mob, proximity)
	if(!can_be_used)
		return
	if(!proximity)
		return

	if (istype(A, /obj/structure/simple_door))
		var/turf/T = get_turf(A)
		var/obj/item/tape/P = new tape_type(T.x,T.y,T.z)
		P.loc = locate(T.x,T.y,T.z)
		P.update_icon()
		P.layer = 3.2
		to_chat(user, "<span class='notice'>You finish placing \the [src].</span>")

	if (isfloor(A))
		initialize_hazard_overlays()
		var/turf/F = A
		var/direction = user.loc == F ? user.dir : turn(user.dir, 180)
		var/image/hazard_overlay = hazard_overlays["[direction]"]
		if (!hazard_overlay)
			return

		// Floor appearance refreshes rebuild the visible overlays from decals.
		if (F.decals && (hazard_overlay in F.decals))
			user.visible_message("\The [user] uses the adhesive of \the [src] to remove area markings from \the [F].", "You use the adhesive of \the [src] to remove area markings from \the [F].")
			F.decals -= hazard_overlay
			F.overlays -= hazard_overlay
		else
			user.visible_message("\The [user] applied \the [src] on \the [F] to create area markings.", "You apply \the [src] on \the [F] to create area markings.")
			if (!F.decals)
				F.decals = list()
			F.decals |= hazard_overlay
			F.overlays |= hazard_overlay
		return

/// Crumples the tape and renames it.
/obj/item/tape/proc/crumple()
	if(!crumpled)
		crumpled = 1
		update_icon()
		name = "crumpled [name]"

/obj/item/tape/CanPass(atom/movable/mover, turf/target, height=0, air_group=0)
	if (istype(mover, /obj/structure/drone))
		var/obj/structure/drone/D = mover
		if (D.flying)
			return TRUE
	if(!lifted && ismob(mover))
		var/mob/M = mover
		add_fingerprint(M)
		to_chat(M, "<span class='warning'>You are not supposed to go past [src]...</span>")
		if(M.a_intent == I_HELP)
			return 0
		crumple()
	return ..(mover)

/obj/item/tape/attackby(obj/item/weapon/W as obj, mob/user as mob)
	breaktape(W, user)

/obj/item/tape/attack_hand(mob/user as mob)
	if (user.a_intent == I_HELP)
		user.show_viewers("<span class='notice'>\The [user] lifts \the [src], allowing passage.</span>")
		for(var/obj/item/tape/T in gettapeline())
			T.lift(100) //~10 seconds
	else
		breaktape(null, user)

/// Lifts the tape out of the way for time, then lowers it again.
/obj/item/tape/proc/lift(time)
	lifted = 1
	layer = 8
	spawn(time)
		lifted = 0
		layer = initial(layer)

// Returns a list of all tape objects connected to src, including itself.
/// Returns the list of directions the tape line runs in.
/obj/item/tape/proc/gettapeline()
	var/list/dirs = list()
	if(tape_dir & NORTH)
		dirs += NORTH
	if(tape_dir & SOUTH)
		dirs += SOUTH
	if(tape_dir & WEST)
		dirs += WEST
	if(tape_dir & EAST)
		dirs += EAST

	var/list/obj/item/tape/tapeline = list()
	for (var/obj/item/tape/T in storey_contents(get_turf(src), src))
		tapeline += T
	for(var/dir in dirs)
		var/turf/cur = get_step(src, dir)
		var/not_found = 0
		while (!not_found)
			not_found = 1
			for (var/obj/item/tape/T in storey_contents(cur, src))
				tapeline += T
				not_found = 0
			cur = get_step(cur, dir)
	return tapeline




/// Breaks the tape with W for user, if the item can cut it.
/obj/item/tape/proc/breaktape(obj/item/weapon/W as obj, mob/user as mob)
	if(user.a_intent == I_HELP && ((!can_puncture(W))))
		to_chat(user, "You can't break \the [src] with that!")
		return
	user.show_viewers("<span class='notice'>\The [user] breaks \the [src]!</span>")

	for (var/obj/item/tape/T in gettapeline())
		if(T == src)
			continue
		if(T.tape_dir & get_dir(T, src))
			qdel(T)

	qdel(src) //TODO: Dropping a trash item holding fibers/fingerprints of all broken tape parts
	return
