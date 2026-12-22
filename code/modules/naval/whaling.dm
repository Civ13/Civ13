// Whaling and sealing (docs: this header).
//
// Whales cruise open, deep salt water and blow now and then, so a lookout can
// find them; seals haul out on shores next to salt water. Both are sea
// mammals: they flee when hurt, shy away from a hull that comes close (the
// hull_near() hook, which other sea features may override) and float when
// dead instead of sinking, so a carcass can be cut up from a boat alongside.
//
// They exist only on demand (ecology/on_demand_spawning.dm, Val 2026-11-30:
// "Sea life is expensive, and I'd rather that they not exist at all until
// they're needed"): the ecology cycle places a few out of sight around players
// near salt water and removes living ones nobody is near. They are never saved.
//
// - Hand harpoons (iron harpoon, Wagons & Ships) are thrown as before.
// - The harpoon gun (Field Artillery) is loaded with a harpoon and fires it at
//   something out of reach; a gun-fired harpoon strikes a sea mammal much
//   harder than a thrown one.
// - A whale cuts up into blubber (fat that boils down in a pot into lamp oil,
//   like any animal fat), meat and whalebone; a seal gives meat, fat and hide.

#define SEA_MAMMAL_HULL_RANGE 3
#define SEA_MAMMAL_FLEE_TIME (6 SECONDS)
#define WHALE_BLOW_GAP_MIN (30 SECONDS)
#define WHALE_BLOW_GAP_MAX (90 SECONDS)
#define WHALE_BLUBBER 8
#define WHALE_MEAT 4
#define WHALE_BONE 6
#define HARPOON_GUN_BONUS 60 // extra damage a gun-fired harpoon does a sea mammal
#define HARPOON_GUN_WINDOW 20 // deciseconds a fired harpoon counts as gun-fired
#define SEA_MAMMAL_VISIT_RANGE 6 // tiles from salt water a player counts as a visitor

// Whether a dead mob floats on deep water instead of sinking (floor_types.dm).
/// Returns whether this mob floats when dead. FALSE by default.
/mob/living/proc/floats_when_dead()
	return FALSE

// Open salt water a whale can swim in: deep, salty, not under a hull and not
// underwater turf.
/// Returns TRUE when T is open deep salt water that is not covered.
/proc/whale_water(turf/T)
	return istype(T, /turf/floor/beach/water/deep) && !istype(T, /turf/floor/beach/water/deep/saltwater/underwater) && T:salty && !T.iscovered()

// Salt water of any depth at the surface.
/// Returns TRUE when T is salt water a sea mammal can use.
/proc/sea_mammal_salt(turf/T)
	return istype(T, /turf/floor/beach/water) && !istype(T, /turf/floor/beach/water/deep/saltwater/underwater) && T:salty

/////////////////////////////////////////////////////////////////////////////
// The animals

/mob/living/simple_animal/sea_mammal
	name = "sea mammal"
	faction = "sea"
	behaviour = "sea"
	wander = FALSE
	starves = FALSE
	minbodytemp = 0
	speak_chance = 0
	response_help = "pats"
	response_disarm = "pushes"
	response_harm = "hits"
	// Spawned on demand around visitors and removed after: never saved.
	should_save = FALSE
	var/idle_chance = 40 // percent of AI ticks with a wandering step
	var/swim_interval = 8 // ticks for one tile
	var/tmp/flee_until = 0
	var/tmp/turf/flee_from = null

/mob/living/simple_animal/sea_mammal/floats_when_dead()
	return TRUE

/mob/living/simple_animal/sea_mammal/harvest_mammal()
	return TRUE

// Whales live in deep water; seals swim through it (mammal_can_enter decides where each goes).
/mob/living/simple_animal/sea_mammal/can_cross_deep_water()
	return TRUE

// Where this animal may go.
/// Returns TRUE when the sea mammal can enter turf T. FALSE by default.
/mob/living/simple_animal/sea_mammal/proc/mammal_can_enter(turf/T)
	return FALSE

// A hull came within SEA_MAMMAL_HULL_RANGE: H is its nearest covered tile.
// Sea mammals shy away; other features may override this per kind.
/// Called when a hull is near turf H. The mammal flees from it.
/mob/living/simple_animal/sea_mammal/proc/hull_near(turf/H)
	mammal_flee(H)

