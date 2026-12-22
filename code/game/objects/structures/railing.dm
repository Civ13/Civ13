/obj/structure/railing
	name = "railing"
	desc = "An ordinary wood railing. Prevents from human stupidity."
	icon = 'icons/obj/railing.dmi'
	density = TRUE
	throwpass = TRUE
	climbable = TRUE
	layer = 3.2//Just above doors
	anchored = TRUE
	flags = ON_BORDER
	icon_state = "railing0"
	var/broken = FALSE
	health=70
	maxhealth=70
	var/check = FALSE
	flammable = TRUE
	not_movable = TRUE
	not_disassemblable = FALSE

/obj/structure/railing/steel
	name = "steel railing"
	desc = "An ordinary steel railing. Prevents from human stupidity."
	icon = 'icons/obj/railing_white.dmi'
	color = "#697585"
	flammable = FALSE

/obj/structure/railing/New(loc, constructed=0)
	..()
	if (constructed)	//player-constructed railings
		anchored = FALSE

	if (anchored)
		spawn(5)
			update_icon(0)

/obj/structure/railing/Destroy()
	anchored = null
	flags = null
	broken = TRUE
	for (var/obj/structure/railing/R in oview(src, TRUE))
		R.update_icon()
	..()

/// Returns TRUE when mover can pass the railing, such as a flying drone or something that passes tables.
/obj/structure/railing/proc/mover_ignores_railing(atom/movable/mover)
	if (istype(mover, /obj/structure/drone))
		var/obj/structure/drone/D = mover
		if (D.flying)
			return TRUE
	return istype(mover) && mover.checkpass(PASSTABLE)

/obj/structure/railing/CanPass(atom/movable/mover, turf/target, height=0, air_group=0)
	if (!mover || mover_ignores_railing(mover))
		return TRUE
	if (get_dir(loc, target) == dir)
		return !density
	else
		return TRUE

// On a deck under way a rail stands off its tile by pixels, and the engine then treats it as a solid tile. Someone walking along it a
// pixel out of line caught on it at every step, though a move along a rail never crosses it.
/obj/structure/railing/Cross(atom/movable/mover)
	if (isliving(mover) && (step_x || step_y) && mover.z == z)
		var/off_x = abs((mover.x - x) * world.icon_size + mover.step_x - step_x)
		var/off_y = abs((mover.y - y) * world.icon_size + mover.step_y - step_y)
		if (dir & (NORTH | SOUTH) ? (off_y < world.icon_size && off_x >= world.icon_size) : (off_x < world.icon_size && off_y >= world.icon_size))
			return TRUE
	return ..()

/obj/structure/railing/examine(mob/user)
	. = ..()
	if (health < maxhealth)
		switch(health / maxhealth)
			if (0.0 to 0.25)
				to_chat(user, "<span class='warning'>It looks severely damaged!</span>")
			if (0.25 to 0.5)
				to_chat(user, "<span class='warning'>It looks damaged!</span>")
			if (0.5 to 1.0)
				to_chat(user, "<span class='notice'>It has a few scrapes and dents.</span>")

/// Reduces the railing's health by amount and breaks it when health runs out.
/obj/structure/railing/proc/take_damage(amount)
	health -= amount
	if (health <= 0)
		visible_message("<span class='warning'>\The [src] breaks down!</span>")
		playsound(loc, 'sound/effects/grillehit.ogg', 50, TRUE)
		var/turf/T = get_turf(src)
		if (T && map.ID != MAP_GULAG13 && map.ID != MAP_BAGNE13) //disabled due to abuse in gulag rounds
			if (flammable == TRUE)
				new /obj/item/stack/material/wood(T)
			else
				new /obj/item/stack/rods(T)
		qdel(src)

