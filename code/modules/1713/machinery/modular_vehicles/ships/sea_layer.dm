// The sea layer: open water under the ocean that submarines dive into.
//
// A map with sea_layer_surface_z set turns the solid rock straight under its
// deep ocean, on the level below that surface, into open sea. Only cells
// under open water qualify: every neighbour on the surface must be deep
// saltwater as well, and every neighbour below must still be rock or sea, so a
// one-tile rock shell stays under the coast and around any tunnel dug there
// before. Continents, islands and shallows therefore wall the sea layer in,
// and a submerged boat goes only where the ocean above is open.
//
// Only divers sealed in a diving suit and sea animals move through the open
// water down here (seabed.dm). Everyone else may stand only where a vessel's
// frame covers the tile, so a tunnel that later reaches the sea meets a wall
// of water rather than flooding. Nobody steps straight between a boat and the
// open sea: the submarine's lock-out hatch is the way in and out. Loose
// objects come to rest on the seabed instead of sinking out of the world.
//
// The conversion runs once the startup import has settled (like the standing
// building level), and only ever changes rock into sea, so later rounds find
// it done and the scan costs a pass over the surface. Changed cells save like
// any other changed turf.
//
// A save load ends with a burst of its own work: restored players, ecology,
// daylight and the region handshake. The pass therefore waits a minute after
// the world becomes ready, and for the server to catch up while it is behind,
// then works in small batches that each leave most of the tick to the game.
// Opening a cell rebuilds a turf, so it counts for many cells of the scan.

/obj/map_metadata/var/sea_layer_surface_z = 0

/turf/floor/beach/water/deep/saltwater/underwater/sea_layer
	name = "open sea"
	desc = "Cold, dark water over the seabed. Only a submarine or a diver in a sealed diving suit can go here."
	move_delay = 3

/turf/floor/beach/water/deep/saltwater/underwater/sea_layer/CanPass(atom/movable/mover)
	if (!ismob(mover))
		return ..()
	var/mob/M = mover
	var/turf/from = get_turf(M)
	var/stepping = from && from != src
	// Crew in trapped air are walking inside the same sealed compartment,
	// not swimming through its hull. Normal turf/object collision still applies.
	if (stepping && iscovered() && from.iscovered() && sunken_hull_pressure_same_shelter(from, src, storey_of_own(M)))
		return ..()
	// Aboard from a seabed base through a docking collar (naval/hull_docking.dm).
	if (stepping && iscovered() && hull_docked_step(from, src))
		return ..()
	if (iscovered() && !submerged_built_hull_deck(src))
		// Aboard a boat; never straight in from the open sea.
		if (stepping && sea_layer_cell(from) && (!from.iscovered() || submerged_built_hull_deck(from)))
			return FALSE
		return ..()
	// Free divers also keep to the depth their swimming reaches (free_diving.dm).
	if (!M.can_walk_seabed() || !M.seabed_zone_allowed(src))
		return FALSE
	// Never straight out of a boat either: the lock-out hatch floods first.
	if (stepping && from.iscovered() && !submerged_built_hull_deck(from))
		return FALSE
	return TRUE

#define SEA_LAYER_POLL (5 SECONDS)
// Quiet time after the world is ready before the pass starts.
#define SEA_LAYER_SETTLE (60 SECONDS)
// Time dilation (percent) above which the pass keeps waiting...
#define SEA_LAYER_BUSY_DILATION 50
// ...but never longer than this after it was ready, so a busy server still
// gets its sea layer.
#define SEA_LAYER_BUSY_LIMIT (10 MINUTES)
// Scan units for one opened cell: ChangeTurf is far heavier than a check.
#define SEA_LAYER_CHANGE_COST 64

var/global/sea_layer_watch = FALSE
var/global/sea_layer_built = FALSE
var/global/sea_layer_converted = 0
var/global/sea_layer_ready_at = 0 // world.time the world was first seen ready

// Open ocean at the surface: deep saltwater that is not itself under water.
/// Returns TRUE when turf T is open sea surface.
/proc/sea_layer_open_surface(turf/T)
	return is_open_sea(T)

/// Returns TRUE when turf T is an underwater sea layer cell.
/proc/sea_layer_cell(turf/T)
	return istype(T, /turf/floor/beach/water/deep/saltwater/underwater/sea_layer)

// The level the sea layer lies on for this map, or 0 when it has none: also
// once the sea migration (storey_sea_migration.dm) has closed it, after which
// the land dives down its water storeys like every other.
/// Returns the level of the sea layer below the surface, or 0 if the map has none or it was closed.
/proc/sea_layer_z()
	if (!map || !map.sea_layer_surface_z)
		return 0
	var/below = multiz_level_below(map.sea_layer_surface_z)
	return (below && !sea_layer_closed_on(below)) ? below : 0

