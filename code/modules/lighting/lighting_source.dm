// This is where the fun begins.

// A light under the floorboards: how far it reaches, in tiles, and the share of its power that comes through the cracks.
#define LIGHT_CRAWL_RANGE 2
#define LIGHT_CRAWL_POWER 0.5
// These are the main datums that emit light.

/datum/light_source
	var/atom/top_atom	   // The atom we're emitting light from (for example a mob if we're from a flashlight that's being held).
	var/atom/source_atom // holder: The atom that we belong to.

	var/turf/source_turf	// The turf under the above.
	var/light_power		 // Intensity of the emitter light.
	var/light_range		 // The range of the emitted light.
	var/light_color		 // The colour of the light, string, decomposed by parse_light_color()

	// Variables for keeping track of the colour.
	var/lum_r
	var/lum_g
	var/lum_b

	// The lumcount values used to apply the light.
	var/tmp/applied_lum_r
	var/tmp/applied_lum_g
	var/tmp/applied_lum_b

	var/list/datum/lighting_corner/effect_str	 // List used to store how much we're affecting corners.
	var/list/turf/affecting_turfs

	var/applied			 // Whether we have applied our light yet or not.

	var/vis_update		  // Whether we should smartly recalculate visibility. and then only update tiles that became (in)visible to us.
	var/needs_update		// Whether we are queued for an update.
	var/destroyed		   // Whether we are destroyed and need to stop emitting light.
	var/force_update

	// The atom's own range and power; light_range and light_power above are what
	// is applied, cut down under the floorboards (storey_light_cut).
	var/tmp/raw_range
	var/tmp/raw_power
	// The storey the light was last applied from (storey_of the top atom).
	var/tmp/light_storey = 0

/datum/light_source/New(var/atom/owner, var/atom/top)
	source_atom = owner // Set our new owner.
	if (!source_atom.light_sources)
		source_atom.light_sources = list()

	source_atom.light_sources += src // Add us to the lights of our owner.
	top_atom = top
	if (top_atom != source_atom)
		if (!top.light_sources)
			top.light_sources	 = list()

		top_atom.light_sources += src

	source_turf = top_atom
	light_power = source_atom.light_power
	light_range = source_atom.light_range
	raw_power = light_power
	raw_range = light_range
	light_color = source_atom.light_color

	parse_light_color()

	effect_str	  = list()
	affecting_turfs = list()

	update()
	rock_light_file() // storey_rock_index.dm: lights near someone in the rock

	return ..()

// Kill ourselves.
/// Destroys this light source, detaching it from its atom and removing its light.
/datum/light_source/proc/destroy()
	destroyed = TRUE
	rock_light_file() // storey_rock_index.dm
	force_update()
	if (source_atom && source_atom.light_sources)
		source_atom.light_sources -= src
		source_atom				= null

	if (top_atom && top_atom.light_sources)
		top_atom.light_sources	-= src
		top_atom				   = null

#ifdef LIGHTING_INSTANT_UPDATES
/// Re-checks this light source and reapplies its light if anything changed.
/datum/light_source/proc/effect_update()
	. = check()
	if (destroyed || . || force_update)
		remove_lum(destroyed)
		if (!destroyed)
			apply_lum()
			civ13_lazy_flush_unlights()

	else if (vis_update)	// We smartly update only tiles that became (in) visible to use.
		smart_vis_update()

	vis_update   = FALSE
	force_update = FALSE
	needs_update = FALSE
#else

// Call it dirty, I don't care.
// This is here so there's no performance loss on non-instant updates from the fact that the engine can also do instant updates.
// If you're wondering what's with the "BYOND" argument: BYOND won't let me have a () macro that has no arguments :|.
#define effect_update(BYOND)			\
	if (!needs_update)				   \
	{								   \
		lighting_update_lights += src;  \
		needs_update			= TRUE; \
	}
#endif

// This proc will cause the light source to update the top atom, and add itself to the update queue.
/// Updates this light source, re-parenting it to new_atom's top atom if that changed.
/datum/light_source/proc/update(var/atom/new_top_atom)
	// This top atom is different.
	if (new_top_atom && new_top_atom != top_atom)
		if (top_atom != source_atom) // Remove ourselves from the light sources of that top atom.
			top_atom.light_sources -= src

		top_atom = new_top_atom

		if (top_atom != source_atom)
			if (!top_atom.light_sources)
				top_atom.light_sources = list()

			top_atom.light_sources += src // Add ourselves to the light sources of our new top atom.

	effect_update(null)

// Will force an update without checking if it's actually needed.
/// Forces a full recalculation of this light source.
/datum/light_source/proc/force_update()
	force_update = TRUE
	effect_update(null)

// Will cause the light source to recalculate turfs that were removed or added to visibility only.
/// Forces this light source to recompute which turfs it can see.
/datum/light_source/proc/vis_update()
	vis_update = TRUE
	effect_update(null)

