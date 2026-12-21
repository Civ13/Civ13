// ============================================================
// Feedstock ores and the air separation plant (docs/chemical-feedstocks.md)
// ------------------------------------------------------------
// The last elements the chemistry recipes need, from rock and air:
// - borax (boron), rutile (titanium), wolframite (tungsten), spodumene
//   (lithium), fluorite (fluorine), monazite (thorium) and beryl
//   (beryllium) turn up in mined rock from their eras;
//   an empty extraction kit purifies one lump into 5 units of the element
//   once the character knows the research that isolated it;
// - a powered air separation plant (Electricity) liquefies and distils air
//   into nitrogen and oxygen.
// Nothing here is sold to anyone. These are simplified game conversions.
// ============================================================

// ---- Ores ----

/obj/item/stack/ore/feedstock
	name = "feedstock ore"
	icon = 'icons/obj/chemical_ores.dmi'
	singular_name = "lump"
	flammable = FALSE
	// The element an extraction kit purifies from one lump, and the research
	// a character needs to do it.
	var/element = null
	var/element_node = null
	// Percent per mined wall, the era it first turns up and the amount found.
	var/mine_chance = 0
	var/mine_age = 0
	var/mine_min = 4
	var/mine_max = 8
	var/find_colour = "#ffffff"

/obj/item/stack/ore/feedstock/attackby(obj/item/W, mob/living/human/H)
	if (!istype(W, /obj/item/weapon/reagent_containers/glass/extraction_kit) || !istype(H) || !element)
		return ..()
	var/obj/item/weapon/reagent_containers/glass/extraction_kit/ET = W
	if (ET.reagents.total_volume > 0)
		to_chat(H, SPAN_NOTICE("Empty \the [ET] first."))
		return TRUE
	if (element_node && !crafting_node_allowed_or_warn(H, element_node))
		return TRUE
	visible_message(SPAN_NOTICE("[H] starts to purify \the [src] with \the [ET]..."), SPAN_NOTICE("You start to purify \the [src] with \the [ET]."))
	playsound(src, 'sound/effects/pickaxe.ogg', 100, 1)
	if (kit_wait(H, 110 / H.getStatCoeff("dexterity")))
		// One lump per use: the kit holds 5 units, so the rest of the stack stays.
		if (ET.reagents.total_volume <= 0 && !QDELETED(src) && use(1))
			ET.reagents.add_reagent(element, 5)
			ET.update_icon()
			if (!QDELETED(src))
				update_icon()
	return TRUE

/obj/item/stack/ore/feedstock/borax
	name = "borax"
	desc = "Chalky white borate crystals from dried lake beds. Purified, it gives boron."
	icon_state = "ore_borax"
	element = "boron"
	element_node = "galvanic_cells"
	mine_chance = 2
	mine_age = 2
	find_colour = "#e6e2d6"

/obj/item/stack/ore/feedstock/rutile
	name = "rutile"
	desc = "Reddish-black needles of titanium oxide. Purified, it gives titanium."
	icon_state = "ore_rutile"
	element = "titanium"
	element_node = "alloys"
	mine_chance = 2
	mine_age = 5
	find_colour = "#8a3b22"

/obj/item/stack/ore/feedstock/wolframite
	name = "wolframite"
	desc = "Heavy brown-black crystals of tungsten ore. Purified, it gives tungsten."
	icon_state = "ore_wolframite"
	element = "tungsten"
	element_node = "steelmaking"
	mine_chance = 1.5
	mine_age = 4
	find_colour = "#4a3f36"

/obj/item/stack/ore/feedstock/spodumene
	name = "spodumene"
	desc = "Long, glassy lilac crystals of lithium ore. Purified, it gives lithium."
	icon_state = "ore_spodumene"
	element = "lithium"
	element_node = "galvanic_cells"
	mine_chance = 1.5
	mine_age = 4
	find_colour = "#c7b3cf"

/obj/item/stack/ore/feedstock/fluorite
	name = "fluorite"
	desc = "Purple and green cubic crystals of fluorspar. Purified, it gives fluorine."
	icon_state = "ore_fluorite"
	element = "fluorine"
	element_node = "electricity"
	mine_chance = 2
	mine_age = 1
	find_colour = "#8d5bb8"

// Thorium and beryllium for molten-salt reactor salt (reactor_salts.dm).
/obj/item/stack/ore/feedstock/monazite
	name = "monazite sand"
	desc = "Heavy reddish-brown grains of a phosphate mineral, panned from old beach sands. Purified, it gives thorium."
	icon_state = "ore_monazite"
	element = "thorium"
	element_node = "nuclear_power"
	mine_chance = 1
	mine_age = 5
	find_colour = "#b0643a"

