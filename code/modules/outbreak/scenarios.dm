// The scenarios an Outbreak round can play (scenario_round.dm). Each says where
// everyone starts, what they have, what the county is like and what happens.

/// Returns list(x, y) of a free tile on one of the lots by the roads that are one of kinds, or null. In a building when the lot has one.
/datum/ground_source/outbreak/proc/lot_spot(list/kinds)
	var/list/found = list()
	for (var/i in 0 to cells_x - 1)
		for (var/j in 0 to cells_y - 1)
			var/datum/outbreak_cell/C = cell_at(i, j)
			for (var/number in 1 to C.lots.len)
				var/list/lot = C.lots[number]
				if ((lot[5] in kinds) && lot[1] > 200 && lot[2] > 200 && lot[3] < width - 200 && lot[4] < height - 200)
					found += list(list(C, number))
	while (found.len)
		var/list/one = pick(found)
		found -= list(one)
		var/datum/outbreak_cell/C = one[1]
		var/list/lot = C.lots[one[2]]
		var/datum/zombie_city_generator/block/G = lot_plan(C, one[2])
		var/list/inside = list()
		for (var/datum/zombie_city_building/D in G.layout.buildings)
			inside |= D.kind
		var/list/free = inside.len ? free_floor(G, inside) : list()
		if (!inside.len)
			for (var/x in 3 to G.w - 2)
				for (var/y in 3 to G.h - 2)
					if (!G.props[G.index(x, y)] && G.passable(G.cell(x, y)))
						free += list(list(x, y))
		if (free.len)
			var/list/at = pick(free)
			return list(lot[1] + at[1] - 1, lot[2] + at[2] - 1)
	return null

/// Returns the free tiles of the building everyone starts in, or an empty list.
/datum/outbreak_scenario/proc/building_tiles()
	. = list()
	var/datum/ground_source/outbreak/county = streamed_ground.source
	var/list/found = base ? county.building_at(base[1], base[2]) : null
	if (!found)
		return
	var/datum/zombie_city_building/D = found[1]
	var/turf/T1 = streamed_ground.turf_at(found[2] + D.x1 - 1, found[3] + D.y1 - 1, FALSE)
	var/turf/T2 = streamed_ground.turf_at(found[2] + D.x2 - 1, found[3] + D.y2 - 1, FALSE)
	if (!T1 || !T2)
		return
	for (var/turf/T as anything in block(T1, T2))
		if (!T.density && !streamed_ground.is_filler(T))
			. += T

/// Changes the clothes of H for path.
/datum/outbreak_scenario/proc/dress(mob/living/human/H, path)
	var/obj/item/old = H.w_uniform
	if (old)
		H.drop_from_inventory(old)
		qdel(old)
	H.equip_to_slot_or_del(new path(H), slot_w_uniform)

// ---------------------------------------------------------------- winter

/datum/outbreak_scenario/early_frost
	name = "Early Frost"
	words = "You wake up in a house by the road, with next to nothing in the cupboards. It is autumn, and the first snow is minutes away."
	minutes = 50
	// Twelve minutes before the end of autumn.
	day = 4
	season_from = 31.9
	var/tmp/next_storm = 0

/datum/outbreak_scenario/early_frost/settings()
	return list("numbers" = 0.7, "loot" = 0.7, "mains" = "off", "sleep" = "no")

/datum/outbreak_scenario/early_frost/find_base(datum/ground_source/outbreak/county)
	return county.lot_spot(list("house"))

/datum/outbreak_scenario/early_frost/second(list/living)
	if (season != SEASON_WINTER || world.time < next_storm)
		return
	next_storm = world.time + 5 MINUTES
	world_state.storm(TRUE)

// ---------------------------------------------------------------- the burning house

/datum/outbreak_scenario/bad_morning
	name = "Bad Morning"
	words = "You slept off a long night. You have a cold, you are still drunk, and the house is on fire."
	minutes = 40
	hour = "Morning"
	/// Tiles of the house that have been on fire.
	var/tmp/list/burnt = list()
	var/tmp/next_fire = 0
	var/tmp/fires_left = 40

