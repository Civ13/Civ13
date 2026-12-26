/* Tables and Racks
 * Contains:
 *		Tables
 *		Glass Tables
 *		Wooden Tables
 *		Reinforced Tables
 *		Racks
 *		Rack Parts
 */

/*
 * Tables
 */

/obj/structure/table
	name = "table"
	desc = "A square piece of metal standing on four metal legs. It can not move."
	icon = 'icons/obj/structures.dmi'
	icon_state = "table"
	var/flipped_icon = "table-flipped"
	density = TRUE
	anchored = TRUE
	layer = 2.8
	climbable = TRUE
	var/frame = /obj/structure/table_frame
	var/framestack = /obj/item/stack/rods
	var/buildstack = /obj/item/stack/material/iron
	var/busy = FALSE
	var/buildstackamount = TRUE
	var/framestackamount = 2
	var/deconstructable = TRUE
	var/flipped = FALSE // WIP? - 4.17.2024 - yes heavy WIP.
	health = 100
	throwpass = TRUE
	not_movable = FALSE
	not_disassemblable = FALSE
	mouse_drop_zone = TRUE
	var/fixedsprite
	var/tilt_legs = 5 // rows of its picture that show its legs, for the Tilted View

/obj/structure/table/New(turf/site, unused_material, frame_storey = null)
	..()
	if (frame_storey)
		storey_fitting_put(frame_storey)
	if(!fixedsprite)
		for (var/obj/structure/table/T in loc) // any storey: the storey is checked below
			if (T != src && T.storey_fitting == storey_fitting)
				qdel(T)
		update_icon()
		if (!ground_placing)
			update_neighbor_table_icons()

/obj/structure/table/Destroy()
	if (!ground_placing && isturf(loc))
		update_neighbor_table_icons()
	..()

/// Updates the icons of all neighbouring tables.
/obj/structure/table/proc/update_neighbor_table_icons()
	for (var/direction in alldirs)
		var/obj/structure/table/neighbor = table_beside(direction)
		if (neighbor)
			neighbor.update_icon()

/// Returns the table on the tile in direction that this one draws as one top with: a joining table of the same look on the same storey, or null.
/obj/structure/table/proc/table_beside(direction)
	var/own = storey_of(src)
	for (var/obj/structure/table/T in get_step(src, direction)) // any storey: the storey is checked below
		if (!T.fixedsprite && T.icon == icon && initial(T.icon_state) == initial(icon_state) && storey_of(T) == own)
			return T
	return null

/obj/structure/table/verb/Flip()
	set category = null
	set src in view(1)

	if (!istype(usr, /mob/living))
		return
	if (istype(src, /obj/structure/table/rack))
		to_chat(usr, SPAN_WARNING("You can't flip this."))
		return
	if (istype(src, /obj/structure/table/modern/billiard))
		to_chat(usr, SPAN_WARNING("You can't flip the table, it's too heavy."))
		return
	else
		for (var/obj/I in storey_contents(get_turf(src), src))
			if (istype(I, /obj/structure/table))
				var/obj/structure/table/table = I
				if (table != src) // Check to make sure we aren't trying to flip a table onto the same table in the same flip dir.
					if (table.dir == usr.dir && table.flipped)
						to_chat(usr, SPAN_WARNING("You can't flip the table towards this direction. \A [table] is already flipped that way."))
						return

		to_chat(usr, SPAN_NOTICE("You start flipping the table..."))
		if (do_after(usr, 12, src))
			for (var/obj/O in storey_contents(get_turf(src), src))
				if (istype(O, /obj/structure/table))
					var/obj/structure/table/table = O
					if(table != src) // Re-check to make sure we aren't trying to flip a table onto the same table in the same flip dir.
						if (table.dir == usr.dir && table.flipped)
							to_chat(usr, SPAN_WARNING("You can't flip the table towards this direction. \A [table] is already flipped that way."))
							return
			flipped = !flipped
			if (flipped)
				visible_message("<span class='warning'>[usr] flips the table!</span>")
				if (istype(usr, /mob/living))
					var/mob/living/L = usr
					dir = L.dir
			else
				layer = 2.8
				visible_message("<span class='warning'>[usr] puts the table back up.</span>")
			update_icon()

