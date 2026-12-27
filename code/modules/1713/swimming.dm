// ============================================================
// Swimming in deep water (docs/river-flow.md, "Swimming")
// ------------------------------------------------------------
// A person may wade out of their depth and swim. Swimming tires: a swimmer
// stays afloat for about fifty seconds in calm water, less in a storm, and then
// goes under. Under the water they hold their breath for a few seconds more
// and can still reach the shallows, a boat or something that floats; after
// that they drown as anyone in deep water used to at once. Rest on land, in
// the shallows or on a deck brings the strength and the breath back. A lifejacket
// or a sealed diving suit floats its wearer and costs nothing.
//
// Swimming is a body skill (100 to 250). A better swimmer tires more slowly,
// moves faster through deep water, recovers sooner and holds their breath
// longer. It is learned by swimming: every stretch of new water crossed
// under your own power teaches a little, while someone is playing the
// character, and the first swim in each kind of water teaches more. Floating
// on the spot or paddling back and forth over the same few tiles teaches
// nothing. Mastering it pays Natural Science (learning_by_doing.dm).
//
// A dropped connection does not drown a swimmer: a player's body that lost
// its client treads water without tiring for two minutes, and is then washed
// up on the nearest shallows or shore, spent, instead of going under. At most
// once every ten minutes, and it also covers a body loaded into deep water.
//
// Only on the open-world maps (map.nomads): battle maps use deep water as
// their edge and keep it closed. People with nobody behind them keep out of
// deep water as before, so nobody walks into the sea on their own.
// ============================================================

#define SWIM_LIMIT 100 // tiredness at which a swimmer goes under
#define SWIM_EFFORT 2 // a life tick (one second) of calm water: 50 seconds afloat
#define SWIM_REST 4 // a life tick out of deep water: 25 seconds to recover
#define SWIM_SKILL_MIN 100
#define SWIM_SKILL_MAX 250
// Skill divides the cost of a step in deep water, never below this.
#define SWIM_STEP_FLOOR 8
// Training: one lesson per this many tiles not among the last few crossed.
#define SWIM_TRAIN_TILES 10
#define SWIM_RECENT_TILES 24
#define SWIM_TRAIN_GAIN 0.6 // a lesson (adaptStat): about an hour from 100 to 250
#define SWIM_ROUGH_TRAIN 1.5 // rain, snow or a storm sea teach more
#define SWIM_FIRST_GAIN 3 // the first swim in each kind of water...
#define SWIM_FIRST_EVERY (30 MINUTES) // ...at most this often
// Inactive players (client.inactivity, ds) learn nothing.
#define SWIM_TRAIN_IDLE 1200
// Breath: seconds held at skill 100, and the surface refill a second.
#define SWIM_BREATH_BASE 10
#define SWIM_BREATH_REFILL 3
// Extra effort a second for each point of a heavy suit's slowdown.
#define SWIM_SUIT_EFFORT 0.5
// A player's body with no client: how long it treads water, how often, and
// how far the sea carries it to the shallows afterwards.
#define SWIM_GRACE (2 MINUTES)
#define SWIM_GRACE_EVERY (10 MINUTES)
#define SWIM_WASH_RANGE 12
#define SWIM_WASH_COARSE_MAX 60
#define SWIM_WASH_COARSE_STEP 4
#define SWIM_CURRENT_MIN 0.02
#define SWIM_CURRENT_PULL_MAX 45
#define SWIM_CURRENT_EFFORT 5
#define SWIM_CURRENT_EFFORT_MAX 1.5

/mob/living/human
	var/tmp/swim_tiredness = 0
	var/tmp/swim_breath = -1 // seconds of held breath left; below 0 means full
	var/tmp/swim_under = FALSE // spent and holding their breath under the water
	var/tmp/list/swim_recent = null // the last few tiles crossed swimming
	var/tmp/swim_new_tiles = 0
	var/tmp/list/swim_kind_lessons = null // kind of water => world.time of its last first-swim lesson
	var/tmp/free_diving = FALSE // down on the seabed on a held breath (free_diving.dm)
	var/tmp/swim_grace_until = 0 // treading water for a lost connection until this world.time
	var/tmp/swim_grace_next = 0 // no new grace before this world.time

