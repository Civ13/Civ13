/area
	luminosity		   = TRUE
	var/dynamic_lighting = TRUE

/area/New()
	. = ..()

	if (dynamic_lighting)
		luminosity = FALSE

/// Hook called when this atom moves from old_area to new_area. Does nothing by default.
/atom/proc/change_area(var/area/old_area, var/area/new_area)
	return