// ============================================================
// Working meteorites (docs/antarctic-frontier-plan.md, part 1)
// ------------------------------------------------------------
// - On an anvil, in any age, an iron or stony-iron meteorite is cold-hammered
//   into meteoric iron bars, as people did long before they could smelt iron.
//   From the age of open hearth steel the hammering also frees nickel ore,
//   and cobalt ore an age later. A stony-iron meteorite gives up peridots too.
// - At a reaction bench, from the Modern age on, an iron or stony-iron
//   meteorite can instead be dissolved for its iridium, nickel and cobalt.
//   Iridium is found nowhere else.
// - A lunar or Martian meteorite fed to a mission console is analysed like a
//   sample a probe brought home (survey.dm).
// ============================================================

#define METEORITE_HAMMER_TIME 150
#define METEORITE_DISSOLVE_TIME 200
#define METEORITE_NICKEL_AGE 4 // as mined nickel ore (alloy_steels.dm)
#define METEORITE_COBALT_AGE 5
#define METEORITE_IRIDIUM_AGE 8

/obj/item/meteorite
	var/iron_bars = 0 // meteoric iron bars the anvil makes of it, at least
	var/iron_bars_extra = 0 // and up to this many more
	var/iridium_chance = 0 // percent chance of one iridium when dissolved
	var/peridots = 0 // most peridots a stony-iron one gives

/obj/item/meteorite/iron
	iron_bars = 3
	iron_bars_extra = 3
	iridium_chance = 100

/obj/item/meteorite/pallasite
	iron_bars = 2
	iron_bars_extra = 1
	iridium_chance = 50
	peridots = 3

// What examining it says about working it (antarctic_meteorites.dm examine).
/// Returns a hint on how the meteorite can be worked, or null.
/obj/item/meteorite/proc/working_hint()
	if (iron_bars)
		return "It is mostly metal: it could be cold-hammered into bars on an anvil, or dissolved for its rarer metals at a reaction bench."
	if (istype(src, /obj/item/meteorite/lunar) || istype(src, /obj/item/meteorite/martian))
		return "A mission console could analyse it like a sample from another world."
	return null

/obj/item/meteorite/afterattack(atom/target, mob/user, proximity)
	if (!proximity || !ishuman(user) || buried)
		return ..()
	if (istype(target, /obj/structure/anvil))
		hammer_on_anvil(target, user)
		return
	if (istype(target, /obj/structure/reaction_bench))
		dissolve_at_bench(target, user)
		return
	return ..()

// ---------- Meteoric iron ----------

/obj/item/stack/material/iron/meteoric
	name = "meteoric iron"
	singular_name = "meteoric iron bar"
	desc = "Iron and nickel from a fallen star, hammered cold into a bar. A faint crystalline sheen runs through it. It works like good iron."
	icon = 'icons/obj/meteoric_metals.dmi'
	icon_state = "meteoric_iron"
	apply_colour = FALSE
	value = 6

/obj/item/stack/material/iron/meteoric/update_icon()
	icon_state = "meteoric_iron"

/obj/item/stack/iridium
	name = "iridium"
	singular_name = "iridium bead"
	desc = "A small, very heavy bead of silvery-white metal that no fire will tarnish. It comes only from meteorites."
	icon = 'icons/obj/meteoric_metals.dmi'
	icon_state = "iridium"
	w_class = ITEM_SIZE_TINY
	max_amount = 20
	amount = 1
	flammable = FALSE
	value = 40
	flags = CONDUCT

/obj/item/stack/gemstone/peridot
	name = "peridots"
	singular_name = "peridot"
	desc = "A clear olive-green crystal from inside a stony-iron meteorite. Set it into clothing or jewellery with a chisel held in your other hand."
	icon = 'icons/obj/meteoric_metals.dmi'
	icon_state = "olivine"
	gem_colour = "#8fb53a"
	value = 16

// What one meteorite gives on the anvil in this age: list(path = amount).
/// Returns a list of item types and amounts obtained by hammering, depending on age.
/obj/item/meteorite/proc/hammer_yield(age)
	. = list()
	if (!iron_bars)
		return
	.[/obj/item/stack/material/iron/meteoric] = iron_bars + rand(0, iron_bars_extra)
	if (age >= METEORITE_NICKEL_AGE)
		.[/obj/item/stack/ore/nickel] = rand(2, 4)
	if (age >= METEORITE_COBALT_AGE)
		.[/obj/item/stack/ore/cobalt] = rand(1, 2)
	if (peridots)
		.[/obj/item/stack/gemstone/peridot] = rand(1, peridots)

