// Better armed enemies: scavengers and contractors get a gun and spare magazines
// from a table and reload from what they carry, and a contractor leader with
// guards holds one place on the map in about half of the raids.

/// Returns the cached list of extraction boss markers in the world.
/proc/extraction_boss_markers()
	var/static/list/markers = list()
	return markers

/// Returns the guns enemies carry, by kind of enemy: gun -> weight, magazine and rounds fired at a time.
/proc/extraction_enemy_guns()
	var/static/list/guns = extraction_enemy_guns_table()
	return guns

/// Builds the table of enemy guns.
/proc/extraction_enemy_guns_table()
	return list(
		"scavenger" = list(
			/obj/item/weapon/gun/projectile/pistol/m9beretta = list("weight" = 40, "magazine" = /obj/item/ammo_magazine/m9beretta, "burst" = 1),
			/obj/item/weapon/gun/projectile/pistol/makarov = list("weight" = 40, "magazine" = /obj/item/ammo_magazine/makarov, "burst" = 1),
			/obj/item/weapon/gun/projectile/semiautomatic/sks = list("weight" = 12, "burst" = 1),
			/obj/item/weapon/gun/projectile/submachinegun/ak47 = list("weight" = 8, "magazine" = /obj/item/ammo_magazine/ak47, "burst" = 1)),
		"contractor" = list(
			/obj/item/weapon/gun/projectile/pistol/m9beretta = list("weight" = 15, "magazine" = /obj/item/ammo_magazine/m9beretta, "burst" = 1),
			/obj/item/weapon/gun/projectile/submachinegun/mp40/mp5 = list("weight" = 35, "magazine" = /obj/item/ammo_magazine/mp40/mp5, "burst" = 3),
			/obj/item/weapon/gun/projectile/submachinegun/ak74m = list("weight" = 30, "magazine" = /obj/item/ammo_magazine/ak74/ak74m, "burst" = 2),
			/obj/item/weapon/gun/projectile/submachinegun/m16/commando/m4 = list("weight" = 20, "magazine" = /obj/item/ammo_magazine/m16, "burst" = 2)),
		"boss" = list(
			/obj/item/weapon/gun/projectile/submachinegun/m16/commando/m4 = list("weight" = 50, "magazine" = /obj/item/ammo_magazine/m16, "burst" = 3),
			/obj/item/weapon/gun/projectile/submachinegun/ak74m = list("weight" = 50, "magazine" = /obj/item/ammo_magazine/ak74/ak74m, "burst" = 3)))

/mob/living/simple_animal/hostile/human/extraction
	/// How many rounds it fires each time it shoots.
	var/tmp/burst = 1

/// Returns which kind of enemy this is, for its guns and for kill tasks.
/mob/living/simple_animal/hostile/human/extraction/proc/enemy_kind()
	return contractor ? "contractor" : "scavenger"

/// Gives this enemy a gun of its kind in place of the one it has, with spare magazines.
/mob/living/simple_animal/hostile/human/extraction/proc/arm(path, spares = 1)
	var/list/guns = extraction_enemy_guns()[enemy_kind()]
	if (!path)
		var/list/weights = list()
		for (var/candidate in guns) weights[candidate] = guns[candidate]["weight"]
		path = pickweight(weights)
	var/list/spec = guns[path]
	if (!spec) return FALSE
	var/obj/item/weapon/gun/projectile/old = gun
	gun = new path(src)
	burst = spec["burst"]
	var/magazine = spec["magazine"]
	if (old) qdel(old)
	carry(gun)
	if (magazine)
		for (var/i in 1 to spares) carry(new magazine(src))
	shots = 60
	return TRUE

/// Puts I among this enemy's things as something found in the raid.
/mob/living/simple_animal/hostile/human/extraction/proc/carry(obj/item/I)
	var/obj/map_metadata/extraction_survival/M = map
	if (istype(M)) M.codec.set_raid_provenance(I, TRUE)
	I.should_save = FALSE
	if (I.loc != src) I.forceMove(src)

/// Swaps the empty magazine for a spare one from this enemy's things. Returns FALSE when there is none.
/mob/living/simple_animal/hostile/human/extraction/proc/reload()
	var/list/spec = gun ? extraction_enemy_guns()[enemy_kind()]?[gun.type] : null
	if (!spec || !spec["magazine"]) return FALSE
	for (var/obj/item/ammo_magazine/spare in contents)
		if (spare.type != spec["magazine"] || !spare.stored_ammo.len) continue
		var/obj/item/ammo_magazine/empty = gun.ammo_magazine
		if (empty)
			empty.forceMove(get_turf(src))
			var/obj/map_metadata/extraction_survival/M = map
			if (istype(M)) M.track_loot(empty)
		spare.forceMove(gun)
		gun.ammo_magazine = spare
		gun.update_icon()
		visible_message("<span class='warning'>[src] reloads.</span>")
		next_shot = world.time + 4 SECONDS
		return TRUE
	return FALSE

