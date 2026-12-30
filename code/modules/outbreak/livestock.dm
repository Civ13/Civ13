// Animals of an Outbreak county: farms with a pen of them, wild ones around
// people (land_wildlife.dm does that), and what noise and the dead do to both.
//
// A startled animal runs from what startled it. One that is upset gives no
// milk and lays no eggs until it has been left in peace, and a farm animal
// calls out, which the dead hear.

/// Tiles of noise that startle an animal: less than this is people going about their day.
#define STARTLE_REACH 11
/// How near one of the dead has to be to upset an animal.
#define STARTLE_DEAD 5
/// How long an animal stays upset after the last fright, at most.
#define UPSET_TIME (3 MINUTES)
/// How far a farm animal's call carries.
#define ANIMAL_CALL_REACH 14
/// Game days until as few farm animals are left as there will be.
#define LIVESTOCK_DAYS 40
/// Tiles across a stretch of country with animals of its own.
#define WILD_STRETCH 96

/mob/living/simple_animal
	/// world.time until which it is upset.
	var/tmp/upset_until = 0
	/// world.time from which it may call out again.
	var/tmp/next_call = 0

/// Returns TRUE while a fright keeps the animal from giving anything.
/mob/living/simple_animal/proc/is_upset()
	return upset_until > world.time

/// Startles the animal by something at from: it runs, stays upset for a while and may call out.
/mob/living/simple_animal/proc/startle(turf/from)
	if (stat || client || rider || !from)
		return
	var/first = !is_upset()
	upset_until = world.time + UPSET_TIME
	if (buckled || pulledby || following_mob || !isturf(loc))
		return
	if (first || get_dist(src, from) <= STARTLE_DEAD)
		walk_away(src, from, STARTLE_REACH + 6, 2)
		schedule_native_flee_stop()
	if ((domestic_family() || istype(src, /mob/living/simple_animal/chicken) || istype(src, /mob/living/simple_animal/rooster)) && world.time >= next_call && prob(35))
		next_call = world.time + rand(15, 40) * 10
		visible_message(SPAN_NOTICE("\The [src] cries out in fright."), SPAN_NOTICE("You hear a frightened animal."))
		outbreak_noise(src, ANIMAL_CALL_REACH)

/// Calms an upset animal down a little. Returns TRUE when it was upset.
/mob/living/simple_animal/proc/soothe(mob/user)
	if (!is_upset())
		return FALSE
	upset_until -= 30 SECONDS
	to_chat(user, is_upset() ? SPAN_NOTICE("\The [src] is still trembling.") : SPAN_NOTICE("\The [src] has calmed down."))
	return TRUE

/datum/outbreak_dead
	/// Noises of the last second, as list(turf, reach): animals hear them on the next pass.
	var/list/heard = list()

/// Notes a noise for the animals. The loudest few of a second are enough.
/datum/outbreak_dead/proc/note_noise(turf/T, reach)
	if (reach >= STARTLE_REACH && heard.len < 12)
		heard += list(list(T, reach))

/// Lets animals take fright at the noises since the last pass and at the dead near them.
/datum/outbreak/proc/work_animals()
	var/list/noises = dead.heard
	dead.heard = list()
	for (var/mob/living/simple_animal/A in living_mob_list)
		if (A.stat || istype(A, /mob/living/simple_animal/hostile/human) || !isturf(A.loc))
			continue
		leave_sign(A)
		var/turf/from = null
		for (var/list/noise as anything in noises)
			// Its own kind's call does not set it off, or a herd would never stop.
			if (noise[2] != ANIMAL_CALL_REACH && get_dist(A, noise[1]) <= noise[2] * 0.7)
				from = noise[1]
				break
		if (!from && !(A.predatory_carnivore) && dead.walkers.len)
			for (var/mob/living/simple_animal/hostile/human/zombie/walker/Z in range(STARTLE_DEAD, A))
				if (Z.stat != DEAD && storey_of(Z) == storey_of(A))
					from = Z.loc
					break
		if (from)
			A.startle(from)

// ---------------------------------------------------------------- farms

/// Returns the kinds of herd a farm may keep, each a list of the animals in it.
/proc/outbreak_herds()
	var/static/list/herds
	if (!herds)
		herds = list(
			list(/mob/living/simple_animal/cattle/cow, /mob/living/simple_animal/cattle/cow, /mob/living/simple_animal/cattle/bull),
			list(/mob/living/simple_animal/sheep/female, /mob/living/simple_animal/sheep/female, /mob/living/simple_animal/sheep, /mob/living/simple_animal/sheep/female),
			list(/mob/living/simple_animal/pig_gilt, /mob/living/simple_animal/pig_gilt, /mob/living/simple_animal/pig_boar),
			list(/mob/living/simple_animal/goat/female, /mob/living/simple_animal/goat/female, /mob/living/simple_animal/goat),
			list(/mob/living/simple_animal/chicken, /mob/living/simple_animal/chicken, /mob/living/simple_animal/chicken, /mob/living/simple_animal/rooster))
	return herds

