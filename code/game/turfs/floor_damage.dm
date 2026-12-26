/// Hook called when this floor is drilled. Does nothing by default.
/turf/floor/proc/gets_drilled()
	return

/// Breaks this floor tile, first stripping it to plating if needed.
/turf/floor/proc/break_tile_to_plating()
	if (!is_plating())
		make_plating()
	break_tile()

/// Breaks this floor tile if its flooring can break. Rust makes it fully damaged.
/turf/floor/proc/break_tile(rust)
	var/decl/flooring/F = effective_flooring()
	if (!F || !(F.flags & TURF_CAN_BREAK) || !isnull(broken))
		return
	if (rust)
		broken = F.has_damage_range + 1
	else if (F.has_damage_range)
		broken = rand(0,F.has_damage_range)
	else
		broken = FALSE
	update_icon()

/// Burns this floor tile if its flooring can burn.
/turf/floor/proc/burn_tile()
	var/decl/flooring/F = effective_flooring()
	if (!F || !(F.flags & TURF_CAN_BURN) || !isnull(burnt))
		return
	if (F.has_burn_range)
		burnt = rand(0,F.has_burn_range)
	else
		burnt = FALSE
	update_icon()