/// Makes the sea mammal flee from source for a short time.
/mob/living/simple_animal/sea_mammal/proc/mammal_flee(atom/source)
	var/turf/T = get_turf(source)
	if (!T)
		return
	flee_from = T
	flee_until = world.time + SEA_MAMMAL_FLEE_TIME

/mob/living/simple_animal/sea_mammal/do_behaviour(t_behaviour = null)
	if (stat != CONSCIOUS)
		return FALSE
	if (t_behaviour == "scared" || t_behaviour == "defends")
		mammal_flee(lastattacker)
	return FALSE

/mob/living/simple_animal/sea_mammal/death(gibbed, deathmessage = "goes still.")
	flee_from = null
	return ..(gibbed, deathmessage)

/mob/living/simple_animal/sea_mammal/handle_ai()
	if (stat != CONSCIOUS || client || !isturf(loc) || buckled || !canmove)
		return
	var/turf/hull = mammal_nearest_hull()
	if (hull)
		hull_near(hull)
	if (flee_from && world.time < flee_until)
		mammal_step(get_dir(flee_from, src))
		return
	flee_from = null
	if (prob(idle_chance))
		mammal_step(pick(alldirs))

// The nearest covered tile (a boat's or ship's hull) in range, or null.
/// Returns the nearest covered water turf within hull range of the mammal, or null.
/mob/living/simple_animal/sea_mammal/proc/mammal_nearest_hull()
	var/turf/best = null
	var/best_dist = SEA_MAMMAL_HULL_RANGE + 1
	for (var/turf/T in range(SEA_MAMMAL_HULL_RANGE, src))
		if (T.iscovered() && istype(T, /turf/floor/beach/water))
			var/d = get_dist(src, T)
			if (d < best_dist)
				best_dist = d
				best = T
	return best

// One step in dir, or the nearest open direction beside it.
/// Moves the sea mammal one step in dir, or a random direction, trying nearby headings. Returns TRUE when it moved.
/mob/living/simple_animal/sea_mammal/proc/mammal_step(dir)
	if (!dir)
		dir = pick(alldirs)
	for (var/try_dir in list(dir, turn(dir, 45), turn(dir, -45), turn(dir, 90), turn(dir, -90)))
		var/turf/T = get_step(src, try_dir)
		if (T && mammal_can_enter(T) && !(storey_locate(/mob/living, T, src)))
			set_dir(try_dir)
			if (ai_step(T, swim_interval))
				return TRUE
	return FALSE

// A spot beside site where what is cut from a carcass floating in deep water
// will not sink: a deck, the shore or the shallows.
/// Returns a nearby uncovered turf instead of site when site is covered deep water.
/mob/living/simple_animal/sea_mammal/proc/dry_site(turf/site)
	if (!istype(site, /turf/floor/beach/water/deep) || site.iscovered())
		return site
	for (var/turf/T in orange(1, site))
		if (!T.density && (!istype(T, /turf/floor/beach/water/deep) || T.iscovered()))
			return T
	return site

/mob/living/simple_animal/sea_mammal/harvest_products(turf/site, skin)
	return ..(dry_site(site), skin)

// A harpoon fired from a harpoon gun strikes harder than a thrown one.
/mob/living/simple_animal/sea_mammal/hitby(atom/movable/AM, speed)
	. = ..()
	var/obj/item/weapon/material/harpoon/H = AM
	if (istype(H) && H.fired_at && world.time - H.fired_at <= HARPOON_GUN_WINDOW && stat != DEAD)
		H.fired_at = 0
		adjustBruteLoss(HARPOON_GUN_BONUS)
		visible_message(SPAN_DANGER("\The [H] drives deep into \the [src]!"))

// ---- Whale ----

/mob/living/simple_animal/sea_mammal/whale
	name = "whale"
	desc = "A great whale, rolling at the surface between breaths."
	icon = 'icons/mob/whale.dmi'
	icon_state = "whale"
	icon_living = "whale"
	icon_dead = "whale_dead"
	pixel_x = -16
	maxHealth = 400
	health = 400
	mob_size = MOB_LARGE
	idle_chance = 25
	swim_interval = 10
	var/tmp/next_blow = 0

/mob/living/simple_animal/sea_mammal/whale/mammal_can_enter(turf/T)
	return whale_water(T)

