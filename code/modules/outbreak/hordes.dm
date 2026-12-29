// Hordes: the dead that walk together.
//
// Those who are only a number drift from square to square (roam()). Those who stand for real set out as a group: idle ones
// close to each other take one heading and one pace, and keep their places in the crowd. A square many of them stand on
// brings them out side by side, still going the way the horde drifted.

/// How many make a horde, and how far apart they may stand to set out together.
#define HORDE_LEAST 4
#define HORDE_REACH 8
/// How far one goes before it stands about again, in tiles.
#define HORDE_WAY 26
/// How long a square remembers which way a horde came onto it.
#define HORDE_MEMORY (2 MINUTES)
/// From how many on a square they are brought out together, and how many besides the first.
#define HORDE_CROWD 7
#define HORDE_TOGETHER 5

/datum/outbreak_dead
	/// When hordes drift next.
	var/next_roam = 0
	/// "cx,cy" -> list(dx, dy, world.time until it counts) for the squares a horde just drifted onto.
	var/list/drifts = list()

/mob/living/simple_animal/hostile/human/zombie/walker
	/// Deciseconds a step takes while it walks with others, or 0.
	var/tmp/horde_pace = 0

/// Lets a horde near each person drift a square, mostly to where people have been, and those who stand about set out together.
/datum/outbreak_dead/proc/roam()
	for (var/key in drifts)
		if (drifts[key][3] < world.time)
			drifts -= key
	for (var/mob/living/human/H as anything in people)
		var/turf/T = get_turf(H)
		if (!still && prob(70))
			set_out(T)
		var/cx = round((streamed_ground.world_x(T) - 1) / GROUND_SQUARE) + rand(-6, 6)
		var/cy = round((streamed_ground.world_y(T) - 1) / GROUND_SQUARE) + rand(-6, 6)
		if (cx < 0 || cy < 0 || count(cx, cy) < 3)
			continue
		var/list/way = horde_heading((cx + 0.5) * GROUND_SQUARE, (cy + 0.5) * GROUND_SQUARE)
		if (shift(cx, cy, way[1], way[2], 0.6))
			drifts["[cx + way[1]],[cy + way[2]]"] = list(way[1], way[2], world.time + HORDE_MEMORY)

/// Returns the way a horde at x, y goes as list(dx, dy), each -1, 0 or 1 and not both 0: half the time to where people have been.
/datum/outbreak_dead/proc/horde_heading(x, y)
	var/list/busy = prob(50) ? streamed_ground.hottest_near(x, y, 160) : null
	if (busy)
		var/dx = sign(round((busy[1] - 1) / GROUND_SQUARE) - round((x - 1) / GROUND_SQUARE))
		var/dy = sign(round((busy[2] - 1) / GROUND_SQUARE) - round((y - 1) / GROUND_SQUARE))
		if (dx || dy)
			return list(dx, dy)
	return pick(list(list(0, 1), list(1, 1), list(1, 0), list(1, -1), list(0, -1), list(-1, -1), list(-1, 0), list(-1, 1)))

/// Sends a group of the idle dead near T off together. Returns how many went.
/datum/outbreak_dead/proc/set_out(turf/T, list/way = null)
	var/list/idle = list()
	for (var/mob/living/simple_animal/hostile/human/zombie/walker/Z as anything in walkers)
		if (Z.may_set_out() && get_dist(Z, T) <= HORDE_WAY)
			idle += Z
	if (idle.len < HORDE_LEAST)
		return 0
	var/mob/living/simple_animal/hostile/human/zombie/walker/first = pick(idle)
	var/list/group = list()
	for (var/mob/living/simple_animal/hostile/human/zombie/walker/Z as anything in idle)
		if (get_dist(Z, first) <= HORDE_REACH)
			group += Z
	if (group.len < HORDE_LEAST)
		return 0
	walk_together(group, first, way || horde_heading(streamed_ground.world_x(first), streamed_ground.world_y(first)))
	return group.len

/// Gives everyone of group one pace and a goal the way list(dx, dy) from first, each keeping its place in the crowd.
/datum/outbreak_dead/proc/walk_together(list/group, atom/first, list/way)
	var/pace = 0
	for (var/mob/living/simple_animal/hostile/human/zombie/walker/Z as anything in group)
		pace = max(pace, Z.pace)
	var/min_gx = 2
	var/max_gx = world.maxx - 1
	var/min_gy = 2
	var/max_gy = world.maxy - 1
	if (streamed_ground?.use_bubble_atlas && streamed_ground.atlas && first.z == streamed_ground.z)
		var/datum/atlas_bubble/B = streamed_ground.atlas.bubble_at_phys_tile(first.x, first.y)
		if (B)
			min_gx = B.phys_cx1 * GROUND_SQUARE + 2
			max_gx = min(world.maxx - 1, (B.phys_cx2 + 1) * GROUND_SQUARE - 1)
			min_gy = B.phys_cy1 * GROUND_SQUARE + 2
			max_gy = min(world.maxy - 1, (B.phys_cy2 + 1) * GROUND_SQUARE - 1)
	for (var/mob/living/simple_animal/hostile/human/zombie/walker/Z as anything in group)
		Z.goal_x = clamp(first.x + way[1] * HORDE_WAY + clamp(Z.x - first.x, -5, 5), min_gx, max_gx)
		Z.goal_y = clamp(first.y + way[2] * HORDE_WAY + clamp(Z.y - first.y, -5, 5), min_gy, max_gy)
		Z.horde_pace = pace + 3
		Z.goal_until = world.time + HORDE_WAY * (pace + 3) * 1.5
		Z.next_act = world.time + rand(1, 12)

/// Returns TRUE for one that stands about in the open with nothing to go for.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/may_set_out()
	return stat == CONSCIOUS && pose == WALKER_STANDING && !prey && !pulledby && goal_until <= world.time && isturf(loc) && !storey_of(src) && !istype(loc.loc, /area/caribbean/outbreak/indoors)

/// Brings out the others of a horde beside one just made on spot of square key. Returns how many.
/datum/outbreak_dead/proc/bring_horde(mob/living/simple_animal/hostile/human/zombie/walker/first, key)
	. = 0
	var/list/group = list(first)
	var/comma = findtext(key, ",")
	var/cx = text2num(copytext(key, 1, comma))
	var/cy = text2num(copytext(key, comma + 1))
	var/inside = istype(first.loc.loc, /area/caribbean/outbreak/indoors)
	if (!inside && count(cx, cy) >= HORDE_CROWD)
		var/list/around = list()
		for (var/turf/T in range(3, first))
			around += T
		for (var/turf/T as anything in shuffle(around))
			if (. >= HORDE_TOGETHER || count(cx, cy) < 1)
				break
			if (T == first.loc || world_state.turf_blocked(T) || istype(T.loc, /area/caribbean/outbreak/indoors) || !unseen(T) || streamed_ground.home_at(streamed_ground.world_x(T), streamed_ground.world_y(T)))
				continue
			add_delta(cx, cy, -1)
			group += make(T)
			.++
	var/list/drift = drifts[key]
	if (drift && drift[3] >= world.time && !inside)
		walk_together(group, first, drift)

#undef HORDE_LEAST
#undef HORDE_REACH
#undef HORDE_WAY
#undef HORDE_MEMORY
#undef HORDE_CROWD
#undef HORDE_TOGETHER