/datum/outbreak_scenario/bad_morning/settings()
	return list("numbers" = 0.9, "sleep" = "no")

/datum/outbreak_scenario/bad_morning/equip(mob/living/human/H)
	H.reagents?.add_reagent("ethanol", 15)
	H.slurring = max(H.slurring, 60)
	H.disease = TRUE
	H.disease_type = "flu"
	H.disease_progression = 0
	H.disease_treatment = 0

/datum/outbreak_scenario/bad_morning/second(list/living)
	if (world.time < next_fire || fires_left <= 0)
		return
	next_fire = world.time + 5 SECONDS
	var/list/tiles = building_tiles()
	var/turf/next = null
	for (var/turf/T in shuffle(tiles))
		if (T in burnt)
			continue
		if (!burnt.len)
			if (max(abs(streamed_ground.world_x(T) - base[1]), abs(streamed_ground.world_y(T) - base[2])) >= 4)
				next = T
				break
		else
			for (var/turf/near in orange(1, T))
				if (near in burnt)
					next = T
					break
			if (next)
				break
	if (!next)
		fires_left = 0
		return
	fires_left--
	burnt += next
	ignite_turf(next, 50, 5)
	if (burnt.len == 1)
		tell(living, "You smell smoke. Get out of the house.")

// ---------------------------------------------------------------- the clinic

/datum/outbreak_scenario/fast_ones
	name = "The Fast Ones"
	words = "You come to in a clinic. The street is quiet, until somebody screams. The dead here run."
	minutes = 25
	pickup = TRUE
	day = 1

/datum/outbreak_scenario/fast_ones/settings()
	return list("speed" = "sprinters", "numbers" = 0.45, "toughness" = "fragile", "sight" = "poor", "sleep" = "no", "events" = "no")

/datum/outbreak_scenario/fast_ones/find_base(datum/ground_source/outbreak/county)
	return county.work_spot(county.middle_towns(1)[1], list("medical", "pharmacy"))

/datum/outbreak_scenario/fast_ones/equip(mob/living/human/H)
	dress(H, /obj/item/clothing/under/scrubs)
	hand(H, /obj/item/stack/medical/bruise_pack/gauze)

// ---------------------------------------------------------------- the party

/datum/outbreak_scenario/last_orders
	name = "Last Orders"
	words = "It was a good party, in the middle of town. Now it is night, the music has stopped and something is banging on the door."
	minutes = 35
	pickup = TRUE
	day = 2
	hour = "Night"
	var/tmp/next_bang = 0
	var/tmp/bangs = 0

/datum/outbreak_scenario/last_orders/settings()
	return list("numbers" = 1.3, "mains" = "lasting", "sleep" = "no", "events" = "no")

/datum/outbreak_scenario/last_orders/find_base(datum/ground_source/outbreak/county)
	return county.work_spot(county.middle_towns(1)[1], list("diner"))

/datum/outbreak_scenario/last_orders/equip(mob/living/human/H)
	dress(H, pick(/obj/item/clothing/under/merchant_suit, /obj/item/clothing/under/sundress/blue, /obj/item/clothing/under/sundress/red))
	H.reagents?.add_reagent("ethanol", 8)
	H.slurring = max(H.slurring, 40)
	hand(H, /obj/item/weapon/reagent_containers/food/drinks/bottle/whiskey)

/datum/outbreak_scenario/last_orders/second(list/living)
	if (bangs >= 4 || world.time < next_bang)
		return
	next_bang = world.time + 20 SECONDS
	bangs++
	var/turf/T = streamed_ground.turf_at(base[1], base[2], FALSE)
	if (!T)
		return
	playsound(T, 'sound/effects/doorknock3.ogg', 60, TRUE)
	world_state.dead.noise(T, 35)

// ---------------------------------------------------------------- the shelter

