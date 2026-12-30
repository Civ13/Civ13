// The dead of an Outbreak world. Nearly all of them are a number.
//
// The county gives every square of ground how many it starts with
// (/datum/ground_source/outbreak/proc/dead_in()), from the seed. What happened
// since is kept as a difference for each square it happened on (moved), so a
// county with a hundred thousand of the dead costs nothing until somebody
// walks into them.
//
// Around people the numbers turn into mobs (walker.dm), out of sight, and turn
// back into the number of the square they stand on when everybody has gone.
// Someone who died and rose is remembered one by one (risen), with what they
// carry.

/// Tiles from a person within which the dead stand for real, and beyond which they are a number again.
#define DEAD_NEAR 28
#define DEAD_FAR 44
/// None appears nearer than this, or than DEAD_HIDDEN where nobody can see the spot.
#define DEAD_UNSEEN 15
#define DEAD_HIDDEN 7
/// The most that stand for real at once, for the whole county and around one person.
#define DEAD_MOST 300
#define DEAD_MOST_EACH 45
/// The most made in one pass.
#define DEAD_A_PASS 6

/datum/outbreak_dead
	should_save = FALSE
	var/datum/outbreak/world_state
	var/datum/ground_source/outbreak/county
	/// "cx,cy" -> how many more (or fewer) than the seed says are on that square now.
	var/list/moved = list()
	/// Every walker that stands for real.
	var/list/walkers = list()
	/// Records of people who rose, while they are not in the world: list("x", "y", "name", "outfit", "build", "face", "parts", "things").
	var/list/risen = list()
	/// Living people the dead may notice, as of the last pass.
	var/list/people = list()
	/// Person -> list(x, y) at the last pass, to tell who walks.
	var/list/stood = list()
	/// Set to keep new ones from appearing (tests).
	var/still = FALSE
	var/killed = 0
	/// Where the last pass over the walkers stopped.
	var/turn = 0

/datum/outbreak_dead/New(datum/outbreak/O)
	world_state = O
	county = streamed_ground.source

/// Returns what the world's record keeps of the dead. Those standing for real count for the square they are on.
/datum/outbreak_dead/proc/record()
	var/list/now
	if (streamed_ground?.sidecar_open)
		now = streamed_ground.sidecar_dead_deltas_dump()
		for (var/key in moved)
			add_to(now, key, moved[key])
	else
		now = moved.Copy()
	var/list/names = risen.Copy()
	for (var/mob/living/simple_animal/hostile/human/zombie/walker/Z as anything in walkers)
		if (QDELETED(Z) || Z.stat == DEAD || !isturf(Z.loc))
			continue
		if (Z.once)
			names += list(risen_record(Z))
		else
			add_to(now, square_key(streamed_ground.world_x(Z), streamed_ground.world_y(Z)), 1)
	return list("moved" = now, "risen" = names, "killed" = killed)

/// Takes the dead of a world's record.
/datum/outbreak_dead/proc/read(list/record)
	if (islist(record?["moved"]))
		if (streamed_ground?.sidecar_open)
			streamed_ground.sidecar_dead_deltas_load(record["moved"])
			moved = list()
		else
			moved = record["moved"]
	if (islist(record?["risen"]))
		risen = record["risen"]
	killed = record?["killed"] || 0

/datum/outbreak_dead/proc/square_key(x, y)
	return "[round((x - 1) / GROUND_SQUARE)],[round((y - 1) / GROUND_SQUARE)]"

/datum/outbreak_dead/proc/add_to(list/counts, key, amount)
	counts[key] += amount
	if (!counts[key])
		counts -= key

/// Returns the signed dead-count delta for square cx, cy from the 64-bit sidecar or pure-DM moved list.
/datum/outbreak_dead/proc/delta_at(cx, cy)
	if (streamed_ground?.sidecar_open)
		var/d = streamed_ground.sidecar_get_dead_delta(cx, cy)
		if (moved.len)
			d += moved["[cx],[cy]"]
		return d
	return moved["[cx],[cy]"] || 0

/// Adds signed amount to the dead-count delta of square cx, cy (offloaded to 64-bit sidecar when open).
/datum/outbreak_dead/proc/add_delta(cx, cy, amount)
	if (!amount)
		return
	if (streamed_ground?.sidecar_open)
		streamed_ground.sidecar_add_dead_delta(cx, cy, amount)
		return
	add_to(moved, "[cx],[cy]", amount)