// Breath, the spent state and the training record start fresh after a load:
// swim_recent holds turfs, and none of it is worth keeping.
/mob/living/human/persistence_runtime_var(key)
	return (key in list("swim_breath", "swim_under", "swim_recent", "swim_new_tiles")) || ..()

// TRUE when this person may leave the shallows under their own power.
/mob/living/human/proc/can_swim_deep()
	if (!map || !map.nomads)
		return FALSE
	// A body treading water for a lost connection (below) stays afloat; asking
	// here never starts that grace, so an absent player's body on land keeps out.
	return client || agent_characters[src] || (swim_grace_until && world.time < swim_grace_until && swim_player_away()) ? TRUE : FALSE

// TRUE for a player's character whose player is not connected right now.
/mob/living/human/proc/swim_player_away()
	return !client && !agent_characters[src] && istext(persistence_owner_ckey) && length(persistence_owner_ckey)

// TRUE while this body treads water for a player who lost their connection.
// The grace starts on the first life tick such a body spends in deep water
// (swim_step), so it covers a logout, a crash and a body loaded there alike.
/mob/living/human/proc/swim_grace_step()
	if (client)
		swim_grace_until = 0
		return FALSE
	if (stat || !swim_player_away())
		return FALSE
	if (!swim_grace_until && world.time >= swim_grace_next)
		swim_grace_until = world.time + SWIM_GRACE
		swim_grace_next = world.time + SWIM_GRACE_EVERY
	return swim_grace_until && world.time < swim_grace_until

/// Returns TRUE when floor turf F is safe shallow water or shore to wash a disconnected swimmer onto.
/proc/swim_wash_turf_ok(turf/floor/F)
	if (!istype(F) || F.density || istype(F, /turf/floor/beach/water/deep))
		return FALSE
	if (flood_band_at(F) == FLOOD_BAND_DEEP || is_blocked_turf(F))
		return FALSE
	return TRUE

