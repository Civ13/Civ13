// Reactor fuel cycle (PR 4 of the nuclear and steam power plan): uranium ore
// to yellowcake at a uranium mill, yellowcake into clad fuel at a fuel
// fabrication bench, burned fuel into a spent fuel pool to cool, and cooled
// fuel into a lead safe or dry cask. Ruined cores and dumped waste leave
// radioactive debris that stays until it is shovelled up and stored.
//
// Fuel life is in seconds of full-power running. There is no reprocessing:
// spent fuel is waste.

#define FUEL_EMIT_INTERVAL 10 // deciseconds between radiation pulses from loose fuel or waste
#define SPENT_HOT_DOSE 60 // mSv a second next to uncooled spent fuel
#define SPENT_COOLED_DOSE 10 // mSv a second next to cooled spent fuel
#define FRESH_FUEL_DOSE 0 // natural uranium metal in its can is barely radioactive
#define DEBRIS_DOSE 20
#define MILL_ORE_PER_CAKE 5
#define FAB_CAKE_PER_SLUG 2
#define FAB_ENRICHED_PER_FUEL_SALT 4 // measures of enriched uranium dissolved into one fuel salt canister
#define FAB_SALT_PER_CANISTER 30 // units of each salt one canister takes
#define FAB_SALT_POT 120 // units each salt pot holds
#define POOL_SLOTS 12

/// Returns TRUE when A sits inside something that shields its radiation: a lead safe, dry cask or fuel pool.
/proc/radiation_shielded(atom/movable/A)
	var/atom/container = A ? A.loc : null
	while (container && !isturf(container))
		if (istype(container, /obj/structure/closet/crate/lead) || istype(container, /obj/structure/spent_fuel_pool) || istype(container, /obj/structure/reactor_core) || istype(container, /obj/structure/engine/external/steam/nuclear))
			return TRUE
		container = container.loc
	return FALSE

//////////////////////////////////////////////////////////////////////////////
// Fuel elements

/obj/item/reactor_fuel_element
	name = "reactor fuel element"
	desc = "A clad element of reactor fuel."
	icon = 'icons/obj/reactors.dmi'
	icon_state = "fuel_slug"
	w_class = ITEM_SIZE_NORMAL
	flammable = FALSE
	var/base_state = "fuel_slug"
	var/life = 1209600 // seconds of full-power running when fresh
	var/fuel_left = 1209600
	var/cooling_left = 0 // seconds in a pool before it is safe to cask; set when it is spent
	var/tmp/last_emit = 0

/obj/item/reactor_fuel_element/New()
	..()
	processing_objects |= src
	update_icon()

/obj/item/reactor_fuel_element/Destroy()
	processing_objects -= src
	return ..()

/obj/item/reactor_fuel_element/persistence_runtime_var(key)
	return key == "last_emit" || ..()

/obj/item/reactor_fuel_element/after_load()
	. = ..()
	fuel_left = clamp(fuel_left, 0, life)
	cooling_left = max(0, cooling_left)
	processing_objects |= src
	update_icon()

/// Returns the seconds a spent element must cool in a pool.
/obj/item/reactor_fuel_element/proc/initial_cooling()
	return 3600

/// Burns seconds of full-power running from the element.
/obj/item/reactor_fuel_element/proc/burn(seconds)
	if (fuel_left <= 0)
		return
	fuel_left = max(0, fuel_left - seconds)
	if (fuel_left <= 0)
		cooling_left = initial_cooling()
		update_icon()

/// Returns the running time left as text, in the largest whole unit.
/obj/item/reactor_fuel_element/proc/life_text()
	var/hours = fuel_left / 3600
	if (hours >= 48)
		return "about [round(hours / 24)] days"
	if (hours >= 1)
		return "about [round(hours)] hours"
	return "about [round(fuel_left / 60)] minutes"

/// Returns the mSv a second it gives off to people near it, before shielding.
/obj/item/reactor_fuel_element/proc/dose()
	if (fuel_left >= life)
		return FRESH_FUEL_DOSE
	return cooling_left > 0 ? SPENT_HOT_DOSE : SPENT_COOLED_DOSE

