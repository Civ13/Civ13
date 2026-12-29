// Tracks and droppings of the county's wild animals. An animal that walks leaves
// them behind it, and one that comes from elsewhere has left a trail on its way
// in. They point the way it went and fade, sooner in the rain. Whoever knows
// about hunting can tell what it was and how long ago.

/// Tiles an animal walks between two signs.
#define SIGN_STEP 5
/// How long a sign lasts, dry.
#define SIGN_TIME (15 MINUTES)
/// The most signs there are at once.
#define SIGN_MOST 500

/mob/living/simple_animal
	/// Where it left its last sign.
	var/tmp/sign_x = 0
	var/tmp/sign_y = 0

/// Returns what kind of prints animal type path leaves: a state of animal_signs.dmi, or null for none.
/proc/animal_print(path)
	if (ispath(path, /mob/living/simple_animal/deer) || ispath(path, /mob/living/simple_animal/boar_boar) || ispath(path, /mob/living/simple_animal/boar_gilt) || ispath(path, /mob/living/simple_animal/cattle) || ispath(path, /mob/living/simple_animal/goat) || ispath(path, /mob/living/simple_animal/sheep))
		return "hoof"
	if (ispath(path, /mob/living/simple_animal/hostile/bear))
		return "bear"
	if (ispath(path, /mob/living/simple_animal/hostile/wolf) || ispath(path, /mob/living/simple_animal/hostile/fox) || ispath(path, /mob/living/simple_animal/pet/cat))
		return "paw"
	if (ispath(path, /mob/living/simple_animal/rabbit))
		return "rabbit"
	if (ispath(path, /mob/living/simple_animal/turkey_m) || ispath(path, /mob/living/simple_animal/turkey_f))
		return "bird"
	return null

/obj/effect/animal_sign
	name = "tracks"
	desc = "Something walked here."
	icon = 'icons/obj/animal_signs.dmi'
	icon_state = "hoof"
	layer = TURF_LAYER + 0.1
	anchored = TRUE
	should_save = FALSE
	var/tmp/animal = "animal"
	var/tmp/left_at = 0
	/// Minutes it has aged by rain.
	var/tmp/washed = 0
	/// Who has already learned from it.
	var/tmp/list/read_by

/// Returns how old the sign is, in tenths of a second.
/obj/effect/animal_sign/proc/age()
	return world.time - left_at + washed

/obj/effect/animal_sign/examine(mob/living/human/user, distance = -1)
	..()
	var/level = istype(user) ? round((user.getStatCoeff("hunting") - 1) / 0.15 + 0.01) : 0
	if (level < 1)
		to_chat(user, SPAN_NOTICE("You cannot tell what it was."))
	else
		to_chat(user, SPAN_NOTICE("\A [animal]. It went [dir2text(dir)]."))
	if (level >= 3)
		var/old = age()
		to_chat(user, SPAN_NOTICE(old < 2 MINUTES ? "They are fresh: it is close." : (old < 7 MINUTES ? "It passed a little while ago." : "They are old and crumbling.")))
	if (istype(user) && !(user.real_name in read_by))
		LAZYADD(read_by, user.real_name)
		user.adaptStat("hunting", 0.5)

/datum/outbreak
	/// The tracks and droppings there are, oldest first.
	var/list/signs = list()
	var/next_sign_check = 0

/// Puts a sign of A on T, pointing way. Returns it, or null.
/datum/outbreak/proc/put_sign(mob/living/simple_animal/A, turf/T, way, old = 0)
	var/print = animal_print(A.type)
	if (!print || !isturf(T) || !ecology_ground(T) || T.density || (locate(/obj/effect/animal_sign) in T)) // any storey: prints lie on the ground
		return null
	if (signs.len >= SIGN_MOST)
		var/oldest = signs[1]
		signs.Cut(1, 2)
		qdel(oldest)
	var/obj/effect/animal_sign/S = new(T)
	S.animal = initial(A.name)
	S.left_at = world.time - old
	S.set_dir(way)
	if (print != "bird" && prob(18))
		S.name = "droppings"
		S.desc = "Something wild has been here."
		S.icon_state = "droppings"
	else
		S.icon_state = print
	S.alpha = sign_alpha(S)
	signs += S
	return S

/// Returns how plainly S can still be seen.
/datum/outbreak/proc/sign_alpha(obj/effect/animal_sign/S)
	return clamp(210 - 170 * S.age() / SIGN_TIME, 30, 210)

/// Lets A leave a sign when it has walked far enough, or the trail it came by when it has none yet.
/datum/outbreak/proc/leave_sign(mob/living/simple_animal/A)
	if (!A.on_demand_transient || storey_of(A) || !animal_print(A.type))
		return
	var/wx = streamed_ground ? streamed_ground.world_x(A) : A.x
	var/wy = streamed_ground ? streamed_ground.world_y(A) : A.y
	if (!A.sign_x)
		A.sign_x = wx
		A.sign_y = wy
		lay_trail(A)
		return
	var/far = max(abs(wx - A.sign_x), abs(wy - A.sign_y))
	if (far < SIGN_STEP)
		return
	var/turf/from = streamed_ground ? streamed_ground.turf_at(A.sign_x, A.sign_y, FALSE) : locate(A.sign_x, A.sign_y, A.z)
	A.sign_x = wx
	A.sign_y = wy
	// Something carried or put elsewhere has not walked.
	if (from && far <= SIGN_STEP * 4)
		put_sign(A, A.loc, get_dir(from, A))

/// Lays the trail by which A came: a few signs from some way off, the oldest furthest away.
/datum/outbreak/proc/lay_trail(mob/living/simple_animal/A)
	if (!prob(60))
		return
	var/way = pick(alldirs)
	var/turf/T = A.loc
	for (var/n in 1 to rand(3, 6))
		for (var/step in 1 to rand(3, 5))
			T = get_step(T, prob(75) ? way : turn(way, pick(45, -45)))
			if (!T)
				return
		put_sign(A, T, turn(way, 180), n * 1 MINUTES)

/// Lets the signs fade, faster in the rain, and takes away those that are gone.
/datum/outbreak/proc/work_signs()
	if (world.time < next_sign_check)
		return
	next_sign_check = world.time + 20 SECONDS
	for (var/obj/effect/animal_sign/S as anything in signs.Copy())
		if (QDELETED(S) || !isturf(S.loc))
			signs -= S
			continue
		S.washed += 60 SECONDS * weather_storm_strength(sparse_atlas_world_x(S), sparse_atlas_world_y(S))
		if (S.age() > SIGN_TIME)
			signs -= S
			qdel(S)
			continue
		S.alpha = sign_alpha(S)

/// Returns the edible and healing plants of the county's woods, and those that only look it.
/proc/outbreak_wild_plants()
	var/static/list/plants
	if (!plants)
		plants = wild_herb_types_for("temperate")
		plants += list(/obj/structure/wild/forage/wild_garlic, /obj/structure/wild/forage/nettle, /obj/structure/wild/forage/chanterelle, /obj/structure/wild/forage/acorns, /obj/structure/wild/forage/fiddlehead)
	return plants

#undef SIGN_STEP
#undef SIGN_TIME
#undef SIGN_MOST
