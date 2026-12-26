// The flown landing: a crew takes a Kettle down by hand (docs/landing-party.md).
//
// The lander starts DESCENT_START metres up, sinking and drifting. One of the crew flies. They set how fast it should sink, and the
// engine holds that; they lean it to push it sideways. They are not told how high they are, how much fuel is left or what the ground
// is like. The others read that out, mark a place to land and lower the legs (descent_stations.dm). Someone alone gets everything.
//
// The craft holds the crew. It stands for the lander on the map: near the ground it follows it, and it is what the crew look from.
// What they see further up is drawn on their screens (descent_view.dm).

#define DESCENT_GRAVITY 3.71
#define DESCENT_THRUST_MOST 9
/// Seconds the engine takes to follow the throttle.
#define DESCENT_THRUST_LAG 0.6
#define DESCENT_LEAN_MOST 20
/// Degrees a second.
#define DESCENT_LEAN_RATE 28
/// How hard the engine works at a sink rate that is off, in metres a second squared for each metre a second.
#define DESCENT_SINK_HOLD 1.2
/// Tiles from the edge of the map where the guidance starts to push back.
#define DESCENT_EDGE 14
/// Metres up below which the craft follows the ground, so that the real map is ready when the picture of it fades.
#define DESCENT_FOLLOW 90
#define DESCENT_REACH 2
#define DESCENT_SLOPE_GOOD 1
#define DESCENT_SLOPE_POOR 2
/// Tiles round the place they came down where the hull may still settle.
#define DESCENT_SETTLE 16
#define DESCENT_SEATS 6
#define DESCENT_CALL_TIME 50
/// Hull panels a crash opens. The cargo has a patch kit for each.
#define DESCENT_HOLES 3

/obj/structure/descent_craft
	name = "Kettle lander"
	desc = "A Kettle on its way down."
	icon = null
	anchored = TRUE
	density = FALSE
	opacity = FALSE
	mouse_opacity = 0
	not_movable = TRUE
	not_disassemblable = TRUE
	flammable = FALSE
	sinkable = FALSE
	animate_movement = NO_STEPS
	should_save = FALSE
	var/phase = DESCENT_ORBIT
	/// Metres above the ground.
	var/height = DESCENT_START
	/// Metres a second downwards.
	var/sink = DESCENT_START_SINK
	/// The point of the ground under it, in tiles; a tile's middle is a whole number.
	var/ground_x = 0
	var/ground_y = 0
	var/drift_x = 0
	var/drift_y = 0
	/// Degrees it leans east and north.
	var/lean_x = 0
	var/lean_y = 0
	/// What the engine gives now, in metres a second squared.
	var/thrust = 0
	var/fuel = DESCENT_FUEL
	var/legs = FALSE
	/// The place in sink_rates() the pilot has set.
	var/sink_step = 1
	/// Which way the pilot leans it: -1, 0 or 1 east and north.
	var/push_x = 0
	var/push_y = 0
	/// The tile a caller marked, as list(x, y), or null.
	var/list/marked = null
	var/call_text = null
	var/tmp/call_until = 0
	/// How the landing went, once it is down.
	var/landed_as = 0
	var/tmp/mob/living/human/pilot = null // carried
	var/tmp/datum/habitat_ledger/cabin_air = null
	/// Crew member = what is on their screen.
	var/tmp/list/views = list()
	var/tmp/running = FALSE
	var/tmp/ticks = 0

/// Returns the sink rates a pilot can set, fastest first.
/obj/structure/descent_craft/proc/sink_rates()
	return list(30, 22, 16, 11, 7, 4, 2, 1, 0)

/obj/structure/descent_craft/New()
	..()
	ground_x = x
	ground_y = y
	sink_step = sink_rates().Find(DESCENT_START_SINK)
	var/way = rand(0, 359)
	drift_x = DESCENT_START_DRIFT * sin(way)
	drift_y = DESCENT_START_DRIFT * cos(way)