/obj/structure/table/do_climb(var/mob/living/user)
	if (!can_climb(user))
		return
	if (map.check_caribbean_block(user, get_turf(src)))
		return

	var/turf/T = get_step(get_turf(src), dir) // Target-Turf

	var/climb_dir = src.dir  // Direction of the table that the user is trying to climb
	var/opposite_dir = reverse_direction(climb_dir)  // Reverse the direction to simulate a table in the opposite direction facing towards us.

	// Check if the user is not directly in front of or behind the barrier
	var/turf/next_turf = get_step(src, climb_dir) 
	if (flipped)  // If the table is flipped
		if (user.loc != next_turf)  // If the user's location is not in front of the barrier
			next_turf = get_turf(src)
			if (user.loc != next_turf)  
				to_chat(user, SPAN_WARNING("You can't vault this barrier. You must be directly next to it."))
				return

	// Check if there's a barrier with opposite direction facing the climbing direction
	for (var/obj/I in storey_contents(T, src))
		if (I.dir == opposite_dir && istype(I, /obj/structure/window/barrier))
			to_chat(user, SPAN_WARNING("You can't vault this table. \A [I.name] is blocking the way."))
			return
		else if(istype(I, /obj/structure/table)) // You should be able to flip tables against sandbags, just not noclip thru the balance of opposite barriers.
			var/obj/structure/table/table = I
			if (table.flipped && table.dir == opposite_dir)
				to_chat(user, SPAN_WARNING("You can't vault over this table. Another table is blocking the way."))
				return

	if (!neighbor_turf_passable())
		to_chat(user, SPAN_DANGER("You can't climb there, the way is blocked."))
		climbers -= user
		return
	// Loose joints: the top comes off under you (furniture_joints.dm).
	if (furniture_joint_climb_refusal(src, user))
		climbers -= user
		return

	// Descriptive text for the visible_msgs.
	var/climb_desc = null
	if (flipped) // If the table is flipped, we climb over it.
		climb_desc = "over"
		user.face_atom(T) // Face target-turf (movingto)
	else // Else, we climb "onto" it.
		climb_desc = "onto"
		user.face_atom(src) //Face directly onto the table if not flipped on side.

	// Display a message and mark the user as climbing
	user.visible_message(SPAN_WARNING("[user] starts climbing [climb_desc] \the [src]!</span>"), SPAN_WARNING("You start climbing [climb_desc] \the [src]!"))
	climbers |= user

	if (!do_after(user,(issmall(user) ? 20 : 34)))
		climbers -= user
		return

	if (!can_climb(user, post_climb_check=1))
		climbers -= user
		return

	// A flipped table is crossed in two steps; an upright table is climbed onto.
	var/turf/climb_destination = get_turf(src)
	if (flipped && get_turf(user) == climb_destination)
		climb_destination = get_step(src, dir)
	var/turf/climb_origin = get_turf(user)
	user.forceMove(climb_destination)

	if (climb_destination && climb_origin != climb_destination && get_turf(user) == climb_destination)
		user.visible_message(SPAN_WARNING("[user] climbs [climb_desc] \the [src]!"), SPAN_WARNING("You climb [climb_desc] \the [src]!"))
		if (istype(src, /obj/structure/table/glass))
			var/obj/structure/table/glass/G = src
			G.shatter()
	climbers -= user
	if (get_turf(user) == climb_destination && climb_origin != climb_destination)
		furniture_climbed(src) // furniture_joints.dm: climbing works a table's joints

/obj/structure/table/verb/rotate_left()
	set name = "Rotate Left"
	set category = null
	set src in oview(1)

	if (!istype(usr, /mob/living))
		return

	set_dir(turn(dir, -90))
	update_icon()
	return

