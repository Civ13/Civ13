// Livestock lines (docs/genetics-plan.md, phase 4).
//
// Cattle, pigs, goats, sheep and chickens carry two traits, 20 to 80 like the
// horse's speed and stamina (horse_breeding.dm); a new animal rolls 35 to 65.
// - Productivity: milk per milking, wool per shearing, how often a hen lays
//   and how much meat a carcass gives.
// - Constitution: the animal's health, and one more neighbour it puts up with
//   before crowding stops breeding (at 65 or more).
// A newborn gets the mean of its dam and sire plus or minus 5. The dam notes
// the sire's values when she conceives, so nothing is looked up later. A
// chick takes after the hen that laid its egg.
//
// Stock Breeding (Agriculture, era 3) gives the herd book, which reads an
// animal's exact values, its generation and its parents' values.
// Artificial Insemination (Agriculture, era 6): a straw of semen drawn from a
// tame grown male (cattle, pigs, goats, sheep) gets a tame female of the same
// kind with young anywhere, in any land. A straw keeps 2 real hours on its own
// and 3 real days in a cold flask, so a good line can travel by sea.
// Nothing ticks: values are read when the animal already acts.

#define STOCK_MIN 20
#define STOCK_MAX 80
#define STOCK_NEW_MIN 35
#define STOCK_NEW_MAX 65
#define STOCK_DRIFT 5
#define STOCK_HARDY 65
#define STRAW_FRESH 72000 // deciseconds of real time: 2 hours
#define STRAW_FRESH_COLD 2592000 // 3 days in a cold flask

/mob/living/simple_animal
	var/stock_productivity = 0 // 0 until the animal's line is first read
	var/stock_constitution = 0
	var/stock_generation = 0 // bred generations behind this animal
	var/stock_sire_productivity = 0 // noted at conception
	var/stock_sire_constitution = 0
	var/stock_sire_generation = 0
	var/stock_dam_productivity = 0 // this animal's own parents, for the herd book
	var/stock_sire_seen = 0

/obj/item/weapon/reagent_containers/food/snacks/egg
	var/stock_productivity = 0
	var/stock_constitution = 0
	var/stock_generation = 0

// The kinds whose lines count. A proc, not a global.
/// Returns the livestock kind of animal A, such as cattle or pig, or null if it is not livestock.
/proc/livestock_kind(mob/living/simple_animal/A)
	if (istype(A, /mob/living/simple_animal/cattle))
		return "cattle"
	if (istype(A, /mob/living/simple_animal/pig_gilt) || istype(A, /mob/living/simple_animal/pig_boar))
		return "pig"
	if (istype(A, /mob/living/simple_animal/goat))
		return "goat"
	if (istype(A, /mob/living/simple_animal/sheep))
		return "sheep"
	if (istype(A, /mob/living/simple_animal/chicken) || istype(A, /mob/living/simple_animal/rooster) || istype(A, /mob/living/simple_animal/chick))
		return "chicken"
	return null

/// Whether this herd animal is still in its juvenile growth stage.
/mob/living/simple_animal/proc/livestock_juvenile()
	return FALSE

/mob/living/simple_animal/cattle/livestock_juvenile()
	return calf

/mob/living/simple_animal/pig_boar/livestock_juvenile()
	return piglet

/mob/living/simple_animal/pig_gilt/livestock_juvenile()
	return piglet

/mob/living/simple_animal/goat/livestock_juvenile()
	return lamb

/mob/living/simple_animal/sheep/livestock_juvenile()
	return lamb

/// Returns TRUE when animal A is a female livestock animal.
/proc/livestock_female(mob/living/simple_animal/A)
	return istype(A, /mob/living/simple_animal/cattle/cow) || istype(A, /mob/living/simple_animal/pig_gilt) || istype(A, /mob/living/simple_animal/goat/female) || istype(A, /mob/living/simple_animal/sheep/female) || istype(A, /mob/living/simple_animal/chicken)

