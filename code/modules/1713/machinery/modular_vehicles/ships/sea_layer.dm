// What is left of the sea layer: open water on a level of its own under
// Gaia's ocean, retired once the sea migration moved everything on it onto
// the water storeys (docs/rock-storeys.md, "Moving the sea layer"). Divers,
// submarines, seabed bases and cables now live down the water storeys
// (storey_sea_columns.dm, storey_sea_diving.dm).

// The open sea of the sea layer. No map or save holds it any more; the type
// stays for the reef pilot fixture (tests/ocean_maps).
/turf/floor/beach/water/deep/saltwater/underwater/sea_layer
	name = "open sea"
	desc = "Cold, dark water over the seabed."
	move_delay = 3

// The migration closed the sea layer with this bedrock in its level's corner,
// and Gaia's live save keeps it there: plain bedrock now.
/turf/wall/rockwall/bedrock/sea_layer_closed

// Removed with the cave migration code (phase 6, cave part)
// No map sets this any more; the underground drop and its probe still read it.
/obj/map_metadata/var/sea_layer_surface_z = 0

// Removed with the cave migration code (phase 6, cave part)
/// Returns the level of the old sea layer below the surface, or 0: 0 on every map now.
/proc/sea_layer_z()
	if (!map || !map.sea_layer_surface_z)
		return 0
	var/below = multiz_level_below(map.sea_layer_surface_z)
	return (below && !istype(locate(1, 1, below), /turf/wall/rockwall/bedrock/sea_layer_closed)) ? below : 0

// Removed with the cave migration code (phase 6, cave part)
/// Returns FALSE: no turf is on the sea layer any more.
/proc/sea_layer_cell(turf/T)
	return FALSE