/obj/structure/table/verb/rotate_right()
	set name = "Rotate Right"
	set category = null
	set src in oview(1)

	if (!istype(usr, /mob/living))
		return

	set_dir(turn(dir, 90))
	update_icon()
	return

/obj/structure/table/update_icon()
	if (flipped)
		icon_state = flipped_icon
		if (dir == SOUTH)
			layer = 5
		else
			layer = 2.8
	else if(!fixedsprite)
		spawn(2) // Wait for a removed neighbor to leave its turf.
			if (QDELETED(src) || flipped || fixedsprite)
				return // A newer state owns the sprite and direction.
			var/dir_sum = FALSE
			for (var/direction in list(1,2,4,8,5,6,9,10))
				var/skip_sum = FALSE
				for (var/obj/structure/window/W in storey_contents(loc, src))
					if (W.dir == direction) //So smooth tables don't go smooth through windows
						skip_sum = TRUE
						continue
				var/inv_direction //inverse direction
				switch(direction)
					if (1)
						inv_direction = 2
					if (2)
						inv_direction = 1
					if (4)
						inv_direction = 8
					if (8)
						inv_direction = 4
					if (5)
						inv_direction = 10
					if (6)
						inv_direction = 9
					if (9)
						inv_direction = 6
					if (10)
						inv_direction = 5
				for (var/obj/structure/window/W in storey_contents(get_step(src,direction), src))
					if (W.dir == inv_direction) //So smooth tables don't go smooth through windows when the window is on the other table's tile
						skip_sum = TRUE
						continue
				if (!skip_sum) //means there is a window between the two tiles in this direction
					if (table_beside(direction))
						if (direction <5)
							dir_sum += direction
						else
							if (direction == 5)	//This permits the use of all table directions. (Set up so clockwise around the central table is a higher value, from north)
								dir_sum += 16
							if (direction == 6)
								dir_sum += 32
							if (direction == 8)	//Aherp and Aderp.  Jezes I am stupid.  -- SkyMarshal
								dir_sum += 8
							if (direction == 10)
								dir_sum += 64
							if (direction == 9)
								dir_sum += 128

			var/table_type = 0 //stand_alone table
			if ((dir_sum%16) in cardinal)
				table_type = 1 //endtable
				dir_sum %= 16
			if ((dir_sum%16) in list(3,12))
				table_type = 2 //1 tile thick, streight table
				if (dir_sum%16 == 3) //3 doesn't exist as a dir
					dir_sum = 2
				if (dir_sum%16 == 12) //12 doesn't exist as a dir.
					dir_sum = 4
			if ((dir_sum%16) in list(5,6,9,10))
				if (table_beside(dir_sum%16))
					table_type = 3 //full table (not the TRUE tile thick one, but one of the 'tabledir' tables)
				else
					table_type = 2 //1 tile thick, corner table (treated the same as streight tables in code later on)
				dir_sum %= 16
			if ((dir_sum%16) in list(13,14,7,11)) //Three-way intersection
				table_type = 5 //full table as three-way intersections are not sprited, would require 64 sprites to handle all combinations.  TOO BAD -- SkyMarshal
				switch(dir_sum%16)	//Begin computation of the special type tables.  --SkyMarshal
					if (7)
						if (dir_sum == 23)
							table_type = 6
							dir_sum = 8
						else if (dir_sum == 39)
							dir_sum = 4
							table_type = 6
						else if (dir_sum == 55 || dir_sum == 119 || dir_sum == 247 || dir_sum == 183)
							dir_sum = 4
							table_type = 3
						else
							dir_sum = 4
					if (11)
						if (dir_sum == 75)
							dir_sum = 5
							table_type = 6
						else if (dir_sum == 139)
							dir_sum = 9
							table_type = 6
						else if (dir_sum == 203 || dir_sum == 219 || dir_sum == 251 || dir_sum == 235)
							dir_sum = 8
							table_type = 3
						else
							dir_sum = 8
					if (13)
						if (dir_sum == 29)
							dir_sum = 10
							table_type = 6
						else if (dir_sum == 141)
							dir_sum = 6
							table_type = 6
						else if (dir_sum == 189 || dir_sum == 221 || dir_sum == 253 || dir_sum == 157)
							dir_sum = TRUE
							table_type = 3
						else
							dir_sum = TRUE
					if (14)
						if (dir_sum == 46)
							dir_sum = TRUE
							table_type = 6
						else if (dir_sum == 78)
							dir_sum = 2
							table_type = 6
						else if (dir_sum == 110 || dir_sum == 254 || dir_sum == 238 || dir_sum == 126)
							dir_sum = 2
							table_type = 3
						else
							dir_sum = 2 //These translate the dir_sum to the correct dirs from the 'tabledir' icon_state.
			if (dir_sum%16 == 15)
				table_type = 4 //4-way intersection, the 'middle' table sprites will be used.
			switch(table_type)
				if (0)
					icon_state = "[initial(icon_state)]"
				if (1)
					icon_state = "[initial(icon_state)]_1tileendtable"
				if (2)
					icon_state = "[initial(icon_state)]_1tilethick"
				if (3)
					icon_state = "[initial(icon_state)]_dir"
				if (4)
					icon_state = "[initial(icon_state)]_middle"
				if (5)
					icon_state = "[initial(icon_state)]_dir2"
				if (6)
					icon_state = "[initial(icon_state)]_dir3"
			if (dir_sum in list(1,2,4,8,5,6,9,10))
				dir = dir_sum
			else
				dir = 2
	else
		icon_state = "[initial(icon_state)]"