/datum/outbreak_scenario/empty_shelves
	name = "Empty Shelves"
	words = "You sat it out in a storage unit for three months. The last can is gone, and somebody has to go out."
	minutes = 50
	day = 90
	var/tmp/food_in = 0
	var/tmp/next_count = 0

/datum/outbreak_scenario/empty_shelves/settings()
	return list("mains" = "off", "loot" = 0.8, "numbers" = 0.8, "sleep" = "no")

/datum/outbreak_scenario/empty_shelves/find_base(datum/ground_source/outbreak/county)
	return county.lot_spot(list("storage"))

/datum/outbreak_scenario/empty_shelves/equip(mob/living/human/H)
	hand(H, /obj/item/flashlight/flashlight)
	hand(H, /obj/item/weapon/hammer/modern)
	H.nutrition = min(H.nutrition, H.max_nutrition * 0.45)

/// Returns how much food there has to be.
/datum/outbreak_scenario/empty_shelves/proc/wanted()
	return min(40, 8 + 4 * joined.len)

/datum/outbreak_scenario/empty_shelves/goal_words()
	return "Bring [wanted()] things to eat back to the unit within [minutes] minutes."

/// Counts what there is to eat in the unit, also in bags and cupboards, but not on people.
/datum/outbreak_scenario/empty_shelves/proc/count_food()
	. = 0
	for (var/turf/T as anything in building_tiles())
		var/list/look = list()
		for (var/obj/O in T) // any storey: everything in the unit counts
			look += O
		while (look.len)
			var/obj/O = look[look.len]
			look.len--
			if (istype(O, /obj/item/weapon/reagent_containers/food/snacks) || istype(O, /obj/item/weapon/can/filled))
				.++
			else
				for (var/obj/inside in O)
					look += inside

/datum/outbreak_scenario/empty_shelves/second(list/living)
	if (world.time < next_count)
		return
	next_count = world.time + 5 SECONDS
	var/now = count_food()
	if (now > food_in && now < wanted())
		tell(living, "[now] of [wanted()] things to eat are in the unit.")
	food_in = now

/datum/outbreak_scenario/empty_shelves/done(list/living)
	return joined.len && food_in >= wanted()

/datum/outbreak_scenario/empty_shelves/won()
	return food_in >= wanted()

/datum/outbreak_scenario/empty_shelves/result(list/living)
	if (won())
		return "The shelves are full again. [..()]"
	return "Only [food_in] of [wanted()] things to eat came back to the unit."

/datum/outbreak_scenario/empty_shelves/screen_line(mob/living/human/H)
	. = ..()
	if (.)
		. = "Food: [food_in] of [wanted()], [.]"

// ---------------------------------------------------------------- the woods

/datum/outbreak_scenario/off_the_trail
	name = "Off the Trail"
	words = "Three days of camping without a phone. This morning there was smoke over the hills, and somebody stood between the trees and did not answer."
	minutes = 30
	pickup = TRUE
	day = 3
	hour = "Morning"

/datum/outbreak_scenario/off_the_trail/settings()
	return list("numbers" = 1.6, "sleep" = "no", "events" = "no")

/datum/outbreak_scenario/off_the_trail/find_base(datum/ground_source/outbreak/county)
	return county.lot_spot(list("camp"))

/datum/outbreak_scenario/off_the_trail/equip(mob/living/human/H)
	hand(H, /obj/item/weapon/material/hatchet)
	hand(H, /obj/item/weapon/reagent_containers/food/drinks/bottle/plastic/water)

// ---------------------------------------------------------------- half a year on

/datum/outbreak_scenario/half_a_year
	name = "Half a Year On"
	words = "It has been six months. Grass stands in the streets, the shops are empty, and there are more of the dead than ever."
	minutes = 60
	day = 180
	season_from = 0

/datum/outbreak_scenario/half_a_year/settings()
	return list("numbers" = 1.2, "growth" = 2, "loot" = 0.35, "mains" = "off", "sleep" = "no")