// Rolls a fresh line the first time it is needed.
/// Gives this animal random productivity and constitution values if it has none yet.
/mob/living/simple_animal/proc/livestock_traits()
	if (!stock_productivity)
		stock_productivity = rand(STOCK_NEW_MIN, STOCK_NEW_MAX)
	if (!stock_constitution)
		stock_constitution = rand(STOCK_NEW_MIN, STOCK_NEW_MAX)
		livestock_apply_constitution()

/// Scales the animal's maximum health by its constitution, keeping its health ratio.
/mob/living/simple_animal/proc/livestock_apply_constitution()
	var/scaled = max(1, round(initial(maxHealth) * (0.8 + stock_constitution / 200)))
	var/ratio = maxHealth ? health / maxHealth : 1
	maxHealth = scaled
	health = max(1, round(maxHealth * ratio))

/// Returns an offspring trait value from dam and sire values, averaged with a small random drift.
/proc/livestock_child_value(dam, sire)
	return clamp(round((dam + sire) / 2) + rand(-STOCK_DRIFT, STOCK_DRIFT), STOCK_MIN, STOCK_MAX)

// The dam notes the sire when she conceives (the breeding code in farm_animals.dm).
/// Records the sire's traits when this animal conceives. Returns FALSE if sire is not an animal.
/mob/living/simple_animal/proc/livestock_conceive(mob/living/simple_animal/sire)
	if (!istype(sire))
		return FALSE
	sire.livestock_traits()
	stock_sire_productivity = sire.stock_productivity
	stock_sire_constitution = sire.stock_constitution
	stock_sire_generation = sire.stock_generation
	return TRUE

// A newborn of this dam (farm_animals.dm births).
/// Sets the traits of child from this animal and its recorded sire. Returns FALSE if child is invalid.
/mob/living/simple_animal/proc/livestock_offspring(mob/living/simple_animal/child)
	if (!istype(child))
		return FALSE
	livestock_traits()
	var/sire_p = stock_sire_productivity ? stock_sire_productivity : stock_productivity
	var/sire_c = stock_sire_constitution ? stock_sire_constitution : stock_constitution
	child.stock_productivity = livestock_child_value(stock_productivity, sire_p)
	child.stock_constitution = livestock_child_value(stock_constitution, sire_c)
	child.stock_generation = max(stock_generation, stock_sire_generation) + 1
	child.stock_dam_productivity = stock_productivity
	child.stock_sire_seen = sire_p
	child.livestock_apply_constitution()
	stock_sire_productivity = 0
	stock_sire_constitution = 0
	stock_sire_generation = 0
	return TRUE

// Milk, wool and the like: base scaled 0.7 to 1.3 by productivity.
/// Returns base scaled by this animal's productivity.
/mob/living/simple_animal/proc/livestock_yield(base)
	livestock_traits()
	return base * (0.5 + stock_productivity / 100)

// A whole count: the fraction is a chance of one more.
/// Returns the whole number of products from base, rounding the fraction up at random.
/mob/living/simple_animal/proc/livestock_yield_count(base)
	var/amount = livestock_yield(base)
	. = round(amount)
	if (prob((amount - .) * 100))
		.++
	. = max(1, .)

// Added to the butcher's harvest bonus: -0.3 to +0.3.
/// Returns the fractional meat yield bonus from this animal's productivity.
/mob/living/simple_animal/proc/livestock_meat_bonus()
	if (!livestock_kind(src))
		return 0
	livestock_traits()
	return (stock_productivity - 50) / 100

// Life ticks between eggs for a hen: base scaled 1.3 (poor) to 0.7 (good).
/// Returns the egg or product interval from base, shorter for productive animals.
/mob/living/simple_animal/proc/livestock_lay_interval(base)
	livestock_traits()
	return round(base * (1.5 - stock_productivity / 100))

// How many neighbours a breeding animal puts up with.
/// Returns the crowding cap from base, one higher for hardy animals.
/mob/living/simple_animal/proc/livestock_crowd_cap(base)
	livestock_traits()
	return base + (stock_constitution >= STOCK_HARDY ? 1 : 0)