// Will check if we actually need to update, and update any variables that may need to be updated.
/// Checks whether the source atom and its light settings changed. Destroys the source if it no longer emits light.
/datum/light_source/proc/check()
	if (!source_atom || !light_range || !light_power)
		destroy()
		return TRUE

	if (!top_atom)
		top_atom = source_atom
		. = TRUE

	if (istype(top_atom, /turf))
		if (source_turf != top_atom)
			source_turf = top_atom
			. = TRUE
	else if (top_atom.loc != source_turf)
		source_turf = top_atom.loc
		. = TRUE

	if (source_atom.light_power != raw_power)
		raw_power = source_atom.light_power
		. = TRUE

	if (source_atom.light_range != raw_range)
		raw_range = source_atom.light_range
		. = TRUE

	// Filed by where its holder stands, for sight in the rock (storey_rock_index.dm).
	rock_light_file()
	// Storeys (loft_storeys.dm): nothing to look up while the world has no loft pieces.
	var/storey = length(loft_pieces) ? storey_of(top_atom) : 0
	if (storey != light_storey)
		light_storey = storey
		. = TRUE

	light_range = raw_range
	light_power = raw_power
	if (light_storey < 0 && !rock_storey(light_storey))
		storey_light_cut()

	if (light_range && light_power && !applied)
		. = TRUE

	if (source_atom.light_color != light_color)
		light_color = source_atom.light_color
		parse_light_color()
		. = TRUE

// Storeys share their tiles' lighting, so a light lights every storey of the
// tiles it reaches. Under the floorboards it reaches the room above only
// through the cracks: dimmed and short. A lamp on a loft lights the loft and,
// through its open edges and boards, the room below, as before.
// A lamp down in the rock (storey_rock.dm) keeps its full reach: the people
// there see by it alone (storey_rock_sight.dm).
/// Cuts the applied range and power of a light shining from under the floorboards.
/datum/light_source/proc/storey_light_cut()
	light_range = min(light_range, LIGHT_CRAWL_RANGE)
	light_power = light_power * LIGHT_CRAWL_POWER

// Decompile the hexadecimal colour into lumcounts of each perspective.
/// Converts the light colour into red, green and blue fractions.
/datum/light_source/proc/parse_light_color()
	if (light_color)
		lum_r = GetRedPart   (light_color) / 255
		lum_g = GetGreenPart (light_color) / 255
		lum_b = GetBluePart  (light_color) / 255
	else
		lum_r = TRUE
		lum_g = TRUE
		lum_b = TRUE

// Macro that applies light to a new corner.
// It is a macro in the interest of speed, yet not having to copy paste it.
// If you're wondering what's with the backslashes, the backslashes cause BYOND to not automatically end the line.
// As such this all gets counted as a single line.
// The braces and semicolons are there to be able to do this on a single line.

#define APPLY_CORNER(C, RANGE_DIVISOR)			  \
	. = LUM_FALLOFF(C, source_turf, RANGE_DIVISOR); \
									 \
	. *= light_power;				\
									 \
	effect_str[C] = .;			   \
									 \
	C.update_lumcount				\
	(								\
		. * applied_lum_r,		   \
		. * applied_lum_g,		   \
		. * applied_lum_b			\
	);

// I don't need to explain what this does, do I?
#define REMOVE_CORNER(C)			 \
	. = -effect_str[C];			  \
	C.update_lumcount				\
	(								\
		. * applied_lum_r,		   \
		. * applied_lum_g,		   \
		. * applied_lum_b			\
	);

// This is the define used to calculate falloff.
#define LUM_FALLOFF(C, T, RANGE_DIVISOR) (1 - CLAMP01(sqrt((C.x - T.x) ** 2 + (C.y - T.y) ** 2 + LIGHTING_HEIGHT) / (RANGE_DIVISOR)))

/// Applies this light's brightness to every corner it reaches.
/datum/light_source/proc/apply_lum()
	applied = TRUE

	// Keep track of the last applied lum values so that the lighting can be reversed
	applied_lum_r = lum_r
	applied_lum_g = lum_g
	applied_lum_b = lum_b

	if (istype(source_turf))
		var/falloff_range = max(1, light_range)
		var/list/turf_corners
		FOR_DVIEW(var/turf/T, light_range, source_turf, INVISIBILITY_LIGHTING)
			if (streamed_ground && !T.lighting_overlay)
				streamed_ground.light_tile(T) // ground_daylight.dm
			else if (lazy_daylight_instance && !T.lighting_overlay && lazy_daylight_instance.manages_z(T.z))
				lazy_daylight_instance.light_tile(T)
			if (!T.has_opaque_atom)
				if (!turf_corners)
					turf_corners = new/list(4)
				// Snapshot all corners in corner_list() order before applying the light.
				turf_corners[1] = T.corner_ne
				turf_corners[2] = T.corner_se
				turf_corners[3] = T.corner_sw
				turf_corners[4] = T.corner_nw
				for (var/A in turf_corners)
					if (!A)
						continue

					var/datum/lighting_corner/C = A
					if (C in effect_str)
						continue

					if (!C.active)
						continue

					if (!C.affecting)
						C.affecting = list()
					C.affecting += src
					APPLY_CORNER(C, falloff_range)

			if (!T.affecting_lights)
				T.affecting_lights = list()

			var/datum/lighting_corner/northeast_corner = T.corner_ne
			if (northeast_corner && !northeast_corner.active)
				continue

			T.affecting_lights += src
			affecting_turfs += T
		END_FOR_DVIEW