/obj/item/stack/ore/feedstock/beryl
	name = "beryl"
	desc = "Pale green-blue six-sided crystals. Purified, it gives beryllium."
	icon_state = "ore_beryl"
	element = "beryllium"
	element_node = "alloys"
	mine_chance = 1
	mine_age = 5
	find_colour = "#7fc8b8"

/// Returns the list of feedstock ore types.
/proc/feedstock_ore_types()
	return list(/obj/item/stack/ore/feedstock/borax, /obj/item/stack/ore/feedstock/rutile, /obj/item/stack/ore/feedstock/wolframite, /obj/item/stack/ore/feedstock/spodumene, /obj/item/stack/ore/feedstock/fluorite, /obj/item/stack/ore/feedstock/monazite, /obj/item/stack/ore/feedstock/beryl)

// Feedstock ores found in one mined wall, independent of the other ore rolls
// (floor_attackby.dm). TRUE when any were found.
/// Gives H a chance of feedstock ores when mining this turf, adding to rubble. Returns TRUE if any were found.
/turf/proc/mining_feedstock_ores(mob/living/human/H, list/rubble = null)
	. = FALSE
	if (!map)
		return
	var/doubled = istype(get_area(src), /area/caribbean/void/caves/special)
	for (var/path in feedstock_ore_types())
		var/obj/item/stack/ore/feedstock/O = path
		var/resource = initial(O.element)
		if (map.ordinal_age < initial(O.mine_age) || !prob(initial(O.mine_chance) * continent_ore_factor(resource, src)))
			continue
		var/amount = rand(initial(O.mine_min), initial(O.mine_max)) * (doubled ? 2 : 1)
		quarry_drop_ore(path, amount, rubble)
		if (H)
			to_chat(H, SPAN_GREEN_BOLD("You found some <font color=[initial(O.find_colour)]><b>[initial(O.name)]</b></font>!"))
		. = TRUE

// ---- Drawing liquids from a gas works ----

// Draws one of ids from W's store into an open glass container, asking which
// when there are several. TRUE when the container was handled.
/// Has user fill container G from gas works W. Returns FALSE when it cannot.
/proc/gas_works_draw(obj/structure/gas_works/W, obj/item/weapon/reagent_containers/glass/G, mob/user, list/ids)
	if (!istype(W) || !istype(G) || !G.is_open_container() || !G.reagents)
		return FALSE
	var/list/choices = list()
	for (var/id in ids)
		if (W.reagents.get_reagent_amount(id) >= 1)
			choices[capitalize(gas_name(id))] = id
	if (!choices.len)
		to_chat(user, SPAN_WARNING("\The [W] has nothing to draw yet."))
		return TRUE
	var/id = choices[choices[1]]
	if (choices.len > 1)
		var/pick = WWinput(user, "Draw which?", W.name, choices[1], choices)
		id = choices[pick]
		if (!id || !within_reach(user, W) || G.loc != user)
			return TRUE
	var/moved = W.reagents.trans_id_to(G, id, min(G.amount_per_transfer_from_this, G.reagents.get_free_space()))
	if (moved <= 0)
		to_chat(user, SPAN_WARNING("\The [G] is full."))
		return TRUE
	to_chat(user, SPAN_NOTICE("You draw [round(moved, 0.1)] units of [gas_name(id)] into \the [G]."))
	return TRUE

// ---- Air separation plant ----

// Compressed, cooled air is liquefied and distilled: about three parts
// nitrogen to one of oxygen. Fill a gasbag with the oxygen, draw the liquid
// nitrogen into a glass container, or pipe either away.
/obj/structure/gas_works/air_separation
	name = "air separation plant"
	desc = "An insulated cold box with a compressor at its foot. Cabled to power, it liquefies air and distils it into nitrogen and oxygen. Fill a gasbag with the oxygen, draw the nitrogen into a glass container, or pipe them away."
	icon = 'icons/obj/air_separation.dmi'
	base_state = "air_separation_plant"
	icon_state = "air_separation_plant"
	powerneeded = 10

/obj/structure/gas_works/air_separation/work()
	if (reagents.get_free_space() < 4 || !powered_now())
		return FALSE
	make("nitrogen", 3)
	make("oxygen", 1)
	return TRUE

/obj/structure/gas_works/air_separation/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/weapon/reagent_containers/glass) && gas_works_draw(src, W, user, list("nitrogen")))
		return TRUE
	return ..()

/obj/structure/gas_works/air_separation/examine(mob/user, distance)
	..(user, distance)
	to_chat(user, SPAN_NOTICE("It holds [round(reagents.get_reagent_amount("nitrogen"))] units of nitrogen."))

/obj/structure/gas_works/air_separation/fluid_supplies(id)
	return (id in stored_gases) || id == "nitrogen"