/// Recalculates how this railing joins neighbouring railings, optionally updating the neighbours too.
/obj/structure/railing/proc/NeighborsCheck(var/UpdateNeighbors = TRUE)
	check = FALSE
	//if (!anchored) return
	var/Rturn = turn(dir, -90)
	var/Lturn = turn(dir, 90)

	for (var/obj/structure/railing/R in storey_contents(loc, src))
		if ((R.dir == Lturn) && R.anchored)
			//LeftSide[1] = TRUE
			check |= 32
			if (UpdateNeighbors)
				R.update_icon(0)
		if ((R.dir == Rturn) && R.anchored)
			//RightSide[1] = TRUE
			check |= 2
			if (UpdateNeighbors)
				R.update_icon(0)

	for (var/obj/structure/railing/R in storey_contents(get_step(src, Lturn), src))
		if ((R.dir == dir) && R.anchored)
			//LeftSide[2] = TRUE
			check |= 16
			if (UpdateNeighbors)
				R.update_icon(0)
	for (var/obj/structure/railing/R in storey_contents(get_step(src, Rturn), src))
		if ((R.dir == dir) && R.anchored)
			//RightSide[2] = TRUE
			check |= TRUE
			if (UpdateNeighbors)
				R.update_icon(0)

	for (var/obj/structure/railing/R in storey_contents(get_step(src, (Lturn + dir)), src))
		if ((R.dir == Rturn) && R.anchored)
			check |= 64
			if (UpdateNeighbors)
				R.update_icon(0)
	for (var/obj/structure/railing/R in storey_contents(get_step(src, (Rturn + dir)), src))
		if ((R.dir == Lturn) && R.anchored)
			check |= 4
			if (UpdateNeighbors)
				R.update_icon(0)


/*	for (var/obj/structure/railing/R in get_step(src, dir))
		if ((R.dir == Lturn) && R.anchored)
			LeftSide[3] = TRUE
		if ((R.dir == Rturn) && R.anchored)
			RightSide[3] = TRUE*/
	//to_chat(check, "check: [check]")
	//to_chat(world, "dir = [dir]")
	//to_chat(world, "railing[LeftSide[1]][LeftSide[2]][LeftSide[3]]-[RightSide[1]][RightSide[2]][RightSide[3]]")

/obj/structure/railing/update_icon(var/UpdateNeighgors = TRUE)
	NeighborsCheck(UpdateNeighgors)
	//icon_state = "railing[LeftSide[1]][LeftSide[2]][LeftSide[3]]-[RightSide[1]][RightSide[2]][RightSide[3]]"
	overlays.Cut()
	if (!check || !anchored)//|| !anchored
		icon_state = "railing0"
	else
		icon_state = "railing1"
		if (check & 32)
			overlays += image (src.icon, src, "corneroverlay")
			//to_chat(world, "32 check")
		if ((check & 16) || !(check & 32) || (check & 64))
			overlays += image (src.icon, src, "frontoverlay_l")
			//to_chat(world, "16 check")
		if (!(check & 2) || (check & TRUE) || (check & 4))
			overlays += image (src.icon, src, "frontoverlay_r")
			//to_chat(world, "no 4 or 2 check")
			if (check & 4)
				switch (dir)
					if (NORTH)
						overlays += image (src.icon, src, "mcorneroverlay", pixel_x = 32)
					if (SOUTH)
						overlays += image (src.icon, src, "mcorneroverlay", pixel_x = -32)
					if (EAST)
						overlays += image (src.icon, src, "mcorneroverlay", pixel_y = -32)
					if (WEST)
						overlays += image (src.icon, src, "mcorneroverlay", pixel_y = 32)


//obj/structure/railing/proc/NeighborsCheck2()


/obj/structure/railing/CheckExit(atom/movable/O as mob|obj, target as turf, exit_direction = null)
	if (mover_ignores_railing(O))
		return TRUE
	if ((isnull(exit_direction) ? get_dir(O.loc, target) : exit_direction) == dir)
		return FALSE
	return TRUE