/// Removes this light's brightness from every corner it affected.
/datum/light_source/proc/remove_lum(flush_lazy = TRUE)
	applied = FALSE

	for (var/A in affecting_turfs)
		if (!A)
			continue

		var/turf/T = A
		if (T.affecting_lights)
			T.affecting_lights -= src
		if (lazy_daylight_instance && T.lighting_overlay && lazy_daylight_instance.manages_z(T.z))
			civ13_lazy_queue_unlight(T)

	affecting_turfs.Cut()

	for (var/A in effect_str)
		if (!A)
			continue

		var/datum/lighting_corner/C = A
		REMOVE_CORNER(C)

		if (C.affecting)
			C.affecting -= src
		if (lazy_daylight_instance && !length(C.affecting))
			for (var/mi in 1 to 4)
				var/turf/MT = C.master_turf(mi)
				if (MT && MT.lighting_overlay)
					civ13_lazy_queue_unlight(MT)

	effect_str.Cut()
	if (flush_lazy)
		civ13_lazy_flush_unlights()

/// Recalculates this light's effect on corner C.
/datum/light_source/proc/recalc_corner(var/datum/lighting_corner/C)
	if (effect_str.Find(C)) // Already have one.
		REMOVE_CORNER(C)

	APPLY_CORNER(C, max(1, light_range))

/// Recomputes which corners this light reaches, skipping turfs blocked by opaque atoms.
/datum/light_source/proc/smart_vis_update()
	var/list/datum/lighting_corner/corners = list()
	var/list/turf_corners
	FOR_DVIEW(var/turf/T, light_range, source_turf, FALSE)
		if (streamed_ground && !T.lighting_overlay)
			streamed_ground.light_tile(T)
		else if (lazy_daylight_instance && !T.lighting_overlay && lazy_daylight_instance.manages_z(T.z))
			lazy_daylight_instance.light_tile(T)
		if (T.has_opaque_atom)
			corners |= null
			continue
		if (!turf_corners)
			turf_corners = new/list(4)
		// Union copies the values. Fill all four slots in corner_list() order.
		turf_corners[1] = T.corner_ne
		turf_corners[2] = T.corner_se
		turf_corners[3] = T.corner_sw
		turf_corners[4] = T.corner_nw
		corners |= turf_corners
	END_FOR_DVIEW

	#ifndef LIGHTING_INSTANT_UPDATES
	var/falloff_range = max(1, light_range)
	#endif

	for (var/A in corners - effect_str) // New corners
		if (!A)
			continue

		var/datum/lighting_corner/C = A
		if (!C.active)
			continue

		var/turf/T = C.first_master()
		if (T)
			if (!T.affecting_lights)
				T.affecting_lights = list()
			T.affecting_lights += src

		if (!C.affecting)
			C.affecting = list()
		C.affecting += src
		#ifdef LIGHTING_INSTANT_UPDATES
		// Immediate overlay callbacks can run before the next corner.
		APPLY_CORNER(C, max(1, light_range))
		#else
		APPLY_CORNER(C, falloff_range)
		#endif

	for (var/A in effect_str - corners) // Old, now gone, corners.
		if (!A)
			continue

		var/datum/lighting_corner/C = A
		if (!C.active)
			continue

		var/turf/T = C.first_master()
		if (T)
			if (T.affecting_lights)
				T.affecting_lights -= src

		if (C.affecting)
			C.affecting -= src
		REMOVE_CORNER(C)
		effect_str -= C
		if (lazy_daylight_instance && !length(C.affecting))
			for (var/mi in 1 to 4)
				var/turf/MT = C.master_turf(mi)
				if (MT && MT.lighting_overlay)
					civ13_lazy_queue_unlight(MT)
	civ13_lazy_flush_unlights()

#undef effect_update
#undef LIGHT_CRAWL_RANGE
#undef LIGHT_CRAWL_POWER
#undef LUM_FALLOFF
#undef REMOVE_CORNER
#undef APPLY_CORNER