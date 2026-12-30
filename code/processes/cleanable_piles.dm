// Decals piled on one tile settle to the newest on each storey. A tile is
// looked at only when a decal lands where another already lies, once, thirty
// seconds later, instead of recounting every decal on the map every pass.
#define CLEANABLE_PILE_DELAY (30 SECONDS)
#define CLEANABLE_PILE_BATCH 128

// Lazy (global init limit): tiles waiting to settle, by when.
var/global/datum/deadline_queue/cleanable_piles

/// Returns the cleanable pile queue, creating it on first use.
/proc/cleanable_pile_queue()
	if (!cleanable_piles)
		cleanable_piles = new /datum/deadline_queue(1 SECOND)
	return cleanable_piles

/// Files this decal's tile to settle later if another decal already lies there on the same storey.
/obj/effect/decal/cleanable/proc/cleanable_pile_note()
	var/turf/T = loc
	if (!istype(T) || QDELETED(src))
		return
	var/datum/deadline_queue/Q = cleanable_pile_queue()
	if (Q.holds(T))
		return
	var/storey = storey_of(src)
	for (var/obj/effect/decal/cleanable/C in T) // any storey: the storey is checked below
		if (C != src && !QDELETED(C) && storey_of(C) == storey)
			Q.schedule(T, world.time + CLEANABLE_PILE_DELAY)
			return

/// Keeps only the newest decal on each storey of tile T. Returns how many were removed.
/proc/cleanable_pile_trim(turf/T)
	. = 0
	if (!istype(T))
		return
	var/list/newest = list() // storey -> the decal kept so far
	for (var/obj/effect/decal/cleanable/C in T.contents.Copy())
		if (QDELETED(C) || C.loc != T)
			continue
		var/key = "[storey_of(C)]"
		var/obj/effect/decal/cleanable/kept = newest[key]
		if (kept)
			qdel(kept)
			.++
		newest[key] = C // contents run oldest to newest

/process/cleanable_piles/setup()
	name = "cleanable decal piles"
	schedule_interval = 5 SECONDS
	start_delay = 1 SECOND
	fires_at_gamestates = list(GAME_STATE_PREGAME, GAME_STATE_SETTING_UP, GAME_STATE_PLAYING, GAME_STATE_FINISHED)
	priority = PROCESS_PRIORITY_LOW
	processes.cleanable_piles = src

/process/cleanable_piles/fire()
	if (!cleanable_piles || !cleanable_piles.count)
		return
	if (world.maxz == 1 && sparse_atlas_should_hibernate_env(1))
		return
	for (var/turf/T in cleanable_piles.pop_due(world.time, CLEANABLE_PILE_BATCH))
		cleanable_pile_trim(T)

#undef CLEANABLE_PILE_DELAY
#undef CLEANABLE_PILE_BATCH
