// Portable petrol generators in an Outbreak world. Connected by someone who
// knows how, one feeds the house around it without a cable: the lights,
// fridges, stoves and televisions near it. It is loud, its fumes kill indoors,
// and it wears out.

/// Tiles and storeys a running generator feeds.
#define GENERATOR_REACH 20
#define GENERATOR_STOREYS 3
/// Tiles the dead hear one, and how often.
#define GENERATOR_NOISE 22
/// Litres a second at work: a tank lasts five game days.
#define GENERATOR_BURN (1 / 3600)
/// Condition lost a second: about ten game days to the point where it stalls.
#define GENERATOR_WEAR 0.0009
#define GENERATOR_POOR 35
#define GENERATOR_BAD 12

/datum/outbreak
	/// Generators switched on, wherever their ground is loaded.
	var/list/generators = list()
	var/generator_beat = 0

/obj/structure/civ_generator/portable_petrol
	/// 100 for a new one, 0 for scrap. Only an Outbreak world wears it.
	var/condition = 100

/// Returns the running generator that feeds tile T on storey, or null.
/datum/outbreak/proc/generator_near(turf/T, storey = 0)
	for (var/obj/structure/civ_generator/portable_petrol/G as anything in generators)
		if (!QDELETED(G) && G.enabled && G.fuel > 0 && get_dist(G, T) <= GENERATOR_REACH && abs(storey_of(G) - storey) <= GENERATOR_STOREYS)
			return G
	return null

/// Returns TRUE when H knows how to connect a generator to a house.
/mob/living/human/proc/outbreak_knows_generators()
	return survivor && (outbreak_level("electrical") >= 3 || (survivor.occupation in list("Electrician", "Engineer")) || survivor.books["Generators: Care and Connection"] >= 1)

/// Returns why user cannot start this generator, or null. Never stops anyone outside an Outbreak world.
/obj/structure/civ_generator/portable_petrol/proc/outbreak_start_problem(mob/living/human/user)
	if (enabled || !streamed_ground || !outbreak())
		return null
	if (!istype(user) || !user.outbreak_knows_generators())
		return "You do not know how to connect it to a house. An electrician would, or someone who has read a manual."
	if (condition <= 0)
		return "It is worn out. It needs new electronics before it runs again."
	if (condition < GENERATOR_POOR && prob(50))
		return "You pull the cord. It coughs and stops again."
	return null

/// Switches it on or off without a cable, which it does not need in an Outbreak world. Returns FALSE where or when it has one.
/obj/structure/civ_generator/portable_petrol/proc/outbreak_toggle(mob/user)
	if (powersource || !streamed_ground || !outbreak())
		return FALSE
	if (enabled)
		stop_generation()
	else
		enabled = TRUE
	to_chat(user, "You switch the generator [enabled ? "on" : "off"].")
	return TRUE

/// Tells the Outbreak world that this generator was switched on or off.
/obj/structure/civ_generator/portable_petrol/proc/outbreak_switched()
	var/datum/outbreak/O = streamed_ground ? outbreak() : null
	if (!O)
		return
	if (enabled && fuel > 0)
		O.generators |= src
	else
		O.generators -= src

/// Repairs it with electronics. Returns TRUE when W was for that.
/obj/structure/civ_generator/portable_petrol/proc/outbreak_mend(obj/item/W, mob/living/human/user)
	if (!istype(W, /obj/item/stack/material/electronics) || !istype(user) || !user.survivor)
		return FALSE
	var/obj/item/stack/S = W
	if (enabled)
		to_chat(user, SPAN_WARNING("Switch it off first."))
	else if (condition >= 95)
		to_chat(user, "It is in good order.")
	else if (!user.outbreak_knows_generators())
		to_chat(user, SPAN_WARNING("You do not know what goes where in there."))
	else if (do_after(user, 80 - user.outbreak_level("electrical") * 5, src) && !QDELETED(S) && S.use(1))
		condition = min(100, condition + 12 + user.outbreak_level("electrical") * 3)
		user.outbreak_practise("electrical", 3)
		to_chat(user, SPAN_NOTICE("You replace a burnt part. The generator is in [outbreak_condition_word()] condition."))
	return TRUE