/// Returns how many of the dead are on square cx, cy, not counting those who stand there for real.
/datum/outbreak_dead/proc/count(cx, cy)
	// Round a home the dead do not grow in number.
	var/key = "[cx],[cy]"
	var/share = home_on(key) ? world_state.settings.numbers : world_state.dead_share()
	return max(0, round(county.dead_in(cx, cy) * share + 0.5) + delta_at(cx, cy))

/// One pass: who is there to notice, who appears and who goes.
/datum/outbreak_dead/proc/work()
	look_for_people()
	put_back()
	if (!still)
		bring_out()
	if (world.time > next_roam)
		next_roam = world.time + 40 SECONDS
		roam() // hordes.dm
	come_back()

/// Notes the living, and lets the dead hear those who walk.
/datum/outbreak_dead/proc/look_for_people()
	people = list()
	var/list/standing = list()
	for (var/mob/living/human/H in human_mob_list)
		if (H.stat == DEAD || QDELETED(H) || !(H.client || H.zombie_horde_anchor || world_state.present[station_owner_key(H)] == H))
			continue
		var/turf/T = get_turf(H)
		if (!T || T.z != streamed_ground.z || H.taken_by_rope())
			continue
		people += H
		var/wx = streamed_ground.world_x(T)
		var/wy = streamed_ground.world_y(T)
		standing[H] = list(wx, wy)
		var/list/before = stood[H]
		if (before && (before[1] != wx || before[2] != wy))
			var/reach = walk_noise(H)
			if (reach)
				noise(T, reach, H)
	stood = standing

/// Returns how far, in tiles, the dead hear H walk.
/datum/outbreak_dead/proc/walk_noise(mob/living/human/H)
	. = 4
	switch (H.m_intent)
		if ("stealth", "proning")
			. = 1
			// Creeping past one of them is how one learns it.
			if (H.survivor?.seen_dead)
				H.outbreak_practise("sneaking", 0.12)
		if ("run")
			. = H.sprinting ? 9 : 6
	if (!H.survivor)
		return
	if (H.survivor.has("Light on their feet"))
		. *= 0.5
	else if (H.survivor.has("Clumsy"))
		. *= 1.5
	. = round(. * (1 - 0.04 * H.outbreak_level("sneaking")), 1)

/// Turns walkers nobody is near back into a number.
/datum/outbreak_dead/proc/put_back()
	for (var/mob/living/simple_animal/hostile/human/zombie/walker/Z as anything in walkers)
		if (QDELETED(Z) || Z.stat == DEAD)
			walkers -= Z
			continue
		var/near = FALSE
		for (var/mob/living/human/H as anything in people)
			if (get_dist(H, Z) <= DEAD_FAR)
				near = TRUE
				break
		if (!near && !Z.pulledby)
			fold(Z)

/// Takes a walker out of the world and counts it where it stood.
/datum/outbreak_dead/proc/fold(mob/living/simple_animal/hostile/human/zombie/walker/Z)
	if (Z.once)
		risen += list(risen_record(Z))
	else
		add_delta(round((streamed_ground.world_x(Z) - 1) / GROUND_SQUARE), round((streamed_ground.world_y(Z) - 1) / GROUND_SQUARE), 1)
	walkers -= Z
	qdel(Z)