// What one meteorite gives at the reaction bench in this age, or null when it can't be done.
/// Returns a list of item types and amounts obtained by dissolving, or null when not yet known.
/obj/item/meteorite/proc/dissolve_yield(age)
	if (!iron_bars || age < METEORITE_IRIDIUM_AGE)
		return null
	. = list()
	if (prob(iridium_chance))
		.[/obj/item/stack/iridium] = 1
	.[/obj/item/stack/ore/nickel] = rand(4, 8)
	.[/obj/item/stack/ore/cobalt] = rand(2, 4)

/// Spawns the items in yield on turf T and returns a description of them.
/obj/item/meteorite/proc/give_yield(list/yield, turf/T)
	var/list/words = list()
	for (var/path in yield)
		var/amount = yield[path]
		if (amount <= 0)
			continue
		var/obj/item/stack/S = spawn_stack(path, T, amount)
		words += "[amount] [S ? (amount == 1 ? S.singular_name : S.name) : "pieces"]"
	return words.len ? english_list(words) : "nothing useful"

/// Hammers the meteorite on anvil A for H. Returns TRUE on success.
/obj/item/meteorite/proc/hammer_on_anvil(obj/structure/anvil/A, mob/living/human/H)
	if (!iron_bars)
		to_chat(H, SPAN_WARNING("There is too little metal in \the [src] to hammer into anything."))
		return FALSE
	if (A.in_use)
		to_chat(H, SPAN_WARNING("Someone is already working at \the [A]."))
		return FALSE
	to_chat(H, SPAN_NOTICE("You begin hammering \the [src] on \the [A], working the metal out of it cold..."))
	A.in_use = TRUE
	A.update_icon()
	playsound(A.loc, 'sound/effects/clang.ogg', 100, TRUE)
	var/done = do_after(H, METEORITE_HAMMER_TIME, A)
	A.in_use = FALSE
	A.update_icon()
	if (!done || QDELETED(src) || loc != H)
		return FALSE
	var/list/yield = hammer_yield(map ? map.ordinal_age : 0)
	H.remove_from_mob(src)
	var/got = give_yield(yield, get_turf(A))
	to_chat(H, SPAN_NOTICE("You beat \the [src] apart into [got]."))
	qdel(src)
	return TRUE

/// Dissolves the meteorite at reaction bench B for H. Returns TRUE on success.
/obj/item/meteorite/proc/dissolve_at_bench(obj/structure/reaction_bench/B, mob/living/human/H)
	if (!iron_bars)
		to_chat(H, SPAN_WARNING("\The [src] is stone, not metal: there is nothing in it to dissolve out."))
		return FALSE
	var/list/yield = dissolve_yield(map ? map.ordinal_age : 0)
	if (!yield)
		to_chat(H, SPAN_WARNING("Nobody knows yet how to separate the rare metals in \the [src]. That takes the chemistry of [ordinal_age_year(METEORITE_IRIDIUM_AGE)]."))
		return FALSE
	to_chat(H, SPAN_NOTICE("You dissolve \the [src] in acids at \the [B], separating its metals..."))
	if (!do_after(H, METEORITE_DISSOLVE_TIME, B))
		return FALSE
	if (QDELETED(src) || loc != H)
		return FALSE
	H.remove_from_mob(src)
	var/got = give_yield(yield, get_turf(B))
	to_chat(H, SPAN_NOTICE("\The [src] is gone; out of it come [got]."))
	qdel(src)
	return TRUE

// ---------- Lunar and Martian meteorites at a mission console ----------

// The survey sample a meteorite stands for, or null.
/// Returns the space sample made from this meteorite, or null by default.
/obj/item/meteorite/proc/as_space_sample()
	return null

/obj/item/meteorite/lunar/as_space_sample()
	var/obj/item/space_sample/rock/S = new
	S.name = "lunar meteorite sample"
	S.site = "a lunar meteorite from Antarctica"
	return S

/obj/item/meteorite/martian/as_space_sample()
	var/obj/item/space_sample/rock/S = new
	S.name = "martian meteorite sample"
	S.site = "a martian meteorite from Antarctica"
	return S

#undef METEORITE_HAMMER_TIME
#undef METEORITE_DISSOLVE_TIME
#undef METEORITE_NICKEL_AGE
#undef METEORITE_COBALT_AGE
#undef METEORITE_IRIDIUM_AGE
