// What the dead do to people and to what is in their way, and what people do
// to them (walker.dm).

/// A person counts as mobbed by everyone who struck them within this long.
#define MAUL_MEMORY 35
/// Deciseconds longer than a step that one takes to get up into a broken window.
#define SILL_TIME 8

/mob/living/human
	/// Walkers that struck this person lately -> world.time.
	var/tmp/list/outbreak_maulers = null
	/// Until when one of them has hold of this person.
	var/tmp/outbreak_held_until = 0

/// Returns how much slower this person walks with the dead holding on to them.
/mob/living/human/proc/outbreak_held()
	return outbreak_held_until > world.time ? 2.5 : 0

/// Returns how easily the dead notice this person, 1 being the usual.
/mob/living/human/proc/outbreak_notice()
	. = 1
	if (!survivor)
		return
	if (survivor.has("Easily overlooked"))
		. *= 0.7
	else if (survivor.has("Hard to miss"))
		. *= 1.4
	if (m_intent == "stealth" || m_intent == "proning")
		. *= 1 - 0.04 * outbreak_level("sneaking")
	// Someone lying under a canopy does not show.
	if (lying && isturf(loc) && storey_locate(/obj/structure/tent, loc, src))
		. *= 0.5

/// Returns how strong it is, 1 being the usual.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/strength()
	switch (outbreak().settings.strength)
		if ("weak")
			return 0.6
		if ("superhuman")
			return 1.8
	return 1

/// Grabs at H: a scratch, a cut or a bite, if it gets hold of them at all.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/maul(mob/living/human/H)
	do_attack_animation(H)
	var/many = H.outbreak_mobbed(src)
	var/way = get_dir(H, src)
	var/behind = way && !(way & H.dir) && (way & turn(H.dir, 180))
	var/hit = 50 + many * 7 + (behind ? 15 : 0) + (H.lying ? 25 : 0)
	if (H.m_intent == "run")
		hit -= 10
	if (!prob(hit))
		limb_act("dead miss")
		H.visible_message(SPAN_WARNING("[src] grabs at [H] and misses."), SPAN_DANGER("[src] grabs at you and misses."))
		return
	H.outbreak_held_until = world.time + 12
	if (burning_until && prob(25))
		H.adjust_fire_stacks(1)
		H.IgniteMob()
	if (many >= 3 && !H.lying && prob(9 * (many - 2)))
		H.Weaken(8)
		H.visible_message(SPAN_DANGER("<b>The dead drag [H] down!</b>"), SPAN_DANGER("<b>They drag you down!</b>"))
	var/bites = 10 + (behind ? 15 : 0) + (many > 1 ? 8 : 0) + (H.lying ? 25 : 0)
	var/roll = rand(1, 100)
	var/kind = roll <= bites ? "bite" : (roll <= bites + 32 ? "cut" : "scratch")
	if (kind == "scratch" && H.survivor?.has("Thin-skinned") && prob(45))
		kind = "cut"
	limb_act(kind == "bite" ? "dead bite" : "dead claw")
	limb_hold(16)
	var/zone
	if (behind || kind == "bite")
		zone = pick("head", "chest", "l_arm", "r_arm", "l_hand", "r_hand")
	else
		zone = pick("l_arm", "r_arm", "l_hand", "r_hand", "chest", "groin", "l_leg", "r_leg")
	var/obj/item/organ/external/part = H.get_organ(zone) || H.get_organ("chest")
	var/stopped = H.run_armor_check(zone, "melee", 0, "Your clothes stop [src]'s [kind == "bite" ? "teeth" : "nails"].", "Your clothes take part of it.")
	H.outbreak_struck()
	if (stopped >= 2 || H.outbreak_clothes_stop(part, kind, src))
		return
	var/where = parse_zone(zone)
	var/damage
	switch (kind)
		if ("bite")
			damage = rand(9, 15)
			playsound(src, pick('sound/weapons/bite.ogg', 'sound/weapons/bite_2.ogg'), 70, TRUE)
			H.visible_message(SPAN_DANGER("<b>[src] bites [H] in the [where]!</b>"), SPAN_DANGER("<b>[src] bites you in the [where]!</b>"))
		if ("cut")
			damage = rand(6, 10)
			playsound(src, 'sound/animals/zombie/zombiehit.ogg', 60, TRUE)
			H.visible_message(SPAN_DANGER("[src] tears [H]'s [where] open!"), SPAN_DANGER("[src] tears your [where] open!"))
		else
			damage = rand(2, 5)
			playsound(src, 'sound/animals/zombie/zombiehit.ogg', 50, TRUE)
			H.visible_message(SPAN_DANGER("[src] scratches [H]'s [where]!"), SPAN_DANGER("[src] scratches your [where]!"))
	if (H.lying && many >= 3)
		damage *= 2
	H.apply_damage(damage * strength(), BRUTE, part, stopped, sharp = TRUE, edge = kind != "scratch")
	if (!stopped)
		H.outbreak_infect(kind)

