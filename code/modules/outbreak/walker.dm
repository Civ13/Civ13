// One of the dead, standing for real (the_dead.dm counts the others).
//
// Its own process lets it act: act() returns nothing and sets next_act. It
// looks around about once a second, goes for whoever it has noticed, for the
// place it lost them at, or for the last noise it heard, and otherwise stands
// about. What stands in its way it climbs over when low enough and beats on
// when not (walker_attack.dm).

/mob/living/simple_animal/hostile/human/zombie/walker
	should_save = FALSE
	name = "corpse"
	desc = "A walking corpse."
	faction = "zombie"
	starves = FALSE
	wander = FALSE
	stop_automated_movement = TRUE
	speak_chance = FALSE
	behaviour = "hostile"
	/// Which of outbreak_look() it is, and what that gave it: its body, hair and skin.
	var/look = 0
	var/build = 1
	var/face = ""
	/// Clothes it died in, as types from the skin out.
	var/list/outfit = null
	/// TRUE for someone who died in this world and rose: it is remembered as itself and holds what they carried.
	var/once = FALSE
	var/tmp/pose = WALKER_STANDING
	var/tmp/next_act = 0
	var/tmp/next_look = 0
	var/tmp/up_at = 0
	var/tmp/next_hit = 0
	/// Who it is after, and until when it goes on without seeing them.
	LAZY_VAR(/mob/living/human, prey)
	var/tmp/chase_until = 0
	/// Where it is going when it is after nobody, and until when.
	var/tmp/goal_x = 0
	var/tmp/goal_y = 0
	var/tmp/goal_until = 0
	/// Deciseconds a step takes when it chases.
	var/pace = 8
	/// Steps in a row that got it nowhere.
	var/tmp/stuck = 0

/mob/living/simple_animal/hostile/human/zombie/walker/New()
	..()
	var/datum/outbreak/O = outbreak()
	if (!O)
		return
	O.dead.walkers += src
	dir = pick(cardinal)
	settle_nature(O.settings)
	var/roll = rand(1, 100)
	if (roll <= 6)
		pose = WALKER_CRAWLING
	else if (roll <= 14)
		pose = WALKER_LYING
	take_look(outbreak_any_look())
	draw_pose()
	next_act = world.time + rand(5, 20)

/// Rolls how fast, strong and tough this one is.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/settle_nature(datum/outbreak_settings/S)
	switch (S.speed)
		if ("shamblers")
			pace = 9
		if ("fast shamblers")
			pace = 6
		if ("sprinters")
			pace = 3
		else
			pace = pick(6, 7, 8, 9, 9)
	var/tough = S.toughness == "fragile" ? 0.6 : (S.toughness == "tough" ? 1.6 : 1)
	maxHealth = round(rand(60, 110) * tough)
	health = maxHealth
	move_to_delay = pace

/mob/living/simple_animal/hostile/human/zombie/walker/limb_updates()
	return

/mob/living/simple_animal/hostile/human/zombie/walker/examine(mob/user)
	..()
	var/obj/item/left_in = once ? null : locate() in src
	if (left_in)
		to_chat(user, SPAN_WARNING("\A [left_in] sticks out of its back."))

/mob/living/simple_animal/hostile/human/zombie/walker/Destroy()
	outbreak()?.dead.walkers -= src
	SET_LAZY(prey, null)
	return ..()

/mob/living/simple_animal/hostile/human/zombie/walker/handle_ai()
	return

/mob/living/simple_animal/hostile/human/zombie/walker/do_human_behaviour()
	return

// ---------------------------------------------------------------- looks

/// Gives it the body, hair and skin of look number n. Clothes come with dress().
/mob/living/simple_animal/hostile/human/zombie/walker/proc/take_look(n)
	var/datum/outbreak_look/L = outbreak_look(n)
	look = n
	build = L.build
	face = L.face
	bodyparts = outbreak_body_parts()
	bodyparts -= L.lacks
	drags_left = n % 3 == 0
	// Who only crawls has lost a leg, or the use of both.
	if (pose == WALKER_CRAWLING)
		switch (n % 3)
			if (1)
				bodyparts -= list("l_leg_s", "l_foot_s")
			if (2)
				bodyparts -= list("l_leg_s", "l_foot_s", "r_foot_s")
	update_icons()

/// Dresses it in types, a list from the skin out.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/dress(list/types)
	outfit = list()
	for (var/type in types)
		outfit += "[type]"
	update_icons()