// The grace ran out with the player still away: the sea carries the body to
// the nearest shallows or shore, spent. Returns TRUE when it found one.
/mob/living/human/proc/swim_wash_ashore()
	var/turf/here = get_turf(src)
	if (!here)
		return FALSE
	var/turf/best = null
	var/best_dist = INFINITY
	var/hx = here.x
	var/hy = here.y
	var/hz = here.z
	// Expanding square rings up to SWIM_WASH_RANGE find the exact nearest shore
	// without allocating a full 60-tile turf list.
	for (var/r = 1, r <= SWIM_WASH_RANGE, r++)
		if (r * r >= best_dist)
			break
		var/x0 = max(1, hx - r)
		var/x1 = min(world.maxx, hx + r)
		var/ty_start = hy - r >= 1 ? hy - r + 1 : 1
		var/ty_end = hy + r <= world.maxy ? hy + r - 1 : world.maxy
		for (var/tx = x0, tx <= x1, tx++)
			if (hy - r >= 1)
				var/turf/floor/F = locate(tx, hy - r, hz)
				var/d = (tx - hx) * (tx - hx) + r * r
				if (d < best_dist && swim_wash_turf_ok(F))
					best = F
					best_dist = d
			if (hy + r <= world.maxy)
				var/turf/floor/F = locate(tx, hy + r, hz)
				var/d = (tx - hx) * (tx - hx) + r * r
				if (d < best_dist && swim_wash_turf_ok(F))
					best = F
					best_dist = d
		for (var/ty = ty_start, ty <= ty_end, ty++)
			if (hx - r >= 1)
				var/turf/floor/F = locate(hx - r, ty, hz)
				var/d = r * r + (ty - hy) * (ty - hy)
				if (d < best_dist && swim_wash_turf_ok(F))
					best = F
					best_dist = d
			if (hx + r <= world.maxx)
				var/turf/floor/F = locate(hx + r, ty, hz)
				var/d = r * r + (ty - hy) * (ty - hy)
				if (d < best_dist && swim_wash_turf_ok(F))
					best = F
					best_dist = d
	// Coarse perimeter search out to SWIM_WASH_COARSE_MAX if no shore lies within near range.
	if (!best)
		for (var/r = SWIM_WASH_RANGE + SWIM_WASH_COARSE_STEP, r <= SWIM_WASH_COARSE_MAX, r += SWIM_WASH_COARSE_STEP)
			var/x0 = max(1, hx - r)
			var/x1 = min(world.maxx, hx + r)
			var/ty_start = hy - r >= 1 ? hy - r + SWIM_WASH_COARSE_STEP : 1
			var/ty_end = hy + r <= world.maxy ? hy + r - SWIM_WASH_COARSE_STEP : world.maxy
			for (var/tx = x0, tx <= x1, tx += SWIM_WASH_COARSE_STEP)
				if (hy - r >= 1)
					var/turf/floor/F = locate(tx, hy - r, hz)
					var/d = (tx - hx) * (tx - hx) + r * r
					if (d < best_dist && swim_wash_turf_ok(F))
						best = F
						best_dist = d
				if (hy + r <= world.maxy)
					var/turf/floor/F = locate(tx, hy + r, hz)
					var/d = (tx - hx) * (tx - hx) + r * r
					if (d < best_dist && swim_wash_turf_ok(F))
						best = F
						best_dist = d
			for (var/ty = ty_start, ty <= ty_end, ty += SWIM_WASH_COARSE_STEP)
				if (hx - r >= 1)
					var/turf/floor/F = locate(hx - r, ty, hz)
					var/d = r * r + (ty - hy) * (ty - hy)
					if (d < best_dist && swim_wash_turf_ok(F))
						best = F
						best_dist = d
				if (hx + r <= world.maxx)
					var/turf/floor/F = locate(hx + r, ty, hz)
					var/d = r * r + (ty - hy) * (ty - hy)
					if (d < best_dist && swim_wash_turf_ok(F))
						best = F
						best_dist = d
			if (best)
				break
	if (!best)
		return FALSE
	if (buckled)
		buckled.unbuckle_mob()
	forceMove(best)
	swim_tiredness = SWIM_LIMIT - 1
	swim_under = FALSE
	log_game("Swimming: [persistence_owner_ckey]'s character [real_name] was washed ashore at ([best.x],[best.y],[best.z]) after their player lost connection in deep water.")
	return TRUE

// The swimming skill without mood, 100 to 250: thresholds never flicker.
/mob/living/human/proc/swimming_skill()
	ensure_late_stats()
	var/list/pair = islist(stats) ? stats["swimming"] : null
	var/value = (islist(pair) && isnum(pair[1])) ? pair[1] : SWIM_SKILL_MIN
	return clamp(value, SWIM_SKILL_MIN, SWIM_SKILL_MAX)

// Seconds of breath this swimmer can hold: 10 at 100 up to 60 at 250.
/mob/living/human/proc/swim_breath_max()
	return SWIM_BREATH_BASE + (swimming_skill() - SWIM_SKILL_MIN) / 3

// How hard the water here is to swim in, in tiredness a life tick, before skill.
/proc/swim_effort_at(turf/T)
	. = SWIM_EFFORT
	var/wind = weather_wind_at(T)
	if (wind >= 3)
		. += 2 // a storm sea: half the time afloat
	else if (weather_at(T) != WEATHER_NONE)
		. += 1

// This swimmer's effort here: skill divides it, a heavy suit adds to it.
/mob/living/human/proc/swim_effort_for(turf/T)
	. = swim_effort_at(T) * SWIM_SKILL_MIN / swimming_skill()
	if (istype(wear_suit, /obj/item/clothing) && wear_suit.slowdown > 0)
		. += wear_suit.slowdown * SWIM_SUIT_EFFORT

// TRUE where the swimming skill sets the step cost: open deep water.
/mob/living/human/proc/swim_skill_applies(turf/T)
	return istype(T, /turf/floor/beach/water/deep) && !T.iscovered() && !river_ford_at(T)