/// Returns its condition in a word.
/obj/structure/civ_generator/portable_petrol/proc/outbreak_condition_word()
	return condition >= 75 ? "good" : (condition >= GENERATOR_POOR ? "fair" : (condition >= GENERATOR_BAD ? "poor" : "dangerous"))

/// Runs every generator for a second: petrol, wear, noise and fumes.
/datum/outbreak/proc/work_generators()
	if (!generators.len)
		return
	generator_beat++
	for (var/obj/structure/civ_generator/portable_petrol/G as anything in generators)
		if (QDELETED(G) || !G.enabled || G.fuel <= 0 || !isturf(G.loc))
			generators -= G
			if (!QDELETED(G) && G.enabled)
				G.outbreak_stall("runs out of petrol and stops.")
			continue
		G.fuel = max(0, G.fuel - GENERATOR_BURN)
		G.condition = max(0, G.condition - GENERATOR_WEAR)
		if (generator_beat % 3 == 0)
			playsound(G, 'sound/machines/gasoline_loop.ogg', 45, FALSE, 8)
			dead.noise(G.loc, GENERATOR_NOISE)
		if (generator_beat % 4 == 0)
			G.outbreak_fumes()
		if (G.condition < GENERATOR_BAD && prob(0.05))
			G.outbreak_burn()
		else if (G.condition < GENERATOR_POOR && prob(0.1))
			G.outbreak_stall("coughs and stops.")

/// Stops it, with words for those who stand by.
/obj/structure/civ_generator/portable_petrol/proc/outbreak_stall(words)
	stop_generation()
	outbreak_switched()
	playsound(src, 'sound/machines/gasoline_ending.ogg', 50, FALSE)
	visible_message(SPAN_WARNING("[src] [words]"))

/// It catches fire.
/obj/structure/civ_generator/portable_petrol/proc/outbreak_burn()
	outbreak_stall("bursts into flames!")
	condition = 0
	fuel = 0
	ignite_turf(loc, 20, 15, storey_of(src))

/// Its exhaust poisons people who stay in a building with it.
/obj/structure/civ_generator/portable_petrol/proc/outbreak_fumes()
	var/area/place = get_area(src)
	if (place?.location != AREA_INSIDE)
		return
	for (var/mob/living/human/H in range(6, src))
		var/area/there = get_area(H)
		if (H.stat == DEAD || there?.location != AREA_INSIDE || istype(H.wear_mask, /obj/item/clothing/mask/gas) || !outbreak_sees(loc, get_turf(H)))
			continue
		H.adjustToxLoss(2)
		if (H.stat == CONSCIOUS && prob(35))
			to_chat(H, SPAN_WARNING(pick("The exhaust stings in your throat.", "Your head swims from the fumes. You need to get out.", "You feel sick. The generator is choking this room.")))

/// Says what shape it is in and what it feeds.
/obj/structure/civ_generator/portable_petrol/proc/outbreak_words(mob/user)
	if (!streamed_ground || !outbreak())
		return
	to_chat(user, "It is in [outbreak_condition_word()] condition.[condition < 95 ? " Electronics mend it." : ""]")
	to_chat(user, enabled ? "It feeds everything electric within [GENERATOR_REACH] tiles." : "Running, it would feed everything electric within [GENERATOR_REACH] tiles. Keep it out of doors: the fumes kill.")

/obj/item/portable_generator/petrol
	/// What the generator set down from it had left (outbreak/generators.dm).
	var/condition = 100

/// Fills this one as whoever left it did.
/obj/item/portable_generator/petrol/used/on_runtime_spawn()
	..()
	condition = rand(20, 90)
	fuel = prob(40) ? rand(1, 30) / 10 : 0

#undef GENERATOR_REACH
#undef GENERATOR_STOREYS
#undef GENERATOR_NOISE
#undef GENERATOR_BURN
#undef GENERATOR_WEAR
#undef GENERATOR_POOR
#undef GENERATOR_BAD