/obj/effect/extraction_boss_marker
	icon = null
	anchored = TRUE
	invisibility = 101
	/// What the leader found here is called.
	var/boss_name = "Foreman Rusk"
	New()
		..()
		var/list/markers = extraction_boss_markers()
		markers |= src
	Destroy()
		var/list/markers = extraction_boss_markers()
		markers -= src
		return ..()

/mob/living/simple_animal/hostile/human/extraction/contractor/squad
	name = "bodyguard"
	desc = "A contractor who stays close to whoever pays them."
	health = 200
	maxHealth = 200
	var/tmp/mob/living/simple_animal/hostile/human/extraction/contractor/squad/boss/leader
	Destroy()
		if (leader) leader.guards -= src
		SET_WEAK(leader, null)
		return ..()
	// A squad holds its place: it doesn't wander off for loot or leave the raid.
	scavenge_tick()
		return FALSE
	extraction_tick()
		return FALSE
	/// Returns the people fighting beside this one.
	proc/squad()
		if (!leader || leader.stat == DEAD) return list()
		return leader.guards + leader - src
	/// Returns where this one stands when nothing is happening.
	proc/post()
		return leader && leader.stat != DEAD ? get_turf(leader) : null
	/// Turns on whoever attacked someone else of the squad.
	proc/join_fight(mob/living/attacker)
		if (stat != CONSCIOUS || !attacker || attacker == src || attacker.stat == DEAD || (attacker in hostile_entities) || hostile_entities.len >= 64) return
		hostile_entities += attacker
		if (!aggressor || !aggressor.loc || aggressor.stat == DEAD) aggressor = attacker
		next_decision = 0
	provoke(mob/living/attacker)
		..()
		if (!(attacker in hostile_entities)) return
		for (var/mob/living/simple_animal/hostile/human/extraction/contractor/squad/friend in squad()) friend.join_fight(attacker)
	handle_ai()
		var/mob/living/before = target_mob
		..()
		if (stat != CONSCIOUS) return
		if (target_mob)
			if (target_mob != before)
				for (var/mob/living/simple_animal/hostile/human/extraction/contractor/squad/friend in squad()) friend.join_fight(target_mob)
			return
		var/turf/place = post()
		if (!place || place.z != z || get_dist(src, place) <= 3 || world.time < next_step) return
		next_step = world.time + 1 SECOND
		route = fastAstar(get_turf(src), place, 5, 64)
		while (route.len && route[1] == get_turf(src)) route.Cut(1, 2)
		if (route.len) step_towards(src, route[1])

/mob/living/simple_animal/hostile/human/extraction/contractor/squad/boss
	name = "Foreman Rusk"
	desc = "The one the contractors answer to. Never alone."
	health = 450
	maxHealth = 450
	var/tmp/list/guards = list()
	var/tmp/turf/home_post
	Destroy()
		for (var/mob/living/simple_animal/hostile/human/extraction/contractor/squad/guard in guards) SET_WEAK_ON(guard, leader, null)
		guards.Cut()
		home_post = null
		return ..()
	enemy_kind()
		return "boss"
	squad()
		return guards
	post()
		return home_post

/// Fills a leader's pockets: armour, medicine, money and things worth selling.
/mob/living/simple_animal/hostile/human/extraction/contractor/squad/boss/proc/fill_pockets()
	carry(new /obj/item/clothing/accessory/armor/coldwar/plates/b5(src))
	carry(new /obj/item/weapon/storage/firstaid/ifak(src))
	for (var/obj/item/note in extraction_make_notes("EUR", rand(10, 30) * 10)) carry(note)
	carry(new /obj/item/clothing/gloves/watch/goldwatch(src))
	var/sight = pick(/obj/item/weapon/attachment/scope/adjustable/sniper_scope/acog, /obj/item/weapon/attachment/scope/adjustable/advanced/holographic, /obj/item/weapon/attachment/scope/adjustable/sniper_scope/pso1)
	carry(new sight(src))
	var/prize = pick(/obj/item/extraction_valuable/graphics_card, /obj/item/extraction_valuable/processor, /obj/item/weapon/key/extraction_room)
	carry(new prize(src))

/obj/map_metadata/extraction_survival
	/// Chance that a leader and guards are on the map in a raid round.
	var/boss_chance = 50
	var/tmp/boss_round
	var/tmp/boss_due = FALSE