/// Returns TRUE when something laid over this water is walked on: a deck, bridge, dam walkway or a ship's frames. A boat or raft beside a swimmer is not.
/turf/proc/walkway_over_water()
	for (var/obj/covers/C in contents)
		return TRUE
	for (var/obj/structure/hydro_dam/HD in contents)
		return TRUE
	for (var/obj/structure/civ_generator/hydro_turbine/HT in contents)
		return TRUE
	for (var/obj/structure/vehicleparts/frame/ship/S in contents)
		return TRUE
	for (var/obj/structure/vehicleparts/axis/ship/SA in contents)
		return TRUE
	return FALSE

// The step cost of water F for this person, footwear included.
/mob/living/human/proc/water_step_delay(turf/floor/F)
	// On a deck, bridge or walkway over the water: an ordinary step on the planks, not a wade or a swim.
	if (F.walkway_over_water())
		return 0
	// Wading a low-water ford (flood_fords.dm).
	if (river_ford_at(F))
		return river_ford_step_delay() * footwear_terrain_mult(src, "wade")
	. = F.move_delay * footwear_terrain_mult(src, "wade")
	if (swim_skill_applies(F))
		// Never slower than an unskilled swimmer, never faster than the floor.
		. = min(., max(SWIM_STEP_FLOOR, . * SWIM_SKILL_MIN / swimming_skill()))

// The kind of water a swim is in, for the first-swim lesson.
/proc/swim_water_kind(turf/T)
	if (weather_wind_at(T) >= 3)
		return "storm"
	if (!istype(T, /turf/floor/beach/water))
		return "flood"
	var/turf/floor/beach/water/W = T
	return W.salty ? "sea" : "river"

// TRUE while someone is actually playing this character.
/mob/living/human/proc/swim_training_active()
	if (agent_characters[src])
		return TRUE
	return client && client.inactivity < SWIM_TRAIN_IDLE

// Lessons from a life tick afloat at T: new water crossed, and the first
// swim in a while in each kind of water. mult raises the lesson for harder
// water (an open-water dive).
/mob/living/human/proc/swim_train(turf/T, mult = 1)
	if (!T || !swim_training_active())
		return
	var/kind = swim_water_kind(T)
	if (!islist(swim_kind_lessons))
		swim_kind_lessons = list()
	var/last = swim_kind_lessons[kind]
	if (!isnum(last) || world.time - last >= SWIM_FIRST_EVERY)
		swim_kind_lessons[kind] = world.time
		adaptStat("swimming", SWIM_FIRST_GAIN, "water:[kind]")
	if (!islist(swim_recent))
		swim_recent = list()
	if (T in swim_recent)
		return
	swim_recent += T
	if (swim_recent.len > SWIM_RECENT_TILES)
		swim_recent.Cut(1, 2)
	if (++swim_new_tiles < SWIM_TRAIN_TILES)
		return
	swim_new_tiles = 0
	adaptStat("swimming", (swim_effort_at(T) > SWIM_EFFORT ? SWIM_TRAIN_GAIN * SWIM_ROUGH_TRAIN : SWIM_TRAIN_GAIN) * mult)

// A second afloat at T: ocean and tidal currents drift the swimmer and add
// modest effort when swimming against the set.
/// Applies ocean and tidal current drift to a swimming mob at T. Returns the extra effort it causes.
/mob/living/human/proc/swim_sea_current_step(turf/T)
	if (!sea_motion_on())
		return 0
	var/list/c = sea_current_at(T)
	if (!islist(c) || c.len < 2)
		return 0
	var/speed = sqrt(c[1] * c[1] + c[2] * c[2])
	if (speed < SWIM_CURRENT_MIN)
		return 0
	. = 0
	var/fx = (dir & EAST) ? 1 : ((dir & WEST) ? -1 : 0)
	var/fy = (dir & NORTH) ? 1 : ((dir & SOUTH) ? -1 : 0)
	if (fx && fy)
		fx *= 0.70710678
		fy *= 0.70710678
	var/against = -(fx * c[1] + fy * c[2])
	if (against > 0)
		. = min(SWIM_CURRENT_EFFORT_MAX, against * SWIM_CURRENT_EFFORT) * SWIM_SKILL_MIN / swimming_skill()
	var/pull = clamp(round(speed * 100), 1, SWIM_CURRENT_PULL_MAX)
	if (prob(pull) && !buckled && !pulledby)
		var/drift_dir = water_vector_dir(c[1], c[2])
		if (drift_dir)
			var/turf/dest = get_step(T, drift_dir)
			if (dest && sea_water_at(dest) && is_liquid_water(dest) && !dest.iscovered() && !dest.density)
				var/facing = dir
				step(src, drift_dir)
				dir = facing