/obj/structure/descent_craft/Destroy()
	for (var/mob/M in views)
		qdel(views[M])
	views = list()
	pilot = null
	for (var/mob/living/M in contents)
		M.forceMove(get_turf(src))
		M.reset_view(null)
	return ..()

/// Returns the people aboard.
/obj/structure/descent_craft/proc/crew()
	. = list()
	for (var/mob/living/human/H in contents)
		. += H

/// Returns the people aboard who are awake and playing.
/obj/structure/descent_craft/proc/hands()
	. = list()
	for (var/mob/living/human/H in contents)
		if (H.client && H.stat == CONSCIOUS)
			. += H

/// Returns whether it has room for one more, with held seats kept for people on their way.
/obj/structure/descent_craft/proc/has_room(held = 0)
	return phase != DESCENT_DOWN && length(crew()) + held < DESCENT_SEATS

/obj/structure/descent_craft/sealed_cabin()
	if (!cabin_air)
		cabin_air = new /datum/habitat_ledger(DESCENT_SEATS)
	// The ride is short: the lander's own air keeps the cabin fresh.
	cabin_air.oxygen = 21 * DESCENT_SEATS
	cabin_air.inert = 79 * DESCENT_SEATS
	cabin_air.co2 = 0
	cabin_air.temperature = 18
	return cabin_air

/obj/structure/descent_craft/ex_act()
	return

/// Takes H aboard. Returns whether it did.
/obj/structure/descent_craft/proc/board(mob/living/human/H)
	if (!istype(H) || QDELETED(H) || !has_room())
		return FALSE
	H.forceMove(src)
	H.reset_view(src)
	H.species?.handle_vision(H)
	look_after(H)
	keep_going()
	return TRUE

/// Gives H the view from the lander when they have none, such as after they come back.
/obj/structure/descent_craft/proc/look_after(mob/living/human/H)
	var/datum/descent_view/V = views[H]
	if (V && V.owner == H.client)
		return
	qdel(V)
	views -= H
	if (H.client)
		views[H] = new /datum/descent_view(src, H)

/// Starts the way down.
/obj/structure/descent_craft/proc/start_descent()
	if (phase != DESCENT_ORBIT)
		return FALSE
	phase = DESCENT_FLYING
	say_call("Going down", null)
	log_game("Landing party: [length(crew())] aboard, starting down at [round(ground_x)],[round(ground_y)].")
	keep_going()
	return TRUE

/// Runs the lander and its crew's screens until it is down.
/obj/structure/descent_craft/proc/keep_going()
	set waitfor = FALSE
	if (running)
		return
	running = TRUE
	while (!QDELETED(src) && phase != DESCENT_DOWN)
		ticks++
		if (phase == DESCENT_FLYING)
			read_pilot()
			fly(world.tick_lag / 10)
			follow()
			if (height <= 0)
				touchdown()
				break
		if (ticks % 2)
			for (var/mob/living/human/H in crew())
				look_after(H)
			for (var/mob/M in views)
				var/datum/descent_view/V = views[M]
				V.show(world.tick_lag * 2)
		sleep(world.tick_lag)
	running = FALSE

/// Reads the keys the pilot holds.
/obj/structure/descent_craft/proc/read_pilot()
	push_x = 0
	push_y = 0
	if (!pilot || pilot.loc != src || !pilot.client || pilot.stat != CONSCIOUS)
		return
	push_x = pilot.movement_eastwest == EAST ? 1 : (pilot.movement_eastwest == WEST ? -1 : 0)
	push_y = pilot.movement_northsouth == NORTH ? 1 : (pilot.movement_northsouth == SOUTH ? -1 : 0)

