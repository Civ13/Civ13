//This file was auto-corrected by findeclaration.exe on 25.5.2012 20:42:31

/// Calls the Topic of source_obj as if the target link had been clicked.
/proc/dopage(source_obj,target)
	var/href_list
	var/href
	href_list = params2list("src=\ref[source_obj]&[target]=1")
	href = "src=\ref[source_obj];[target]=1"
	//source_obj:temphtml = null
	source_obj:Topic(href, href_list)
	return null

/*/proc/get_area(O)
	var/turf/loc = get_turf(O)
	if (loc)
		return loc.loc
	return null*/

/// Returns the area found by its name N.
/proc/get_area_name(N) //get area by its name
#ifdef CIV13_ZONE_PERSISTENCE
	require_persistence_area_registry()
#endif
	for (var/area/A in area_list)
		if (A.name == N)
			return A
	return FALSE

/// Returns TRUE when source and user are within one tile of each other, on the same storey (loft_storeys.dm).
/proc/in_range(source, user)
	if (get_dist(source, user) <= 1)
		return !storey_out_of_reach(source, user)

	return FALSE //not in range and not telekinetic

// The storey-aware reach check: get_dist(A, B) <= dist, and on the same storey
// (loft_storeys.dm). Use it in place of a raw get_dist() wherever a person (or
// creature) must be within dist tiles to touch, use, take, hand over or hit B.
// The storey half costs one length() check while the world has no loft pieces.
/// Returns TRUE when A and B are within dist tiles of each other and on the same storey.
/proc/within_reach(atom/A, atom/B, dist = 1)
	if (get_dist(A, B) > dist)
		return FALSE
	return !storey_out_of_reach(A, B)

/// Returns the cardinal direction from start toward finish, choosing the axis with the greater distance.
/proc/get_carginal_dir(atom/start, atom/finish)
	var/dx = finish.x - start.x
	var/dy = finish.y - start.y
	if (abs(dy) > abs(dx))
		if (dy > 0)
			return NORTH
		else
			return SOUTH
	else
		if (dx > 0)
			return EAST
		else
			return WEST

// Like view but bypasses luminosity check

/// Returns the list of things that can hear a sound at source within range.
/proc/hear(var/range, var/atom/source)
	if (source)
		var/lum = source.luminosity
		source.luminosity = 6

		var/list/heard = view(range, source)
		source.luminosity = lum

		return heard

/// Returns the turfs in a square of radius rad around centre. Cheaper than range because it ignores other objects.
/proc/trange(rad = FALSE, turf/centre = null) //alternative to range (ONLY processes turfs and thus less intensive)
	if (!centre)
		return

	var/turf/x1y1 = locate(((centre.x-rad)<1 ? TRUE : centre.x-rad),((centre.y-rad)<1 ? TRUE : centre.y-rad),centre.z)
	var/turf/x2y2 = locate(((centre.x+rad)>world.maxx ? world.maxx : centre.x+rad),((centre.y+rad)>world.maxy ? world.maxy : centre.y+rad),centre.z)
	return block(x1y1,x2y2)

/// Returns the turfs within a circle of the given radius around center.
/proc/circlerangeturfs(radius=3,center=usr)

	var/turf/centerturf = get_turf(center)
	var/list/turfs = new/list()
	var/rsq = radius * (radius+0.5)

	for (var/turf/T in range(radius, centerturf))
		var/dx = T.x - centerturf.x
		var/dy = T.y - centerturf.y
		if (dx*dx + dy*dy <= rsq)
			turfs += T
	return turfs

// Returns a list of mobs and/or objects in range of R from source. Used in radio and say code.

/// Returns mobs and/or objects that can be seen or heard within R of source, depending on include_mobs and include_objects.
/proc/get_mobs_or_objects_in_view(var/R, var/atom/source, var/include_mobs = TRUE, var/include_objects = TRUE)

	var/turf/T = get_turf(source)
	var/list/hear = list()

	if (!T)
		return hear

	var/list/range = hear(R, T)

	for (var/I in range)
		if (ismob(I))
			if (include_mobs)
				var/mob/M = I
				if (M.client || agent_character_for(M))
					hear += M
		else if (istype(I,/obj/))
			if (include_objects)
				hear += I

	return hear

proc
	inLineOfSight(X1,Y1,X2,Y2,Z=1,PX1=16.5,PY1=16.5,PX2=16.5,PY2=16.5)
		var/turf/T
		if (X1==X2)
			if (Y1==Y2)
				return TRUE //Light cannot be blocked on same tile
			else
				var/s = ((Y2-Y1) ? ((Y2-Y1) < 0 ? -1 : 1) : 0)
				Y1+=s
				while (Y1!=Y2)
					T=locate(X1,Y1,Z)
					if (T.opacity)
						return FALSE
					Y1+=s
		else
			var/m=(32*(Y2-Y1)+(PY2-PY1))/(32*(X2-X1)+(PX2-PX1))
			var/b=(Y1+PY1/32-0.015625)-m*(X1+PX1/32-0.015625) //In tiles
			var/signX = ((X2-X1) ? ((X2-X1) < 0 ? -1 : 1) : 0)
			var/signY = ((Y2-Y1) ? ((Y2-Y1) < 0 ? -1 : 1) : 0)
			if (X1<X2)
				b+=m
			while (X1!=X2 || Y1!=Y2)
				if (round(m*X1+b-Y1))
					Y1+=signY //Line exits tile vertically
				else
					X1+=signX //Line exits tile horizontally
				T=locate(X1,Y1,Z)
				if (T.opacity)
					return FALSE
		return TRUE

