// ============================================================
// Sea events: an admin kit (docs/hull-ledger.md)
// ------------------------------------------------------------
// Pirate-age sailing, phase 6. Everything here is started by an admin from
// the Sea Events verb (Fun) and nothing is saved: a restart ends any event.
//
// - Treasure race. One treasure map to the same X goes to a sailor aboard
//   every crewed ship afloat in this ocean, outside the daily count
//   (treasure.dm). The first crew to dig it up takes the chest, and every
//   other race map is spent.
// - Stock a strongroom. Fills the chest or crate where the admin stands (or
//   a new ship's strongbox, plunder.dm) with treasure of this epoch, for a
//   fort or a ship the players raid.
// - Rogue whale. A great bull whale comes up near a chosen ship and rams her
//   until she founders, it is killed, or SEA_ROGUE_LIFE passes and it dives.
//   It is a whale like any other: the on-demand sea life (whaling.dm) still
//   takes it away once nobody is near, and a dead one is cut up as usual.
// - Ghost ship. A built hull sails herself at a chosen ship, closing to
//   SEA_GHOST_CLOSE tiles and then lying broadside, and fires every loaded
//   gun aboard that bears. Her guns do not load themselves: load them before
//   setting her on. She keeps on until called off, she or her quarry is
//   gone, or she has lost her quarry for SEA_GHOST_LOST.
// The admin verb is in admin/verbs/sea_events.dm.
//
// - Word to every ship. A message to everyone aboard every ship afloat, for
//   a convoy, a storm warning or the start of a race.
// ============================================================

#define SEA_ROGUE_LIFE (20 MINUTES)
#define SEA_ROGUE_RAM_GAP (12 SECONDS)
#define SEA_ROGUE_RAM 40
#define SEA_ROGUE_RISE_MIN 8
#define SEA_ROGUE_RISE_MAX 14
#define SEA_GHOST_TICK (5 SECONDS)
#define SEA_GHOST_CLOSE 8
#define SEA_GHOST_REACH 24
#define SEA_GHOST_LOST (5 MINUTES)

/datum/craft
	// The ship a ghost ship is set on, and the timer that sails her.
	var/tmp/datum/craft/ghost_quarry = null
	var/tmp/ghost_timer = 0
	var/tmp/ghost_seen_at = 0

// Ships afloat, by a label an admin can pick from.
/// Returns an assoc list of placed ships labelled by name and position.
/proc/sea_event_ships()
	. = list()
	for (var/datum/craft/C in crafts)
		var/turf/T = C.centre()
		if (!T || !C.body || !C.body.placed() || istype(C, /datum/craft/air))
			continue
		.["[C.name] ([T.x],[T.y],[T.z])"] = C

// A sailor aboard her to hand something to: her captain, else one of her
// crew, else anyone aboard with a player. Null when none.
/// Returns a living player aboard to receive events, preferring crew, or null.
/datum/craft/proc/sea_event_sailor()
	if (!body)
		return null
	var/mob/living/human/crewman = null
	var/mob/living/human/anyone = null
	for (var/mob/living/human/H in body.aboard())
		if (H.stat == DEAD || !H.client)
			continue
		if (register && register.is_crew(H))
			if (register.rank_of_role(register.crew[H.real_name]) == "captain")
				return H
			if (!crewman)
				crewman = H
		else if (!anyone)
			anyone = H
	return crewman ? crewman : anyone

// ---- Treasure race ----

// Hands a race map to a sailor aboard every crewed ship. Returns how many.
/proc/sea_treasure_race()
	var/datum/ocean_site/S = sea_treasure_site()
	if (!S)
		return 0
	var/race = "race [world.realtime]"
	var/obj/item/sea_treasure_map/first = null
	. = 0
	var/list/ships = sea_event_ships()
	for (var/label in ships)
		var/datum/craft/C = ships[label]
		var/mob/living/human/H = C.sea_event_sailor()
		if (!H)
			continue
		var/obj/item/sea_treasure_map/M = sea_treasure_issue(get_turf(H), S, FALSE)
		if (!M)
			continue
		if (first)
			M.mark_dx = first.mark_dx
			M.mark_dy = first.mark_dy
		else
			first = M
		M.race = race
		M.name = "race map"
		LAZYADD(map.sea_treasure_race_maps, M)
		H.put_in_hands(M)
		C.crew_message(SPAN_NOTICE("<b>A treasure race!</b> [H] is handed a map with an X on it. Every ship at sea has the same map: the first crew to dig it up takes the chest."))
		.++