/obj/item/reactor_fuel_element/process()
	if (!loc || world.time < last_emit + FUEL_EMIT_INTERVAL)
		return
	last_emit = world.time
	if (fuel_left > 0 && fuel_left < life && istype(loc, /obj/structure/reactor_core))
		return // the core's own shield
	var/severity = dose()
	if (severity <= 0 || radiation_shielded(src))
		return
	radiation_pulse(get_turf(src), 3, severity, 1, FALSE, TRUE)

/obj/item/reactor_fuel_element/update_icon()
	icon_state = fuel_left > 0 ? base_state : "[base_state]_spent"

/obj/item/reactor_fuel_element/examine(mob/user, distance)
	..(user, distance)
	if (fuel_left <= 0)
		to_chat(user, cooling_left > 0 ? SPAN_DANGER("It is spent and still hot. Keep it under water in a spent fuel pool for another [round(cooling_left / 60)] minutes.") : SPAN_WARNING("It is spent and has cooled. Store it in a lead safe or dry cask."))
	else
		to_chat(user, SPAN_NOTICE("It has [life_text()] of full-power running left."))

/obj/item/reactor_fuel_element/natural_slug
	name = "natural uranium slug"
	desc = "A slug of natural uranium metal in an aluminium can, for a graphite pile."
	icon_state = "fuel_slug"
	base_state = "fuel_slug"
	life = 1209600 // two weeks of full power for a full pile load
	fuel_left = 1209600

//////////////////////////////////////////////////////////////////////////////
// Yellowcake

/obj/item/stack/yellowcake
	name = "yellowcake"
	desc = "Uranium oxide concentrate milled out of uranium ore: a coarse yellow powder, faintly radioactive."
	singular_name = "bag of yellowcake"
	icon = 'icons/obj/reactors.dmi'
	icon_state = "yellowcake"
	amount = 1
	max_amount = 20
	w_class = ITEM_SIZE_SMALL
	flammable = FALSE

//////////////////////////////////////////////////////////////////////////////
// Uranium mill

/obj/structure/uranium_mill
	name = "uranium mill"
	desc = "Crushers, leach tanks and a drying kiln. Feed it uranium ore and it gives one bag of yellowcake for every five ore. It needs grid power."
	icon = 'icons/obj/reactors.dmi'
	icon_state = "uranium_mill"
	anchored = TRUE
	density = TRUE
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	powerneeded = 10
	var/ore = 0
	var/tmp/milling = FALSE

/obj/structure/uranium_mill/persistence_runtime_var(key)
	return key == "milling" || key == "powered" || ..()

/obj/structure/uranium_mill/examine(mob/user, distance)
	..(user, distance)
	to_chat(user, SPAN_NOTICE("It holds [ore] uranium ore; [MILL_ORE_PER_CAKE] make a bag of yellowcake."))

/obj/structure/uranium_mill/attackby(obj/item/W, mob/user)
	if (is_tool(W, TOOL_WRENCH))
		timed_toggle_anchor(user)
		return
	if (istype(W, /obj/item/stack/cable_coil))
		connect_cable(user, W)
		return
	if (!istype(W, /obj/item/stack/ore/uranium))
		return ..()
	var/obj/item/stack/ore/uranium/U = W
	if (milling)
		return
	if (!anchored || !draw_cable_power())
		to_chat(user, SPAN_WARNING("\The [src] needs to be fastened down and powered."))
		return
	// Ore left from an interrupted run is milled first, without taking more.
	if (ore < MILL_ORE_PER_CAKE)
		var/take = min(U.amount, MILL_ORE_PER_CAKE - ore)
		if (take <= 0 || !U.use(take))
			return
		ore += take
		if (ore < MILL_ORE_PER_CAKE)
			to_chat(user, SPAN_NOTICE("You feed [take] ore into \the [src]. It needs [MILL_ORE_PER_CAKE - ore] more for a bag."))
			return
	milling = TRUE
	visible_message(SPAN_NOTICE("\The [src] grinds and hisses as it works the ore."))
	if (do_after(user, 100, src) && anchored && draw_cable_power() && ore >= MILL_ORE_PER_CAKE)
		ore -= MILL_ORE_PER_CAKE
		new /obj/item/stack/yellowcake(get_turf(src))
		to_chat(user, SPAN_NOTICE("A bag of yellowcake drops out of \the [src]."))
	milling = FALSE

//////////////////////////////////////////////////////////////////////////////
// Fuel fabrication

