//This file was auto-corrected by findeclaration.exe on 25.5.2012 20:42:31

/*
 * A large number of misc global procs.
 */

//Checks if all high bits in req_mask are set in bitfield
#define BIT_TEST_ALL(bitfield, req_mask) ((~(bitfield) & (req_mask)) == FALSE)
#define PASS pass()

GLOBAL_DATUM_INIT(has_discord_embeddable_links, /regex, regex("(https?://\[^\\s|<\]{2,})"))

///datum may be null, but it does need to be a typed var
#define NAMEOF(datum, X) (#X || ##datum.##X)

/// get rid of vars causing warnings or just do nothing
/proc/pass(arg1, arg2, arg3, arg4, arg5)
	return TRUE

///Inverts the colour of an HTML string
/proc/invertHTML(HTMLstring)

	if (!( istext(HTMLstring) ))
		CRASH("Given non-text argument!")
	if (length(HTMLstring) != 7)
		CRASH("Given non-HTML argument!")
	var/textr = copytext(HTMLstring, 2, 4)
	var/textg = copytext(HTMLstring, 4, 6)
	var/textb = copytext(HTMLstring, 6, 8)
	var/r = hex2num(textr)
	var/g = hex2num(textg)
	var/b = hex2num(textb)
	textr = num2hex(255 - r)
	textg = num2hex(255 - g)
	textb = num2hex(255 - b)
	if (length(textr) < 2)
		textr = text("0[]", textr)
	if (length(textg) < 2)
		textr = text("0[]", textg)
	if (length(textb) < 2)
		textr = text("0[]", textb)
	return text("#[][][]", textr, textg, textb)

///Returns the middle-most value
/proc/dd_range(var/low, var/high, var/num)
	return max(low,min(high,num))

///Returns whether or not A is the middle most value
/proc/InRange(var/A, var/lower, var/upper)
	if (A < lower) return FALSE
	if (A > upper) return FALSE
	return TRUE

///gives us the stack trace from CRASH() without ending the current proc.
/proc/stack_trace(msg)
	CRASH(msg)

// \ref behaviour got changed in 512 so this is necessary to replicate old behaviour.
// If it ever becomes necessary to get a more performant REF(), this lies here in wait
// #define REF(thing) (thing && istype(thing, /datum) && (thing:datum_flags & DF_USE_TAG) && thing:tag ? "[thing:tag]" : "\ref[thing]")
/// Returns a reference text for input, using its tag when the datum is flagged to use one.
/proc/REF(input)
	if(istype(input, /datum))
		var/datum/thing = input
		if(thing.datum_flags & DF_USE_TAG)
			if(!thing.tag)
				stack_trace("A ref was requested of an object with DF_USE_TAG set but no tag: [thing]")
				thing.datum_flags &= ~DF_USE_TAG
			else
				return "\[[url_encode(thing.tag)]\]"
	return "\ref[input]"


/// Returns TRUE when movement from turf A to adjacent turf B is blocked by a wall, window or door.
/proc/LinkBlocked(turf/A, turf/B)
	if (A == null || B == null) return TRUE
	var/adir = get_dir(A,B)
	var/rdir = get_dir(B,A)
	if ((adir & (NORTH|SOUTH)) && (adir & (EAST|WEST)))	//	diagonal
		var/iStep = get_step(A,adir&(NORTH|SOUTH))
		if (!LinkBlocked(A,iStep) && !LinkBlocked(iStep,B)) return FALSE

		var/pStep = get_step(A,adir&(EAST|WEST))
		if (!LinkBlocked(A,pStep) && !LinkBlocked(pStep,B)) return FALSE
		return TRUE

	if (DirBlocked(A,adir)) return TRUE
	if (DirBlocked(B,rdir)) return TRUE
	return FALSE


/// Returns TRUE when a window or door on loc blocks movement in direction dir.
/proc/DirBlocked(turf/loc,var/dir)
	for (var/obj/structure/window/D in loc)
		if (!D.density)			continue
		if (D.dir == SOUTHWEST)	return TRUE
		if (D.dir == dir)		return TRUE

	for (var/obj/structure/simple_door/S in loc)
		if (!S.density)			continue
	/*	if (istype(D, /obj/machinery/door/window))
			if ((dir & SOUTH) && (D.dir & (EAST|WEST)))		return TRUE
			if ((dir & EAST ) && (D.dir & (NORTH|SOUTH)))	return TRUE
		else */
		return TRUE	// it's a real, air blocking door
	return FALSE

