// Unified 3-tier NPC LOD engine with hysteresis, deadline queues, save freeze,
// plain-item fold whitelist, safe dt-scaled biology, in-place hibernation for
// offline player away workers, and rollback-safe npc_lod_v1 map-record storage.

var/global/list/npc_lod_actors = null
var/global/list/npc_lod_live_ids = null
var/global/datum/deadline_queue/npc_lod_tier0_queue = null
var/global/datum/deadline_queue/npc_lod_tier1_queue = null
var/global/npc_lod_next_id = 1
var/global/npc_lod_save_paused = FALSE

/mob/living/simple_animal
	var/tmp/npc_lod_tier = NPC_LOD_TIER2
	var/tmp/npc_lod_last_bio = 0
	var/tmp/npc_lod_tier1_due = FALSE
	var/npc_lod_actor_id = null

/mob/living/human
	var/tmp/npc_lod_tier = NPC_LOD_TIER2
	var/tmp/npc_lod_hibernating = FALSE
	var/tmp/npc_lod_hibernated_until = 0

/datum/npc_actor
	var/actor_id = 0
	var/actor_type = ""
	var/x = 1
	var/y = 1
	var/z = 1
	var/storey = 0
	var/faction = ""
	var/behaviour = "wander"
	var/name = ""
	var/health = 20
	var/maxHealth = 20
	var/simplehunger = 1000
	var/list/plain_items = null
	var/next_tick_at = 0
	var/last_bio_at = 0

/datum/npc_actor/proc/to_record()
	var/list/R = list(
		"actor_id" = actor_id,
		"actor_type" = actor_type,
		"x" = x,
		"y" = y,
		"z" = z,
		"storey" = storey,
		"faction" = faction,
		"behaviour" = behaviour,
		"name" = name,
		"health" = health,
		"maxHealth" = maxHealth,
		"simplehunger" = simplehunger
	)
	if (length(plain_items))
		R["plain_items"] = plain_items.Copy()
	return R

/datum/npc_actor/proc/from_record(list/R)
	if (!islist(R))
		return FALSE
	var/id = R["actor_id"]
	var/tpath = R["actor_type"]
	if (!isnum(id) || id <= 0 || !istext(tpath) || !length(tpath))
		return FALSE
	var/resolved = text2path(tpath)
	if (!ispath(resolved, /mob/living/simple_animal))
		return FALSE
	var/rx = R["x"]
	var/ry = R["y"]
	var/rz = R["z"]
	if (!isnum(rx) || !isnum(ry) || !isnum(rz))
		return FALSE
	actor_id = round(id)
	actor_type = tpath
	x = max(1, min(world.maxx, round(rx)))
	y = max(1, min(world.maxy, round(ry)))
	z = max(1, min(world.maxz, round(rz)))
	storey = isnum(R["storey"]) ? round(R["storey"]) : 0
	faction = istext(R["faction"]) ? R["faction"] : ""
	behaviour = istext(R["behaviour"]) ? R["behaviour"] : "wander"
	name = istext(R["name"]) ? R["name"] : ""
	maxHealth = isnum(R["maxHealth"]) && R["maxHealth"] > 0 ? R["maxHealth"] : 20
	health = isnum(R["health"]) ? clamp(R["health"], 1, maxHealth) : maxHealth
	simplehunger = isnum(R["simplehunger"]) ? clamp(R["simplehunger"], 0, 1000) : 1000
	plain_items = null
	var/list/saved_items = R["plain_items"]
	if (islist(saved_items) && length(saved_items))
		var/list/clean = list()
		for (var/list/entry in saved_items)
			if (!islist(entry))
				continue
			var/ipath = entry["type"]
			var/amt = entry["amount"]
			if (!istext(ipath) || !isnum(amt) || amt < 1)
				continue
			var/resolved_item = text2path(ipath)
			if (!ispath(resolved_item, /obj/item/stack))
				continue
			clean += list(list("type" = ipath, "amount" = round(amt)))
		if (length(clean))
			plain_items = clean
	return TRUE