/obj/structure/fuel_fabrication_bench
	name = "fuel fabrication bench"
	desc = "A glovebox, a small press and a canning jig. Press yellowcake into natural uranium fuel and seal it in its can: a slug for a graphite pile, a finned element for a gas-cooled reactor, or a bundle for a heavy water reactor. Its salt pots take FLiBe and thorium fluoride poured from a beaker, to can molten-salt reactor fuel."
	icon = 'icons/obj/reactors.dmi'
	icon_state = "fuel_bench"
	anchored = TRUE
	density = TRUE
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	var/cake = 0
	var/enriched = 0 // measures of enriched uranium oxide
	// Units of fluoride salt poured into the salt pots, for molten-salt fuel (reactor_salts.dm).
	var/list/salts = null
	var/product = /obj/item/reactor_fuel_element/natural_slug
	var/tmp/working = FALSE

/obj/structure/fuel_fabrication_bench/persistence_runtime_var(key)
	return key == "working" || ..()

/// Returns what the bench makes: fuel path -> list(measures of feed, sheets it cans in, sheet text, label, TRUE when the feed is enriched uranium rather than yellowcake,
/// salt id = units from the salt pots, or null).
/obj/structure/fuel_fabrication_bench/proc/products()
	return list(
		/obj/item/reactor_fuel_element/natural_slug = list(FAB_CAKE_PER_SLUG, list(/obj/item/stack/material/aluminium, /obj/item/stack/material/steel), "aluminium or steel", "natural uranium slug"),
		/obj/item/reactor_fuel_element/magnox = list(3, list(/obj/item/stack/material/aluminium), "aluminium", "magnox fuel element"),
		/obj/item/reactor_fuel_element/candu = list(4, list(/obj/item/stack/material/steel), "steel", "heavy water reactor fuel bundle"),
		/obj/item/reactor_fuel_element/light_water = list(3, list(/obj/item/stack/material/steel), "steel", "light water reactor fuel assembly", TRUE),
		/obj/item/reactor_fuel_element/research = list(1, list(/obj/item/stack/material/steel), "steel", "research reactor fuel element", TRUE),
		/obj/item/reactor_fuel_element/sealed_core = list(8, list(/obj/item/stack/material/steel), "steel", "sealed reactor core", TRUE),
		/obj/item/reactor_fuel_element/fuel_salt = list(FAB_ENRICHED_PER_FUEL_SALT, list(/obj/item/stack/material/steel), "steel", "fuel salt canister", TRUE, list("flibe" = FAB_SALT_PER_CANISTER)),
		/obj/item/thorium_salt = list(0, list(/obj/item/stack/material/steel), "steel", "thorium salt canister", FALSE, list("flibe" = FAB_SALT_PER_CANISTER, "thorium_fluoride" = FAB_SALT_PER_CANISTER)))

/// Returns the salt units the current product takes: id = units, or null.
/obj/structure/fuel_fabrication_bench/proc/salts_needed()
	var/list/entry = products()[product]
	return (entry && entry.len >= 6) ? entry[6] : null

/// Returns what salt the current product still lacks, in words, or null when the pots hold enough.
/obj/structure/fuel_fabrication_bench/proc/salts_missing()
	var/list/need = salts_needed()
	if (!need)
		return null
	var/list/short = list()
	for (var/id in need)
		var/held = salts ? (salts[id] || 0) : 0
		if (held < need[id])
			short += "[need[id] - held] more units of [fab_salt_name(id)]"
	return short.len ? english_list(short) : null

/// Returns the name of salt id as the bench reads it.
/proc/fab_salt_name(id)
	switch (id)
		if ("flibe")
			return "FLiBe salt"
		if ("thorium_fluoride")
			return "thorium fluoride"
	return id

/// Returns TRUE when the current product is made from enriched uranium.
/obj/structure/fuel_fabrication_bench/proc/uses_enriched()
	var/list/entry = products()[product]
	return entry && entry.len >= 5 && entry[5]

/// Returns the feed the bench holds for the current product.
/obj/structure/fuel_fabrication_bench/proc/feed_held()
	return uses_enriched() ? enriched : cake

/// Sets what the bench makes. Returns TRUE when it can make it.
/obj/structure/fuel_fabrication_bench/proc/set_product(path)
	var/list/all = products()
	if (!(path in all))
		return FALSE
	product = path
	return TRUE