/datum/outbreak_scenario/half_a_year/equip(mob/living/human/H)
	H.nutrition = min(H.nutrition, H.max_nutrition * 0.4)
	H.water = min(H.water, H.max_water * 0.4)

// ---------------------------------------------------------------- the last stand

/// Minutes between two waves, how far from the house they start, and the most of the dead at once.
#define STAND_EVERY 4
#define STAND_FROM 24
#define STAND_MOST 70

/datum/outbreak_scenario/last_stand
	name = "The House on the Hill"
	words = "You will not get any further tonight. The house has a pile of wood, a hammer for each of you and a few shotguns, and they are coming from every side."
	minutes = 60
	day = 10
	hour = "Evening"
	var/tmp/wave = 0
	var/tmp/next_wave = 0
	var/tmp/next_call = 0
	/// How many of this wave still have to be put in place.
	var/tmp/waiting = 0
	/// Those who came with the waves.
	var/tmp/list/attackers = list()
	var/tmp/stocked = FALSE

/datum/outbreak_scenario/last_stand/settings()
	return list("numbers" = 0.2, "mains" = "off", "sleep" = "no", "events" = "no", "fighting" = "no")

/datum/outbreak_scenario/last_stand/goal_words()
	return "Hold the house against one wave after another. The last wave comes after [minutes - STAND_EVERY] minutes."

/datum/outbreak_scenario/last_stand/find_base(datum/ground_source/outbreak/county)
	return county.lot_spot(list("house", "farm"))

/datum/outbreak_scenario/last_stand/equip(mob/living/human/H)
	hand(H, /obj/item/weapon/hammer/modern)
	hand(H, joined.len % 2 ? /obj/item/weapon/gun/projectile/shotgun/pump/remington870 : /obj/item/weapon/melee/baseball_bat/nailed)
	hand(H, /obj/item/ammo_magazine/shellbox)
	if (stocked)
		return
	stocked = TRUE
	var/turf/T = get_turf(H)
	new /obj/item/stack/material/wood(T, 60)
	for (var/n in 1 to 3)
		new /obj/item/ammo_magazine/shellbox(T)
		new /obj/item/stack/medical/bruise_pack/gauze(T)

/datum/outbreak_scenario/last_stand/second(list/living)
	if (!next_wave)
		next_wave = world.time + 3 MINUTES
	var/turf/T = streamed_ground.turf_at(base[1], base[2], FALSE)
	if (!T)
		return
	if (world.time >= next_wave)
		next_wave = world.time + STAND_EVERY MINUTES
		wave++
		waiting += round((4 + 3 * wave) * (0.7 + 0.3 * living.len), 1)
		tell(living, "Wave [wave] is coming.")
	attackers = attackers & world_state.dead.walkers
	for (var/attempt in 1 to 12)
		if (waiting <= 0 || attackers.len >= STAND_MOST)
			break
		var/angle = rand(0, 359)
		var/turf/spot = locate(round(T.x + STAND_FROM * cos(angle)), round(T.y + STAND_FROM * sin(angle)), T.z)
		if (!spot || streamed_ground.is_filler(spot) || world_state.turf_blocked(spot) || !world_state.dead.unseen(spot))
			continue
		var/mob/Z = world_state.dead.make(spot)
		attackers += Z
		waiting--
	if (world.time >= next_call)
		next_call = world.time + 10 SECONDS
		for (var/mob/living/simple_animal/hostile/human/zombie/walker/Z as anything in attackers)
			if (!QDELETED(Z))
				Z.hear(T, STAND_FROM * 2)

/datum/outbreak_scenario/last_stand/result(list/living)
	return "The house stood against [wave] wave\s. [..()]"

/datum/outbreak_scenario/last_stand/screen_line(mob/living/human/H)
	. = ..()
	if (.)
		. = "Wave [wave], [.]"

#undef STAND_EVERY
#undef STAND_FROM
#undef STAND_MOST