/proc/npc_lod_ensure_state()
	if (!npc_lod_actors)
		npc_lod_actors = list()
	if (!npc_lod_live_ids)
		npc_lod_live_ids = list()
	if (!npc_lod_tier0_queue)
		npc_lod_tier0_queue = new /datum/deadline_queue(NPC_LOD_T0_TICK)
	if (!npc_lod_tier1_queue)
		npc_lod_tier1_queue = new /datum/deadline_queue(NPC_LOD_T1_TICK)

/proc/npc_lod_track_live_id(mob/living/simple_animal/A)
	if (!istype(A) || QDELETED(A) || !isnum(A.npc_lod_actor_id) || A.npc_lod_actor_id <= 0)
		return
	if (!npc_lod_live_ids)
		npc_lod_live_ids = list()
	npc_lod_live_ids["[A.npc_lod_actor_id]"] = A

/proc/npc_lod_untrack_live_id(mob/living/simple_animal/A)
	if (!npc_lod_live_ids || !istype(A) || !isnum(A.npc_lod_actor_id) || A.npc_lod_actor_id <= 0)
		return
	var/key = "[A.npc_lod_actor_id]"
	if (npc_lod_live_ids[key] == A)
		npc_lod_live_ids -= key

/proc/npc_lod_transitions_blocked()
	return persistence_save_in_progress || npc_lod_save_paused

/proc/npc_lod_pause_for_save()
	npc_lod_save_paused = TRUE

/proc/npc_lod_resume_after_save()
	npc_lod_save_paused = FALSE

/proc/npc_safe_bio_dt(last_time, now = world.time)
	if (!isnum(last_time) || last_time <= 0 || now <= last_time)
		return 1
	return clamp(round((now - last_time) / 10), 1, NPC_LOD_MAX_HAZARD_DT)

/proc/npc_bio_needs_fast_tick(mob/living/simple_animal/A)
	if (!istype(A) || QDELETED(A))
		return FALSE
	if (A.health < A.maxHealth || A.on_fire || A.fire_alert || A.radiation > 0 || weather_hail_about)
		return TRUE
	if (A.starves && A.simplehunger < 200)
		return TRUE
	return FALSE

/// Strict whitelist: only plain healthy idle ground-storey simple_animals
/// carrying nothing except plain /obj/item/stack catalog stacks may fold to
/// Tier 0. Never fold offline player /mob/living/human bodies, vendors, traders,
/// pets, complex_animals, mounts/hitched carts, storey mobs, pregnant/cub
/// animals, books, relics, guns, paper, containers, or mobs linked to spawners.
/// A folded animal is made anew from its type, so one with anything of its own
/// to keep (its age, line, trust, home or load) stays in the world.
/mob/living/simple_animal/proc/can_fold_to_tier0()
	if (domesticable || livestock_kind(src) || livestock_juvenile() || length(friends) || npc_is_pilgrim)
		return FALSE
	return !on_demand_transient // land_wildlife.dm takes these away itself

/mob/living/simple_animal/deer/can_fold_to_tier0()
	return ..() && !babydeer

/mob/living/simple_animal/deer/reindeer/male/can_fold_to_tier0()
	return ..() && !babyreindeer

/mob/living/simple_animal/deer/dikdik/male/can_fold_to_tier0()
	return ..() && !babydikdikdeer

/mob/living/simple_animal/boar_boar/can_fold_to_tier0()
	return ..() && !piglet

/mob/living/simple_animal/boar_gilt/can_fold_to_tier0()
	return ..() && !piglet

/mob/living/simple_animal/bison/can_fold_to_tier0()
	return ..() && !calf

/mob/living/simple_animal/bisonbull/can_fold_to_tier0()
	return ..() && !calf

/mob/living/simple_animal/camel/can_fold_to_tier0()
	return FALSE // may carry packs

/mob/living/simple_animal/pigeon/can_fold_to_tier0()
	return ..() && !pigeon_home_id

/mob/living/simple_animal/civilian/can_fold_to_tier0()
	return FALSE // people, some of them held hostage

/mob/living/simple_animal/hostage/can_fold_to_tier0()
	return FALSE

/mob/living/simple_animal/hostile/poison/snake/can_fold_to_tier0()
	return ..() && !venom_milked

/mob/living/simple_animal/sea/can_fold_to_tier0()
	return ..() && !sea_keep