/// Returns the measures of feed the current product takes.
/obj/structure/fuel_fabrication_bench/proc/cake_needed()
	var/list/entry = products()[product]
	return entry ? entry[1] : FAB_CAKE_PER_SLUG

/obj/structure/fuel_fabrication_bench/examine(mob/user, distance)
	..(user, distance)
	var/list/entry = products()[product]
	if (!entry)
		return
	to_chat(user, SPAN_NOTICE("It holds [cake] bag\s of yellowcake and [enriched] measure\s of enriched uranium."))
	if (salts && salts.len)
		var/list/held = list()
		for (var/id in salts)
			held += "[salts[id]] units of [fab_salt_name(id)]"
		to_chat(user, SPAN_NOTICE("Its salt pots hold [english_list(held)]."))
	var/list/parts = list()
	if (entry[1])
		parts += "[entry[1]] [uses_enriched() ? "measures of enriched uranium" : "bags of yellowcake"]"
	var/list/need = salts_needed()
	for (var/id in need)
		parts += "[need[id]] units of [fab_salt_name(id)]"
	parts += "a sheet of [entry[3]] for its can"
	to_chat(user, SPAN_NOTICE("It is set to make a [entry[4]]: [english_list(parts)]."))

/obj/structure/fuel_fabrication_bench/verb/choose_fuel()
	set name = "Choose Fuel"
	set category = null
	set src in oview(1)
	var/mob/living/L = usr
	if (!istype(L) || L.incapacitated())
		return
	var/list/all = products()
	var/list/names = list()
	for (var/path in all)
		names[all[path][4]] = path
	var/choice = player_input(L, "Which fuel should the bench make?", "Fuel fabrication", null, "anything", names, TRUE)
	if (!choice || L.incapacitated() || !within_reach(L, src))
		return
	var/node_id = get_recipe_node_req("[names[choice]]")
	if (node_id && ishuman(L) && !crafting_node_allowed_or_warn(L, node_id))
		return
	set_product(names[choice])
	to_chat(L, SPAN_NOTICE("You set up the jigs for a [choice]."))

/// Pours the FLiBe and thorium fluoride in container W into the salt pots. Returns the units poured.
/obj/structure/fuel_fabrication_bench/proc/pour_salts(obj/item/W, mob/user)
	var/poured = 0
	for (var/id in list("flibe", "thorium_fluoride"))
		var/held = salts ? (salts[id] || 0) : 0
		var/take = min(W.reagents.get_reagent_amount(id), FAB_SALT_POT - held)
		if (take <= 0)
			continue
		W.reagents.remove_reagent(id, take)
		LAZYINITLIST(salts)
		salts[id] = held + take
		poured += take
		if (user)
			to_chat(user, SPAN_NOTICE("You pour [round(take, 0.1)] units of [fab_salt_name(id)] into the salt pot."))
	return poured

/// Uses up the feed and salt for made and leaves it on the bench's tile. Returns the new item.
/obj/structure/fuel_fabrication_bench/proc/press(made)
	var/need = cake_needed()
	if (uses_enriched())
		enriched -= need
	else
		cake -= need
	var/list/salt_need = salts_needed()
	for (var/id in salt_need)
		salts[id] -= salt_need[id]
	return new made(get_turf(src))