/// Puts the dead of the squares around people in place, out of their sight.
/datum/outbreak_dead/proc/bring_out()
	var/made = 0
	for (var/mob/living/human/H in shuffle(people))
		if (made >= DEAD_A_PASS || walkers.len >= DEAD_MOST)
			return
		var/around = 0
		for (var/atom/Z as anything in walkers)
			if (get_dist(Z, H) <= DEAD_NEAR)
				around++
		if (around >= DEAD_MOST_EACH)
			continue
		var/turf/T = get_turf(H)
		var/wx = streamed_ground.world_x(T)
		var/wy = streamed_ground.world_y(T)
		var/list/squares = list()
		for (var/cx = max(0, round((wx - 1 - DEAD_NEAR) / GROUND_SQUARE)) to min(streamed_ground.width / GROUND_SQUARE - 1, round((wx - 1 + DEAD_NEAR) / GROUND_SQUARE)))
			for (var/cy = max(0, round((wy - 1 - DEAD_NEAR) / GROUND_SQUARE)) to min(streamed_ground.height / GROUND_SQUARE - 1, round((wy - 1 + DEAD_NEAR) / GROUND_SQUARE)))
				var/here = count(cx, cy)
				if (here && streamed_ground.squares["[cx],[cy]"]?:ready)
					squares["[cx],[cy]"] = here
		for (var/attempt in 1 to 3)
			if (!squares.len || made >= DEAD_A_PASS)
				break
			var/key = pickweight(squares)
			var/turf/spot = spot_in(key, H)
			if (!spot)
				continue
			squares -= key
			var/comma = findtext(key, ",")
			add_delta(text2num(copytext(key, 1, comma)), text2num(copytext(key, comma + 1)), -1)
			made += 1 + bring_horde(make(spot, prob(40)), key) // hordes.dm
	bring_risen()

/// Returns a free tile of square key near H that nobody can see, or null.
/datum/outbreak_dead/proc/spot_in(key, mob/living/human/H)
	var/datum/ground_square/S = streamed_ground.squares[key]
	for (var/attempt in 1 to 6)
		var/dx = rand(0, GROUND_SQUARE - 1)
		var/dy = rand(0, GROUND_SQUARE - 1)
		var/turf/T = locate(S.left() + dx, S.bottom() + dy, streamed_ground.z)
		if (get_dist(T, H) <= DEAD_NEAR && unseen(T) && !world_state.turf_blocked(T) && !streamed_ground.home_at(S.world_left() + dx, S.world_bottom() + dy))
			return T
	return null

/// Returns TRUE when nobody is close enough to T to see somebody appear on it, also from a window upstairs.
/datum/outbreak_dead/proc/unseen(turf/T)
	for (var/mob/living/human/H as anything in people)
		var/far = get_dist(T, H)
		if (far < DEAD_HIDDEN || (far < DEAD_UNSEEN && (storey_of(H) ? los_between_storeys(H, T, 1.5) : outbreak_sees(get_turf(H), T))))
			return FALSE
	return TRUE

/// Makes one of the dead on T, dressed for the place, on the upper floor there when it is asked for and has room.
/datum/outbreak_dead/proc/make(turf/T, upstairs = FALSE)
	var/mob/living/simple_animal/hostile/human/zombie/walker/Z = new(T)
	Z.dress(county.outfit_at(streamed_ground.world_x(T), streamed_ground.world_y(T), Z.look))
	if (prob(2))
		var/path = pick(/obj/item/weapon/material/kitchen/utensil/knife, /obj/item/weapon/material/kitchen/utensil/knife/butcher, /obj/item/weapon/screwdriver, /obj/item/weapon/material/hatchet)
		new path(Z)
	if (upstairs)
		Z.start_upstairs()
	return Z

/// Lets one of the dead who was shut in O fall out as it is first opened, now and then.
/datum/outbreak_dead/proc/shut_in(obj/structure/closet/O)
	if (still || !istype(O) || !isturf(O.loc) || istype(O, /obj/structure/closet/crate) || istype(O, /obj/structure/closet/fridge) || istype(O, /obj/structure/closet/cabinet/first_aid) || !prob(2))
		return
	var/turf/T = O.loc
	var/cx = round((streamed_ground.world_x(T) - 1) / GROUND_SQUARE)
	var/cy = round((streamed_ground.world_y(T) - 1) / GROUND_SQUARE)
	if (count(cx, cy) < 1)
		return
	add_delta(cx, cy, -1)
	var/mob/living/simple_animal/hostile/human/zombie/walker/Z = make(T, O.storey_fitting == 1)
	Z.set_pose(WALKER_DOWN, 15)
	Z.visible_message(SPAN_DANGER("[Z] falls out of \the [O]!"))