///Ultra-Fast Bresenham Line-Drawing Algorithm
/proc/getline(atom/M,atom/N, var/exclude_m_turf = FALSE)
	var/px=M.x		//starting x
	var/py=M.y
	var/line[] = list()

	if (!exclude_m_turf)
		line += locate(px,py,M.z)

	var/dx=N.x-px	//x distance
	var/dy=N.y-py
	var/dxabs=abs(dx)//Absolute value of x distance
	var/dyabs=abs(dy)
	var/sdx=((dx) ? ((dx) < 0 ? -1 : 1) : 0)	//Sign of x distance (+ or -)
	var/sdy=((dy) ? ((dy) < 0 ? -1 : 1) : 0)
	var/x=dxabs>>1	//Counters for steps taken, setting to distance/2
	var/y=dyabs>>1	//Bit-shifting makes me l33t.  It also makes getline() unnecessarily fast.
	var/j			//Generic integer for counting
	if (dxabs>=dyabs)	//x distance is greater than y
		for (j=0;j<dxabs;j++)//It'll take dxabs steps to get there
			y+=dyabs
			if (y>=dxabs)	//Every dyabs steps, step once in y direction
				y-=dxabs
				py+=sdy
			px+=sdx		//Step on in x direction
			line+=locate(px,py,M.z)//Add the turf to the list
	else
		for (j=0;j<dyabs;j++)
			x+=dxabs
			if (x>=dyabs)
				x-=dyabs
				px+=sdx
			py+=sdy
			line+=locate(px,py,M.z)
	return line

///Bresenham's algorithm. This one deals efficiently with all 8 octants.
/proc/getline2(atom/from_atom, atom/to_atom, include_from_atom = TRUE)
	if(!from_atom || !to_atom) return 0
	var/list/turf/turfs = list()

	var/cur_x = from_atom.x
	var/cur_y = from_atom.y

	var/w = to_atom.x - from_atom.x
	var/h = to_atom.y - from_atom.y
	var/dx1 = 0
	var/dx2 = 0
	var/dy1 = 0
	var/dy2 = 0
	if(w < 0)
		dx1 = -1
		dx2 = -1
	else if(w > 0)
		dx1 = 1
		dx2 = 1
	if(h < 0) dy1 = -1
	else if(h > 0) dy1 = 1
	var/longest = abs(w)
	var/shortest = abs(h)
	if(!(longest > shortest))
		var/previous_longest = longest
		longest = shortest
		shortest = previous_longest
		if(h < 0) dy2 = -1
		else if (h > 0) dy2 = 1
		dx2 = 0

	var/numerator = longest >> 1
	var/i
	for(i = 0; i <= longest; i++)
		if(i > 0 || include_from_atom)
			turfs += locate(cur_x,cur_y,from_atom.z)
		numerator += shortest
		if(!(numerator < longest))
			numerator -= longest
			cur_x += dx1
			cur_y += dy1
		else
			cur_x += dx2
			cur_y += dy2


	return turfs

#define LOCATE_COORDS(X, Y, Z) locate(between(1, X, world.maxx), between(1, Y, world.maxy), Z)
/// Returns the turfs forming a thin circle of the given radius around center.
/proc/getcircle(turf/center, var/radius) //Uses a fast Bresenham rasterization algorithm to return the turfs in a thin circle.
	if (!radius) return list(center)

	var/x = FALSE
	var/y = radius
	var/p = 3 - 2 * radius

	. = list()
	while (y >= x) // only formulate TRUE/8 of circle

		. += LOCATE_COORDS(center.x - x, center.y - y, center.z) //upper left left
		. += LOCATE_COORDS(center.x - y, center.y - x, center.z) //upper upper left
		. += LOCATE_COORDS(center.x + y, center.y - x, center.z) //upper upper right
		. += LOCATE_COORDS(center.x + x, center.y - y, center.z) //upper right right
		. += LOCATE_COORDS(center.x - x, center.y + y, center.z) //lower left left
		. += LOCATE_COORDS(center.x - y, center.y + x, center.z) //lower lower left
		. += LOCATE_COORDS(center.x + y, center.y + x, center.z) //lower lower right
		. += LOCATE_COORDS(center.x + x, center.y + y, center.z) //lower right right

		if (p < 0)
			p += 4*x++ + 6;
		else
			p += 4*(x++ - y--) + 10;

#undef LOCATE_COORDS

///Returns whether or not a player is a guest using their ckey as an input
/proc/IsGuestKey(key)
	if (findtext(key, "Guest-", TRUE, 7) != TRUE) //was findtextEx
		return FALSE

	var/i = 7, ch, len = length(key)

	if (copytext(key, 7, 8) == "W") //webclient
		i++

	for (, i <= len, ++i)
		ch = text2ascii(key, i)
		if (ch < 48 || ch > 57)
			return FALSE
	return TRUE