/// Passes this animal's productivity to egg E when it is laid.
/mob/living/simple_animal/proc/livestock_lay_egg(obj/item/weapon/reagent_containers/food/snacks/egg/E)
	if (!istype(E))
		return
	livestock_traits()
	E.stock_productivity = stock_productivity
	E.stock_constitution = stock_constitution
	E.stock_generation = stock_generation

/// Passes the egg's stock traits on to the hatched chick.
/obj/item/weapon/reagent_containers/food/snacks/egg/proc/livestock_hatch(mob/living/simple_animal/chick)
	if (!istype(chick) || !stock_productivity)
		return
	chick.stock_productivity = livestock_child_value(stock_productivity, stock_productivity)
	chick.stock_constitution = livestock_child_value(stock_constitution, stock_constitution)
	chick.stock_generation = stock_generation + 1
	chick.stock_dam_productivity = stock_productivity
	chick.livestock_apply_constitution()

// A chick that grows up keeps its line.
/// Copies the breeding line traits from one animal to another.
/proc/livestock_copy_line(mob/living/simple_animal/from, mob/living/simple_animal/to_animal)
	if (!istype(from) || !istype(to_animal))
		return
	for (var/field in list("stock_productivity", "stock_constitution", "stock_generation", "stock_dam_productivity", "stock_sire_seen"))
		to_animal.vars[field] = from.vars[field]
	if (to_animal.stock_constitution)
		to_animal.livestock_apply_constitution()

/// Returns a word describing a trait value from poor to excellent.
/proc/livestock_word(value)
	switch (value)
		if (0 to 34)
			return "poor"
		if (35 to 54)
			return "middling"
		if (55 to 69)
			return "good"
	return "excellent"

// A skilled herder's rough read on examine.
/// Shows skilled farmers a description of this animal's traits when they examine it.
/mob/living/simple_animal/proc/livestock_examine(mob/user)
	if (!livestock_kind(src) || !ishuman(user))
		return
	var/mob/living/human/H = user
	if (H.getStatCoeff("farming") < 1.6)
		return
	livestock_traits()
	to_chat(user, SPAN_NOTICE("A herder's eye says: [livestock_word(stock_productivity)] for yield, [livestock_word(stock_constitution)] constitution."))

// ---- the herd book ------------------------------------------------------------

/obj/item/herd_book
	name = "herd book"
	desc = "A ledger of a herd's lines. Use it on a farm animal to read its yield and constitution exactly, its generation and its parents."
	icon = 'icons/obj/library.dmi'
	icon_state = "book4"
	w_class = ITEM_SIZE_SMALL

/// Shows user the recorded breeding line of animal A. Returns TRUE on success.
/obj/item/herd_book/proc/read_line(mob/living/simple_animal/A, mob/user)
	if (!livestock_kind(A))
		to_chat(user, SPAN_WARNING("\The [A] is not stock you can keep a line of."))
		return FALSE
	if (ishuman(user) && !crafting_node_allowed_or_warn(user, "stock_breeding"))
		return FALSE
	A.livestock_traits()
	to_chat(user, SPAN_NOTICE("You note down \the [A]: yield [A.stock_productivity], constitution [A.stock_constitution] (of [STOCK_MAX]), [A.stock_generation ? "bred [A.stock_generation] generation\s" : "of no recorded line"]."))
	if (A.stock_dam_productivity)
		to_chat(user, SPAN_NOTICE("Its dam gave yield [A.stock_dam_productivity]; its sire's line, [A.stock_sire_seen]."))
	if (A.stock_sire_productivity)
		to_chat(user, SPAN_NOTICE("She carries young by a sire of yield [A.stock_sire_productivity]."))
	return TRUE

/obj/item/herd_book/attack(mob/living/M, mob/living/user, target_zone)
	if (istype(M, /mob/living/simple_animal))
		read_line(M, user)
		return TRUE
	return ..()

// ---- artificial insemination -------------------------------------------------