/// Decides once a round whether a leader is on the map, and brings them in when nobody is near.
/obj/map_metadata/extraction_survival/proc/boss_tick()
	if (!round_id || round_closing) return
	if (boss_round != round_id)
		boss_round = round_id
		boss_due = prob(boss_chance)
	if (!boss_due) return
	var/list/places = list()
	for (var/obj/effect/extraction_boss_marker/marker in extraction_boss_markers())
		if (!mission_z(marker.z)) continue
		var/near_player = FALSE
		for (var/owner in accounts.sessions)
			var/datum/extraction_session/S = accounts.sessions[owner]
			if (S.body?.z == marker.z && get_dist(S.body, marker) < 15) near_player = TRUE
		if (!near_player) places += marker
	if (!places.len) return
	boss_due = FALSE
	spawn_boss(pick(places))

/// Brings a leader with two or three guards to marker. Returns the leader.
/obj/map_metadata/extraction_survival/proc/spawn_boss(obj/effect/extraction_boss_marker/marker)
	var/turf/place = get_turf(marker)
	if (!place || place.density) return null
	var/mob/living/simple_animal/hostile/human/extraction/contractor/squad/boss/B = new(place)
	B.name = marker.boss_name
	B.home_post = place
	B.arm(spares = 3)
	B.fill_pockets()
	npcs += B
	var/list/spots = list()
	for (var/turf/T in view(2, place))
		if (T != place && !is_blocked_turf(T)) spots += T
	for (var/i in 1 to min(spots.len, rand(2, 3)))
		var/mob/living/simple_animal/hostile/human/extraction/contractor/squad/guard = new(pick_n_take(spots))
		SET_WEAK_ON(guard, leader, B)
		B.guards += guard
		guard.arm(spares = 2)
		npcs += guard
	return B

// Elite Raider and Rogue tactical fireteam subtypes for high-tier zones (Labs, Reserve, Customs).
/mob/living/simple_animal/hostile/human/extraction/contractor/raider
	name = "Raider operative"
	desc = "Former private military operator holding the facility with high-tier gear."
	health = 240
	maxHealth = 240

/mob/living/simple_animal/hostile/human/extraction/contractor/raider/enemy_kind()
	return "boss"

/mob/living/simple_animal/hostile/human/extraction/contractor/rogue
	name = "Rogue marksman"
	desc = "Renegade contractor guarding fortified approaches."
	health = 220
	maxHealth = 220

/mob/living/simple_animal/hostile/human/extraction/contractor/rogue/enemy_kind()
	return "contractor"

// Dynamic airdrop supply crate and extraction signal flare.
/obj/structure/extraction_supply_drop
	name = "airdrop supply crate"
	desc = "Parachute-dropped military supply crate containing high-value raid gear."
	icon = 'icons/obj/storage.dmi'
	icon_state = "crate"
	anchored = TRUE
	density = TRUE
	var/opened = FALSE

/obj/structure/extraction_supply_drop/attack_hand(mob/user)
	var/mob/living/human/H = user
	if (!istype(H) || H.stat != CONSCIOUS || !Adjacent(H))
		return
	if (opened)
		to_chat(H, "This supply crate has already been unpacked.")
		return
	opened = TRUE
	var/turf/T = get_turf(src)
	var/list/rewards = list(
		/obj/item/extraction_salvage,
		/obj/item/extraction_valuable/processor,
		/obj/item/weapon/extraction_surgery/cms,
		/obj/item/weapon/reagent_containers/syringe/autoinjector/propital)
	var/obj/map_metadata/extraction_survival/M = map
	for (var/path in rewards)
		var/obj/item/I = new path(T)
		I.should_save = FALSE
		if (istype(M))
			M.codec.set_raid_provenance(I, TRUE)
			M.track_loot(I)
	visible_message("<span class='notice'>[H] cracks open the airdrop supply crate!</span>")

/obj/item/weapon/extraction_flare
	name = "extraction signal flare"
	desc = "Red signal flare used to summon an emergency airdrop supply crate outdoors."
	icon = 'icons/obj/lighting.dmi'
	icon_state = "flare"
	w_class = ITEM_SIZE_SMALL
	var/spent = FALSE

/obj/item/weapon/extraction_flare/attack_self(mob/living/human/user)
	if (!istype(user))
		return ..()
	if (spent)
		to_chat(user, "This flare is already spent.")
		return TRUE
	var/turf/T = get_turf(user)
	if (!T)
		return TRUE
	spent = TRUE
	user.visible_message("<span class='warning'>[user] fires a red signal flare into the sky!</span>")
	addtimer(CALLBACK(GLOBAL_PROC, /proc/extraction_land_supply_drop, T), 60)
	return TRUE

/// Lands an airdrop supply crate at turf T and alerts nearby raiders.
/proc/extraction_land_supply_drop(turf/T)
	if (!istype(T))
		return
	new /obj/structure/extraction_supply_drop(T)
	for (var/mob/living/M in range(12, T))
		to_chat(M, "<span class='warning'>An airdrop supply crate touches down nearby!</span>")