///This will update a mob's name, real_name, mind.name, data_core records, pda and id
///Calling this proc without an oldname will only update the mob and skip updating the pda, id and records ~Carn
/mob/proc/fully_replace_character_name(var/oldname,var/newname)
	if (!newname)	return FALSE
	real_name = newname
	name = newname
	if (mind)
		mind.name = newname
	if (dna)
		dna.real_name = real_name
/*
	if (oldname)
		//update the datacore records! This is goig to be a bit costly.
		for (var/list/L in list(data_core.general,data_core.medical,data_core.security,data_core.locked))
			for (var/datum/data/record/R in L)
				if (R.fields["name"] == oldname)
					R.fields["name"] = newname
					break*/
	return TRUE



//Generalised helper proc for letting mobs rename themselves. Used to be clname() and ainame()
//Last modified by Carn
/// Asks this mob whether they want to change their name for role and applies the chosen name.
/mob/proc/rename_self(var/role, var/allow_numbers=0)
	spawn(0)
		var/oldname = real_name

		var/time_passed = world.time
		var/newname

		for (var/i=1,i<=3,i++)	//we get 3 attempts to pick a suitable name.
			newname = WWinput(src, "You are \a [role]. Would you like to change your name to something else?", "Name change", oldname, "text")
			if ((world.time-time_passed)>3000)
				return	//took too long
			newname = sanitizeName(newname, ,allow_numbers)	//returns null if the name doesn't meet some basic requirements. Tidies up a few other things like bad-characters.

			for (var/mob/living/M in player_list)
				if (M == src)
					continue
				if (!newname || M.real_name == newname)
					newname = null
					break
			if (newname)
				break	//That's a suitable name!
			to_chat(src, "Sorry, that [role]-name wasn't appropriate, please try another. It's possibly too long/short, has bad characters or is already taken.")

		if (!newname)	//we'll stick with the oldname then
			return


		fully_replace_character_name(oldname,newname)



/// returns the turf located at the map edge in the specified direction relative to A
/// used for mass driver
/proc/get_edge_target_turf(var/atom/A, var/direction)

	var/turf/target = locate(A.x, A.y, A.z)
	if (!A || !target)
		return FALSE
		//since NORTHEAST == NORTH & EAST, etc, doing it this way allows for diagonal mass drivers in the future
		//and isn't really any more complicated

		// Note diagonal directions won't usually be accurate
	if (direction & NORTH)
		target = locate(target.x, world.maxy, target.z)
	if (direction & SOUTH)
		target = locate(target.x, TRUE, target.z)
	if (direction & EAST)
		target = locate(world.maxx, target.y, target.z)
	if (direction & WEST)
		target = locate(1, target.y, target.z)

	return target

///Makes sure MIDDLE is between LOW and HIGH. If not, it adjusts it. Returns the adjusted value. Lower bound takes priority.
/proc/between(var/low, var/middle, var/high)
	return max(min(middle, high), low)

///Will return the contents of an atom recursively to a depth of 'searchDepth'
/atom/proc/GetAllContents(searchDepth = 5)
	var/list/toReturn = list()

	for (var/atom/part in contents)
		toReturn += part
		if (part.contents.len && searchDepth)
			toReturn += part.GetAllContents(searchDepth - 1)

	return toReturn

/// Returns TRUE when turf T cannot be walked onto on storey (0: the ground), being dense, deep water, broken floor or holding a dense object. Off the ground it needs a free floor, or stairs down, there.
/proc/is_blocked_turf(var/turf/T, storey = 0)
	if (storey)
		return !loft_walkable(T, null, storey) && !storey_stairs_to(T, storey)
	var/cant_pass = FALSE
	if (!T || T.density) cant_pass = TRUE
	else if (istype(T, /turf/floor/beach/water/deep) && !T.iscovered())
		cant_pass = TRUE
	else if (istype(T, /turf/floor/broken_floor) && !T.iscovered())
		cant_pass = TRUE
	else
		for (var/atom/A in storey_contents_at(T, 0))
			if (A.density)
				if (istype(A, /obj/structure/simple_door))
					var/obj/structure/simple_door/D = A
					if (D.locked)
						cant_pass = TRUE
						break
					continue
				if (istype(A, /obj/covers))
					var/obj/covers/W = A
					if (W.passable == FALSE)
						cant_pass = TRUE
						break
					continue
				cant_pass = TRUE
				break
	return cant_pass