/obj/structure/fuel_fabrication_bench/attackby(obj/item/W, mob/user)
	if (is_tool(W, TOOL_WRENCH))
		timed_toggle_anchor(user)
		return
	if (istype(W, /obj/item/stack/yellowcake))
		var/obj/item/stack/yellowcake/Y = W
		var/take = min(Y.amount, 12 - cake)
		if (take <= 0 || !Y.use(take))
			to_chat(user, SPAN_WARNING("\The [src] holds no more yellowcake."))
			return
		cake += take
		to_chat(user, SPAN_NOTICE("You load [take] bag\s of yellowcake into the glovebox."))
		return
	if (istype(W, /obj/item/stack/enriched_uranium))
		var/obj/item/stack/enriched_uranium/E = W
		var/take = min(E.amount, 12 - enriched)
		if (take <= 0 || !E.use(take))
			to_chat(user, SPAN_WARNING("\The [src] holds no more enriched uranium."))
			return
		enriched += take
		to_chat(user, SPAN_NOTICE("You load [take] measure\s of enriched uranium into the glovebox."))
		return
	if (istype(W, /obj/item/weapon/reagent_containers/glass) && W.reagents)
		if (!pour_salts(W, user))
			return ..()
		return
	if (istype(W, /obj/item/stack/material))
		var/list/entry = products()[product]
		var/fits = FALSE
		for (var/sheet in entry[2])
			if (istype(W, sheet))
				fits = TRUE
		if (!fits)
			if (istype(W, /obj/item/stack/material/steel) || istype(W, /obj/item/stack/material/aluminium))
				to_chat(user, SPAN_WARNING("A [entry[4]] is canned in [entry[3]]."))
				return
			return ..()
		var/obj/item/stack/material/M = W
		if (working)
			return
		var/need = entry[1]
		var/rich = uses_enriched()
		if (feed_held() < need)
			to_chat(user, SPAN_WARNING("Load [need] [rich ? "measures of enriched uranium" : "bags of yellowcake"] first."))
			return
		var/short = salts_missing()
		if (short)
			to_chat(user, SPAN_WARNING("Pour in [short] first."))
			return
		working = TRUE
		var/made = product
		if (do_after(user, 80, src) && product == made && feed_held() >= need && !salts_missing() && M.use(1))
			press(made)
			to_chat(user, SPAN_NOTICE("You press and can a [entry[4]]."))
		working = FALSE
		return
	return ..()

//////////////////////////////////////////////////////////////////////////////
// Spent fuel pool

/obj/structure/spent_fuel_pool
	name = "spent fuel pool"
	desc = "A deep, lined pit of water with racks at the bottom. Spent fuel set in it cools safely; the water stops its radiation. Leave it until it has cooled, then move it to a lead safe or dry cask. A pile beside it pushes its spent slugs straight in."
	icon = 'icons/obj/reactors.dmi'
	icon_state = "fuel_pool"
	anchored = TRUE
	density = FALSE
	flammable = FALSE
	not_movable = TRUE
	not_disassemblable = FALSE
	layer = 2.1
	var/tmp/last_cool = 0

/obj/structure/spent_fuel_pool/New()
	..()
	last_cool = world.time
	processing_objects |= src

/obj/structure/spent_fuel_pool/Destroy()
	processing_objects -= src
	for (var/obj/item/reactor_fuel_element/F in contents)
		F.forceMove(get_turf(src))
	return ..()

/obj/structure/spent_fuel_pool/persistence_runtime_var(key)
	return key == "last_cool" || ..()

/obj/structure/spent_fuel_pool/after_load()
	. = ..()
	last_cool = world.time
	processing_objects |= src
	update_icon()

/obj/structure/spent_fuel_pool/process()
	var/seconds = min(10, (world.time - last_cool) / 10)
	last_cool = world.time
	for (var/obj/item/reactor_fuel_element/F in contents)
		if (F.cooling_left > 0)
			F.cooling_left = max(0, F.cooling_left - seconds)

/// Racks element F in the pool. Returns TRUE when it went in.
/obj/structure/spent_fuel_pool/proc/take_element(obj/item/reactor_fuel_element/F)
	var/count = 0
	for (var/obj/item/reactor_fuel_element/O in contents)
		count++
	if (count >= POOL_SLOTS)
		return FALSE
	F.forceMove(src)
	update_icon()
	return TRUE

/obj/structure/spent_fuel_pool/update_icon()
	var/full = FALSE
	for (var/obj/item/reactor_fuel_element/O in contents)
		full = TRUE
		break
	icon_state = full ? "fuel_pool_full" : "fuel_pool"

/obj/structure/spent_fuel_pool/examine(mob/user, distance)
	..(user, distance)
	var/hot = 0
	var/cool = 0
	for (var/obj/item/reactor_fuel_element/F in contents)
		if (F.cooling_left > 0)
			hot++
		else
			cool++
	to_chat(user, SPAN_NOTICE("Its racks hold [hot] cooling and [cool] cooled element\s, of [POOL_SLOTS]. Use it with an empty hand to lift out a cooled one."))