/// Returns the mob whose ckey matches key, or null.
/proc/get_mob_by_key(var/key)
	for (var/mob/M in mob_list)
		if (M.ckey == lowertext(key))
			return M
	return null


/// Shows image I to the clients in show_to for duration ticks, then removes it.
/proc/flick_overlay(image/I, list/show_to, duration)
	for (var/client/C in show_to)
		C.images += I
	spawn(duration)
		for (var/client/C in show_to)
			C.images -= I

/// Returns the red component of a hex colour string.
/proc/GetRedPart(const/hexa)
	return hex2num(copytext(hexa,2,4))

/// Returns the green component of a hex colour string.
/proc/GetGreenPart(const/hexa)
	return hex2num(copytext(hexa,4,6))

/// Returns the blue component of a hex colour string.
/proc/GetBluePart(const/hexa)
	return hex2num(copytext(hexa,6,8))

/// Returns the average of the hex colours in the list as a single hex colour.
/proc/MixColors(const/list/colors)
	var/list/reds = list()
	var/list/blues = list()
	var/list/greens = list()
	var/list/weights = list()

	for (var/i = FALSE, ++i <= colors.len)
		reds.Add(GetRedPart(colors[i]))
		blues.Add(GetBluePart(colors[i]))
		greens.Add(GetGreenPart(colors[i]))
		weights.Add(1)

	var/r = mixOneColor(weights, reds)
	var/g = mixOneColor(weights, greens)
	var/b = mixOneColor(weights, blues)
	return rgb(r,g,b)

/// Returns a weighted mix of the colours in color using the matching weights, or FALSE on bad input.
/proc/mixOneColor(var/list/weight, var/list/color)
	if (!weight || !color || length(weight)!=length(color))
		return FALSE

	var/contents = length(weight)
	var/i

	//normalize weights
	var/listsum = FALSE
	for (i=1; i<=contents; i++)
		listsum += weight[i]
	for (i=1; i<=contents; i++)
		weight[i] /= listsum

	//mix them
	var/mixedcolor = FALSE
	for (i=1; i<=contents; i++)
		mixedcolor += weight[i]*color[i]
	mixedcolor = round(mixedcolor)

	//until someone writes a formal proof for this algorithm, let's keep this in
//	if (mixedcolor<0x00 || mixedcolor>0xFF)
//		return FALSE
	//that's not the kind of operation we are running here, nerd
	mixedcolor=min(max(mixedcolor,0),255)

	return mixedcolor

/// Converts seconds to game ticks (tenths of a second).
/proc/SecondsToTicks(var/seconds)
	return seconds * 10

// Bound environment sweeps independently of the general 90% tick threshold.
// A sweep always does ENVIRONMENT_SWEEP_MIN_BATCH steps per resume: a busy
// server can be past the tick gate whenever a sleeping proc resumes, and a gate
// checked from the first step then allowed one step per tick. Live Gaia's first
// daylight sweep (~334k overlays) stalled for hours that way, leaving every
// overlay hidden and players in black.
#define ENVIRONMENT_SWEEP_BATCH 4096
#define ENVIRONMENT_SWEEP_MIN_BATCH 512
#define ENVIRONMENT_SWEEP_TICK_LIMIT 20
/// While the world lights its map at start-up (create_lighting) no round is
/// running, and a pause every 512 steps kept a 952,200-cell world asleep for
/// three quarters of a ten-minute boot. The start-up sweeps work this many
/// percent of a tick between pauses instead; the lobby still gets every pause.
#define ENVIRONMENT_SWEEP_STARTUP_TICK_LIMIT 1000
/// Sleeps for one tick when a sweep has done enough work or the tick is busy. Returns TRUE if it slept.
/proc/environment_sweep_pause(work)
	if (lighting_startup_in_progress)
		if (work >= ENVIRONMENT_SWEEP_MIN_BATCH && world.tick_usage >= ENVIRONMENT_SWEEP_STARTUP_TICK_LIMIT)
			sleep(world.tick_lag)
			return TRUE
		return FALSE
	if (work >= ENVIRONMENT_SWEEP_BATCH || (work >= ENVIRONMENT_SWEEP_MIN_BATCH && world.tick_usage >= ENVIRONMENT_SWEEP_TICK_LIMIT))
		sleep(world.tick_lag)
		// A save nobody watches has the server to itself until it is done.
		while (persistence_active_operation && persistence_active_operation.kind == "save" && !clients.len)
			sleep(5)
		return TRUE
	return FALSE