/mob/living/simple_animal/sea_mammal/whale/handle_ai()
	..()
	if (stat == CONSCIOUS && world.time >= next_blow)
		blow()

// Breathing out: a spout of spray a lookout can see.
/// Makes the whale blow a spout of spray and schedules the next blow.
/mob/living/simple_animal/sea_mammal/whale/proc/blow()
	next_blow = world.time + rand(WHALE_BLOW_GAP_MIN, WHALE_BLOW_GAP_MAX)
	flick("whale_blow", src)
	visible_message(SPAN_NOTICE("\The [src] blows a tall spout of spray."))

/mob/living/simple_animal/sea_mammal/whale/harvest_products(turf/site, skin)
	site = dry_site(site)
	for (var/i = 1, i <= harvest_skill_amount(WHALE_BLUBBER, harvest_bonus), i++)
		harvest_food(/obj/item/weapon/reagent_containers/food/snacks/animalfat/blubber, site)
	for (var/i = 1, i <= harvest_skill_amount(WHALE_MEAT, harvest_bonus), i++)
		harvest_food(/obj/item/weapon/reagent_containers/food/snacks/meat, site)
	new /obj/item/stack/material/bone(site, WHALE_BONE)

// ---- Seal ----

/mob/living/simple_animal/sea_mammal/seal
	name = "seal"
	desc = "A seal, hauled out to rest by the water."
	icon = 'icons/mob/animal.dmi' // the existing leopard seal art
	icon_state = "leopard_seal"
	icon_living = "leopard_seal"
	icon_dead = "leopard_seal_dead"
	maxHealth = 60
	health = 60
	mob_size = MOB_MEDIUM
	has_fat = TRUE

// Shore beside salt water, or the shallows.
/mob/living/simple_animal/sea_mammal/seal/mammal_can_enter(turf/T)
	if (!T || T.density || T.iscovered())
		return FALSE
	if (istype(T, /turf/floor/beach/water))
		return sea_mammal_salt(T) && !istype(T, /turf/floor/beach/water/deep)
	return seal_shore(T)

/// Returns TRUE when T is dry floor within two tiles of the sea, suitable for seals to haul out.
/proc/seal_shore(turf/T)
	if (!istype(T, /turf/floor) || istype(T, /turf/floor/beach/water) || T.density)
		return FALSE
	for (var/turf/W in orange(2, T)) // a haul-out within two tiles of the sea
		if (sea_mammal_salt(W))
			return TRUE
	return FALSE

/////////////////////////////////////////////////////////////////////////////
// Products and gear

/obj/item/weapon/reagent_containers/food/snacks/animalfat/blubber
	name = "whale blubber"
	desc = "A thick slab of whale blubber. Boiled down in a pot, it gives a good deal of lamp oil."
	color = "#D8C9B0"

/obj/item/weapon/reagent_containers/food/snacks/animalfat/blubber/New()
	..()
	reagents.add_reagent("lard", 20)

/obj/item/weapon/material/harpoon
	var/tmp/fired_at = 0 // world.time a harpoon gun fired it

/obj/item/weapon/harpoon_gun
	name = "harpoon gun"
	desc = "A short, heavy gun that fires a harpoon with a powder charge, far harder than any arm can throw it. Load it with a harpoon, then aim at something out of reach."
	icon = 'icons/obj/whaling.dmi'
	icon_state = "harpoon_gun"
	item_state = "harpoon"
	w_class = ITEM_SIZE_HUGE
	slot_flags = SLOT_SHOULDER
	force = 8
	value = 40
	var/obj/item/weapon/material/harpoon/loaded = null // carried

/obj/item/weapon/harpoon_gun/Destroy()
	if (loaded)
		loaded.forceMove(get_turf(src))
		loaded = null
	return ..()

/obj/item/weapon/harpoon_gun/update_icon()
	icon_state = loaded ? "harpoon_gun_loaded" : "harpoon_gun"

/obj/item/weapon/harpoon_gun/examine(mob/user)
	..()
	to_chat(user, loaded ? "It is loaded with \a [loaded]." : "It is empty.")

/obj/item/weapon/harpoon_gun/attackby(obj/item/W, mob/user)
	if (!istype(W, /obj/item/weapon/material/harpoon))
		return ..()
	if (loaded)
		to_chat(user, SPAN_WARNING("\The [src] is already loaded."))
		return
	user.visible_message("[user] starts loading \the [src].", SPAN_NOTICE("You ram a charge and \the [W] into \the [src]."))
	if (!do_after(user, 30, src) || loaded || W.loc != user)
		return
	user.drop_from_inventory(W)
	W.forceMove(src)
	loaded = W
	update_icon()