/// Moves the lander on by dt seconds.
/obj/structure/descent_craft/proc/fly(dt)
	lean_x += clamp(push_x * DESCENT_LEAN_MOST - lean_x, -DESCENT_LEAN_RATE * dt, DESCENT_LEAN_RATE * dt)
	lean_y += clamp(push_y * DESCENT_LEAN_MOST - lean_y, -DESCENT_LEAN_RATE * dt, DESCENT_LEAN_RATE * dt)
	var/upright = cos(lean_x) * cos(lean_y)
	var/wanted = 0
	if (fuel > 0)
		wanted = clamp((DESCENT_GRAVITY + DESCENT_SINK_HOLD * (sink - sink_rates()[sink_step])) / upright, 0, DESCENT_THRUST_MOST)
	thrust += (wanted - thrust) * min(1, dt / DESCENT_THRUST_LAG)
	fuel = max(0, fuel - thrust * dt)
	sink += (DESCENT_GRAVITY - thrust * upright) * dt
	drift_x += thrust * sin(lean_x) * dt
	drift_y += thrust * sin(lean_y) * dt
	// Past the edge there is no map to land on.
	drift_x += edge_push(ground_x, drift_x, world.maxx) * dt
	drift_y += edge_push(ground_y, drift_y, world.maxy) * dt
	ground_x = clamp(ground_x + drift_x * dt, 1, world.maxx)
	ground_y = clamp(ground_y + drift_y * dt, 1, world.maxy)
	height = max(0, height - sink * dt)

/// Returns how hard the guidance pushes the lander back from the edge of the map, at place at with speed drift, on a map size tiles long.
/obj/structure/descent_craft/proc/edge_push(at, drift, size)
	if (at < DESCENT_EDGE)
		return max(0, 1 - drift) * 3
	if (at > size - DESCENT_EDGE)
		return min(0, -1 - drift) * 3
	return 0

/// Moves the craft on the map to the middle of what its crew see.
/obj/structure/descent_craft/proc/follow()
	if (height > DESCENT_FOLLOW)
		return
	var/cx = clamp(ground_x, 1, world.maxx)
	var/cy = clamp(ground_y + descent_ground_drop(height) / (32 * TILT_SQUASH), 1, world.maxy)
	var/turf/T = locate(round(cx, 1), round(cy, 1), z)
	if (T != loc)
		forceMove(T)
	step_x = round((cx - T.x) * 32)
	step_y = round((cy - T.y) * 32)

/// Returns how fast it drifts over the ground.
/obj/structure/descent_craft/proc/drift()
	return sqrt(drift_x * drift_x + drift_y * drift_y)

/// Returns how far it leans, in degrees.
/obj/structure/descent_craft/proc/lean()
	return sqrt(lean_x * lean_x + lean_y * lean_y)

/// Returns the tile under it.
/obj/structure/descent_craft/proc/ground_turf()
	return locate(clamp(round(ground_x, 1), 1, world.maxx), clamp(round(ground_y, 1), 1, world.maxy), z)

/// Shows everyone aboard text large, as said by H.
/obj/structure/descent_craft/proc/say_call(text, mob/living/human/H)
	call_text = text
	call_until = world.time + DESCENT_CALL_TIME
	for (var/mob/living/human/M in crew())
		to_chat(M, H ? "<b>[H.real_name]</b>: [text]." : "<b>[text]</b>.")
		if (M != H && M.client)
			M << sound('sound/machines/ping.ogg', volume = 35)

/// Returns DESCENT_GROUND_* for a lander whose middle is T. The callers' chart shows the same (tests/sprites/create_descent_ground.py).
/proc/descent_ground(turf/T)
	if (!T || T.x <= DESCENT_REACH || T.y <= DESCENT_REACH || T.x > world.maxx - DESCENT_REACH || T.y > world.maxy - DESCENT_REACH)
		return DESCENT_GROUND_STEEP
	var/low = null
	var/high = null
	for (var/turf/N in block(locate(T.x - DESCENT_REACH, T.y - DESCENT_REACH, T.z), locate(T.x + DESCENT_REACH, T.y + DESCENT_REACH, T.z)))
		if (N.density)
			return DESCENT_GROUND_ROCKS
		for (var/obj/O in N) // any storey: a lander comes down through every storey
			if (O.density)
				return DESCENT_GROUND_ROCKS
		var/level = terrain_height_at(N)
		low = isnull(low) ? level : min(low, level)
		high = isnull(high) ? level : max(high, level)
	if (high - low > DESCENT_SLOPE_POOR)
		return DESCENT_GROUND_STEEP
	return high - low > DESCENT_SLOPE_GOOD ? DESCENT_GROUND_SLOPE : DESCENT_GROUND_GOOD

