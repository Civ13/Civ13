// River currents use reviewed, deterministic map sidecars. Water levels in the
// terrain-height files are flat, so their direction comes from outlet topology.

#define WATER_SEA_DRIFT_MIN 0.02

/obj/map_metadata
	var/tmp/datum/river_flow/river_flow_cache = null
	var/tmp/river_flow_loaded = FALSE

/datum/river_flow
	should_save = FALSE
	var/z_level = 0
	var/list/rows = list()

/// Parses the text of a river flow file for the current world. Returns the flow data, or null if it is invalid.
/proc/river_flow_read(text)
	if (!istext(text) || !length(text))
		return null
	var/list/lines = splittext(replacetext(text, ascii2text(13), ""), "\n")
	if (lines.len < world.maxy + 3 || lines[1] != "civ13-river-flow 1" || lines[2] != "size [world.maxx] [world.maxy]")
		return null
	var/list/zline = splittext(lines[3], " ")
	if (zline.len != 2 || zline[1] != "z")
		return null
	var/z = text2num(zline[2])
	if (!isnum(z) || z != round(z) || z < 1 || z > world.maxz)
		return null
	var/datum/river_flow/F = new
	F.z_level = z
	var/static/regex/bad = regex(@"[^.neswabcd]")
	for (var/i = 1, i <= world.maxy, i++)
		var/row = lines[i + 3]
		if (length(row) != world.maxx || bad.Find(row))
			qdel(F)
			return null
		F.rows += row
	return F

/// Returns the map's loaded river flow data, loading it once from the terrain height file.
/obj/map_metadata/proc/river_flow()
	if (river_flow_loaded)
		return river_flow_cache
	river_flow_loaded = TRUE
	if (!terrain_height_file)
		return null
	var/path = replacetext(terrain_height_file, ".txt", ".flow.txt")
	if (fexists(path))
		river_flow_cache = river_flow_read(file2text(path))
		if (!river_flow_cache)
			log_debug("River flow [path] ignored: invalid sidecar")
	return river_flow_cache

/// Returns the direction the river current runs at T, or 0 if there is no current.
/proc/river_current_direction(turf/T)
	// Ice holds what lies on it; the water under it is not this turf's affair.
	if (!is_liquid_water(T) || !map)
		return 0
	var/datum/river_flow/F = map.river_flow()
	if (!F || F.z_level != T.z || T.x < 1 || T.x > world.maxx || T.y < 1 || T.y > world.maxy)
		return 0
	var/code = copytext(F.rows[world.maxy - T.y + 1], T.x, T.x + 1)
	switch (code)
		if ("n") return NORTH
		if ("e") return EAST
		if ("s") return SOUTH
		if ("w") return WEST
		if ("a") return NORTHEAST
		if ("b") return SOUTHEAST
		if ("c") return SOUTHWEST
		if ("d") return NORTHWEST
	return 0

var/global/list/river_active_water = list()
var/global/list/river_initial_scan = null
var/global/river_scan_index = 1
var/global/list/river_moved = list()

/// Returns TRUE when the current can carry A along, such as loose items and swimmers.
/proc/river_carryable(atom/movable/A)
	if (QDELETED(A) || A.anchored)
		return FALSE
	if (istype(A, /obj/item))
		return TRUE
	// A carcass snags on the river bed: drifting one tile per pulse broke
	// butchering and carried kills into deep water, where they sink.
	if (istype(A, /mob/living/simple_animal))
		var/mob/living/simple_animal/carcass = A
		if (carcass.stat == DEAD)
			return FALSE
	if (istype(A, /mob/living))
		var/mob/living/L = A
		return !L.buckled && !L.captured && !L.pulling && !L.pulledby
	return FALSE

// An empty raft goes where the water takes it. One with anybody or anything aboard is
// being handled, and the wide boats keep their place.
/// Returns TRUE when A is an empty raft that the current carries away.
/proc/river_adrift(atom/movable/A)
	if (!istype(A, /obj/structure/vehicle/raft) || QDELETED(A) || A.anchored)
		return FALSE
	var/obj/structure/vehicle/raft/R = A
	return !R.driver && !R.ontop.len && !R.ontop_o.len && !R.moving

/// Converts an east, north vector into the nearest 8-way compass direction, or 0 for zero.
/proc/water_vector_dir(east, north)
	if (!east && !north)
		return 0
	var/bearing = orbit_heading_normal(90 - arctan(east, north))
	var/compass = round(bearing / 45, 1) % 8
	var/static/list/dirs
	if (!dirs)
		dirs = list(NORTH, NORTHEAST, EAST, SOUTHEAST, SOUTH, SOUTHWEST, WEST, NORTHWEST)
	return dirs[compass + 1]

