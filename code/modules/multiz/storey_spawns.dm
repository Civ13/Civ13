// Join points up on a storey (loft_storeys.dm, storey_fittings.dm)
// ------------------------------------------------------------
// A join landmark laid on a storey (storey_fitting set, as the storey map
// converter in byond-devtools keeps it on an authored landmark) still names
// its surface tile in latejoin_turfs, like every landmark, and notes its
// storey here. A player who joins there wakes up on that storey's floor
// (loft_wake_on) instead of in the room under it, and the spot is free when
// that floor is walkable (nobody standing there, nothing solid built on it).
// Landmarks on the ground behave as before.

/// The storeys of join landmarks laid on a storey: landmark name -> list(turf -> storey).
/proc/latejoin_storeys()
	var/static/list/storeys = list()
	return storeys

/// Notes that the join landmark name on T stood on storey. Called from landmark New().
/proc/latejoin_storey_note(name, turf/T, storey)
	if (!storey || !isturf(T))
		return
	var/list/all = latejoin_storeys()
	var/list/spots = all[name]
	if (!spots)
		spots = list()
		all[name] = spots
	spots[T] = storey

/// Returns the storey of the join landmark name on T (0: the ground).
/proc/latejoin_storey_at(name, turf/T)
	var/list/all = latejoin_storeys()
	var/list/spots = all[name]
	return (spots && T) ? (spots[T] || 0) : 0