// The sea migration closes the layer by setting this bedrock in its level's
// corner. The corner is saved like any changed cell, so the closed layer stays
// closed after a restore, and a bedrock corner reads as bedrock everywhere
// else (dug_underground.dm).
/turf/wall/rockwall/bedrock/sea_layer_closed

/// Returns TRUE when the sea layer that was on level z has been closed (its corner holds the closed-sea marker).
/proc/sea_layer_closed_on(z)
	return z && istype(locate(1, 1, z), /turf/wall/rockwall/bedrock/sea_layer_closed)

/// Closes the sea layer on level z for good: sets the closed-sea marker in its corner.
/proc/sea_layer_close(z)
	var/turf/corner = locate(1, 1, z)
	if (corner && !sea_layer_closed_on(z))
		corner.ChangeTurf(/turf/wall/rockwall/bedrock/sea_layer_closed)

// TRUE when the rock at B (under surface cell S) may become sea.
// Unformed rock (dug_underground.dm) counts as rock: the layer forms it.
/// Returns TRUE when turf T is rock wall or dug out underground.
/proc/sea_layer_rock(turf/T)
	return T && (T.type == /turf/wall/rockwall || dug_underground_unformed(T))

/// Returns TRUE when rock turf B below open surface S can become a sea layer cell.
/proc/sea_layer_candidate(turf/B, turf/S)
	if (!sea_layer_rock(B) || !sea_layer_open_surface(S))
		return FALSE
	for (var/atom/movable/M in B)
		if (M.density)
			return FALSE
	for (var/d in alldirs)
		var/turf/N = get_step(S, d)
		if (N && !sea_layer_open_surface(N))
			return FALSE
		var/turf/NB = get_step(B, d)
		if (NB && !sea_layer_rock(NB) && !sea_layer_cell(NB))
			return FALSE
	return TRUE

// Converts every candidate cell; returns how many it changed. Pauses while a
// save runs so a save never captures a half-built layer twice over, and
// yields in bounded batches (environment_sweep_pause) so the pass never takes
// more than a slice of a tick.
/// Builds the sea layer under the surface level. Returns the number of cells built.
/proc/sea_layer_build(surface_z, below_z)
	. = 0
	if (!surface_z || !below_z)
		return
	var/work = 0
	for (var/y = 1, y <= world.maxy, y++)
		for (var/x = 1, x <= world.maxx, x++)
			var/turf/B = locate(x, y, below_z)
			if (sea_layer_candidate(B, locate(x, y, surface_z)))
				B.ChangeTurf(/turf/floor/beach/water/deep/saltwater/underwater/sea_layer)
				.++
				work += SEA_LAYER_CHANGE_COST
			if (environment_sweep_pause(++work))
				work = 0
				while (persistence_save_in_progress)
					sleep(SEA_LAYER_POLL)

// TRUE once the world has been ready long enough, and is keeping up, for the
// pass to start without stacking on the end of a save load.
/// Returns TRUE once the world has been ready long enough to build the sea layer.
/proc/sea_layer_settled()
	if (!sea_layer_ready_at)
		sea_layer_ready_at = world.time
	var/waited = world.time - sea_layer_ready_at
	if (waited < SEA_LAYER_SETTLE)
		return FALSE
	if (waited < SEA_LAYER_BUSY_LIMIT && processes && processes.time_track && processes.time_track.stored_averages["dilation"] > SEA_LAYER_BUSY_DILATION)
		return FALSE
	return TRUE

/// Tries to build the sea layer for the current map. Returns TRUE when done or not needed.
/proc/sea_layer_try()
	if (!map)
		return FALSE // Map metadata is not chosen yet.
	if (sea_layer_built || !map.sea_layer_surface_z)
		return TRUE
	var/below = sea_layer_z()
	if (!below)
		return TRUE // Nothing under this surface.
	if (!building_standing_ready())
		return FALSE
	if (!sea_layer_settled())
		return FALSE
	sea_layer_built = TRUE
	sea_layer_converted = sea_layer_build(map.sea_layer_surface_z, below)
	if (sea_layer_converted)
		world.log << "Sea layer: [sea_layer_converted] cells of rock under the ocean opened to the sea on level [below]."
	// Depth zones are runtime only, so they are worked out every round.
	seabed_zone_pass(below)
	return TRUE

/// Loops in the background until the sea layer has been built.
/proc/sea_layer_watch_loop()
	set waitfor = FALSE
	if (sea_layer_watch)
		return
	sea_layer_watch = TRUE
	while (!sea_layer_try())
		sleep(SEA_LAYER_POLL)
	sea_layer_watch = FALSE

/// Startup hook that starts watching for when to build the sea layer.
/hook/startup/proc/sea_layer()
	sea_layer_watch_loop()
	return TRUE

#undef SEA_LAYER_POLL
#undef SEA_LAYER_SETTLE
#undef SEA_LAYER_BUSY_DILATION
#undef SEA_LAYER_BUSY_LIMIT
#undef SEA_LAYER_CHANGE_COST
