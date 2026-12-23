// The ride of a lift through storeys (storey_lifts.dm), as players see it.
//
// The car and what is on it stand on the storey they leave until the ride is nearly over, and on the other from then on. Each of
// them is drawn on its way by a storey_climb of its own (storey_climbing.dm): one part up to that moment and another for the rest
// of the way, or one back when the ride is given up. Every part starts from where the last one has got to, so nothing jumps.
//
// A tilted view raises them all the way (free_view/riding.dm). The flat map can't show height, and only has them drift a little the
// way they go (pixel_z), out of the one storey and into the other. A tilted view takes that off its pictures again: see drift_end.

#define LIFT_RIDE_LAST 10 // most deciseconds of a ride that are still to come once the car is on its new storey
#define LIFT_RIDE_EASE 4 // deciseconds it takes to get up speed, and again to stop
#define LIFT_RIDE_KEEP 10 // most deciseconds from the end of the first part to what follows it
#define LIFT_RIDE_FADE 2.5 // deciseconds the car takes to fade out or in for players who see only one of the two storeys
#define LIFT_RIDE_UNDER 10 // pixels that a player is still, or already, under a floor when it fades in or away for them
// Parts of a ride.
#define LIFT_RIDE_LEAVES 1
#define LIFT_RIDE_ARRIVES 2
#define LIFT_RIDE_RETURNS 3

/datum/storey_climb/lift
	through = TRUE
	var/part = LIFT_RIDE_LEAVES
	var/length = 0 // deciseconds the whole ride takes,
	var/split = 0 // and how many of them the first part does
	var/drift_end = 0 // how far off its rest the flat map leaves the thing at the end of this part, in pixels up
	LAZY_VAR(/mob/living, rider)  // whose ride it is, if it is somebody's: they can take a step meanwhile
	var/list/keys = null // see fade_keys()
	var/list/floors_up = null // when this part takes it up past each storey on the way
	// Each point of path has one more number: how many pixels up from its rest the flat map shows the thing.

/// Returns how many deciseconds of a ride that takes time are left when the car is put on its new storey.
/proc/lift_ride_last(time)
	return min(time / 2, LIFT_RIDE_LAST)

/// Returns how much of its way a car that takes time for it has behind it after gone deciseconds: it gets up speed, keeps it, and slows down again.
/proc/lift_ride_share(gone, time)
	var/ease = min(LIFT_RIDE_EASE, time / 3)
	var/pace = 1 / (time - ease)
	if (gone < ease)
		return pace * gone * gone / (2 * ease)
	if (gone > time - ease)
		return 1 - pace * (time - gone) * (time - gone) / (2 * ease)
	return pace * (gone - ease / 2)

/// Returns when a car that takes time for its way has this share of it behind it.
/proc/lift_ride_when(share, time)
	var/ease = min(LIFT_RIDE_EASE, time / 3)
	var/slow = ease / (2 * (time - ease)) // its share of getting up speed, or of slowing down
	if (share < slow)
		return ease * sqrt(share / slow)
	if (share > 1 - slow)
		return time - ease * sqrt((1 - share) / slow)
	return share * (time - ease) + ease / 2

/// Returns the ride that A is drawn in now, or null.
/proc/lift_ride_of(atom/movable/A)
	var/datum/storey_climb/lift/ride = A.storey_climb_now()
	return istype(ride) ? ride : null

/// Returns a new part of the ride that A goes on with from before, or begins, with no way laid out yet.
/proc/lift_ride_part(atom/movable/A, part, datum/storey_climb/lift/before)
	var/datum/storey_climb/lift/C = new
	C.part = part
	C.started = world.time
	SET_LAZY_ON(C, rider, isliving(A) ? A : null)
	if (before)
		C.faded_before = before.faded
		C.from_storey = before.from_storey
		C.to_storey = before.to_storey
		C.length = before.length
		C.split = before.split
	return C

/// Has A, which stands on storey from, be drawn riding to storey to_ over the first deciseconds split of length, and returns that part of the ride. drift: how many pixels up the flat map moves it meanwhile.
/proc/lift_ride_leave(atom/movable/A, from, to_, length, split, drift)
	var/datum/storey_climb/lift/before = lift_ride_of(A)
	var/list/now = before ? before.at() : list(0, 0, 0, 0)
	var/datum/storey_climb/lift/C = lift_ride_part(A, LIFT_RIDE_LEAVES, before)
	C.from_storey = from
	C.to_storey = to_
	C.length = length
	C.split = split
	C.lay(0, split, now[3], (to_ - from) * TILT_STOREY * lift_ride_share(split, length), now[4], drift)
	C.time = split + LIFT_RIDE_KEEP
	C.keys = list(list(0, 1, 0), list(max(0.1, split - LIFT_RIDE_FADE), 1, 0), list(split, 0, 0), list(C.time - world.tick_lag, 0, 0), list(C.time, 1, 0))
	A.storey_climb = C
	return C