/// Returns the drift direction on water turf T from river flow, or ocean currents when sea motion is on.
/proc/water_drift_direction(turf/T, probabilistic = FALSE)
	var/river_dir = river_current_direction(T)
	if (river_dir)
		return river_dir
	var/turf/floor/beach/water/W = T
	if (!istype(W) || !W.salty || !is_liquid_water(W) || !sea_motion_on())
		return 0
	var/list/c = sea_current_at(W)
	if (!islist(c) || c.len < 2)
		return 0
	var/speed = sqrt(c[1] * c[1] + c[2] * c[2])
	if (speed < WATER_SEA_DRIFT_MIN)
		return 0
	if (probabilistic && !prob(clamp(round(speed * 500), 1, 100)))
		return 0
	return water_vector_dir(c[1], c[2])

/turf/floor/beach/water/Entered(atom/movable/A)
	. = ..()
	if ((river_carryable(A) || river_adrift(A)) && water_drift_direction(src))
		river_active_water |= src

/turf/floor/beach/water/examine(mob/user)
	..()
	var/direction = river_current_direction(src)
	if (direction)
		if (salty)
			to_chat(user, "A sea current sets [dir2text(direction)] here. It will carry off anything left adrift.")
		else
			to_chat(user, "The current flows [dir2text(direction)].")
	rip_examine(user)
	tide_examine(user) // flood_tides.dm

/// Marks this water as active if something on it can be carried by the current.
/turf/floor/beach/water/proc/river_wake_if_occupied()
	if (!contents.len || !water_drift_direction(src))
		return
	for (var/atom/movable/A in src)
		if (river_carryable(A) || river_adrift(A))
			river_active_water |= src
			return

/// Moves anything drifting on this water one tile downstream.
/turf/floor/beach/water/proc/river_current_step()
	var/river_dir = river_current_direction(src)
	var/direction = river_dir
	var/sea_drift = FALSE
	if (!direction)
		direction = water_drift_direction(src, FALSE)
		sea_drift = !!direction
	var/turf/destination = direction ? get_step(src, direction) : null
	if (!direction || !istype(destination, /turf/floor/beach/water) || (sea_drift && !is_liquid_water(destination)))
		river_active_water -= src
		return
	// Recheck occupied covered water: a bridge or boat may be removed later.
	var/occupied = FALSE
	var/move_now = !sea_drift || water_drift_direction(src, TRUE)
	// An empty raft drifts with whatever lies on it left behind in the water.
	for (var/obj/structure/vehicle/raft/R in contents)
		if (river_adrift(R) && !(R in river_moved))
			occupied = TRUE
			if (move_now)
				river_moved |= R
				step(R, direction)
	var/sheltered = iscovered()
	// A river in flood carries things two tiles a pulse; at low water, sometimes none.
	var/steps = river_current_steps(src)
	if (sea_drift)
		steps = 1
	for (var/atom/movable/A in contents.Copy())
		if (!river_carryable(A))
			continue
		occupied = TRUE
		// Conscious deep-water swimmers already receive 1-second ocean drift in swim_step().
		if (sea_drift && ishuman(A) && istype(src, /turf/floor/beach/water/deep))
			var/mob/living/human/H = A
			if (!H.stat && H.can_swim_deep())
				continue
		if (move_now && !sheltered && !(A in river_moved))
			river_moved |= A
			var/d = direction
			for (var/i in 1 to steps)
				var/turf/before = A.loc
				step(A, d)
				if (A.loc == before || !istype(A.loc, /turf/floor/beach/water))
					break
				d = river_current_direction(A.loc)
				if (!d)
					break
	if (!occupied)
		river_active_water -= src


// ---- flow lines ---------------------------------------------
// Flowing water shows which way it runs: pale streaks that slide with the
// current (tools/weather/make_flow.py). They are shared images in the turf's
// overlays, in the slot hill shading uses on land (terrain_height.dm), so the
// same hooks put them back after a floor icon rebuild or a turf change, they
// are never clickable and never saved. Ice and still water have none.
var/global/list/water_flow_images = list()

/// Returns the shared image showing the current direction at T, or null.
/proc/water_flow_image(turf/T)
	var/direction = river_current_direction(T)
	if (!direction)
		return null
	var/key = "flow_[dir2text(direction)][(T.x * 3 + T.y * 5) % 2 ? "2" : ""]"
	var/image/I = water_flow_images[key]
	if (!I)
		I = image('icons/turf/water_flow.dmi', icon_state = key, layer = 2.035)
		I.plane = FLOOR_PLANE
		I.mouse_opacity = 0
		water_flow_images[key] = I
	return I

#undef WATER_SEA_DRIFT_MIN