/obj/structure/table/ex_act(severity, target)
	..()
	if (severity == 3)
		if (prob(25))
			table_destroy(1)

/obj/structure/table/bullet_act(var/obj/item/projectile/P)
	return
/obj/structure/table/CanPass(atom/movable/mover, turf/target)
	if (istype(mover, /obj/structure/drone))
		var/obj/structure/drone/D = mover
		if (D.flying)
			return TRUE
	if (istype(mover,/obj/item/projectile))
		return (check_cover(mover,target))
	if (flipped == TRUE)
		if (get_dir(loc, target) == dir)
			return !density
		else
			return TRUE
	if (istype(mover) && mover.checkpass(PASSTABLE))
		return TRUE
	if (storey_locate(/obj/structure/table, get_turf(mover), mover))
		return TRUE
	return FALSE

//checks if projectile 'P' from turf 'from' can hit whatever is behind the table. Returns TRUE if it can, FALSE if bullet stops.
/// Returns whether the table covers a shot projectile P coming from turf from.
/obj/structure/table/proc/check_cover(obj/item/projectile/P, turf/from)
	var/turf/cover
	if (flipped)
		cover = get_turf(src)
	else
		cover = get_step(loc, get_dir(from, loc))
	if (!cover)
		return TRUE
	if (get_dist(P.starting, loc) <= 1) //Tables won't help you if people are THIS close
		return TRUE
	var/chance = 20
	if (ismob(P.original))
		var/mob/M = P.original
		if (M.lying)
			chance += 10				//Lying down lets you catch less bullets
	if (flipped==1)
		if (get_dir(loc, from) == OPPOSITE_DIR(dir))	//Flipped tables catch mroe bullets
			chance += 20
		else
			return TRUE	//But only from one side

	if (prob(chance))
		health -= P.damage/2
		if (health > 0)
			visible_message("<span class='warning'>[P] hits \the [src]!</span>")
			return FALSE
		else
			visible_message("<span class='warning'>[src] breaks down!</span>")
			break_to_parts()
			return TRUE
	return TRUE