/// Has A, which the car has just taken to storey to_, be drawn on the rest of its way there. before: the part of the ride it was in until then, if it was in one. drift: how many pixels up from its rest the flat map has it begin.
/proc/lift_ride_arrive(atom/movable/A, datum/storey_climb/lift/before, from, to_, length, split, drift)
	var/list/now = before ? before.at() : list(0, 0, 0, 0)
	var/datum/storey_climb/lift/C = lift_ride_part(A, LIFT_RIDE_ARRIVES, before)
	C.from_storey = from
	C.to_storey = to_
	C.length = length
	C.split = split
	C.lay(split, length, now[3] - (to_ - from) * TILT_STOREY, 0, drift, 0)
	C.time = length - split
	C.keys = list(list(0, 0, 0), list(min(C.time, LIFT_RIDE_FADE), 1, 0))
	A.storey_climb = C

/// Lets A, whose ride is given up or which has got off, down to where it stands in time deciseconds. drifts: the flat map has it settle as well, and not at once.
/proc/lift_ride_return(atom/movable/A, time, drifts = TRUE)
	var/datum/storey_climb/lift/before = lift_ride_of(A)
	if (!before)
		return
	var/list/now = before.at()
	var/datum/storey_climb/lift/C = lift_ride_part(A, LIFT_RIDE_RETURNS, before)
	C.time = time
	C.path = list(list(0, 0, 0, now[3], drifts ? now[4] : 0), list(time, 0, 0, 0, 0))
	C.keys = list(list(0, before.opaque(), 0), list(time, 1, 0))
	C.to_storey = before.stands_on()
	A.storey_climb = C

/// Lays out this part of the ride, from first deciseconds after the start of the whole to last: up runs from low to high, and what the flat map shows from drift to drift_to.
/datum/storey_climb/lift/proc/lay(first, last, low, high, drift, drift_to)
	var/ease = min(LIFT_RIDE_EASE, length / 3)
	var/list/moments = list(first)
	for (var/when in list(ease / 2, ease, length - ease, length - ease / 2))
		if (when > first + 0.1 && when < last - 0.1)
			moments += when
	moments += last
	var/before = lift_ride_share(first, length)
	var/whole = lift_ride_share(last, length) - before
	floors_up = list()
	for (var/floor = TILT_STOREY, floor < high, floor += TILT_STOREY)
		if (floor <= low)
			continue
		var/when = lift_ride_when(before + whole * (floor - low) / (high - low), length)
		if (when > last - 1)
			break // the car is on its new storey by then
		floors_up += when - first
		moments |= list(when, when + world.tick_lag)
	moments = sortTim(moments, /proc/cmp_numeric_asc)
	path = list()
	for (var/when in moments)
		var/share = (lift_ride_share(when, length) - before) / whole
		path += list(list(when - first, 0, 0, low + (high - low) * share, drift + (drift_to - drift) * share))
	drift_end = drift_to

/// Returns the step its rider is drawn in as list(pixels east and north off their place at the start, when that was, how long it takes), or null.
/datum/storey_climb/lift/proc/step_now()
	var/list/S = rider ? rider.straight_slide : null
	return S && world.time < S[3] + S[4] ? S : null

/// Returns the same as on stairs, and then how many pixels up the flat map has the thing now, and has it at the end of this part.
/datum/storey_climb/lift/at(later = 0)
	var/when = world.time - started + later
	var/list/last = path[1]
	var/up = null
	var/drift = 0
	for (var/k = 2 to path.len)
		var/list/next = path[k]
		if (when < next[1])
			var/share = max(0, (when - last[1]) / (next[1] - last[1]))
			up = last[4] + (next[4] - last[4]) * share
			drift = last[5] + (next[5] - last[5]) * share
			break
		last = next
	if (isnull(up)) // it waits there for what follows
		up = last[4]
		drift = last[5]
	var/list/S = step_now()
	var/left = S ? clamp(1 - (world.time + later - S[3]) / S[4], 0, 1) : 0
	return list(left ? S[1] * left : 0, left ? S[2] * left : 0, up, drift, drift_end)