/// Returns the step from ref toward trg, trying neighbouring directions when the direct step is blocked.
/proc/get_step_towards2(var/atom/ref , var/atom/trg)
	var/storey = storey_of(ref)
	var/base_dir = get_dir(ref, get_step_towards(ref,trg))
	var/turf/temp = get_step_towards(ref,trg)

	if (is_blocked_turf(temp, storey))
		var/dir_alt1 = turn(base_dir, 90)
		var/dir_alt2 = turn(base_dir, -90)
		var/turf/turf_last1 = temp
		var/turf/turf_last2 = temp
		var/free_tile = null
		var/breakpoint = FALSE

		while (!free_tile && breakpoint < 10)
			if (!is_blocked_turf(turf_last1, storey))
				free_tile = turf_last1
				break
			if (!is_blocked_turf(turf_last2, storey))
				free_tile = turf_last2
				break
			turf_last1 = get_step(turf_last1,dir_alt1)
			turf_last2 = get_step(turf_last2,dir_alt2)
			breakpoint++

		if (!free_tile) return get_step(ref, base_dir)
		else return get_step_towards(ref,free_tile)

	else return get_step(ref, base_dir)

///Returns: all the areas in the world
/proc/return_areas()
#ifdef CIV13_ZONE_PERSISTENCE
	require_persistence_area_registry()
#endif
	var/list/area/areas = list()
	for (var/area/A in area_list)
		areas += A
	return areas

///Returns: all the areas in the world, sorted.
/proc/return_sorted_areas()
	return sortAtom(return_areas())

///Takes: Area type as text string or as typepath OR an instance of the area.
///Returns: A list of all atoms	(objs, turfs, mobs) in areas of that type of that type in the world.
/proc/get_area_all_atoms(var/areatype)
#ifdef CIV13_ZONE_PERSISTENCE
	require_persistence_area_registry()
#endif
	if (!areatype) return null
	if (istext(areatype)) areatype = text2path(areatype)
	if (isarea(areatype))
		var/area/areatemp = areatype
		areatype = areatemp.type

	var/list/atoms = new/list()
	for (var/area/N in area_list)
		if (istype(N, areatype))
			for (var/atom/A in N)
				atoms += A
	return atoms

/datum/coords //Simple datum for storing coordinates.
	var/x_pos = null
	var/y_pos = null
	var/z_pos = null


///chances are TRUE:value. anyprob(1) will always return true
proc/anyprob(value)
	return (rand(1,value)==value)

proc/get_mob_with_client_list()
	var/list/mobs = list()
	for (var/mob/M in mob_list)
		if (M.client)
			mobs += M
	return mobs


/// Returns the readable name of a body zone, such as left arm.
/proc/parse_zone(zone)
	if (zone == "r_hand") return "right hand"
	else if (zone == "l_hand") return "left hand"
	else if (zone == "l_arm") return "left arm"
	else if (zone == "r_arm") return "right arm"
	else if (zone == "l_leg") return "left leg"
	else if (zone == "r_leg") return "right leg"
	else if (zone == "l_foot") return "left foot"
	else if (zone == "r_foot") return "right foot"
	else if (zone == "l_hand") return "left hand"
	else if (zone == "r_hand") return "right hand"
	else if (zone == "l_foot") return "left foot"
	else if (zone == "r_foot") return "right foot"
	else return zone

//gets the turf the atom is located in (or itself, if it is a turf).
//returns null if the atom is not in a turf.
/*/proc/get_turf(atom/A)
	if (!istype(A)) return
	for (A, A && !isturf(A), A=A.loc);
	return A*/

//Quick type checks for some tools

/// Returns TRUE when O is a wirecutter tool.
/proc/iswirecutter(O)
	if (is_tool(O, TOOL_WIRECUTTER))
		return TRUE
	return FALSE

/// Returns TRUE when O is a screwdriver or hammer tool.
/proc/isscrewdriver(O)
	if (is_tool(O, TOOL_HAMMER)|| is_tool(O, TOOL_SCREWDRIVER)) // TO DO: separate hammers and screwdrivers in the whole codebase
		return TRUE
	return FALSE
proc/is_hot(obj/item/W as obj)
	switch(W.type)
		if (/obj/item/weapon/flame/lighter)
			if (W:lit)
				return 1500
			else
				return FALSE
		if (/obj/item/weapon/flame/match)
			if (W:lit)
				return 1000
			else
				return FALSE
		if (/obj/item/clothing/mask/smokable/cigarette)
			if (W:lit)
				return 1000
			else
				return FALSE
/*		if (/obj/item/weapon/melee/energy)
			return 3500*/
		else
			return FALSE

