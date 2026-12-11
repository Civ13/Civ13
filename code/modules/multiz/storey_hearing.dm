// Hearing and sight of messages across storeys (loft_storeys.dm).
//
// The rule, after the header's "their steps on the boards are heard":
//   - Sounds carry through the floor: a sound made by something on another
//     storey is heard, at half volume (kept on purpose as sensory leakage).
//     Over a connector (open loft floor, stairs) nothing is between them, as
//     with open_space between z-levels, so it plays at full volume. A sound played at a turf (footsteps on
//     the boards) is every storey's and plays as it is.
//   - Speech carries through the floor muffled: someone on another storey
//     hears the words starred, as an eavesdropper would. A whisper does not
//     carry through the floor at all. Over a connector speech and whispers
//     carry as on one storey (storey_connected).
//   - A visible message is seen only by those who could see it: nobody
//     looks up through the boards (invisibility already hides a loft), and
//     someone up on a loft sees the room below only where their storey has no
//     floor over the spot (the open edge or the stairwell).
// All of these are free while the world has no loft pieces.

// The share of a sound's volume that comes through the floor.
#define STOREY_SOUND_THROUGH_FLOOR 0.5

// Like open_air_view between z-levels: another storey is seen only through open
// floor (no boards from one storey to the other) over the seen thing's tile.
/// Returns TRUE when a storey floor (boards, either way up or down) lies between viewer and A over A's tile.
/proc/storey_sight_hidden(atom/viewer, atom/A)
	if (!length(loft_pieces) || !viewer || !A || viewer == A || isturf(A) || isarea(A))
		return FALSE
	var/sv = storey_of(viewer)
	var/sa = storey_of(A)
	if (sv == sa || istype(A, /obj/structure/loft_stairs))
		return FALSE
	var/turf/T = get_turf(A)
	return !T || !storey_column_open(T, min(sv, sa), max(sv, sa))

/// Returns the volume listener hears a sound from source at: lowered when source is on another storey.
/proc/storey_sound_volume(atom/listener, atom/source, vol)
	if (storey_blocks(listener, source))
		return vol * STOREY_SOUND_THROUGH_FLOOR
	return vol

/// Returns message as listener hears speaker say it: muffled through a floor.
/proc/storey_heard_words(atom/listener, atom/speaker, message)
	if (storey_blocks(listener, speaker))
		return stars(message)
	return message

/// Removes from L everyone a storey floor separates from speaker (no connector); returns L.
/proc/storey_same_floor_only(list/L, atom/speaker)
	if (!length(loft_pieces))
		return L
	for (var/atom/A in L)
		if (storey_blocks(A, speaker))
			L -= A
	return L

#undef STOREY_SOUND_THROUGH_FLOOR