/// Brings one of the dead near H when none stands there, out of sight, and sends it their way. Returns it, or null.
/datum/outbreak_dead/proc/bring_one(mob/living/human/H)
	var/turf/T = get_turf(H)
	if (still || !T || T.z != streamed_ground.z)
		return null
	for (var/atom/Z as anything in walkers)
		if (get_dist(Z, H) <= DEAD_UNSEEN + 5)
			return null
	for (var/attempt in 1 to 60)
		var/turf/spot = locate(T.x + rand(-DEAD_UNSEEN - 5, DEAD_UNSEEN + 5), T.y + rand(-DEAD_UNSEEN - 5, DEAD_UNSEEN + 5), T.z)
		// In the open: one shut in a room would never get here.
		if (!spot || streamed_ground.is_filler(spot) || istype(spot.loc, /area/caribbean/outbreak/indoors) || !unseen(spot) || world_state.turf_blocked(spot))
			continue
		var/mob/living/simple_animal/hostile/human/zombie/walker/Z = make(spot)
		Z.pose = WALKER_STANDING
		Z.draw_pose()
		Z.hear(T, DEAD_NEAR)
		return Z
	return null

// ---------------------------------------------------------------- noise

/// Lets the dead within reach tiles of T hear something. by is who made it, whom they do not mistake for one of their own.
/datum/outbreak_dead/proc/noise(turf/T, reach, atom/by = null)
	if (!T || T.z != streamed_ground.z || istype(by, /mob/living/simple_animal/hostile/human/zombie))
		return
	note_noise(T, reach)
	world_state.note_loud(T, reach)
	if (reach >= LESSON_LOUD && ismob(by))
		tutorial_event_for(by, "dead_noise") // lessons.dm
	var/ears = 1
	switch (world_state.settings.hearing)
		if ("poor")
			ears = 0.6
		if ("pinpoint")
			ears = 1.6
	reach *= ears * outbreak_hush(T)
	var/storey = by ? storey_of(by) : 0
	for (var/mob/living/simple_animal/hostile/human/zombie/walker/Z as anything in walkers)
		if (get_dist(Z, T) <= reach)
			Z.hear(T, reach, storey)
	if (reach > DEAD_NEAR)
		call_from_afar(T, reach)

/// Moves part of the dead that are only a number one square nearer to a loud noise at T.
/datum/outbreak_dead/proc/call_from_afar(turf/T, reach)
	var/x = round((streamed_ground.world_x(T) - 1) / GROUND_SQUARE)
	var/y = round((streamed_ground.world_y(T) - 1) / GROUND_SQUARE)
	var/rings = min(12, round(reach / GROUND_SQUARE) + 1)
	if (streamed_ground?.sidecar_open && outbreak_shim_has_batch && !moved.len)
		var/max_cx = streamed_ground.width / GROUND_SQUARE
		var/max_cy = streamed_ground.height / GROUND_SQUARE
		var/base_share = world_state.dead_share()
		var/home_share = world_state.settings.numbers
		var/list/triples = list()
		// Nearest ring first so nobody is moved twice; sidecar updates dead_moved in 1 RPC.
		for (var/ring in 1 to rings)
			for (var/cx in max(0, x - ring) to min(max_cx - 1, x + ring))
				for (var/cy in max(0, y - ring) to min(max_cy - 1, y + ring))
					if (max(abs(cx - x), abs(cy - y)) != ring)
						continue
					var/nx = cx + sign(x - cx)
					var/ny = cy + sign(y - cy)
					if (nx < 0 || ny < 0 || nx >= max_cx || ny >= max_cy)
						continue
					var/share = home_on("[cx],[cy]") ? home_share : base_share
					var/base_cnt = max(0, round(county.dead_in(cx, cy) * share + 0.5))
					triples += cx
					triples += cy
					triples += base_cnt
		if (triples.len)
			streamed_ground.sidecar_horde_pull_deltas(x, y, rings, 300, rand(1, 16777215), triples)
		return
	// The nearest first, so that nobody is moved twice.
	for (var/ring in 1 to rings)
		for (var/cx in x - ring to x + ring)
			for (var/cy in y - ring to y + ring)
				if (max(abs(cx - x), abs(cy - y)) == ring)
					shift(cx, cy, sign(x - cx), sign(y - cy), 0.3)

/// Moves a share of the dead on square cx, cy, those who are only a number, one square over. Returns how many went.
/datum/outbreak_dead/proc/shift(cx, cy, dx, dy, share)
	if (cx < 0 || cy < 0 || cx >= streamed_ground.width / GROUND_SQUARE || cy >= streamed_ground.height / GROUND_SQUARE)
		return 0
	if (cx + dx < 0 || cy + dy < 0 || cx + dx >= streamed_ground.width / GROUND_SQUARE || cy + dy >= streamed_ground.height / GROUND_SQUARE)
		return 0
	var/many = count(cx, cy) * share
	many = round(many) + prob((many - round(many)) * 100)
	if (many)
		add_delta(cx, cy, -many)
		add_delta(cx + dx, cy + dy, many)
	return many

