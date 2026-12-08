// Hearing and sight of messages across storeys (loft_storeys.dm).
//
// The rule, after the header's "their steps on the boards are heard":
//   - Sounds carry through the floor: a sound made by something on another
//     storey is heard, at half volume. A sound played at a turf (footsteps on
//     the boards) is every storey's and plays as it is.
//   - Speech carries through the floor muffled: someone on another storey
//     hears the words starred, as an eavesdropper would. A whisper does not
//     carry through the floor at all.
//   - A visible message is seen only by those who could see it: nobody
//     looks up through the boards (invisibility already hides a loft), and
//     someone up on a loft sees the room below only where their storey has no
//     floor over the spot (the open edge or the stairwell).
// All of these are free while the world has no loft pieces.

// The share of a sound's volume that comes through the floor.
#define STOREY_SOUND_THROUGH_FLOOR 0.5

/// Returns TRUE when viewer, on a storey above A, has its own floor between them and A.
/proc/storey_sight_hidden(atom/viewer, atom/A)
	if (!length(loft_pieces) || !viewer || !A || viewer == A)
		return FALSE
	var/up = storey_of(viewer)
	if (up <= storey_of(A))
		return FALSE
	return !!loft_at(get_turf(A), up)

/// Returns the volume listener hears a sound from source at: lowered when source is on another storey.
/proc/storey_sound_volume(atom/listener, atom/source, vol)
	if (storey_out_of_reach(listener, source))
		return vol * STOREY_SOUND_THROUGH_FLOOR
	return vol

/// Returns message as listener hears speaker say it: muffled through a floor.
/proc/storey_heard_words(atom/listener, atom/speaker, message)
	if (storey_out_of_reach(listener, speaker))
		return stars(message)
	return message

/// Removes from L everyone on another storey than speaker; returns L.
/proc/storey_same_floor_only(list/L, atom/speaker)
	if (!length(loft_pieces))
		return L
	for (var/atom/A in L)
		if (storey_out_of_reach(A, speaker))
			L -= A
	return L

#undef STOREY_SOUND_THROUGH_FLOOR