/proc/npc_can_fold_to_tier0(mob/living/simple_animal/A)
	if (!istype(A) || QDELETED(A))
		return FALSE
	if (A.client || A.stat != CONSCIOUS || !isturf(A.loc))
		return FALSE
	if (A.origin || A.rider || A.buckled || A.hitched_cart || A.following_mob || A.target_mob || A.pulling || A.pulledby || A.provoked_by)
		return FALSE
	if (storey_of_own(A) != 0)
		return FALSE
	if (A.stance != HOSTILE_STANCE_IDLE)
		return FALSE
	if (npc_bio_needs_fast_tick(A))
		return FALSE
	if (!A.can_fold_to_tier0())
		return FALSE
	if (istype(A, /mob/living/simple_animal/pet) || istype(A, /mob/living/simple_animal/complex_animal) || istype(A, /mob/living/simple_animal/hostile/commanded) || istype(A, /mob/living/simple_animal/hostile/human) || istype(A, /mob/living/simple_animal/npc_vendor) || istype(A, /mob/living/simple_animal/pepelsibirsk_trader))
		return FALSE
	if (("pregnant" in A.vars) && A.vars["pregnant"])
		return FALSE
	if (("cub" in A.vars) && A.vars["cub"])
		return FALSE
	if (istype(A, /mob/living/simple_animal/hostile/wolf))
		var/mob/living/simple_animal/hostile/wolf/W = A
		if (W.cub || W.pregnant || W.btype != initial(W.btype))
			return FALSE
	if (istype(A, /mob/living/simple_animal/hostile/bear))
		var/mob/living/simple_animal/hostile/bear/B = A
		if (B.cub || B.pregnant || B.btype != initial(B.btype))
			return FALSE
	for (var/atom/I in A.contents)
		if (!istype(I, /obj/item/stack))
			return FALSE
		if (istype(I, /obj/item/weapon/book) || istype(I, /obj/item/weapon/paper) || istype(I, /obj/item/weapon/gun) || istype(I, /obj/item/weapon/storage))
			return FALSE
		if (length(I.contents))
			return FALSE
	return TRUE

/proc/npc_lod_fold_actor(mob/living/simple_animal/A)
	if (npc_lod_transitions_blocked() || !npc_can_fold_to_tier0(A))
		return null
	var/turf/T = get_turf(A)
	if (!T)
		return null
	npc_lod_ensure_state()
	var/id = A.npc_lod_actor_id
	if (!isnum(id) || id <= 0)
		id = npc_lod_next_id++
		A.npc_lod_actor_id = id
	var/key = "[id]"
	if (npc_lod_actors[key])
		return npc_lod_actors[key]
	var/datum/npc_actor/actor = new /datum/npc_actor()
	actor.actor_id = id
	actor.actor_type = "[A.type]"
	actor.x = T.x
	actor.y = T.y
	actor.z = T.z
	actor.storey = storey_of_own(A)
	actor.faction = "[A.faction]"
	actor.behaviour = "[A.behaviour]"
	actor.name = "[A.name]"
	actor.health = A.health
	actor.maxHealth = A.maxHealth
	actor.simplehunger = A.simplehunger
	actor.last_bio_at = world.time
	actor.next_tick_at = world.time + NPC_LOD_T0_TICK
	var/list/items = null
	for (var/obj/item/stack/S in A.contents)
		if (!items)
			items = list()
		items += list(list("type" = "[S.type]", "amount" = max(1, round(S.amount))))
	actor.plain_items = items
	npc_lod_actors[key] = actor
	npc_lod_tier1_queue.cancel(A)
	npc_lod_tier0_queue.schedule(actor, actor.next_tick_at)
	npc_spatial_unindex_mob(A)
	qdel(A)
	return actor

/proc/npc_lod_turf_walkable(turf/T)
	if (!T || T.density)
		return FALSE
	if (istype(T, /turf/floor/beach/water))
		return FALSE
	if (istype(T, /turf/floor/broken_floor) && !T.iscovered())
		return FALSE
	if (sea_storey_is_water(T, 0))
		return FALSE
	for (var/atom/A in storey_contents(T, 0))
		if (A.density)
			return FALSE
	return TRUE