// ---------------------------------------------------------------- those who rose

/// Returns Z, someone who died and rose, as a record.
/datum/outbreak_dead/proc/risen_record(mob/living/simple_animal/hostile/human/zombie/walker/Z)
	var/list/things = list()
	for (var/obj/item/I in Z)
		var/list/thing = region_travel_generic_capture(I, 0, null, null, REGION_TRAVEL_ROOT_GROUND)
		if (thing)
			things += list(thing)
	return list("x" = streamed_ground.world_x(Z), "y" = streamed_ground.world_y(Z), "storey" = storey_of(Z), "name" = Z.name, "outfit" = Z.outfit, "build" = Z.build, "face" = Z.face, "parts" = Z.bodyparts, "things" = things)

/// Puts those who rose back where they were left, once somebody comes near.
/datum/outbreak_dead/proc/bring_risen()
	for (var/list/record in risen)
		var/turf/T = streamed_ground.turf_at(record["x"], record["y"], FALSE)
		if (!T || !unseen(T) || streamed_ground.is_filler(T))
			continue
		for (var/mob/living/human/H as anything in people)
			if (get_dist(H, T) > DEAD_NEAR)
				continue
			risen -= list(record)
			var/mob/living/simple_animal/hostile/human/zombie/walker/Z = new(T)
			Z.once = TRUE
			Z.name = record["name"]
			if (record["face"])
				Z.build = record["build"]
				Z.face = record["face"]
				var/list/parts = record["parts"]
				Z.bodyparts = parts.Copy()
			Z.dress(record["outfit"])
			for (var/list/thing in record["things"])
				region_travel_generic_build(thing, Z)
			if (record["storey"] && Z.npc_loft_wake_on(record["storey"]))
				Z.draw_pose()
			break

// ---------------------------------------------------------------- what others call

/// Returns TRUE when nothing opaque lies between tiles A and B. For the dead: it asks no client and costs a step per tile.
/proc/outbreak_sees(turf/A, turf/B)
	if (!A || !B || A.z != B.z)
		return FALSE
	var/turf/T = A
	for (var/n in 1 to 40)
		T = get_step_towards(T, B)
		if (!T || T == B)
			return TRUE
		if (T.opacity || T.has_opaque_atom)
			return FALSE
	return FALSE

/// Tells the dead of an Outbreak world of a noise at source that carries reach tiles. Does nothing on any other map.
/proc/outbreak_noise(atom/source, reach)
	if (streamed_ground)
		outbreak()?.dead.noise(get_turf(source), reach, source)

/// Lets the dead hear a game sound: a loud one carries further.
/proc/outbreak_sound(atom/source, volume, extra)
	if (streamed_ground && volume >= 40)
		outbreak()?.dead.noise(get_turf(source), 3 + volume / 14 + extra / 2, source)

/// Runs the dead: they think and step here.
/process/outbreak_dead/setup()
	name = "outbreak dead"
	schedule_interval = 2
	start_delay = 6 SECONDS
	fires_at_gamestates = list(GAME_STATE_PLAYING, GAME_STATE_FINISHED)

/process/outbreak_dead/fire()
	outbreak()?.dead.step_all()

/// Lets every walker whose time has come act. Past two thirds of a tick the rest wait for the next pass.
/datum/outbreak_dead/proc/step_all()
	var/many = walkers.len
	for (var/n in 1 to many)
		turn = turn % many + 1
		var/mob/living/simple_animal/hostile/human/zombie/walker/Z = turn <= walkers.len ? walkers[turn] : null
		if (Z && Z.next_act <= world.time && !QDELETED(Z) && Z.stat != DEAD)
			Z.act()
			if (TICK_USAGE_REAL > 65)
				return

#undef DEAD_NEAR
#undef DEAD_FAR
#undef DEAD_UNSEEN
#undef DEAD_HIDDEN
#undef DEAD_MOST
#undef DEAD_MOST_EACH
#undef DEAD_A_PASS
