// Civ13 adapter for tipping between flat and tilted views (core/core/modules/free_view/tip.dm).

/// Tips this client's view to how far toward the tilted one: 0 is flat and 1 all the way. time: how long it takes. At 0 the flat view comes back, unless stay is set, for more movements to come.
/client/proc/tilt_tip(how_far, time = TIP_TIME, stay = FALSE)
	how_far = clamp(how_far, 0, 1)
	if (view_squash == 1)
		if (!how_far && !stay)
			return
		tilt_view(TRUE)
		if (view_squash == 1)
			return // not here
		free_view.tip_put(0)
	free_view?.tip_begin(how_far, time, stay)

/// Returns the flat picture of the roof over T, or null when it has none.
/datum/free_view/proc/roof_cover(turf/T)
	var/obj/roof/R = locate() in T
	var/image/from = R?.roof_overlay
	if (!from)
		return null
	var/image/I = new /image/free_view_picture
	I.appearance = from.appearance
	I.icon = turned_ground_cut(from.icon, from.icon_state, SOUTH)
	I.icon_state = ""
	I.loc = T
	I.appearance_flags |= RESET_TRANSFORM | RESET_COLOR | RESET_ALPHA
	return I

/datum/free_view/civ13/fv_roof_cover(turf/T)
	return roof_cover(T)

/datum/free_view/civ13/fv_on_tip_flat()
	owner?.tilt_view(FALSE)
