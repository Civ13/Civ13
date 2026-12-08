/obj/structure/wild/berrybush
	name = "berry bush"
	icon = 'icons/obj/flora/berries.dmi'
	icon_state = "tintobush_1"
	deadicon = 'icons/obj/flora/berries.dmi'
	deadicon_state = "burnedbush"
	opacity = FALSE
	density = FALSE
	health = 40
	maxhealth = 40
	var/berries = 0
	var/btype = /obj/item/weapon/reagent_containers/food/snacks/grown/berries
	var/berry_regrow_remaining
	var/tmp/berry_regrow_due = 0
	var/tmp/berry_regrow_timer

/// Adds a berry to the bush after a delay.
/obj/structure/wild/berrybush/proc/berryproc()
	schedule_berry_regrowth(5 MINUTES)

/obj/structure/wild/berrybush/proc/schedule_berry_regrowth(delay)
	if (berry_regrow_timer)
		return
	delay = max(world.tick_lag, delay)
	berry_regrow_due = world.time + delay
	berry_regrow_timer = addtimer(CALLBACK(src, PROC_REF(finish_berry_regrowth)), delay, TIMER_STOPPABLE)

/obj/structure/wild/berrybush/proc/finish_berry_regrowth()
	berry_regrow_timer = null
	berry_regrow_due = 0
	berry_regrow_remaining = null
	if (!berries)
		berries = 1

/obj/structure/wild/berrybush/before_save()
	. = ..()
	// Save time still owed, not the previous world's tick counter.
	berry_regrow_remaining = berry_regrow_timer ? max(0, berry_regrow_due - world.time) : null

/obj/structure/wild/berrybush/get_saved_vars()
	. = ..()
	// Wild structures use an allowlist that does not include berry stock.
	if (berries != initial(berries))
		. |= "berries"
	if (isnum(berry_regrow_remaining))
		. |= "berry_regrow_remaining"

/obj/structure/wild/berrybush/after_load()
	..()
	if (berries)
		return
	if (isnum(berry_regrow_remaining))
		schedule_berry_regrowth(clamp(berry_regrow_remaining, 0, 5 MINUTES))
	else if (initial(berries) > 0)
		// If an older save recorded empty stock without a countdown, restart it.
		berryproc()

/obj/structure/wild/berrybush/persistence_runtime_var(key)
	return key == "berry_regrow_due" || key == "berry_regrow_timer" || ..()

/obj/structure/wild/berrybush/Destroy()
	deltimer(berry_regrow_timer)
	berry_regrow_timer = null
	return ..()

/obj/structure/wild/berrybush/fire_act(temperature)
	if (prob(55 * (temperature/500)))
		visible_message("<span class = 'warning'>\The [src] is burned away.</span>")
		if (prob(18))
			new/obj/structure/wild/burnedbush(src.loc)
		qdel(src)

/obj/structure/wild/berrybush/attack_hand(mob/user as mob)
	if (user.a_intent == I_GRAB && ishuman(user) && berries > 0)
		harvest_berries(user, FALSE)
	else
		..()
/obj/structure/wild/berrybush/attackby(obj/item/weapon/W as obj, mob/user as mob)
	if(istype(W, /obj/item/weapon/berriesgatherer))
		if (ishuman(user) && berries > 0)
			harvest_berries(user, TRUE)
	else
		..()

/// Gathers berries from the bush for user, showing a message while gathering is set.
/obj/structure/wild/berrybush/proc/harvest_berries(mob/user, gathering)
	if (gathering)
		to_chat(user, "You start gathering some berries...")
	else
		to_chat(user, "You start foraging for some berries...")
	if (do_after(user, 80, src))
		if (src && berries >= 1)
			if (!gathering)
				to_chat(user, "You collect some berries.")
			new btype(get_turf(src))
			if (gathering)
				new btype(get_turf(src))
			berries--
			berryproc()
		else
			to_chat(user, "There are no berries to harvest here.")
	else if (gathering)
		to_chat(user, "You stop gathering berries.")
	else
		to_chat(user, "You stop foraging.")

/obj/structure/wild/berrybush/tinto
	name = "tinto berry bush"
	icon_state = "tintobush_1"
	berries = 1
	btype = /obj/item/weapon/reagent_containers/food/snacks/grown/berries/tinto

/obj/structure/wild/berrybush/amar
	name = "amar berry bush"
	icon_state = "amarbush_1"
	berries = 1
	btype = /obj/item/weapon/reagent_containers/food/snacks/grown/berries/amar

/obj/structure/wild/berrybush/azul
	name = "azul berry bush"
	icon_state = "azulbush_1"
	berries = 1
	btype = /obj/item/weapon/reagent_containers/food/snacks/grown/berries/azul

/obj/structure/wild/berrybush/majo
	name = "majo berry bush"
	icon_state = "majobush_1"
	berries = 1
	btype = /obj/item/weapon/reagent_containers/food/snacks/grown/berries/majo

/obj/structure/wild/berrybush/narco
	name = "narco berry bush"
	icon_state = "narcobush_1"
	berries = 1
	btype = /obj/item/weapon/reagent_containers/food/snacks/grown/berries/narco