/obj/item/semen_straw
	name = "insemination straw"
	desc = "A thin glass straw for artificial insemination. Use it on a tame grown male to fill it, then on a tame female of the same kind to get her with young. It keeps two hours, or three days in a cold flask."
	icon = 'icons/obj/syringe.dmi'
	icon_state = "0"
	w_class = ITEM_SIZE_TINY
	var/kind = null
	var/sire_productivity = 0
	var/sire_constitution = 0
	var/sire_generation = 0
	var/drawn_at = 0 // world.realtime when filled

/// Returns TRUE while the straw is still fresh enough to use, longer if kept in a cold flask.
/obj/item/semen_straw/proc/fresh()
	if (!kind)
		return FALSE
	var/keep = istype(loc, /obj/item/weapon/storage/cold_flask) ? STRAW_FRESH_COLD : STRAW_FRESH
	return world.realtime - drawn_at <= keep

/obj/item/semen_straw/examine(mob/user, distance)
	..()
	if (!kind)
		to_chat(user, SPAN_NOTICE("It is empty."))
	else
		to_chat(user, fresh() ? SPAN_NOTICE("It holds [kind] semen.") : SPAN_WARNING("The [kind] semen in it has spoiled."))

/obj/item/semen_straw/attack(mob/living/M, mob/living/user, target_zone)
	var/mob/living/simple_animal/A = M
	if (!istype(A) || !livestock_kind(A) || livestock_kind(A) == "chicken")
		return ..()
	if (ishuman(user) && !crafting_node_allowed_or_warn(user, "artificial_insemination"))
		return TRUE
	if (A.stat != CONSCIOUS || A.wild || A.livestock_juvenile())
		to_chat(user, SPAN_WARNING("Only a tame, grown and healthy animal will do."))
		return TRUE
	if (!kind)
		if (livestock_female(A))
			to_chat(user, SPAN_WARNING("Draw the straw from a male."))
			return TRUE
		if (!do_after(user, 50, A))
			return TRUE
		A.livestock_traits()
		kind = livestock_kind(A)
		sire_productivity = A.stock_productivity
		sire_constitution = A.stock_constitution
		sire_generation = A.stock_generation
		drawn_at = world.realtime
		name = "[kind] insemination straw"
		to_chat(user, SPAN_NOTICE("You fill \the [src] from \the [A]."))
		return TRUE
	if (!livestock_female(A) || livestock_kind(A) != kind)
		to_chat(user, SPAN_WARNING("This straw is for a [kind] female."))
		return TRUE
	if (!fresh())
		to_chat(user, SPAN_WARNING("The semen has spoiled."))
		return TRUE
	if (!("pregnant" in A.vars) || A.vars["pregnant"])
		to_chat(user, SPAN_WARNING("\The [A] is already with young."))
		return TRUE
	if (!do_after(user, 50, A))
		return TRUE
	if (A.vars["pregnant"])
		to_chat(user, SPAN_WARNING("\The [A] is already with young."))
		return TRUE
	A.vars["pregnant"] = TRUE
	A.vars["birthCountdown"] = 600
	A.stock_sire_productivity = sire_productivity
	A.stock_sire_constitution = sire_constitution
	A.stock_sire_generation = sire_generation
	to_chat(user, SPAN_NOTICE("You inseminate \the [A]. She should bear young in time."))
	qdel(src)
	return TRUE

/obj/item/weapon/storage/cold_flask
	name = "cold flask"
	desc = "A stoppered iron flask packed with ice and straw. Insemination straws kept in it stay good for three days."
	icon = 'icons/obj/mercury.dmi'
	icon_state = "flask"
	w_class = ITEM_SIZE_SMALL
	storage_slots = 6
	max_w_class = ITEM_SIZE_TINY
	can_hold = list(/obj/item/semen_straw)

#undef STOCK_MIN
#undef STOCK_MAX
#undef STOCK_NEW_MIN
#undef STOCK_NEW_MAX
#undef STOCK_DRIFT
#undef STOCK_HARDY
#undef STRAW_FRESH
#undef STRAW_FRESH_COLD