///Whether or not the given item counts as cutting with an edge in terms of removing limbs
/proc/has_edge(obj/O as obj)
	if (!O) return 0
	if (O.edge) return 1
	return 0


///Whether or not the given item counts as sharp in terms of dealing damage
/proc/is_sharp(obj/O as obj)
	if (!O) return FALSE
	if (O.sharp) return TRUE
	if (O.edge) return TRUE
	return FALSE

///Returns TRUE if the given item is capable of popping things like balloons, inflatable barriers, or cutting police tape.
/proc/can_puncture(obj/item/W as obj)		// For the record, WHAT THE HELL IS THIS METHOD OF DOING IT?
	if (!W) return FALSE
	if (W.sharp) return TRUE
	return ( \
		W.sharp													  || \
		is_tool(W, TOOL_HAMMER)				   || \
		istype(W, /obj/item/weapon/pen)						   || \
		istype(W, /obj/item/weapon/flame/lighter/zippo)			  || \
		istype(W, /obj/item/weapon/flame/match)					  || \
		istype(W, /obj/item/clothing/mask/smokable/cigarette) 			  || \
		is_tool(W, TOOL_SHOVEL) \
	)

///check if mob is lying down on something we can operate him on.
/proc/can_operate(mob/living/human/M)
	if (istype(M) && M.offline_sleep_protected())
		return FALSE
	var/M_turf = get_turf(M)
	for (var/obj/structure/optable/O in M_turf)
		return TRUE
	for (var/obj/structure/bed/B in M_turf)
		return prob(95)
	for (var/obj/structure/table/T in M_turf)
		return prob(90)
	return prob(85)

/// Returns the direction opposite to dir.
/proc/reverse_direction(var/dir)
	switch(dir)
		if (NORTH)
			return SOUTH
		if (NORTHEAST)
			return SOUTHWEST
		if (EAST)
			return WEST
		if (SOUTHEAST)
			return NORTHWEST
		if (SOUTH)
			return NORTH
		if (SOUTHWEST)
			return NORTHEAST
		if (WEST)
			return EAST
		if (NORTHWEST)
			return SOUTHEAST

/// Returns text with the proper and improper formatting markers removed.
/proc/format_text(text)
	return replacetext(replacetext(text,"\proper ",""),"\improper ","")

/// Returns a random hex colour. With simple set, picks from a rainbow list, otherwise random channels between lower and upper.
/proc/get_random_colour(var/simple, var/lower, var/upper)
	var/colour
	if (simple)
		colour = pick(list("FF0000","FF7F00","FFFF00","00FF00","0000FF","4B0082","8F00FF"))
	else
		for (var/i=1;i<=3;i++)
			var/temp_col = "[num2hex(rand(lower,upper))]"
			if (length(temp_col )<2)
				temp_col  = "0[temp_col]"
			colour += temp_col
	return "#[colour]"

var/mob/dview/dview_mob = new

///Version of view() which ignores darkness, because BYOND doesn't have it.
/proc/dview(var/range = 7, var/center, var/invis_flags = FALSE)
	if (!center)
		return

	dview_mob.loc = center

	dview_mob.see_invisible = invis_flags

	. = view(range, dview_mob)
	dview_mob.loc = null

/mob/dview
	invisibility = 101
	density = FALSE

	anchored = TRUE
	simulated = FALSE

	see_in_dark = 1e6

/// Copies the colour and light settings of origin onto this atom.
/atom/proc/get_light_and_color(var/atom/origin)
	if (origin)
		color = origin.color
		set_light(origin.light_range, origin.light_power, origin.light_color)

/mob/dview/New()
	..()
	// We don't want to be in any mob lists; we're a dummy not a mob.
	mob_list -= src
	if (stat == DEAD)
		dead_mob_list -= src
	else
		unregister_living_mob(src)

/// call to generate a stack trace and print to runtime logs
/proc/crash_with(msg)
	CRASH(msg)

/// Calls proctype on source with arguments without waiting for it to finish.
/proc/CallAsync(datum/source, proctype, list/arguments)
	set waitfor = FALSE
	return call(source, proctype)(arglist(arguments))

/// Returns the pixel x offset of the tile one step in direction d (32, -32 or 0).
/proc/step_offset_x(d)
	return (d & EAST) ? world.icon_size : ((d & WEST) ? -world.icon_size : 0)

/// Returns the pixel y offset of the tile one step in direction d (32, -32 or 0).
/proc/step_offset_y(d)
	return (d & NORTH) ? world.icon_size : ((d & SOUTH) ? -world.icon_size : 0)