/// Returns the pictures of an outfit as people wear it. dirt colours what has no colour of its own.
/proc/outbreak_worn(list/outfit, dirt = "#c8bfb0")
	. = list()
	for (var/type in outfit)
		var/obj/item/I = text2path("[type]")
		if (!I)
			continue
		var/sheet
		if (ispath(I, /obj/item/clothing/under))
			sheet = 'icons/mob/uniform.dmi'
		else if (ispath(I, /obj/item/clothing/suit))
			sheet = 'icons/mob/suit.dmi'
		else if (ispath(I, /obj/item/clothing/head))
			sheet = 'icons/mob/head.dmi'
		else if (ispath(I, /obj/item/clothing/shoes))
			sheet = 'icons/mob/feet.dmi'
		else if (ispath(I, /obj/item/weapon/storage/backpack))
			sheet = 'icons/mob/back.dmi'
		else
			continue
		var/image/worn = image(sheet, initial(I.icon_state))
		worn.color = initial(I.color) || dirt // weeks of it
		. += worn

/// Returns the pictures of its body.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/look_body()
	return outbreak_skin(build, bodyparts, face, outbreak_rot_shown())

/// Returns the pictures of its clothes but for what is on its head, and of the fire on them.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/look_clothes()
	. = list()
	for (var/image/worn as anything in outbreak_worn(outfit, outbreak_dirt_colour(outbreak_rot_shown())))
		if (worn.icon != 'icons/mob/head.dmi')
			. += worn
	if (burning_until)
		. += image('icons/mob/OnFire.dmi', "Generic_mob_burning")

/// Returns the pictures of its hair, beard and hat.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/look_head()
	. = list()
	if (!("head_s" in bodyparts))
		return
	. += outbreak_head(face, outbreak_rot_shown())
	for (var/image/worn as anything in outbreak_worn(outfit, outbreak_dirt_colour(outbreak_rot_shown())))
		if (worn.icon == 'icons/mob/head.dmi')
			. += worn

/mob/living/simple_animal/hostile/human/zombie/walker/update_icons()
	icon = outbreak_body_icon(build)
	overlays = look_body() + look_clothes() + look_head()
	limbs_dress()

/// Draws it standing or lying, by its pose. from is its transform before, for a fall or a rise that is shown.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/draw_pose(matrix/from = null)
	var/flat = pose != WALKER_STANDING
	density = !flat
	// Near enough to the layer of who stands that turned and tilted views go on drawing it as a creature
	// (visibility/creature_depth.dm). Further down it would lie in the ground until their next look.
	creature_depth_set_layer((loft_floor ? LOFT_WALKER_LAYER : MOB_LAYER) - (flat ? 0.02 : 0))
	if (pose == WALKER_CRAWLING && (dir & (EAST | WEST)))
		lies_left = !!(dir & WEST) // its head goes first, also where it already faced
	if (!from || !limb_topple(from))
		transform = pose_transform()

/// Sets its pose. A knock over ends by itself after time.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/set_pose(how, time = 0)
	if (pose == WALKER_CRAWLING && how == WALKER_STANDING)
		return
	if (pose == WALKER_CRAWLING)
		next_act = max(next_act, world.time + time)
		return
	var/was_flat = pose != WALKER_STANDING
	var/matrix/from = matrix(transform)
	pose = how
	up_at = world.time + time
	next_act = max(next_act, world.time + 5)
	if (!was_flat)
		lies_left = dir == WEST
	draw_pose(was_flat == (how != WALKER_STANDING) ? null : from)

// ---------------------------------------------------------------- senses

/// Returns how many tiles away it would notice H from here, before anything in the way.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/sees_to(mob/living/human/H)
	var/datum/outbreak_settings/S = outbreak().settings
	. = S.sight == "poor" ? 7 : (S.sight == "eagle" ? 15 : 10)
	var/turf/T = get_turf(H)
	// By starlight a third of the distance; a torch gives its bearer away.
	. *= 0.35 + 0.65 * min(1, T.get_lumcount() * 1.4)
	. *= outbreak_haze(T)
	if (prey == H)
		return . * 1.4
	switch (H.m_intent)
		if ("stealth")
			. *= 0.55
		if ("proning")
			. *= 0.35
		if ("run")
			. *= 1.15
	// Someone who stands behind it is only noticed close by.
	var/way = get_dir(src, H)
	if (way && !(way & dir))
		. *= 0.35
	. *= H.outbreak_notice()

