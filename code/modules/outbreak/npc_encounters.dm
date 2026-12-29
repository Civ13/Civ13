// Autonomous NPC survivors and outskirts looters in an Outbreak county
// (events.dm).
//
// When county events are enabled, solo and small-group survivors occasionally
// meet wandering NPC survivors who fight walkers, shelter indoors at night and
// share spare gauze or canned food once when approached peacefully. When
// survivor-on-survivor fighting is enabled in Outbreak Settings, rare hostile
// outskirts looters also prowl abandoned blocks after day two.

#define OUTBREAK_NPC_CHECK (30 SECONDS)
#define OUTBREAK_NPC_COOLDOWN (8 MINUTES)
#define OUTBREAK_NPC_STAY (12 MINUTES)
#define OUTBREAK_NPC_CAP 2

/datum/outbreak
	var/tmp/list/live_npcs = null
	var/tmp/next_npc_check = 0
	var/tmp/next_npc_spawn = 0

/mob/living/simple_animal/hostile/human/outbreak_scavenger
	name = "wandering survivor"
	desc = "A tired survivor carrying a scavenged pack and keeping watch for the dead."
	icon_state = "pirate_friendly1"
	icon_dead = "pirate_friendly_dead"
	faction = "Survivors"
	behaviour = "defends"
	starves = FALSE
	speak_chance = 0
	maxHealth = 110
	health = 110
	melee_damage_lower = 15
	melee_damage_upper = 24
	attacktext = "strikes"
	should_save = FALSE
	var/tmp/depart_at = 0
	var/tmp/shared_aid = FALSE
	var/tmp/mob/living/provoked_attacker = null

/mob/living/simple_animal/hostile/human/outbreak_scavenger/New()
	..()
	should_save = FALSE

/mob/living/simple_animal/hostile/human/outbreak_scavenger/Destroy()
	var/datum/outbreak/O = outbreak()
	if (O && islist(O.live_npcs))
		O.live_npcs -= src
	SET_WEAK(provoked_attacker, null)
	return ..()

/mob/living/simple_animal/hostile/human/outbreak_scavenger/attackby(obj/item/O, mob/user)
	if (isliving(user) && user != src && user.a_intent != I_HELP)
		var/mob/living/L = user
		SET_WEAK(provoked_attacker, L)
		npc_set_combat_target(L)
		stance = HOSTILE_STANCE_ATTACK
	return ..()

/mob/living/simple_animal/hostile/human/outbreak_scavenger/FindTarget(list/precomputed_targets = null)
	if (provoked_attacker && !QDELETED(provoked_attacker) && provoked_attacker.stat == CONSCIOUS && get_dist(src, provoked_attacker) <= aggro_vision_range)
		return provoked_attacker
	var/list/candidates = islist(precomputed_targets) ? precomputed_targets : ListTargets(aggro_vision_range)
	for (var/atom/A in candidates)
		if (!isliving(A) || A == src || !SA_attackable(A))
			continue
		var/mob/living/L = A
		if (L.stat == DEAD || storey_of(L) != storey_of(src))
			continue
		if (istype(L, /mob/living/simple_animal/hostile/human/zombie) || istype(L, /mob/living/simple_animal/hostile/human/outbreak_bandit))
			return L
	return null

/mob/living/simple_animal/hostile/human/outbreak_scavenger/attack_hand(mob/living/human/user)
	if (istype(user) && user.stat == CONSCIOUS && user.a_intent == I_HARM && within_reach(user, src))
		SET_WEAK(provoked_attacker, user)
		npc_set_combat_target(user)
		stance = HOSTILE_STANCE_ATTACK
		return ..()
	if (!istype(user) || user.stat != CONSCIOUS || user.a_intent != I_HELP || !within_reach(user, src))
		return ..()
	if (provoked_attacker == user)
		return ..()
	if (shared_aid)
		to_chat(user, SPAN_NOTICE("The survivor says, \"Keep low and watch the windows. That was all I could spare.\""))
		return
	shared_aid = TRUE
	var/turf/drop_turf = get_turf(user) || get_turf(src)
	if (!drop_turf)
		return
	var/aid_path = user.getTotalDmg() > 15 ? /obj/item/stack/medical/bruise_pack/gauze : /obj/item/weapon/can/filled
	var/obj/item/gift = new aid_path(drop_turf)
	user.put_in_hands(gift)
	to_chat(user, SPAN_NOTICE("The survivor hands you \the [gift] and whispers, \"Stay quiet out here.\""))