/// Notes that Z struck this person, and returns how many of the dead did so lately and are still at them.
/mob/living/human/proc/outbreak_mobbed(mob/living/simple_animal/hostile/human/zombie/walker/Z)
	LAZYINITLIST(outbreak_maulers)
	outbreak_maulers[Z] = world.time
	for (var/mob/living/simple_animal/hostile/human/zombie/walker/other as anything in outbreak_maulers)
		if (QDELETED(other) || world.time - outbreak_maulers[other] > MAUL_MEMORY || !within_reach(other, src))
			outbreak_maulers -= other
	return length(outbreak_maulers)

// ---------------------------------------------------------------- what is in the way

/// Climbs over or beats on what stands in the way there. Returns TRUE when it did either.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/force_way(way)
	for (var/one in ((way & (way - 1)) ? list(way, way & (NORTH|SOUTH), way & (EAST|WEST)) : list(way)))
		var/turf/T = get_step(src, one)
		if (!T || streamed_ground.is_filler(T))
			continue
		var/obj/structure/thing = in_the_way(T)
		if (!thing)
			continue
		if (outbreak_low(thing) && pose != WALKER_CRAWLING && !(loft_floor ? !loft_at(T, loft_floor.storey) : T.density))
			climb_over(thing, T)
		else
			beat(thing)
		return TRUE
	return FALSE

/// Returns what on T it has to break or climb, or null.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/in_the_way(turf/T, storey = storey_of(src))
	var/obj/structure/boards/nailed = boards_over(T, storey)
	if (nailed)
		return nailed
	for (var/obj/structure/S in storey_contents_at(T, storey))
		if (istype(S, /obj/structure/railing) && !(S.dir & get_dir(T, src)))
			continue // it runs along another side
		if ((S.density || S.fills_tile()) && !istype(S, /obj/structure/closet) && !istype(S, /obj/structure/props))
			return S
	return null

/// Returns TRUE for something the dead fall over rather than break.
/proc/outbreak_low(obj/structure/S)
	if (istype(S, /obj/structure/boards))
		return FALSE
	return S.climbable || istype(S, /obj/structure/grille/fence/picket) || istype(S, /obj/structure/window_frame)

/// Takes a step in way, slowly up into a broken window and headlong out of it. Returns TRUE when it moved.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/tread(way)
	var/turf/was = loc
	var/storey = storey_of(src)
	if (!way || !step(src, way) || loc == was)
		return FALSE
	if (window_frame_on(was, storey))
		visible_message(SPAN_WARNING(pose == WALKER_CRAWLING ? "[src] drags itself through the window." : "[src] tumbles through the window."))
		playsound(src, 'sound/effects/thud.ogg', 45, TRUE)
		sprawl(18)
	else if (window_frame_on(loc, storey_of(src)))
		next_act += SILL_TIME
	return TRUE

/// Lies where it fell for time deciseconds. Someone right beside it can be knocked off balance.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/sprawl(time)
	set_pose(WALKER_DOWN, time)
	next_act = max(next_act, world.time + time)
	if (prey && within_reach(prey, src) && prob(35))
		prey.Weaken(1)
		to_chat(prey, SPAN_DANGER("[src] falls against you and you lose your balance!"))

/// Tumbles over thing onto T and lies there a moment.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/climb_over(obj/structure/thing, turf/T)
	visible_message(SPAN_WARNING("[src] tumbles over [thing]."))
	var/obj/structure/loft/floor = loft_floor ? loft_at(T, loft_floor.storey) : null
	forceMove(T)
	if (floor)
		npc_loft_land_on(floor)
	sprawl(18)

/// Beats on thing until it gives.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/beat(obj/structure/thing)
	next_act = world.time + 13
	deaf = TRUE // to its own banging, or it would forget where it was going
	dir = get_dir(src, thing) || dir
	do_attack_animation(thing)
	var/damage = rand(5, 10) * strength()
	if (istype(thing, /obj/structure/boards))
		var/obj/structure/boards/B = thing
		playsound(B, 'sound/effects/wooddoorhit.ogg', 70, TRUE)
		B.batter(damage)
	else if (istype(thing, /obj/structure/window))
		var/obj/structure/window/W = thing
		W.take_damage(damage)
	else if (istype(thing, /obj/structure/simple_door))
		playsound(thing, 'sound/effects/wooddoorhit.ogg', 80, TRUE)
		if (istype(thing, /obj/structure/simple_door/key_door))
			var/obj/structure/simple_door/key_door/D = thing
			D.update_damage(-damage)
		else
			thing.health -= damage
			if (thing.health <= 0)
				thing.visible_message(SPAN_DANGER("[thing] gives way!"))
				qdel(thing)
	else if (istype(thing, /obj/structure/grille))
		var/obj/structure/grille/G = thing
		playsound(G, G.hitsound, 70, TRUE)
		G.health -= damage / 3
		G.healthcheck()
	else
		playsound(thing, 'sound/effects/wooddoorhit.ogg', 70, TRUE)
		thing.health -= damage
		if (thing.health <= 0)
			thing.visible_message(SPAN_DANGER("[thing] gives way!"))
			qdel(thing)
	deaf = FALSE
	// The banging brings others.
	for (var/mob/living/simple_animal/hostile/human/zombie/walker/Z in range(7, src))
		if (Z != src && !Z.prey && Z.goal_until < world.time && prob(30))
			Z.hear(loc, 7, storey_of(src))
	if (!prey && prob(3))
		goal_until = 0