/// Looks around for the living, also those near a window of another floor. The nearest one it notices becomes its prey.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/look()
	var/mob/living/human/best = null
	var/best_at = 100
	var/storey = storey_of(src)
	for (var/mob/living/human/H as anything in outbreak().dead.people)
		var/far = get_dist(src, H)
		if (far > 21 || far >= best_at || H.stat == DEAD || H.z != z)
			continue
		if ((far > 1 || storey_of(H) != storey) && (far > sees_to(H) || !outbreak_sees_who(src, H)))
			continue
		best = H
		best_at = far
	if (best)
		notice(best)

/// Goes after H, and brings the others around with it.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/notice(mob/living/human/H)
	var/known = prey == H
	SET_LAZY(prey, H)
	target_mob = H
	stance = HOSTILE_STANCE_ATTACK
	chase_until = world.time + memory_time()
	// Where they are heading is where it looks for them once it loses them.
	var/turf/T = get_turf(H)
	var/turf/ahead = get_step(get_step(T, H.dir), H.dir)
	goal_x = ahead ? ahead.x : T.x
	goal_y = ahead ? ahead.y : T.y
	goal_storey = storey_of(H)
	goal_until = chase_until
	if (known)
		return
	if (world.time < feeds_until)
		// Up from its meal first.
		feeds_until = 0
		next_act = max(next_act, world.time + 9)
	if (pose == WALKER_LYING)
		set_pose(WALKER_DOWN, 12)
	moan()
	for (var/mob/living/simple_animal/hostile/human/zombie/walker/Z in range(6, src))
		if (Z != src && !Z.prey)
			Z.hear(T, 100, goal_storey)

/// Returns how long it goes on for someone it cannot see any more.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/memory_time()
	switch (outbreak().settings.memory)
		if ("none")
			return 0
		if ("short")
			return 15 SECONDS
		if ("long")
			return 120 SECONDS
	return 45 SECONDS

/// Hears something at T, on storey, that carries reach tiles, and goes to see unless it is after someone.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/hear(turf/T, reach, storey = 0)
	if (prey || deaf || !T)
		return
	var/far = get_dist(src, T)
	// The further away, the less it knows where from.
	var/off = min(4, round(far / 8))
	var/min_gx = 1
	var/max_gx = world.maxx
	var/min_gy = 1
	var/max_gy = world.maxy
	if (streamed_ground?.use_bubble_atlas && streamed_ground.atlas && T.z == streamed_ground.z)
		var/datum/atlas_bubble/B = streamed_ground.atlas.bubble_at_phys_tile(T.x, T.y)
		if (B)
			min_gx = B.phys_cx1 * GROUND_SQUARE + 1
			max_gx = (B.phys_cx2 + 1) * GROUND_SQUARE
			min_gy = B.phys_cy1 * GROUND_SQUARE + 1
			max_gy = (B.phys_cy2 + 1) * GROUND_SQUARE
	goal_x = clamp(T.x + rand(-off, off), min_gx, min(max_gx, world.maxx))
	goal_y = clamp(T.y + rand(-off, off), min_gy, min(max_gy, world.maxy))
	goal_storey = storey
	goal_until = world.time + 30 SECONDS + far * 10
	if (pose == WALKER_LYING && far < 8)
		set_pose(WALKER_DOWN, 12)
	horde_pace = 0
	var/turns = world.time + rand(3, 12)
	// Not in the middle of a step: the next one would begin with the body still far behind, and it would be drawn a tile ahead at once.
	if (isnum(npc_tile_step_at))
		turns = max(turns, npc_tile_step_at + npc_tile_step_interval)
	next_act = min(next_act, turns)

/mob/living/simple_animal/hostile/human/zombie/walker/proc/moan()
	if (prob(40))
		playsound(src, pick('sound/animals/zombie/zombie_sight1.ogg', 'sound/animals/zombie/zombie_sight2.ogg', 'sound/animals/zombie/zombie_sight3.ogg', 'sound/animals/zombie/zombie_sight4.ogg'), 60, TRUE)

// ---------------------------------------------------------------- acting