/obj/structure/wild/berrybush/zelenyy
	name = "zelenyy berry bush"
	icon_state = "zelenyybush_1"
	berries = 1
	btype = /obj/item/weapon/reagent_containers/food/snacks/grown/berries/zelenyy

/obj/structure/wild/berrybush/marron
	name = "marron berry bush"
	icon_state = "marronbush_1"
	berries = 1
	btype = /obj/item/weapon/reagent_containers/food/snacks/grown/berries/marron

/obj/structure/wild/berrybush/corcairghorm
	name = "corcairghorm berry bush"
	icon_state = "corcairghormbush_1"
	berries = 1
	btype = /obj/item/weapon/reagent_containers/food/snacks/grown/berries/corcairghorm


/obj/item/weapon/reagent_containers/food/snacks/grown/berries
	name = "berries"
	icon = 'icons/obj/flora/berries.dmi'
	icon_state = "tintoberry"
	satisfaction = 3
	var/randeffect = "neutral"
	nutriment_desc = list("fruit" = 1)
	nutriment_amt = 1
	decay = 18*600
/obj/item/weapon/reagent_containers/food/snacks/grown/berries/New()
	..()
	// A restored berry keeps the reagents and taste it was picked with. The
	// map's berry configuration is only restored after the world's objects, so
	// applying it here would give restored berries the fresh boot roll.
	if (!restoring)
		apply_berry_effect()

/// Applies this berry's random effect from the map's berry effect list.
/obj/item/weapon/reagent_containers/food/snacks/grown/berries/proc/apply_berry_effect()
	for (var/list/i in map.berryeffects)
		if (i[1] == randeffect)
			switch (i[2])
				if ("drug","poisonous","healing")
					reagents.add_reagent(i[3],5)
					nutriment_desc = list("bitterness" = 1)
				if ("tasty")
					satisfaction = 6
					nutriment_desc = list("sweetness" = 1)
				if ("disgusting")
					satisfaction = -6
					nutriment_desc = list("disgusting food" = 1)

/obj/item/berryseeds
	name = "berry seeds"
	desc = "Seeds of some sort of berry."
	icon = 'icons/obj/flora/berries.dmi'
	icon_state = "berryseeds"
	var/bushtype = /obj/structure/wild/berrybush

/obj/item/berryseeds/attack_self(mob/user)
	new bushtype(user.loc)
	src.amount--
	if(src.amount <= 0)
		qdel(src)

/obj/item/weapon/reagent_containers/food/snacks/grown/berries/tinto
	name = "tinto berries"
	icon_state = "tintoberry"
	randeffect = "tinto"

/obj/item/weapon/reagent_containers/food/snacks/grown/berries/azul
	name = "azul berries"
	icon_state = "azulberry"
	randeffect = "azul"

/obj/item/weapon/reagent_containers/food/snacks/grown/berries/amar
	name = "amar berries"
	icon_state = "amarberry"
	randeffect = "amar"

/obj/item/weapon/reagent_containers/food/snacks/grown/berries/majo
	name = "majo berries"
	icon_state = "majoberry"
	randeffect = "majo"

/obj/item/weapon/reagent_containers/food/snacks/grown/berries/narco
	name = "narco berries"
	icon_state = "narcoberry"
	randeffect = "narco"

/obj/item/weapon/reagent_containers/food/snacks/grown/berries/zelenyy
	name = "zelenyy berries"
	icon_state = "zelenyyberry"
	randeffect = "zelenyy"

/obj/item/weapon/reagent_containers/food/snacks/grown/berries/marron
	name = "marron berries"
	icon_state = "marronberry"
	randeffect = "marron"

/obj/item/weapon/reagent_containers/food/snacks/grown/berries/corcairghorm
	name = "corcairghorm berries"
	icon_state = "corcairghormberry"
	randeffect = "corcairghorm"

// Version the meaning as well as the randomized world configuration. This is an
// opaque context, never a display label or a source of inferred poison knowledge.
// Durable metadata already preserves berryeffects; equal restored configurations
// retain their context. Entries always describe a smelled sample, not all berries.
/// Returns the map's berry discovery data as plain rows for hashing, or null if the map has none.
/proc/berry_discovery_context()
	if (!map || !islist(map.berryeffects))
		return null
	// A world load rebuilds the rows through the metadata graph, which leaves
	// each entry with a null association, so json_encode would write objects
	// keyed "/list" and lose the rows. Hash plain copies instead.
	var/list/rows = list()
	for (var/list/row in map.berryeffects)
		var/list/plain = list()
		for (var/value in row)
			plain += list(value)
		rows += list(plain)
	return md5(json_encode(list("berry-smell-v1", "[map.type]", rows)))

/obj/item/weapon/reagent_containers/food/snacks/grown/berries/record_smell_discovery(mob/user, observation)
	if (!istype(user, /mob/living) || user.stat != CONSCIOUS || !user.mind || user.mind.current != user)
		return
	var/context = berry_discovery_context()
	if (!context)
		return
	user.mind.learn_discovery("berry_smell", "[type]|[randeffect]", context, name, "I smelled a sample and noticed [observation].")