// The race M was handed out for is won: every other race map is spent.
/proc/sea_treasure_race_won(obj/item/sea_treasure_map/M, mob/living/human/H)
	if (!M.race || !map || !map.sea_treasure_race_maps)
		return
	for (var/obj/item/sea_treasure_map/O in map.sea_treasure_race_maps.Copy())
		if (O.race != M.race)
			continue
		LAZYREMOVE(map.sea_treasure_race_maps, O)
		if (O == M || QDELETED(O))
			continue
		O.dug = TRUE
		O.name = "old treasure map"
		var/mob/holder = O.loc
		if (istype(holder))
			to_chat(holder, SPAN_WARNING("Word comes over the water: [H] has dug up the treasure on your map. The race is lost."))
	log_game("[key_name(H)] won the treasure race ([M.race]).")

// ---- Strongroom ----

// Fills the chest or crate at T (or a new ship's strongbox) with lots of
// treasure of this epoch. Returns the container.
/proc/sea_stock_strongroom(turf/T, lots)
	var/obj/structure/closet/box = locate(/obj/structure/closet) in T // any storey: the strongroom box sits in the hold, on any storey
	if (!box)
		box = new /obj/structure/closet/crate/sea_strongbox(T)
	for (var/i = 1, i <= lots, i++)
		for (var/list/lot in sea_treasure_loot(map ? map.ordinal_age : 0))
			var/path = lot[1]
			if (ispath(path, /obj/item/stack))
				new path(box, lot[2])
			else
				new path(box)
	return box

// ---- Rogue whale ----

/mob/living/simple_animal/sea_mammal/whale/rogue
	name = "great bull whale"
	desc = "A huge, scarred bull whale. It is not shy of ships."
	maxHealth = 800
	health = 800
	idle_chance = 10
	swim_interval = 6
	var/tmp/datum/craft/quarry = null
	var/tmp/next_ram = 0
	var/tmp/dives_at = 0

/mob/living/simple_animal/sea_mammal/whale/rogue/New(loc, datum/craft/target)
	..()
	quarry = target
	dives_at = world.time + SEA_ROGUE_LIFE

/mob/living/simple_animal/sea_mammal/whale/rogue/Destroy()
	quarry = null
	return ..()

// It does not shy from hulls or flee when hurt.
/mob/living/simple_animal/sea_mammal/whale/rogue/hull_near(turf/H)
	return

/mob/living/simple_animal/sea_mammal/whale/rogue/do_behaviour(t_behaviour = null)
	return FALSE

/mob/living/simple_animal/sea_mammal/whale/rogue/handle_ai()
	if (stat != CONSCIOUS || client || !isturf(loc))
		return
	if (world.time >= dives_at || !rogue_quarry_ok())
		visible_message(SPAN_NOTICE("\The [src] rolls, lifts its flukes and sounds into the deep."))
		qdel(src)
		return
	if (world.time >= next_blow)
		blow()
	var/turf/hull = rogue_nearest_cell()
	if (!hull)
		return
	if (get_dist(src, hull) <= 1)
		if (world.time >= next_ram)
			rogue_ram(hull)
		return
	mammal_step(get_dir(src, hull))

/// Returns TRUE when the whale's target ship is still afloat.
/mob/living/simple_animal/sea_mammal/whale/rogue/proc/rogue_quarry_ok()
	return quarry && !QDELETED(quarry) && quarry.body && quarry.body.placed()

// The nearest of her tiles on this level.
/// Returns the nearest hull tile of the whale's target ship.
/mob/living/simple_animal/sea_mammal/whale/rogue/proc/rogue_nearest_cell()
	var/turf/best = null
	var/best_dist = 1000
	for (var/turf/T in quarry.body.cells())
		if (T.z != z)
			continue
		var/d = get_dist(src, T)
		if (d < best_dist)
			best_dist = d
			best = T
	return best

/// Makes the whale ram the hull turf, shaking the crew and damaging the ship.
/mob/living/simple_animal/sea_mammal/whale/rogue/proc/rogue_ram(turf/hull)
	next_ram = world.time + SEA_ROGUE_RAM_GAP
	set_dir(get_dir(src, hull))
	playsound(hull, 'sound/effects/bang.ogg', 100, TRUE)
	quarry.crew_message(SPAN_DANGER("<b>The whale rams the [quarry.name]!</b> Her timbers groan."))
	for (var/mob/living/M in quarry.body.aboard())
		if (M.client)
			shake_camera(M, 4, 2)
	quarry.body.hazard_damage(SEA_ROGUE_RAM)