/obj/structure/railing/attackby(obj/item/W as obj, mob/user as mob)
	// Dismantle
	if (is_tool(W, TOOL_HAMMER) && !anchored)
		playsound(loc, 'sound/items/Ratchet.ogg', 50, TRUE)
		if (do_after(user, 20, src))
			// Another player may fasten or dismantle the railing during the wait.
			if (QDELETED(src) || anchored)
				return
			user.visible_message("<span class='notice'>\The [user] dismantles \the [src].</span>", "<span class='notice'>You dismantle \the [src].</span>")
			if (flammable == TRUE)
				new /obj/item/stack/material/wood(get_turf(src))
				new /obj/item/stack/material/wood(get_turf(src))
			else
				new /obj/item/stack/rods(get_turf(src))
				new /obj/item/stack/rods(get_turf(src))
			qdel(src)
			return


	// Install
	if (is_tool(W, TOOL_WRENCH))
		var/was_anchored = anchored
		user.visible_message(was_anchored ? "<span class='notice'>\The [user] begins to unfasten \the [src].</span>" : "<span class='notice'>\The [user] begins to fasten \the [src].</span>" )
		playsound(loc, 'sound/items/Screwdriver.ogg', 75, TRUE)
		if (do_after(user, 10, src) && !QDELETED(src))
			if (anchored != was_anchored)
				to_chat(user, SPAN_NOTICE(was_anchored ? "\The [src] is already unfastened." : "\The [src] is already fastened."))
				return
			anchored = !was_anchored
			to_chat(user, (anchored ? "<span class='notice'>You have fastened \the [src] to the floor.</span>" : "<span class='notice'>You have unfastened \the [src] from the floor.</span>"))
			update_icon()
		return

	// Handle harm intent grabbing/tabling.
	if (istype(W, /obj/item/weapon/grab) && within_reach(src, user))
		var/obj/item/weapon/grab/G = W
		if (istype(G.affecting, /mob/living))
			var/mob/living/M = G.affecting
			var/obj/occupied = turf_is_crowded()
			if (occupied)
				to_chat(user, "<span class='danger'>There's \a [occupied] in the way.</span>")
				return
			if (G.state < 2)
				if (user.a_intent == I_HARM)
					if (prob(15))	M.Weaken(5)
					M.apply_damage(8,def_zone = "head")
					take_damage(8)
					visible_message("<span class='danger'>[G.assailant] slams [G.affecting]'s face against \the [src]!</span>")
					playsound(loc, 'sound/effects/grillehit.ogg', 50, TRUE)
				else
					to_chat(user, "<span class='danger'>You need a better grip to do that!</span>")
					return
			else
				if (get_turf(G.affecting) == get_turf(src))
					G.affecting.forceMove(get_step(src, dir))
				else
					G.affecting.forceMove(get_turf(src))
				G.affecting.Weaken(5)
				visible_message("<span class='danger'>[G.assailant] throws [G.affecting] over \the [src]!</span>")
			qdel(W)
			return

	else
		playsound(loc, 'sound/effects/grillehit.ogg', 50, TRUE)
		take_damage(W.force)

	return ..()

/obj/structure/railing/ex_act(severity)
	switch(severity)
		if (1.0)
			qdel(src)
			return
		if (2.0)
			qdel(src)
			return
		if (3.0)
			qdel(src)
			return
		else
	return

/obj/structure/railing/do_climb(var/mob/living/user)
	if (!can_climb(user))
		return
	if (map.check_caribbean_block(user, get_turf(src)))
		return

	user.visible_message(SPAN_WARNING("[user] starts climbing onto \the [src]!"), SPAN_WARNING("You start climbing onto \the [src]!"))
	climbers |= user

	if (!do_after(user,(issmall(user) ? 20 : 34), src))
		climbers -= user
		return

	if (!can_climb(user, post_climb_check=1))
		climbers -= user
		return

	if (!neighbor_turf_passable())
		to_chat(user, SPAN_DANGER("You can't climb there, the way is blocked."))
		climbers -= user
		return

	if (get_turf(user) == get_turf(src))
		usr.forceMove(get_step(src, dir))
	else
		usr.forceMove(get_turf(src))

	user.visible_message(SPAN_WARNING("[user] climbs over \the [src]!</span>"), SPAN_WARNING("You climb over \the [src]!"))
	if (!anchored)	take_damage(maxhealth) // Fatboy
	climbers -= user