/// Returns DESCENT_SOFT to DESCENT_WRECK for a landing at these speeds and lean, on ground of this kind, with the legs down or not.
/proc/descent_grade(sink, drift, lean, ground, legs)
	var/blow = max(0, sink) + drift * 0.7 + lean / 6
	switch (ground)
		if (DESCENT_GROUND_SLOPE) blow += 1.5
		if (DESCENT_GROUND_STEEP) blow += 4
		if (DESCENT_GROUND_ROCKS) blow += 4
	if (!legs)
		blow += 5
	if (blow < 3.5)
		return DESCENT_SOFT
	if (blow < 6)
		return DESCENT_FIRM
	return blow < 11 ? DESCENT_HARD : DESCENT_WRECK

/// Sets the lander down where it is: works out how it went, puts the real Kettle there under the dust and lets the crew out onto its deck.
/obj/structure/descent_craft/proc/touchdown()
	phase = DESCENT_DOWN
	var/turf/T = ground_turf()
	landed_as = descent_grade(sink, drift(), lean(), descent_ground(T), legs)
	log_game("Landing party: down at [T.x],[T.y], sinking [round(sink, 0.1)], drifting [round(drift(), 0.1)], legs [legs ? "down" : "up"], ground [descent_ground(T)]: [landed_as].")
	for (var/mob/M in views)
		var/datum/descent_view/V = views[M]
		V.cover()
	addtimer(CALLBACK(src, PROC_REF(set_down), T), 10)

/// Puts the landed Kettle, its crew and its cargo on the ground near T.
/obj/structure/descent_craft/proc/set_down(turf/T)
	var/turf/spot = descent_spot(T)
	var/obj/structure/landed_lander/kettle/K = new(spot)
	K.lander_id = "landing-party-[num2text(world.realtime, 20)]"
	K.ascent_ready = 1
	K.deploy()
	K.landing_wear(landed_as >= DESCENT_HARD)
	if (landed_as >= DESCENT_HARD)
		K.leg_condition = min(K.leg_condition, landed_as == DESCENT_WRECK ? 0 : 20)
	if (landed_as == DESCENT_WRECK)
		var/holes = DESCENT_HOLES
		for (var/turf/ring in shuffle(K.hull_ring()))
			var/obj/structure/lander_hull/P = K.panel_on(ring)
			if (holes && P && !istype(P, /obj/structure/lander_hull/hatch))
				P.condition = 0
				holes--
	descent_cargo(K, landed_as)
	var/list/deck = list()
	for (var/turf/D in range(1, spot))
		if (D != spot)
			deck += D
	for (var/mob/living/human/H in crew())
		var/turf/place = deck.len ? pick_n_take(deck) : spot
		H.forceMove(place)
		H.reset_view(null)
		H.species?.handle_vision(H)
		descent_shake(H, landed_as)
	var/obj/map_metadata/nomads/barren/landing_party/M = map
	if (istype(M))
		SET_WEAK_ON(M, lander, K)
	for (var/mob/M2 in views)
		var/datum/descent_view/V = views[M2]
		V.lift(landed_as)
	views = list()
	addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(qdel), src), 5)