/obj/structure/table/CheckExit(atom/movable/O as mob|obj, target as turf, exit_direction = null)
	if (istype(O, /obj/structure/drone))
		var/obj/structure/drone/D = O
		if (D.flying)
			return TRUE
	if (istype(O) && O.checkpass(PASSTABLE))
		return TRUE
	if (flipped)
		if ((isnull(exit_direction) ? get_dir(loc, target) : exit_direction) == dir)
			return !density
		else
			return TRUE
	return TRUE

/obj/structure/table/MouseDrop_T(atom/movable/O, mob/user)
	..()
	if ((!( istype(O, /obj/item/weapon) ) || user.get_active_hand() != O))
		return
	if (!user.drop_item())
		return
	if (O.loc != loc)
		step(O, get_dir(O, src))
	return

/// Breaks the table into its parts and shards, returning everything if full_return is set.
/obj/structure/table/proc/break_to_parts(full_return = FALSE)
	var/list/shards = list()
	var/obj/item/weapon/material/shard/S = null
	if (buildstack)
		if (map && map.ID == MAP_WIZARD_BOY && (buildstack == /obj/item/stack/material/wood || buildstack == /obj/item/stack/material/woodplank))
			new /obj/item/wand_part/mdf_board(loc)
		else
			new buildstack (loc)
/*	if (carpeted && (full_return || prob(50))) // Higher chance to get the carpet back intact, since there's no non-intact option
		new /obj/item/stack/tile/carpet(loc)*/
	else if (full_return || prob(20))
		new /obj/item/stack/material/steel(loc)
	else
		var/material/M = get_material_by_name(DEFAULT_WALL_MATERIAL)
		S = M.place_shard(loc)
		if (S) shards += S
	qdel(src)
	return shards

/// Pushes the grabbed mob in I onto the table for user. Returns FALSE when it cannot be done.
/obj/structure/table/proc/tablepush(obj/item/I, mob/user)
	if (within_reach(src, user))
		var/obj/item/weapon/grab/G = I
		if (G.affecting.buckled)
			to_chat(user, "<span class='warning'>[G.affecting] is buckled to [G.affecting.buckled]!</span>")
			return FALSE
		if (G.state < GRAB_AGGRESSIVE)
			to_chat(user, "<span class='warning'>You need a better grip to do that!</span>")
			return FALSE
		if (!G.confirm())
			return FALSE
		if (!G.affecting.persistence_set_loc(loc)) return FALSE
		G.affecting.Weaken(2)
		G.affecting.visible_message("<span class='danger'>[G.assailant] pushes [G.affecting] onto [src].</span>", \
									"<span class='userdanger'>[G.assailant] pushes [G.affecting] onto [src].</span>")
		add_logs(G.assailant, G.affecting, "pushed")
		furniture_shoved(src) // furniture_joints.dm
		qdel(I)
		return TRUE
	qdel(I)

/obj/structure/table/attackby(obj/item/I as obj, mob/user as mob, params)
	if (istype(I, /obj/item/weapon/grab))
		tablepush(I, user)
		return
	
	if (istype(I, /obj/item/weapon/hammer) || istype(I, /obj/item/weapon/wrench))
		if (user.a_intent == I_HARM)
			..()
			return TRUE // Resolves the attack so we don't get invisible wrenches/hammers.
		else
			user.drop_item(loc)
			playsound(loc, I.dropsound, 100, TRUE)
			return
	
	user.drop_item(loc)
	playsound(loc, I.dropsound, 100, TRUE)
	
	// Center the icon where the user clicked if we can.
	var/list/click_params = params2list(params)
	if (!click_params || !click_params["icon-x"] || !click_params["icon-y"])
		return 
	// Clamp it so that the icon never moves more than 16 pixels in either direction (thus leaving the table turf)
	I.pixel_x = Clamp(text2num(click_params["icon-x"]) - 16, -(world.icon_size/2), world.icon_size/2)
	I.pixel_y = Clamp(text2num(click_params["icon-y"]) - 16, -(world.icon_size/2), world.icon_size/2)