/// Day/night survival step: seeks indoor cover at night and fights nearby walkers.
/mob/living/simple_animal/hostile/human/outbreak_scavenger/proc/tick_scavenger()
	if (QDELETED(src) || stat != CONSCIOUS)
		return
	if (!target_mob)
		var/mob/living/threat = FindTarget()
		if (threat)
			npc_set_combat_target(threat)
			stance = HOSTILE_STANCE_ATTACK
			return
	if (target_mob)
		return
	var/at_night = (time_of_day == "Night" || time_of_day == "Dark Night")
	var/area/here_area = get_area(src)
	if (at_night && (!here_area || here_area.location != AREA_INSIDE))
		for (var/turf/T in range(10, src))
			if (T.density)
				continue
			var/area/A = get_area(T)
			if (A && A.location == AREA_INSIDE)
				do_movement(T)
				return

/mob/living/simple_animal/hostile/human/outbreak_bandit
	name = "outskirts looter"
	desc = "An armed scavenger picking over abandoned houses on the edge of town."
	icon_state = "bandit2"
	icon_dead = "bandit2_dead"
	faction = "Outbreak Bandits"
	behaviour = "hostile"
	starves = FALSE
	speak_chance = 0
	maxHealth = 95
	health = 95
	melee_damage_lower = 13
	melee_damage_upper = 20
	attacktext = "strikes"
	should_save = FALSE
	var/tmp/depart_at = 0

/mob/living/simple_animal/hostile/human/outbreak_bandit/New()
	..()
	should_save = FALSE

/mob/living/simple_animal/hostile/human/outbreak_bandit/Destroy()
	var/datum/outbreak/O = outbreak()
	if (O && islist(O.live_npcs))
		O.live_npcs -= src
	return ..()

/// Periodic Outbreak NPC encounter loop driven from work_events().
/datum/outbreak/proc/work_npc_encounters()
	if (world.time < next_npc_check)
		return
	next_npc_check = world.time + OUTBREAK_NPC_CHECK
	if (settings.events != "yes")
		if (islist(live_npcs))
			for (var/mob/M in live_npcs.Copy())
				if (!QDELETED(M))
					qdel(M)
			live_npcs.Cut()
		return
	if (!live_npcs)
		live_npcs = list()
	for (var/mob/living/simple_animal/hostile/human/NPC in live_npcs.Copy())
		if (QDELETED(NPC) || NPC.stat == DEAD)
			live_npcs -= NPC
			continue
		var/expired = FALSE
		if (istype(NPC, /mob/living/simple_animal/hostile/human/outbreak_scavenger))
			var/mob/living/simple_animal/hostile/human/outbreak_scavenger/SC = NPC
			expired = world.time >= SC.depart_at
			if (!expired)
				SC.tick_scavenger()
		else if (istype(NPC, /mob/living/simple_animal/hostile/human/outbreak_bandit))
			var/mob/living/simple_animal/hostile/human/outbreak_bandit/BD = NPC
			expired = world.time >= BD.depart_at || settings.fighting != "yes"
		if (expired && !ecology_visible_to_players(get_turf(NPC), 4))
			live_npcs -= NPC
			qdel(NPC)
	if (length(live_npcs) >= OUTBREAK_NPC_CAP || world.time < next_npc_spawn || !dead.people.len)
		return
	var/mob/living/human/anchor = someone_outside()
	if (!anchor)
		return
	var/turf/center = get_turf(anchor)
	if (!center)
		return
	var/cwx = streamed_ground.world_x(center)
	var/cwy = streamed_ground.world_y(center)
	var/turf/spawn_turf = null
	for (var/attempt in 1 to 10)
		var/dx = pick(-1, 1) * rand(22, 32)
		var/dy = pick(-1, 1) * rand(22, 32)
		var/turf/candidate = streamed_ground.turf_at(clamp(cwx + dx, 10, streamed_ground.width - 10), clamp(cwy + dy, 10, streamed_ground.height - 10), FALSE)
		if (!candidate || streamed_ground.is_filler(candidate) || candidate.density || ecology_visible_to_players(candidate, 2))
			continue
		var/blocked = FALSE
		for (var/obj/O in storey_contents_at(candidate, 0))
			if (O.density)
				blocked = TRUE
				break
		if (!blocked)
			spawn_turf = candidate
			break
	if (!spawn_turf)
		return
	next_npc_spawn = world.time + OUTBREAK_NPC_COOLDOWN
	var/spawn_bandit = (settings.fighting == "yes" && days() >= 2 && prob(30))
	if (spawn_bandit)
		var/mob/living/simple_animal/hostile/human/outbreak_bandit/B = new(spawn_turf)
		B.depart_at = world.time + OUTBREAK_NPC_STAY
		live_npcs += B
	else
		var/mob/living/simple_animal/hostile/human/outbreak_scavenger/S = new(spawn_turf)
		S.depart_at = world.time + OUTBREAK_NPC_STAY
		live_npcs += S

#undef OUTBREAK_NPC_CHECK
#undef OUTBREAK_NPC_COOLDOWN
#undef OUTBREAK_NPC_STAY
#undef OUTBREAK_NPC_CAP