// One life tick in open deep water without anything to float on. Returns
// TRUE while the swimmer is still afloat.
/mob/living/human/proc/swim_step(turf/T)
	if (!stat && swim_player_away())
		// Treading water for a lost connection costs nothing and teaches nothing.
		if (swim_grace_step())
			return TRUE
		// The grace has just run out: washed ashore rather than drowned.
		if (swim_grace_until)
			swim_grace_until = 0
			if (swim_wash_ashore())
				return TRUE
	if (stat || !can_swim_deep())
		return FALSE
	if (swim_under)
		return FALSE // spent: under until out of deep water
	var/before = swim_tiredness
	// Rip currents (rip_currents.dm) and ocean/tidal currents drag swimmers and tire them faster.
	var/rip_cost = swim_rip_step(T)
	var/sea_cost = loc == T ? swim_sea_current_step(T) : 0
	swim_tiredness = min(SWIM_LIMIT, swim_tiredness + swim_effort_for(T) + rip_cost + sea_cost)
	if (before < 50 && swim_tiredness >= 50)
		to_chat(src, SPAN_WARNING("Your arms and legs are tiring. You cannot swim much longer."))
	else if (before < 80 && swim_tiredness >= 80)
		to_chat(src, SPAN_DANGER("You are nearly spent. Reach the shallows or something that floats, now!"))
	if (swim_tiredness >= SWIM_LIMIT)
		return FALSE
	swim_refill_breath()
	swim_train(T)
	return TRUE

// A life tick spent and under the water. Returns TRUE while the held breath
// lasts, and FALSE once the swimmer is drowning.
/mob/living/human/proc/swim_hold_breath()
	if (stat || !can_swim_deep())
		return FALSE
	if (swim_breath < 0)
		swim_breath = swim_breath_max()
	if (!swim_under)
		swim_under = TRUE
		body_motion_sink()
		to_chat(src, SPAN_DANGER("You are spent and slip under the water. Hold your breath and reach the shallows or something that floats!"))
	swim_breath = max(0, swim_breath - 1)
	return swim_breath > 0

/mob/living/human/proc/swim_refill_breath()
	if (swim_breath < 0)
		return
	swim_breath += SWIM_BREATH_REFILL
	if (swim_breath >= swim_breath_max())
		swim_breath = -1

// A life tick anywhere else: breath and strength come back.
/mob/living/human/proc/swim_rest()
	swim_under = FALSE
	swim_refill_breath()
	if (swim_tiredness)
		swim_tiredness = max(0, swim_tiredness - SWIM_REST * swimming_skill() / SWIM_SKILL_MIN)

#undef SWIM_LIMIT
#undef SWIM_EFFORT
#undef SWIM_REST
#undef SWIM_SKILL_MIN
#undef SWIM_SKILL_MAX
#undef SWIM_STEP_FLOOR
#undef SWIM_TRAIN_TILES
#undef SWIM_RECENT_TILES
#undef SWIM_TRAIN_GAIN
#undef SWIM_ROUGH_TRAIN
#undef SWIM_FIRST_GAIN
#undef SWIM_FIRST_EVERY
#undef SWIM_TRAIN_IDLE
#undef SWIM_BREATH_BASE
#undef SWIM_BREATH_REFILL
#undef SWIM_SUIT_EFFORT
#undef SWIM_GRACE
#undef SWIM_GRACE_EVERY
#undef SWIM_WASH_RANGE
#undef SWIM_WASH_COARSE_MAX
#undef SWIM_WASH_COARSE_STEP
#undef SWIM_CURRENT_MIN
#undef SWIM_CURRENT_PULL_MAX
#undef SWIM_CURRENT_EFFORT
#undef SWIM_CURRENT_EFFORT_MAX
