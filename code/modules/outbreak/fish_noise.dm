// What a loud noise does for the next few minutes: the fish near it stay down.

/// Tiles a noise carries before fish mind it, how long they do, and the most noises kept.
#define LOUD_REACH 18
#define LOUD_FOR (2 MINUTES)
#define LOUD_KEPT 40

/datum/outbreak
	/// Loud noises of the last minutes, as list(x, y, tiles around, world.time it is forgotten).
	var/tmp/list/loud = list()

/// Notes a noise at T that carries reach tiles.
/datum/outbreak/proc/note_loud(turf/T, reach)
	if (reach < LOUD_REACH || !T)
		return
	for (var/list/noise as anything in loud)
		if (abs(noise[1] - T.x) <= 6 && abs(noise[2] - T.y) <= 6)
			noise[3] = max(noise[3], round(reach / 2))
			noise[4] = world.time + LOUD_FOR
			return
	loud += list(list(T.x, T.y, round(reach / 2), world.time + LOUD_FOR))
	if (loud.len > LOUD_KEPT)
		loud.Cut(1, 2)

/// Returns TRUE when a loud noise near T is not long past.
/datum/outbreak/proc/loud_near(turf/T)
	for (var/list/noise as anything in loud)
		if (world.time < noise[4] && abs(noise[1] - T.x) <= noise[3] && abs(noise[2] - T.y) <= noise[3])
			return TRUE
	return FALSE

#undef LOUD_REACH
#undef LOUD_FOR
#undef LOUD_KEPT