/// Does one thing and sets when the next is due.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/act()
	next_act = world.time + 10
	if (stat != CONSCIOUS || !isturf(loc) || client)
		return
	if (burning_until && burn())
		return
	if (pose == WALKER_DOWN)
		if (world.time < up_at)
			next_act = up_at
			return
		set_pose(WALKER_STANDING)
	if (prey && (QDELETED(prey) || prey.stat == DEAD || prey.z != z || prey.taken_by_rope()))
		lose()
	if (world.time >= next_look)
		next_look = world.time + (prey || goal_until > world.time ? 8 : 15)
		look()
	if (prey)
		if (world.time > chase_until)
			lose()
		else
			chase()
			return
	if (pose == WALKER_LYING)
		next_act = world.time + 20
		return
	if (goal_until > world.time)
		var/turf/T = locate(goal_x, goal_y, z)
		if (T && storey_of(src) != goal_storey && change_floor(goal_storey))
			return
		if (T && get_dist(src, T) > 1)
			go(T, horde_pace || pace + 3)
			return
		goal_until = 0
		horde_pace = 0
	idle()

/// Forgets who it was after.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/lose()
	SET_LAZY(prey, null)
	target_mob = null
	stance = HOSTILE_STANCE_IDLE

/// Goes for its prey, or bites when they are in reach.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/chase()
	var/mob/living/human/H = prey
	target_mob = H
	var/storey = storey_of(src)
	var/theirs = storey_of(H)
	if (storey == theirs && (storey ? within_reach(src, H) : Adjacent(H)))
		stuck = 0
		if (world.time >= next_hit)
			next_hit = world.time + 14
			dir = get_dir(src, H) || dir
			var/obj/structure/vehicleparts/frame/car = car_between(H)
			if (car)
				beat_car(car, get_dir(car, src))
			else
				maul(H)
		next_act = world.time + 4
		return
	if (storey != theirs && change_floor(theirs))
		return
	// People somewhere no stairs near lead to: the storeys' own chase may know a way.
	if (storey != theirs && npc_storey_chase_wanted() && npc_storey_chase())
		next_act = world.time + 10
		return
	var/turf/T = outbreak_sees_who(src, H) ? get_turf(H) : locate(goal_x, goal_y, z)
	if (get_dist(src, T) < 1)
		// Not where it thought.
		lose()
		goal_until = 0
		return
	go(T, pace)

/// Takes one step towards T at a pace of delay a step.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/go(turf/T, delay)
	if (pose == WALKER_CRAWLING)
		delay *= 2
	next_act = world.time + delay
	move_to_delay = delay
	var/way = get_dir(src, T)
	var/turf/next = loft_floor ? floor_way(T) : (get_dist(src, T) <= 14 ? get_step_to(src, T, 0) : null)
	var/step_dir = next ? get_dir(src, next) : way
	if (tread(step_dir))
		stuck = 0
		trample_plants()
		return
	// No open way: straight on, through whatever is there. A way found can lead through whole glass, which is not dense.
	if ((!next || loft_floor || in_the_way(next)) && force_way(step_dir))
		return
	for (var/turning in shuffle(list(45, -45)))
		if (tread(turn(way, turning)))
			return
	if (++stuck > 12)
		stuck = 0
		goal_until = 0
		if (!prey || !outbreak_sees_who(src, prey))
			lose()

/// Nothing to go for: it stands, turns, takes a step, or finds a body to feed on.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/idle()
	next_act = world.time + rand(15, 45)
	if (prob(3))
		playsound(src, pick('sound/animals/zombie/zombie_idle1.ogg', 'sound/animals/zombie/zombie_idle2.ogg', 'sound/animals/zombie/zombie_idle3.ogg', 'sound/animals/zombie/zombie_idle4.ogg'), 35, TRUE)
	if (prob(20))
		for (var/mob/living/human/H in range(7, src))
			if (H.stat != DEAD || !same_storey(src, H))
				continue
			if (get_dist(src, H) <= 1)
				feed_on(H)
			else
				goal_x = H.x
				goal_y = H.y
				goal_storey = storey_of(H)
				goal_until = world.time + 20 SECONDS
			return
	if (prob(25))
		tread(pick(cardinal))
	else if (prob(30))
		dir = pick(cardinal)
	else if (pose == WALKER_STANDING && prob(60))
		limb_act(pick("dead sway", "dead twitch", "dead sniff"))

/// Kneels over the body H for a while.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/feed_on(mob/living/human/H)
	dir = get_dir(src, H) || dir
	next_act = world.time + 60
	feeds_until = next_act
	limb_feed()
	playsound(src, 'sound/weapons/bite.ogg', 50, TRUE)
	if (prob(30))
		visible_message(SPAN_DANGER("[src] tears at [H]'s body."))
		storey_put_new(new /obj/effect/decal/cleanable/blood(get_turf(H)), storey_of(H))