/// Returns the tile nearest T with room for a Kettle, or T with the rocks cleared off when there is none near.
/proc/descent_spot(turf/T)
	var/turf/best = null
	for (var/turf/N in range(DESCENT_SETTLE, T))
		if ((!best || (N.x - T.x) ** 2 + (N.y - T.y) ** 2 < (best.x - T.x) ** 2 + (best.y - T.y) ** 2) && space_deck_clear(N.x, N.y, N.z, DESCENT_REACH + 1))
			best = N
	if (best)
		return best
	var/turf/middle = locate(clamp(T.x, DESCENT_REACH + 2, world.maxx - DESCENT_REACH - 1), clamp(T.y, DESCENT_REACH + 2, world.maxy - DESCENT_REACH - 1), T.z)
	for (var/turf/N in range(DESCENT_REACH + 1, middle))
		for (var/obj/structure/wild/W in N) // any storey: the hull comes down through all of them
			qdel(W)
	return middle

/// Puts what the lander carried beside its hatch, or strews it about after a hard landing. The tile before the hatch stays free: the hatch opens on nothing else.
/proc/descent_cargo(obj/structure/landed_lander/kettle/K, grade)
	var/south = max(1, K.y - DESCENT_REACH - 1)
	var/turf/tools = locate(max(1, K.x - 2), south, K.z)
	var/turf/feed = locate(min(world.maxx, K.x + 2), south, K.z)
	var/list/cargo = list(new /obj/item/weapon/material/shovel/steel(tools), new /obj/item/weapon/wrench(tools), new /obj/item/weapon/crowbar(tools), new /obj/item/transfer_hose(tools))
	for (var/i in 1 to length(cargo))
		var/obj/item/I = cargo[i]
		I.pixel_x = i % 2 ? -8 : 8
		I.pixel_y = i > 2 ? -6 : 6
	cargo += new /obj/structure/print_loom(locate(K.x + 1, south, K.z))
	cargo += loom_starting_stock(feed)
	if (grade == DESCENT_WRECK)
		for (var/i in 1 to DESCENT_HOLES)
			cargo += new /obj/item/habitat_sealant(tools)
	if (grade < DESCENT_HARD)
		return
	var/reach = grade == DESCENT_WRECK ? 9 : 5
	var/list/open = list()
	for (var/turf/T in range(reach, K))
		if (!T.density && get_dist(T, K) > DESCENT_REACH + 1 && !(locate(/obj/structure) in T)) // any storey: open ground
			open += T
	for (var/atom/movable/A in cargo)
		if (open.len)
			A.forceMove(pick(open))

/// Shakes and hurts H as a landing of this grade does. It never kills: it only bruises arms and legs, none of them badly hurt already.
/proc/descent_shake(mob/living/human/H, grade)
	if (grade < DESCENT_HARD || H.stat == DEAD)
		return
	shake_camera(H, grade == DESCENT_WRECK ? 8 : 4, 1)
	if (!(H.status_flags & GODMODE))
		var/share = (grade == DESCENT_WRECK ? rand(18, 30) : rand(4, 9)) / 4
		for (var/part in list("l_arm", "r_arm", "l_leg", "r_leg"))
			var/obj/item/organ/external/limb = H.organs_by_name[part]
			if (limb && !limb.is_stump() && limb.brute_dam + limb.burn_dam + share < limb.max_damage / 2)
				limb.take_damage(share, 0)
		H.updatehealth()
		H.UpdateDamageIcon()
	H.Weaken(grade == DESCENT_WRECK ? 4 : 1)
	to_chat(H, SPAN_DANGER(grade == DESCENT_WRECK ? "You are thrown against your straps as the hull tears." : "The straps cut into you as the legs give way."))

#undef DESCENT_GRAVITY
#undef DESCENT_THRUST_MOST
#undef DESCENT_THRUST_LAG
#undef DESCENT_LEAN_MOST
#undef DESCENT_LEAN_RATE
#undef DESCENT_SINK_HOLD
#undef DESCENT_EDGE
#undef DESCENT_FOLLOW
#undef DESCENT_REACH
#undef DESCENT_SLOPE_GOOD
#undef DESCENT_SLOPE_POOR
#undef DESCENT_SETTLE
#undef DESCENT_SEATS
#undef DESCENT_CALL_TIME
#undef DESCENT_HOLES
