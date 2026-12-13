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
