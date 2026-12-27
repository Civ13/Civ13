// Hearing and sight of messages across storeys (loft_storeys.dm).
//
// The rule, after the header's "their steps on the boards are heard":
//   - Sounds carry through the floor: a sound made by something on another
//     storey is heard, at half volume (kept on purpose as sensory leakage).
//     Over a connector (open loft floor, stairs) nothing is between them, as
//     so it plays at full volume. A generic sound played at a turf is every
//     storey's. Footsteps carry their actual storey and become diffuse thuds
//     through boards, quieter for each closed floor.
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

/// Returns the fewest closed floors in a footstep's path, or -1 between unrelated airborne or submerged storeys.
/proc/storey_footstep_barriers(turf/source, from_storey, turf/listener, to_storey)
	if (!source || !listener || source.z != listener.z || from_storey == to_storey)
		return 0
	// These are separate locations carried by vehicles, not a thousand floors.
	if (from_storey == AIRCRAFT_SKY_STOREY || from_storey == SEA_DIVED_STOREY || to_storey == AIRCRAFT_SKY_STOREY || to_storey == SEA_DIVED_STOREY)
		return -1
	var/low = min(from_storey, to_storey)
	var/high = max(from_storey, to_storey)
	var/source_floors = 0
	var/listener_floors = 0
	for (var/s = low to high - 1)
		if (storey_footstep_floor_closed(source, s))
			source_floors++
		if (listener != source && storey_footstep_floor_closed(listener, s))
			listener_floors++
	return listener == source ? source_floors : min(source_floors, listener_floors)

/// Returns whether a floor or a shut stair lid blocks a footstep at this column.
/proc/storey_footstep_floor_closed(turf/T, storey)
	if (!storey_open_above(T, storey))
		return TRUE
	if (storey < 0)
		return FALSE
	var/obj/structure/loft_stairs/S = storey_stairs_to(T, storey + 1)
	var/obj/structure/simple_door/lid = storey_trapdoor_of(S)
	return lid && !lid.state

/// Returns muffled footstep loudness without positional audio: each barrier and horizontal distance reduce it.
/proc/storey_footstep_volume(volume, distance, floors)
	return round(volume * (STOREY_SOUND_THROUGH_FLOOR ** floors) / (1 + distance / 4))

/// TRUE when airborne or submerged vehicle storeys completely isolate listener and speaker.
/proc/storey_speech_isolated(atom/listener, atom/speaker)
	if (!listener || !speaker || listener == speaker)
		return FALSE
	var/sl = storey_of(listener)
	var/ss = storey_of(speaker)
	if (sl == ss)
		return FALSE
	return sl == AIRCRAFT_SKY_STOREY || sl == SEA_DIVED_STOREY || ss == AIRCRAFT_SKY_STOREY || ss == SEA_DIVED_STOREY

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