/// Picks a walkable non-water, non-open-space turf near the actor's saved (x, y, z)
/// that stays out of observer outbreak_sees() LOS when possible, never teleporting
/// across barriers to an arbitrary tile around an observer.
/proc/npc_lod_project_spawn_turf(x, y, z, storey = 0)
	var/base_x = clamp(round(x), 1, world.maxx)
	var/base_y = clamp(round(y), 1, world.maxy)
	var/base_z = clamp(round(z), 1, world.maxz)
	var/turf/fallback = locate(base_x, base_y, base_z)
	var/list/turfs = npc_observer_macro_turfs
	if (!length(turfs))
		turfs = ecology_observer_turfs
	if (!length(turfs))
		return fallback
	var/turf/best_open = null
	for (var/attempt = 1, attempt <= 16, attempt++)
		var/tx = attempt == 1 ? base_x : clamp(base_x + rand(-6, 6), 1, world.maxx)
		var/ty = attempt == 1 ? base_y : clamp(base_y + rand(-6, 6), 1, world.maxy)
		var/turf/cand = locate(tx, ty, base_z)
		if (!npc_lod_turf_walkable(cand))
			continue
		if (!best_open)
			best_open = cand
		var/seen = FALSE
		for (var/turf/O in turfs)
			if (!O || O.z != base_z)
				continue
			if (max(abs(O.x - tx), abs(O.y - ty)) <= NPC_LOD_T2_ENTER && outbreak_sees(O, cand))
				seen = TRUE
				break
		if (!seen)
			return cand
	return best_open || fallback

/proc/npc_lod_materialize_actor(datum/npc_actor/actor)
	if (!istype(actor) || npc_lod_transitions_blocked())
		return null
	npc_lod_ensure_state()
	var/key = "[actor.actor_id]"
	var/mob/living/simple_animal/existing = npc_lod_live_ids[key]
	if (istype(existing) && !QDELETED(existing) && existing.npc_lod_actor_id == actor.actor_id)
		npc_lod_actors -= key
		npc_lod_tier0_queue.cancel(actor)
		return existing
	if (existing)
		npc_lod_live_ids -= key
	var/tpath = text2path(actor.actor_type)
	if (!ispath(tpath, /mob/living/simple_animal))
		npc_lod_actors -= key
		npc_lod_tier0_queue.cancel(actor)
		return null
	var/turf/spawn_turf = npc_lod_project_spawn_turf(actor.x, actor.y, actor.z, actor.storey)
	if (!spawn_turf)
		return null
	var/mob/living/simple_animal/M = new tpath(spawn_turf)
	if (QDELETED(M))
		return null
	M.npc_lod_actor_id = actor.actor_id
	if (length(actor.name))
		M.name = actor.name
	if (length(actor.faction))
		M.faction = actor.faction
	if (length(actor.behaviour))
		M.behaviour = actor.behaviour
	M.maxHealth = actor.maxHealth
	M.health = clamp(actor.health, 1, M.maxHealth)
	M.simplehunger = actor.simplehunger
	if (length(actor.plain_items))
		for (var/list/entry in actor.plain_items)
			var/ipath = text2path(entry["type"])
			if (ispath(ipath, /obj/item/stack))
				var/obj/item/stack/S = new ipath(M)
				S.amount = max(1, round(entry["amount"]))
	M.npc_lod_tier = NPC_LOD_TIER1
	M.npc_lod_last_bio = world.time
	M.npc_lod_tier1_due = FALSE
	npc_lod_actors -= key
	npc_lod_tier0_queue.cancel(actor)
	npc_lod_tier1_queue.schedule(M, world.time + NPC_LOD_T1_TICK)
	npc_lod_track_live_id(M)
	npc_spatial_index_mob(M)
	if (land_wildlife_on_demand() && land_wildlife_adoptable(M))
		M.on_demand_transient = TRUE // wild: the land takes it away again and no save keeps it
	return M