/*
 * TABLE DESTRUCTION/DECONSTRUCTION
 */

#define TBL_DESTROY TRUE
#define TBL_DISASSEMBLE 2
#define TBL_DECONSTRUCT 3

/// Destroys or dismantles the table depending on destroy_type, on behalf of user.
/obj/structure/table/proc/table_destroy(destroy_type, mob/user)
	if (!deconstructable)
		return

	if (destroy_type == TBL_DESTROY)
		recover_table_parts()
		qdel(src)
		return

	if (destroy_type == TBL_DISASSEMBLE)
		to_chat(user, "<span class='notice'>You start disassembling [src]...</span>")
		playsound(loc, 'sound/items/Screwdriver.ogg', 50, TRUE)
		if (do_after(user, 20, target = src))
			recover_table_parts(return_frame = TRUE)
			qdel(src)
			return

	if (destroy_type == TBL_DECONSTRUCT)
		to_chat(user, "<span class='notice'>You start deconstructing [src]...</span>")
		playsound(loc, 'sound/items/Ratchet.ogg', 50, TRUE)
		if (do_after(user, 40, target = src))
			recover_table_parts()
			playsound(loc, 'sound/items/Deconstruct.ogg', 50, TRUE)
			qdel(src)
			return

/// Drops the table's frame or its component stacks, depending on return_frame.
/obj/structure/table/proc/recover_table_parts(return_frame = FALSE)
	if (return_frame)
		drop_table_component(frame)
	else
		for (var/i = TRUE, i <= framestackamount, i++)
			drop_table_component(framestack)
	for (var/i = TRUE, i <= buildstackamount, i++)
		drop_table_component(buildstack)

/*
 * Glass tables
 */
/obj/structure/table/glass
	name = "glass table"
	desc = "What did I say about leaning on the glass tables? Now you need surgery."
	icon_state = "glass_table"
	flipped_icon = "glass_table-flipped"
	buildstack = /obj/item/stack/material/glass

/obj/structure/table/glass/tablepush(obj/item/I, mob/user)
	if (..())
		visible_message("<span class='warning'>[src] breaks!</span>")
		playsound(loc, "shatter", 50, TRUE)
		new frame(loc)
		new /obj/item/weapon/material/shard(loc)
		qdel(src)

/// Shatters the glass table, dropping its frame and a shard and knocking down anyone on it.
/obj/structure/table/glass/proc/shatter()
	visible_message("<span class='warning'>[src] shatters!</span>")
	playsound(loc, "shatter", 50, TRUE)
	new frame(loc)
	new /obj/item/weapon/material/shard(loc)
	for (var/mob/living/L in climbers|(loc.contents))
		L.Weaken(5)
	qdel(src)

/obj/structure/table/marble
	name = "marble table"
	desc = "A very hard table."
	icon_state = "table"
	frame = /obj/structure/table_frame
	framestack = /obj/item/stack/material/marble
	buildstack = /obj/item/stack/material/marble
	flipped_icon = "table-flipped"
/*
 * Wooden tables
 */

/obj/structure/table/wood
	name = "wooden table"
	desc = "Do not apply fire to this. Rumour says it burns easily."
	icon_state = "wood_table"
	frame = /obj/structure/table_frame/wood
	framestack = /obj/item/stack/material/wood
	buildstack = /obj/item/stack/material/wood
	flammable = TRUE
	flipped_icon = "wood_table-flipped"

/obj/structure/table/wood/flipped
	icon_state = "wood_table-flipped"
	flipped = TRUE
	New()
		..()
		update_icon()

/obj/structure/table/wood/poker //No specialties, Just a mapping object.
	name = "gambling table"
	desc = "A seedy table for seedy dealings in seedy places."
	icon_state = "pokertable"
	flipped_icon = "pokertable-flipped"
	framestack = /obj/item/stack/material/woodplank // built from 7 planks
	buildstack = /obj/item/stack/material/woodplank