// Brings a rogue whale up within reach of C. Returns it, or null.
/// Spawns a rogue whale near craft C and returns it, or null if there is no spot.
/proc/sea_rogue_whale(datum/craft/C)
	var/turf/middle = C ? C.centre() : null
	if (!middle)
		return null
	var/list/spots = list()
	for (var/turf/T in range(SEA_ROGUE_RISE_MAX, middle))
		if (get_dist(T, middle) >= SEA_ROGUE_RISE_MIN && whale_water(T))
			spots += T
	if (!spots.len)
		return null
	var/turf/T = pick(spots)
	var/mob/living/simple_animal/sea_mammal/whale/rogue/W = new(T, C)
	W.should_save = FALSE
	C.crew_message(SPAN_DANGER("<b>A great whale breaks the surface [get_dist(middle, T)] tiles [submarine_bearing(middle, T)] of the [C.name], and turns toward her.</b>"))
	return W

// ---- Ghost ship ----

// Sets her on quarry (null calls her off). Returns why not, or null.
/// Sets or clears the craft this ghost ship pursues.
/datum/craft/proc/ghost_set(datum/craft/quarry)
	if (ghost_timer)
		deltimer(ghost_timer)
		ghost_timer = 0
	ghost_quarry = null
	if (!quarry)
		if (body && body.placed())
			set_speed(VESSEL_SPEED_STOP)
		return null
	if (quarry == src)
		return "she cannot hunt herself"
	if (!body || !body.placed() || !quarry.body || !quarry.body.placed())
		return "both ships must be afloat"
	ghost_quarry = quarry
	ghost_seen_at = world.time
	ghost_timer = addtimer(CALLBACK(src, PROC_REF(ghost_tick)), SEA_GHOST_TICK, TIMER_LOOP | TIMER_STOPPABLE)
	ghost_tick()
	return null

/// Periodic tick that steers the ghost ship after its quarry and fires at it.
/datum/craft/proc/ghost_tick()
	if (QDELETED(src))
		if (ghost_timer)
			deltimer(ghost_timer)
		ghost_timer = 0
		ghost_quarry = null
		return
	var/datum/craft/Q = ghost_quarry
	var/turf/here = centre()
	var/turf/there = Q && !QDELETED(Q) && Q.body && Q.body.placed() ? Q.centre() : null
	if (!here || !body || !body.placed())
		ghost_set(null)
		return
	if (!there || there.z != here.z)
		if (world.time - ghost_seen_at >= SEA_GHOST_LOST)
			ghost_set(null)
		return
	ghost_seen_at = world.time
	if (anchored)
		set_anchor(FALSE)
	var/d = get_dist(here, there)
	var/toward = abs(there.x - here.x) >= abs(there.y - here.y) ? (there.x >= here.x ? EAST : WEST) : (there.y >= here.y ? NORTH : SOUTH)
	var/want = d > SEA_GHOST_CLOSE ? toward : turn(toward, 90)
	if (!turning_to && body.heading() != want)
		if (!order_turn(want) && d <= SEA_GHOST_CLOSE)
			order_turn(turn(toward, -90))
	set_speed(d > SEA_GHOST_CLOSE ? max_speed() : VESSEL_SPEED_SLOW)
	if (d <= SEA_GHOST_REACH)
		ghost_fire(Q)

// Every loaded gun aboard that bears on Q fires. Returns how many fired.
/// Fires this craft's loaded cannons at the quarry Q. Returns the number fired.
/datum/craft/proc/ghost_fire(datum/craft/Q)
	. = 0
	var/list/targets = Q.body.cells()
	for (var/turf/T in body.cells())
		for (var/obj/structure/cannon/G in T) // any storey: a hull carries everything on her, whatever deck it is on
			if (!G.loaded.len || istype(G, /obj/structure/cannon/modern/tank))
				continue
			var/turf/aim = null
			var/best = 1000
			for (var/turf/X in targets)
				if (X.z != G.z || !(get_dir(G, X) & G.dir))
					continue
				var/gd = get_dist(G, X)
				if (gd < best)
					best = gd
					aim = X
			if (!aim || best < G.minrange || best > G.maxrange)
				continue
			G.distance = best
			G.max_distance = G.maxrange
			G.target_x = aim.x - G.x
			G.target_y = aim.y - G.y
			G.discharge(null)
			.++

#undef SEA_ROGUE_LIFE
#undef SEA_ROGUE_RAM_GAP
#undef SEA_ROGUE_RAM
#undef SEA_ROGUE_RISE_MIN
#undef SEA_ROGUE_RISE_MAX
#undef SEA_GHOST_TICK
#undef SEA_GHOST_CLOSE
#undef SEA_GHOST_REACH
#undef SEA_GHOST_LOST