/proc/npc_lod_update_tier(mob/living/simple_animal/A)
	if (!istype(A) || QDELETED(A) || A.client || A.stat == DEAD || !isturf(A.loc))
		return NPC_LOD_TIER2
	var/dist = npc_nearest_observer_dist(get_turf(A))
	if (A.npc_lod_tier == NPC_LOD_TIER2)
		if (dist > NPC_LOD_T2_EXIT)
			A.npc_lod_tier = NPC_LOD_TIER1
			A.npc_lod_last_bio = world.time
			A.npc_lod_tier1_due = FALSE
			npc_lod_ensure_state()
			npc_lod_tier1_queue.schedule(A, world.time + NPC_LOD_T1_TICK)
	else if (A.npc_lod_tier == NPC_LOD_TIER1)
		if (dist <= NPC_LOD_T2_ENTER)
			A.npc_lod_tier = NPC_LOD_TIER2
			A.npc_lod_tier1_due = FALSE
			if (npc_lod_tier1_queue)
				npc_lod_tier1_queue.cancel(A)
		else if (dist > NPC_LOD_T1_EXIT && !npc_lod_transitions_blocked() && npc_can_fold_to_tier0(A))
			npc_lod_fold_actor(A)
			return NPC_LOD_TIER0
	return A.npc_lod_tier

/proc/npc_lod_should_skip_life(mob/living/simple_animal/A)
	if (!istype(A) || QDELETED(A) || A.client || A.stat == DEAD || !isturf(A.loc))
		return FALSE
	var/tier = npc_lod_update_tier(A)
	if (QDELETED(A) || tier == NPC_LOD_TIER0)
		return TRUE
	if (tier == NPC_LOD_TIER2)
		return FALSE
	var/now = world.time
	if (npc_bio_needs_fast_tick(A))
		if (now - A.npc_lod_last_bio < NPC_LOD_BIO_TICK)
			return TRUE
		A.npc_lod_last_bio = now
		return FALSE
	if (A.npc_lod_tier1_due)
		A.npc_lod_tier1_due = FALSE
		A.npc_lod_last_bio = now
		return FALSE
	return TRUE

/// Tier-0 In-Place Hibernation for offline player /mob/living/human away workers.
/// NEVER qdel()s the human so they remain raidable and visible to era_loss.dm.
/proc/npc_lod_away_worker_tick_allowed(mob/living/human/H)
	if (!istype(H) || QDELETED(H))
		return FALSE
	if (H.client || H.stat || H.on_fire || H.health < H.maxHealth)
		H.npc_lod_hibernating = FALSE
		H.npc_lod_hibernated_until = 0
		H.npc_lod_tier = NPC_LOD_TIER2
		return TRUE
	var/turf/T = get_turf(H)
	if (!T)
		return FALSE
	var/dist = npc_nearest_observer_dist(T)
	if (dist <= NPC_LOD_T1_ENTER)
		H.npc_lod_hibernating = FALSE
		H.npc_lod_hibernated_until = 0
		H.npc_lod_tier = dist <= NPC_LOD_T2_ENTER ? NPC_LOD_TIER2 : NPC_LOD_TIER1
		return TRUE
	if (dist > NPC_LOD_T1_EXIT)
		H.npc_lod_hibernating = TRUE
		H.npc_lod_tier = NPC_LOD_TIER0
		if (world.time < H.npc_lod_hibernated_until)
			return FALSE
		H.npc_lod_hibernated_until = world.time + NPC_LOD_AWAY_T0_TICK
		return TRUE
	return !H.npc_lod_hibernating

/proc/npc_lod_on_observer_cells_changed()
	npc_lod_wake_timer_pending = FALSE
	if (npc_lod_transitions_blocked())
		return
	if (length(npc_lod_actors))
		var/list/keys = npc_lod_actors.Copy()
		for (var/k in keys)
			var/datum/npc_actor/actor = npc_lod_actors[k]
			if (!istype(actor))
				npc_lod_actors -= k
				continue
			var/turf/T = locate(actor.x, actor.y, actor.z)
			if (T && npc_nearest_observer_dist(T) <= NPC_LOD_T1_ENTER)
				npc_lod_materialize_actor(actor)
	for (var/mob/living/human/H in human_mob_list)
		if (QDELETED(H) || !H.npc_lod_hibernating)
			continue
		var/turf/HT = get_turf(H)
		if (HT && npc_nearest_observer_dist(HT) <= NPC_LOD_T1_ENTER)
			H.npc_lod_hibernating = FALSE
			H.npc_lod_hibernated_until = 0
			H.npc_lod_tier = NPC_LOD_TIER1