// ---------------------------------------------------------------- what people do to them

/// Returns TRUE when M comes from behind and it has not noticed them.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/taken_unawares(mob/living/M)
	var/way = get_dir(src, M)
	return prey != M && (pose == WALKER_LYING || !(way & dir))

/mob/living/simple_animal/hostile/human/zombie/walker/attack_hand(mob/living/human/M)
	if (!istype(M) || stat == DEAD)
		return ..()
	switch (M.a_intent)
		if (I_DISARM)
			M.setClickCooldown(DEFAULT_ATTACK_COOLDOWN)
			M.do_attack_animation(src)
			playsound(src, 'sound/weapons/punchmiss.ogg', 50, TRUE)
			shoved(M)
			return
		if (I_HARM)
			if (pose != WALKER_STANDING)
				M.setClickCooldown(DEFAULT_ATTACK_COOLDOWN)
				M.limb_blow_next = "stomp"
				M.do_attack_animation(src)
				stomped(M)
				return
	..()
	if (!QDELETED(src) && stat != DEAD)
		notice(M)

/// M pushes it: it falls, or gives ground.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/shoved(mob/living/human/M)
	var/crowd = -1
	for (var/mob/living/simple_animal/hostile/human/zombie/walker/Z in range(1, M))
		crowd++
	notice(M)
	M.outbreak_held_until = 0
	if (pose != WALKER_STANDING)
		return
	var/way = get_dir(M, src)
	step(src, way)
	if (prob(65 - crowd * 12))
		M.visible_message(SPAN_WARNING("[M] shoves [src] over."), SPAN_NOTICE("You shove [src] over."))
		set_pose(WALKER_DOWN, rand(20, 40))
	else
		M.visible_message(SPAN_WARNING("[M] shoves [src] back."), SPAN_NOTICE("You shove [src] back."))
		next_act = max(next_act, world.time + 8)

/// M stamps on it while it is down.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/stomped(mob/living/human/M)
	playsound(src, 'sound/effects/gore/fallsmash.ogg', 50, TRUE)
	M.visible_message(SPAN_DANGER("[M] stamps on [src]'s head!"), SPAN_DANGER("You stamp on [src]'s head!"))
	lastattacker = M
	adjustBruteLoss(rand(14, 26) * (M.shoes ? 1.3 : 0.8))
	if (stat != DEAD)
		notice(M)

/mob/living/simple_animal/hostile/human/zombie/walker/hit_with_weapon(obj/item/O, mob/living/user, effective_force, hit_zone)
	var/unaware = taken_unawares(user)
	var/before = health
	. = ..()
	if (QDELETED(src) || stat == DEAD || !ishuman(user))
		return
	if (health < before)
		if (unaware)
			// It never saw it coming.
			adjustBruteLoss(O.force * 1.5)
			if (stat == DEAD)
				return
		if (pose == WALKER_STANDING && prob(O.sharp ? 15 : 30))
			set_pose(WALKER_DOWN, rand(15, 30))
		else
			limb_struck(user)
			next_act = max(next_act, world.time + 6)
	notice(user)

/mob/living/simple_animal/hostile/human/zombie/walker/bullet_act(obj/item/projectile/P)
	. = ..()
	if (!QDELETED(src) && stat != DEAD)
		limb_struck(P?.firer)
	if (!QDELETED(src) && stat != DEAD && ishuman(P?.firer))
		hear(get_turf(P.firer), 60)

/mob/living/simple_animal/hostile/human/zombie/walker/death(gibbed, deathmessage = "crumples and lies still.")
	if (stat == DEAD)
		return
	var/datum/outbreak/O = outbreak()
	. = ..(gibbed, deathmessage)
	if (!O || QDELETED(src))
		return
	O.dead.walkers -= src
	O.dead.killed++
	var/mob/living/human/killer = lastattacker
	if (istype(killer) && killer.survivor)
		killer.survivor.kills++
		tutorial_event_for(killer, "dead_one") // lessons.dm
	if (!isturf(loc))
		return
	var/obj/structure/outbreak_body/B = new(loc)
	if (storey_of(src))
		storey_put_new(B, storey_of(src))
	B.take_from(src)
	free_views_show(B)
	qdel(src)

#undef MAUL_MEMORY
#undef SILL_TIME