/obj/structure/spent_fuel_pool/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/reactor_fuel_element))
		if (!user.unEquip(W, FALSE, src))
			return
		if (!take_element(W))
			W.forceMove(get_turf(src))
			to_chat(user, SPAN_WARNING("The racks are full."))
			return
		to_chat(user, SPAN_NOTICE("You lower \the [W] into the pool."))
		return
	return ..()

/obj/structure/spent_fuel_pool/attack_hand(mob/user)
	for (var/obj/item/reactor_fuel_element/F in contents)
		if (F.cooling_left <= 0)
			F.forceMove(get_turf(src))
			user.put_in_hands(F)
			update_icon()
			to_chat(user, SPAN_NOTICE("You lift a cooled [F.name] out of the pool."))
			return
	to_chat(user, SPAN_WARNING("Nothing in the pool has cooled enough to lift out."))

//////////////////////////////////////////////////////////////////////////////
// Dry cask

/obj/structure/closet/crate/lead/dry_cask
	name = "dry cask"
	desc = "A thick concrete cask with a steel liner, for storing cooled spent fuel and radioactive waste for good."
	icon = 'icons/obj/reactors.dmi'
	icon_state = "dry_cask"
	icon_opened = "dry_cask_open"
	icon_closed = "dry_cask"

//////////////////////////////////////////////////////////////////////////////
// Contamination

/obj/structure/radioactive_debris
	name = "radioactive debris"
	desc = "Scorched rubble from a ruined reactor core. It is dangerously radioactive. Shovel it up and seal it in a lead safe or dry cask."
	icon = 'icons/obj/reactors.dmi'
	icon_state = "debris"
	anchored = TRUE
	density = FALSE
	flammable = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	layer = 2.2
	var/tmp/last_emit = 0

/obj/structure/radioactive_debris/New()
	..()
	processing_objects |= src

/obj/structure/radioactive_debris/Destroy()
	processing_objects -= src
	return ..()

/obj/structure/radioactive_debris/persistence_runtime_var(key)
	return key == "last_emit" || ..()

/obj/structure/radioactive_debris/after_load()
	. = ..()
	processing_objects |= src

/obj/structure/radioactive_debris/process()
	if (!isturf(loc) || world.time < last_emit + FUEL_EMIT_INTERVAL)
		return
	last_emit = world.time
	radiation_pulse(get_turf(src), 3, DEBRIS_DOSE, 1, FALSE, TRUE)

/obj/structure/radioactive_debris/attackby(obj/item/W, mob/user)
	if (is_tool(W, TOOL_SHOVEL))
		if (!do_after(user, 50, src))
			return
		new /obj/item/radioactive_waste(get_turf(src))
		user.visible_message(SPAN_WARNING("[user] shovels up \the [src]."), SPAN_NOTICE("You shovel up \the [src]. Seal it away quickly."))
		qdel(src)
		return
	return ..()

/obj/item/radioactive_waste
	name = "radioactive waste"
	desc = "A heap of hot rubble shovelled into a sack. Seal it in a lead safe or dry cask; out in the open it irradiates everyone near it."
	icon = 'icons/obj/reactors.dmi'
	icon_state = "waste"
	w_class = ITEM_SIZE_NORMAL
	flammable = FALSE
	var/tmp/last_emit = 0

/obj/item/radioactive_waste/New()
	..()
	processing_objects |= src

/obj/item/radioactive_waste/Destroy()
	processing_objects -= src
	return ..()

/obj/item/radioactive_waste/persistence_runtime_var(key)
	return key == "last_emit" || ..()

/obj/item/radioactive_waste/after_load()
	. = ..()
	processing_objects |= src

/obj/item/radioactive_waste/process()
	if (!loc || world.time < last_emit + FUEL_EMIT_INTERVAL || radiation_shielded(src))
		return
	last_emit = world.time
	radiation_pulse(get_turf(src), 3, DEBRIS_DOSE, 1, FALSE, TRUE)

#undef FUEL_EMIT_INTERVAL
#undef SPENT_HOT_DOSE
#undef SPENT_COOLED_DOSE
#undef FRESH_FUEL_DOSE
#undef DEBRIS_DOSE
#undef MILL_ORE_PER_CAKE
#undef FAB_CAKE_PER_SLUG
#undef FAB_ENRICHED_PER_FUEL_SALT
#undef FAB_SALT_PER_CANISTER
#undef FAB_SALT_POT
#undef POOL_SLOTS