/obj/item/weapon/harpoon_gun/attack_self(mob/user)
	if (!loaded)
		return
	var/obj/item/weapon/material/harpoon/H = loaded
	loaded = null
	H.forceMove(get_turf(user))
	user.put_in_hands(H)
	update_icon()
	to_chat(user, SPAN_NOTICE("You draw \the [H] back out of \the [src]."))

/obj/item/weapon/harpoon_gun/afterattack(atom/target, mob/user, proximity_flag, params)
	if (proximity_flag || !loaded || !isturf(user.loc))
		return ..()
	var/obj/item/weapon/material/harpoon/H = loaded
	loaded = null
	update_icon()
	H.forceMove(user.loc)
	H.fired_at = world.time
	playsound(user.loc, 'sound/weapons/guns/fire/30mm.ogg', 80, TRUE)
	user.visible_message(SPAN_DANGER("[user] fires \the [src]!"))
	H.throw_at(target, 12, 4, user)

/////////////////////////////////////////////////////////////////////////////
// On-demand population

// chance: percent chance per visitor and cycle that a missing herd of this
// kind is even tried. Seals hauled out on land are a rare sight (Val,
// 2026-12-06), so their chance is low; whales keep every chance.
/datum/on_demand_kind/sea_mammal
	var/chance = 100

/datum/on_demand_population/sea_mammals
	name = "whales and seals"
	mob_root = /mob/living/simple_animal/sea_mammal
	local_range = 28
	local_share = 4
	ring_min = 14
	ring_max = 24
	keep_range = 44
	budget = 6
	var/list/kind_list = null

/datum/on_demand_population/sea_mammals/kinds()
	if (!kind_list)
		kind_list = list()
		var/datum/on_demand_kind/sea_mammal/W = new
		W.name = "whale"
		W.path = /mob/living/simple_animal/sea_mammal/whale
		W.herd_min = 1
		W.herd_max = 2
		W.max_target = 6
		kind_list += W
		var/datum/on_demand_kind/sea_mammal/S = new
		S.name = "seal"
		S.path = /mob/living/simple_animal/sea_mammal/seal
		S.herd_min = 1
		S.herd_max = 2
		S.max_target = 4
		S.chance = 15
		kind_list += S
	return kind_list

/datum/on_demand_population/sea_mammals/cap()
	return 10

// Rare kinds only get a try now and then, so a coast is not always lined with seals.
/datum/on_demand_population/sea_mammals/kinds_near(turf/V)
	. = list()
	for (var/datum/on_demand_kind/sea_mammal/K in kinds())
		if (K.chance >= 100 || prob(K.chance))
			. += K

// A living player within SEA_MAMMAL_VISIT_RANGE of open salt water at the surface.
/datum/on_demand_population/sea_mammals/visitor_at(mob/living/M)
	var/turf/T = get_turf(M)
	if (!T || istype(T, /turf/floor/beach/water/deep/saltwater/underwater))
		return null
	for (var/turf/floor/beach/water/W in range(SEA_MAMMAL_VISIT_RANGE, T))
		if (W.salty && !istype(W, /turf/floor/beach/water/deep/saltwater/underwater))
			return T
	return null

/datum/on_demand_population/sea_mammals/site_ok(turf/T, datum/on_demand_kind/K)
	if (!T)
		return FALSE
	if (K.path == /mob/living/simple_animal/sea_mammal/whale)
		if (!whale_water(T))
			return FALSE
		for (var/turf/N in orange(1, T)) // room to turn about
			if (!whale_water(N))
				return FALSE
		return TRUE
	return seal_shore(T) && !T.iscovered()

#undef SEA_MAMMAL_HULL_RANGE
#undef SEA_MAMMAL_FLEE_TIME
#undef WHALE_BLOW_GAP_MIN
#undef WHALE_BLOW_GAP_MAX
#undef WHALE_BLUBBER
#undef WHALE_MEAT
#undef WHALE_BONE
#undef HARPOON_GUN_BONUS
#undef HARPOON_GUN_WINDOW
#undef SEA_MAMMAL_VISIT_RANGE