/// Fences off a pen from x1, y1 to x2, y2 with a gate at gate_x on the side way, a bale of hay and a herd in it.
/datum/zombie_city_generator/block/proc/pen(x1, y1, x2, y2, gate_x, way)
	fill_rect(x1, y1, x2, y2, ZC_YARD_GRASS)
	var/gate_y = way == SOUTH ? y1 : y2
	for (var/x in x1 to x2)
		for (var/y in y1 to y2)
			set_prop(x, y, null, FALSE)
			if (x != x1 && x != x2 && y != y1 && y != y2)
				continue
			if (x == gate_x && y == gate_y)
				set_prop(x, y, /obj/structure/simple_door/fence/picket)
			else
				set_prop(x, y, /obj/structure/grille/fence/picket)
	set_prop(x1 + 2, way == SOUTH ? y2 - 1 : y1 + 1, /obj/structure/hay_bale)
	var/list/herd = outbreak_herds()[rng.between(1, outbreak_herds().len)]
	for (var/path in herd)
		for (var/tries in 1 to 6)
			var/x = rng.between(x1 + 1, x2 - 1)
			var/y = rng.between(y1 + 1, y2 - 1)
			if (!props[index(x, y)])
				set_prop(x, y, path, FALSE)
				break

/// Returns TRUE when the farm animal the seed put on T is still there by now: hunger, the dead and people take them.
/datum/ground_source/outbreak/proc/animal_left(turf/T)
	var/share = min(1, (outbreak()?.days() || 0) / LIVESTOCK_DAYS)
	var/wx = streamed_ground ? streamed_ground.world_x(T) : T.x
	var/wy = streamed_ground ? streamed_ground.world_y(T) : T.y
	return ground_hash(seed, wx, wy, 136) % 100 >= 10 + 70 * share

// ---------------------------------------------------------------- the wild

/// Returns TRUE when wild animals of species S live on this map.
/obj/map_metadata/proc/wild_here(datum/ecology_species/S)
	return TRUE

/// Returns TRUE when species S may appear at T. The ground itself has been checked.
/obj/map_metadata/proc/wild_site(turf/T, datum/ecology_species/S)
	return TRUE

/// Wild animals of the county: how many in a hundred stretches of country have them, and TRUE when they come into towns too.
/proc/outbreak_wild()
	var/static/list/kinds
	if (!kinds)
		kinds = list(
			"deer" = list(55, FALSE),
			"rabbit" = list(60, TRUE),
			"wild boar" = list(20, FALSE),
			"turkey" = list(30, FALSE),
			"pigeon" = list(45, TRUE),
			"snake" = list(12, FALSE),
			"frog" = list(70, TRUE),
			"fox" = list(25, TRUE),
			"wolf" = list(9, FALSE),
			"black bear" = list(6, FALSE),
			"wildcat" = list(12, TRUE))
	return kinds

/// The county's cattle, sheep, horses and hens belong to somebody, and its wild animals are those of its woods.
/obj/map_metadata/nomads/outbreak/wild_here(datum/ecology_species/S)
	return S.name in outbreak_wild()

/// Each stretch of country has its own animals, for two days at a time. Most stay out of towns and off farms.
/obj/map_metadata/nomads/outbreak/wild_site(turf/T, datum/ecology_species/S)
	var/list/kind = outbreak_wild()[S.name]
	var/datum/ground_source/outbreak/county = streamed_ground?.source
	if (!kind || !istype(county))
		return FALSE
	var/wx = streamed_ground.world_x(T)
	var/wy = streamed_ground.world_y(T)
	var/code = county.code_at(wx, wy)
	if (!kind[2] && code != ZC_COUNTRY && code != ZC_WATER && code != ZC_SHORE)
		return FALSE
	var/stretch = round(wx / WILD_STRETCH) * 256 + round(wy / WILD_STRETCH)
	return ground_hash(county.seed + round((outbreak()?.days() || 0) / 2), stretch, outbreak_wild().Find(S.name), 137) % 100 < kind[1]

/// Returns what kind of ground the seed laid at x, y of loaded ground.
/datum/ground_source/outbreak/proc/code_at(x, y)
	var/datum/ground_square/S = streamed_ground.square_at(x, y)
	if (!S)
		return ZC_COUNTRY
	turn_to(S)
	return here.codes[(y - bottom - 1) * GROUND_SQUARE + x - left]

// ---------------------------------------------------------------- what lies about in the streets

/// What people dropped lies in the streets and yards of the towns.
/obj/map_metadata/nomads/outbreak/forage_rubbish(turf/T)
	var/static/list/street
	if (!street)
		street = list(
			/obj/item/weapon/paper = 4,
			/obj/item/stack/material/cloth = 4,
			/obj/item/weapon/reagent_containers/glass/rag = 3,
			/obj/item/stack/material/iron = 1,
			/obj/item/weapon/flame/lighter/random = 1,
			/obj/item/weapon/battery = 1,
			/obj/item/stack/material/stone = 4,
			/obj/item/stack/material/wood_piece = 3)
	var/datum/ground_source/outbreak/county = streamed_ground?.source
	if (!istype(county))
		return null
	for (var/obj/O in T) // any storey: something stands on it
		if (O.density || istype(O, /obj/roof))
			return null
	return (county.code_at(streamed_ground.world_x(T), streamed_ground.world_y(T)) in list(ZC_SIDEWALK, ZC_ALLEY, ZC_PARKING, ZC_YARD_PAVED, ZC_VACANT, ZC_ROAD, ZC_GRAVEL)) ? street : null

#undef WILD_STRETCH
#undef STARTLE_REACH
#undef STARTLE_DEAD
#undef UPSET_TIME
#undef ANIMAL_CALL_REACH
#undef LIVESTOCK_DAYS