/proc/npc_lod_process_queues(limit = NPC_LOD_MAX_QUEUE_BATCH)
	if (npc_lod_transitions_blocked())
		return 0
	npc_lod_ensure_state()
	var/processed = 0
	var/list/due0 = npc_lod_tier0_queue.pop_due(world.time, limit)
	for (var/datum/npc_actor/actor in due0)
		processed++
		if (!istype(actor) || npc_lod_actors["[actor.actor_id]"] != actor)
			continue
		var/turf/T = locate(actor.x, actor.y, actor.z)
		if (T && npc_nearest_observer_dist(T) <= NPC_LOD_T1_ENTER)
			npc_lod_materialize_actor(actor)
		else
			actor.next_tick_at = world.time + NPC_LOD_T0_TICK
			npc_lod_tier0_queue.schedule(actor, actor.next_tick_at)
	var/list/due1 = npc_lod_tier1_queue.pop_due(world.time, limit)
	for (var/mob/living/simple_animal/A in due1)
		processed++
		if (!istype(A) || QDELETED(A) || A.client || A.stat == DEAD || A.npc_lod_tier != NPC_LOD_TIER1)
			continue
		A.npc_lod_tier1_due = TRUE
		npc_lod_tier1_queue.schedule(A, world.time + NPC_LOD_T1_TICK)
	return processed

/// Returns TRUE when a put-away animal is wild, unnamed, carries nothing and is of a kind that returns by itself (land_wildlife.dm).
/proc/npc_lod_actor_untamed(datum/npc_actor/actor)
	if (length(actor.plain_items))
		return FALSE
	var/path = text2path(actor.actor_type)
	if (!path || !wildlife_returns(path))
		return FALSE
	var/colour = null
	if (ispath(path, /mob/living/simple_animal/hostile/wolf))
		var/mob/living/simple_animal/hostile/wolf/W = path
		colour = initial(W.btype)
	else if (ispath(path, /mob/living/simple_animal/hostile/bear))
		var/mob/living/simple_animal/hostile/bear/B = path
		colour = initial(B.btype)
	return !animal_given_name(path, actor.name, colour)

/// Forgets the put-away wild animals an older save brought along. Returns how many.
/proc/npc_lod_drop_wildlife()
	. = 0
	for (var/key in npc_lod_actors?.Copy())
		var/datum/npc_actor/actor = npc_lod_actors[key]
		if (!istype(actor) || !npc_lod_actor_untamed(actor))
			continue
		npc_lod_actors -= key
		npc_lod_tier0_queue.cancel(actor)
		.++
	if (.)
		log_game("Ecology: [.] put-away wild animals from the save were let go.")

/proc/npc_lod_capture_record()
	if (!length(npc_lod_actors))
		return null
	var/list/out = list()
	for (var/k in npc_lod_actors)
		var/datum/npc_actor/actor = npc_lod_actors[k]
		if (istype(actor) && !npc_lod_actor_untamed(actor))
			out += list(actor.to_record())
	if (!length(out))
		return null
	return list("version" = 1, "next_id" = npc_lod_next_id, "actors" = out)

/proc/npc_lod_restore_record(list/data)
	if (!islist(data) || data["version"] != 1)
		return 0
	var/list/raw_actors = data["actors"]
	if (!islist(raw_actors) || !length(raw_actors))
		return 0
	npc_lod_ensure_state()
	var/saved_next = data["next_id"]
	if (isnum(saved_next) && saved_next > npc_lod_next_id)
		npc_lod_next_id = round(saved_next)
	var/restored = 0
	for (var/list/R in raw_actors)
		var/datum/npc_actor/actor = new /datum/npc_actor()
		if (!actor.from_record(R))
			continue
		var/key = "[actor.actor_id]"
		var/mob/living/simple_animal/existing = npc_lod_live_ids[key]
		if (existing && (QDELETED(existing) || existing.npc_lod_actor_id != actor.actor_id))
			npc_lod_live_ids -= key
			existing = null
		if (existing || npc_lod_actors[key])
			continue
		npc_lod_actors[key] = actor
		actor.next_tick_at = world.time + NPC_LOD_T0_TICK
		npc_lod_tier0_queue.schedule(actor, actor.next_tick_at)
		if (actor.actor_id >= npc_lod_next_id)
			npc_lod_next_id = actor.actor_id + 1
		restored++
	return restored
