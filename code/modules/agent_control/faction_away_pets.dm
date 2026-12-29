// Away workers (faction_away_work.dm) look after the settlement's cats: a hungry
// tame cat near their bed gets meat or fish from a stockpile, one piece a meal.
// Rotten and raw food goes first, and what people could eat last. Who does it is
// the work detail "animals" (faction_work_details.dm).

#define AWAY_CAT_LOOK_TIME (15 SECONDS)

/datum/agent_character/disconnect/away
	var/obj/item/pet_food // meat or fish in hand or being fetched, for a cat
	var/next_pet_look = 0
	var/cats_fed = 0

/// TRUE when the worker may feed C now. Someone playing close by does not matter: nothing is taken from them.
/datum/agent_character/disconnect/away/proc/cat_open(mob/living/simple_animal/pet/cat/C)
	return istype(C) && !QDELETED(C) && C.z == body.z && C.wants_food() && get_dist(C, home) <= site_reach() && !has_failed(C) && !claimed(C)

/// Finds the nearest hungry cat there is food for. Returns TRUE when site is set.
/datum/agent_character/disconnect/away/proc/find_hungry_cat()
	SET_WEAK(work_spot, null)
	var/best = INFINITY
	var/mob/living/simple_animal/pet/cat/found
	for (var/mob/living/simple_animal/pet/cat/C in mouser_cat_list)
		if (!cat_open(C))
			continue
		var/dist = away_dist(C, body)
		if (dist < best)
			best = dist
			found = C
	if (!found || !find_pet_food())
		return FALSE
	SET_WEAK(work_spot, found)
	task = "feed"
	return TRUE

/// What to give a cat: what is in hand for it, else the nearest in a stockpile, food fit for people last.
/datum/agent_character/disconnect/away/proc/find_pet_food()
	if (pet_food && !QDELETED(pet_food) && pet_food.loc == body)
		return pet_food
	var/best = INFINITY
	for (var/obj/item/I in stored_items())
		if (!mouser_food(I) || has_failed(I) || claimed(I))
			continue
		var/dist = away_dist(I, body) + (consumable(I) ? 1000 : 0)
		if (dist < best)
			best = dist
			. = I

/// One step of feeding the cat: fetch the food, walk up to it, hand it over.
/datum/agent_character/disconnect/away/proc/work_feed()
	var/mob/living/human/H = body
	var/mob/living/simple_animal/pet/cat/C = work_spot
	if (!pet_food || QDELETED(pet_food) || has_failed(pet_food) || (pet_food.loc != H && !away_goods_loose(pet_food)))
		SET_WEAK(pet_food, find_pet_food())
	if (!pet_food)
		drop_site()
		return
	if (pet_food.loc != H)
		if (hand_free())
			fetch(pet_food)
		else if (!put_away_tool())
			drop_site()
		return
	var/turf/T = get_turf(C)
	if (get_dist(H, T) > 1 || !same_storey(H, C) || !C.Adjacent(H))
		// It wanders, so the walk is to where it is now and is planned again from there.
		var/list/goals = fireside_tiles(C)
		if (!goals.len || has_failed(T))
			drop_site()
		else
			walk_short_route(goals, T, null, storey_of(C))
		return
	if (!bring_to_hand(pet_food))
		note_failed(pet_food)
		return
	var/obj/item/food = pet_food
	H.turn_to_use(C, get_dir(H, C))
	C.attackby(food, H)
	if (!QDELETED(food))
		drop_site()
		return
	cats_fed++
	SET_WEAK(pet_food, null)
	SET_WEAK(work_spot, null)

/proc/away_cat_look_time()
	return AWAY_CAT_LOOK_TIME

#undef AWAY_CAT_LOOK_TIME