/datum/storey_climb/lift/steps_left(settle = FALSE)
	var/gone = world.time - started
	var/list/moments = list()
	for (var/list/point as anything in path)
		if (point[1] > gone)
			moments += point[1] - gone
	var/list/S = step_now()
	if (S)
		moments += S[3] + S[4] - world.time
	if (settle && length(floors_up)) // its pictures end on their own layers
		moments += list(time - gone, time - gone + world.tick_lag)
	return free_view_steps(moments)

/datum/storey_climb/lift/view_left(later = 0)
	var/list/now = at(later)
	return now[3]

/datum/storey_climb/lift/stands_on()
	return part == LIFT_RIDE_LEAVES ? from_storey : to_storey

/// Returns the storey at the other end of the way, or null when it doesn't go there.
/datum/storey_climb/lift/proc/other_storey()
	return part == LIFT_RIDE_LEAVES ? to_storey : part == LIFT_RIDE_ARRIVES ? from_storey : null

/// Returns the storey a player on it is shown: the one they pass. On the way down the floor over them would hide them, and on the way up there would be nothing round them.
/datum/storey_climb/lift/seen_from()
	. = stands_on()
	if (part != LIFT_RIDE_LEAVES)
		return
	var/list/now = at()
	return clamp(. + round((now[3] + LIFT_RIDE_UNDER) / TILT_STOREY), min(from_storey, to_storey), max(from_storey, to_storey))

/// Returns whether it is the last part of a ride, on the storey that leads to.
/datum/storey_climb/lift/proc/arrives()
	return part == LIFT_RIDE_ARRIVES

/datum/storey_climb/lift/order_storey(when)
	. = 0 // the shaft is open, and nothing in it comes between
	for (var/pass in floors_up)
		if (when > pass + 0.01)
			. += TILT_LEVEL // over the floor it has come past

/datum/storey_climb/lift/fade_keys(out = TRUE, in_ = TRUE)
	return in_ ? keys : list(list(0, 0, 0), list(time - world.tick_lag, 0, 0), list(time, 1, 0))

/// Returns how opaque it is now for players who see only one of the two storeys, from 0 to 1.
/datum/storey_climb/lift/proc/opaque()
	var/gone = world.time - started
	var/list/last = keys[1]
	for (var/k = 2 to keys.len)
		var/list/next = keys[k]
		if (gone < next[1])
			return last[2] + (next[2] - last[2]) * (gone - last[1]) / (next[1] - last[1])
		last = next
	return last[2]

/// Slides thing (a part of the ride, or the client of a rider) over the flat map by this part of it, from base, where it rests.
/datum/storey_climb/lift/proc/slide(thing, base = 0)
	var/list/now = at()
	thing:pixel_z = base + now[4]
	var/last = world.time - started
	var/begun = FALSE
	for (var/list/point as anything in path)
		if (point[1] <= last)
			continue
		if (begun)
			animate(pixel_z = base + point[5], time = point[1] - last)
		else
			animate(thing, pixel_z = base + point[5], time = point[1] - last)
		begun = TRUE
		last = point[1]

/// Notes that its rider is drawn in a step from now on, which takes the place of what the flat map showed.
/datum/storey_climb/lift/proc/stepped()
	drift_end = 0
	for (var/list/point as anything in path)
		point[5] = 0

/// Has every tilted view near this lift draw parts, which have just begun a part of their ride. arrived: the car has been put on another storey.
/obj/structure/lift_platform/proc/storey_ride_show(list/parts, arrived = FALSE)
	var/turf/T = get_turf(src)
	var/list/views = list()
	for (var/client/C in clients)
		var/turf/there = get_turf(C.eye)
		if (C.free_view && C.view_squash != 1 && there && T && there.z == T.z && get_dist(T, there) <= BODY_MOTION_WATCH_RANGE)
			views += C.free_view
	if (!views.len)
		return
	if (arrived)
		creature_depth_update() // who sees the riders only now has no picture of them yet
	for (var/datum/free_view/V as anything in views)
		V.ride_look(T, parts, arrived)

#undef LIFT_RIDE_LAST
#undef LIFT_RIDE_EASE
#undef LIFT_RIDE_KEEP
#undef LIFT_RIDE_FADE
#undef LIFT_RIDE_UNDER
#undef LIFT_RIDE_LEAVES
#undef LIFT_RIDE_ARRIVES
#undef LIFT_RIDE_RETURNS