/obj/structure/table/wood/poker/flipped
	icon_state = "pokertable-flipped"
	flipped = TRUE
	New()
		..()
		update_icon()

/obj/structure/table/modern
	name = "iron table"
	desc = "A very hard table."
	icon_state = "table"
	flipped_icon = "table-flipped"
	frame = /obj/structure/table_frame
	framestack = /obj/item/stack/material/iron
	buildstack = /obj/item/stack/material/iron

/obj/structure/table/modern/flipped
	icon_state = "table-flipped"
	flipped = TRUE
	New()
		..()
		update_icon()

/obj/structure/table/modern/table
	name = "wooden table"
	desc = "Do not apply fire to this. Rumour says it burns easily."
	icon_state = "woodtable"
	flipped_icon = "woodtable-flipped"
	frame = /obj/structure/table_frame/wood
	framestack = /obj/item/stack/material/woodplank
	buildstack = /obj/item/stack/material/woodplank
	flammable = TRUE

/obj/structure/table/modern/table/flipped
	icon_state = "woodtable-flipped"
	flipped = TRUE
	New()
		..()
		update_icon()

/obj/structure/table/modern/retable
	name = "reinforced table"
	desc = "A very hard table."
	icon_state = "reinftable"
	flipped_icon = "table-flipped"
	health = 350
	not_movable = TRUE
	frame = /obj/structure/table_frame
	framestack = /obj/item/stack/material/steel
	buildstack = /obj/item/stack/material/steel
/obj/structure/table/modern/retable/flipped
	icon_state = "table-flipped"
	flipped = TRUE
	New()
		..()
		update_icon()

/obj/structure/table/modern/billiard
	name = "billiard table"
	desc = "A bounded table on which cue sports are played."
	icon = 'icons/obj/billiard_table.dmi'
	icon_state = "billiard0"
	tilt_legs = 10
	frame = /obj/structure/table_frame/wood
	framestack = /obj/item/stack/material/woodplank
	buildstack = /obj/item/stack/material/cloth
	flammable = TRUE
	flipped = FALSE
	fixedsprite = TRUE

/obj/structure/table/modern/billiard/New()
	..()
	join_again()

/obj/structure/table/modern/billiard/after_load()
	..()
	join_again() // a save from before the pieces joined by themselves holds an older picture

/obj/structure/table/modern/billiard/Destroy()
	var/list/left = joined()
	. = ..()
	for (var/obj/structure/table/modern/billiard/next in left)
		next.update_icon()

// Unfastened with a wrench, a piece can be pulled away or put up to another.
/obj/structure/table/modern/billiard/Move()
	var/list/left = joined()
	. = ..()
	join_again(left)

/obj/structure/table/modern/billiard/forceMove(atom/destination, special_event, list/throw_hop_token = null)
	var/list/left = joined()
	. = ..()
	join_again(left)

/// Shows the rails and pockets on the sides where the table ends, whichever way the piece was turned.
/obj/structure/table/modern/billiard/update_icon()
	dir = SOUTH
	var/sides = 0
	for (var/way in cardinal)
		if (beside(way))
			sides |= way
	icon_state = "billiard[sides]"

/// Refreshes this piece, those beside it, and the ones in left, which it stood beside before.
/obj/structure/table/modern/billiard/proc/join_again(list/left = list())
	update_icon()
	for (var/obj/structure/table/modern/billiard/next in left | joined())
		next.update_icon()

/// Returns the pieces of the same table beside this one.
/obj/structure/table/modern/billiard/proc/joined()
	. = list()
	for (var/way in cardinal)
		var/obj/structure/table/modern/billiard/next = beside(way)
		if (next)
			. += next

/// Returns the piece of the same table on the next tile that way, or null.
/obj/structure/table/modern/billiard/proc/beside(way)
	var/obj/structure/table/modern/billiard/next = storey_locate_at(/obj/structure/table/modern/billiard, get_step(src, way), storey_of(src))
	return QDELETED(next) ? null : next
