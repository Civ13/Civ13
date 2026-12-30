// Medicine, food, drink, grenades and dog tags that a raider can carry home.
// Exact item types only: a subtype that is not listed cannot be saved.

#define EXTRACTION_CARRY_CHEMICALS 12
#define EXTRACTION_CARRY_FLAVOURS 16

/// Returns the cached table of consumable item types and how each one is saved.
/proc/extraction_consumables()
	var/static/list/consumables = extraction_consumables_table()
	return consumables

/// Builds the table of consumable item types and how each one is saved.
/proc/extraction_consumables_table()
	. = list()
	for (var/path in list(
		/obj/item/stack/medical/bruise_pack/bint,
		/obj/item/stack/medical/bruise_pack/bint/small,
		/obj/item/stack/medical/bruise_pack/gauze,
		/obj/item/stack/medical/advanced/bruise_pack,
		/obj/item/stack/medical/advanced/ointment,
		/obj/item/stack/medical/advanced/sulfa,
		/obj/item/stack/medical/advanced/sulfa/small,
		/obj/item/stack/medical/splint,
		/obj/item/stack/medical/splint/small))
		.[path] = EXTRACTION_CARRY_STACK
	for (var/path in list(
		/obj/item/weapon/reagent_containers/pill/paracetamol,
		/obj/item/weapon/reagent_containers/pill/aspirin,
		/obj/item/weapon/reagent_containers/pill/sal_acid,
		/obj/item/weapon/reagent_containers/pill/diclofenac,
		/obj/item/weapon/reagent_containers/pill/procrit,
		/obj/item/weapon/reagent_containers/pill/tramadol,
		/obj/item/weapon/reagent_containers/pill/adrenaline,
		/obj/item/weapon/reagent_containers/pill/potassium_iodide,
		/obj/item/weapon/reagent_containers/pill/antitox,
		/obj/item/weapon/reagent_containers/pill/antimalaria,
		/obj/item/weapon/reagent_containers/pill/penicillin,
		/obj/item/weapon/reagent_containers/pill/citalopram,
		/obj/item/weapon/reagent_containers/pill/pervitin,
		/obj/item/weapon/reagent_containers/syringe,
		/obj/item/weapon/reagent_containers/syringe/morphine,
		/obj/item/weapon/reagent_containers/syringe/adrenaline,
		/obj/item/weapon/reagent_containers/syringe/penicillin,
		/obj/item/weapon/reagent_containers/syringe/sulfanomides,
		/obj/item/weapon/reagent_containers/syringe/salbutamol,
		/obj/item/weapon/reagent_containers/syringe/combat,
		/obj/item/weapon/reagent_containers/syringe/thc,
		/obj/item/weapon/reagent_containers/syringe/autoinjector,
		/obj/item/weapon/reagent_containers/syringe/autoinjector/morphine,
		/obj/item/weapon/reagent_containers/syringe/autoinjector/adrenaline,
		/obj/item/weapon/reagent_containers/syringe/autoinjector/clotting,
		/obj/item/weapon/reagent_containers/syringe/autoinjector/propital,
		/obj/item/weapon/reagent_containers/syringe/autoinjector/sj6,
		/obj/item/weapon/reagent_containers/syringe/autoinjector/zagustin,
		/obj/item/weapon/reagent_containers/syringe/autoinjector/mule,
		/obj/item/weapon/reagent_containers/syringe/autoinjector/etg_change,
		/obj/item/weapon/reagent_containers/food/drinks/can/monster,
		/obj/item/weapon/reagent_containers/food/drinks/can/lite,
		/obj/item/weapon/reagent_containers/food/drinks/can/water,
		/obj/item/weapon/reagent_containers/food/drinks/can/cola,
		/obj/item/weapon/reagent_containers/food/drinks/can/tonic,
		/obj/item/weapon/reagent_containers/food/drinks/can/ice_tea,
		/obj/item/weapon/reagent_containers/food/drinks/can/lemonade,
		/obj/item/weapon/reagent_containers/food/drinks/bottle/plastic,
		/obj/item/weapon/reagent_containers/food/drinks/bottle/plastic/water,
		/obj/item/weapon/reagent_containers/food/drinks/bottle/plastic/large,
		/obj/item/weapon/reagent_containers/food/drinks/bottle/plastic/large/water,
		/obj/item/weapon/reagent_containers/food/snacks/MRE/generic/german,
		/obj/item/weapon/reagent_containers/food/snacks/MRE/generic/british,
		/obj/item/weapon/reagent_containers/food/snacks/MRE/generic/french,
		/obj/item/weapon/reagent_containers/food/snacks/MRE/generic/italian,
		/obj/item/weapon/reagent_containers/food/snacks/MRE/generic/american,
		/obj/item/weapon/reagent_containers/food/snacks/MRE/generic/russian,
		/obj/item/weapon/reagent_containers/food/snacks/MRE/generic/russian/modern,
		/obj/item/weapon/reagent_containers/food/snacks/MRE/generic/idf,
		/obj/item/weapon/reagent_containers/food/snacks/rice,
		/obj/item/weapon/reagent_containers/food/snacks/boiledrice,
		/obj/item/weapon/reagent_containers/food/snacks/driedmeat,
		/obj/item/weapon/reagent_containers/food/snacks/pemmican))
		.[path] = EXTRACTION_CARRY_REAGENTS
	for (var/path in list(
		/obj/item/weapon/grenade/modern/f1,
		/obj/item/weapon/grenade/modern/impact/rgo,
		/obj/item/weapon/grenade/coldwar/m26,
		/obj/item/weapon/grenade/coldwar/m67,
		/obj/item/weapon/grenade/coldwar/rgd5,
		/obj/item/weapon/grenade/flashbang/m84,
		/obj/item/weapon/grenade/smokebomb/m18smoke,
		/obj/item/weapon/grenade/smokebomb/rdg2))
		.[path] = EXTRACTION_CARRY_GRENADE
	for (var/path in list(
		/obj/item/flashlight,
		/obj/item/weapon/dogtag,
		/obj/item/weapon/generic_MRE_trash,
		/obj/item/weapon/pill_pack,
		/obj/item/weapon/pill_pack/paracetamol,
		/obj/item/weapon/pill_pack/aspirin,
		/obj/item/weapon/pill_pack/sal_acid,
		/obj/item/weapon/pill_pack/diclofenac,
		/obj/item/weapon/pill_pack/procrit,
		/obj/item/weapon/pill_pack/tramadol,
		/obj/item/weapon/pill_pack/adrenaline,
		/obj/item/weapon/pill_pack/potassium_iodide,
		/obj/item/weapon/pill_pack/antitox,
		/obj/item/weapon/pill_pack/antimalaria,
		/obj/item/weapon/pill_pack/pervitin))
		.[path] = EXTRACTION_CARRY_PLAIN

/// Returns the extra variable names saved for a consumable of this path.
/proc/extraction_consumable_fields(path)
	if (path == /obj/item/weapon/dogtag) return list("tag_name", "tag_faction")
	if (path == /obj/item/flashlight) return list("fuel")
	if (ispath(path, /obj/item/weapon/reagent_containers/syringe)) return list("mode", "used")
	if (ispath(path, /obj/item/weapon/reagent_containers/food/snacks)) return list("bitecount", "bitesize", "biteamount")
	return list()

/// Returns why item I cannot be saved in its present state, or null when it can.
/proc/extraction_consumable_refusal(obj/item/I)
	if (extraction_consumables()[I.type] != EXTRACTION_CARRY_GRENADE) return null
	var/obj/item/weapon/grenade/G = I
	return G.active ? "[G.name] is live" : null

/// Returns the flavours of a food chemical as pairs of name and strength.
/proc/extraction_flavours(list/data)
	. = list()
	// Some foods list a flavour without a strength, or a stray number.
	for (var/flavour in data)
		if (!istext(flavour)) continue
		. += list(list("name" = flavour, "strength" = data[flavour] || 0))

/// Returns the saved chemicals of container I, or null when one of them cannot be saved.
/proc/extraction_save_chemicals(obj/item/I)
	. = list()
	if (!I.reagents) return
	for (var/datum/reagent/R in I.reagents.reagent_list)
		var/list/chemical = list("id" = R.id, "volume" = R.volume)
		if (istype(R, /datum/reagent/nutriment))
			chemical["flavours"] = extraction_flavours(R.data)
		// A number only times messages inside a body and starts over.
		else if (!isnull(R.data) && !isnum(R.data))
			return null
		. += list(chemical)

/// Returns TRUE when saved chemicals are known, listed once each and fit in a container of this path.
/proc/extraction_chemicals_valid(path, list/chemicals)
	var/obj/item/weapon/reagent_containers/prototype = path
	if (!islist(chemicals) || chemicals.len > EXTRACTION_CARRY_CHEMICALS) return FALSE
	var/total = 0
	var/list/seen = list()
	for (var/i in 1 to chemicals.len)
		var/list/chemical = chemicals[i]
		if (!islist(chemical)) return FALSE
		var/id = chemical["id"]
		var/volume = chemical["volume"]
		if (!istext(id) || seen[id] || !chemical_reagents_list[id] || !isnum(volume) || volume <= 0) return FALSE
		seen[id] = TRUE
		total += volume
		var/list/flavours = chemical["flavours"]
		if (isnull(flavours)) continue
		if (!istype(chemical_reagents_list[id], /datum/reagent/nutriment) || !islist(flavours) || flavours.len > EXTRACTION_CARRY_FLAVOURS) return FALSE
		for (var/j in 1 to flavours.len)
			var/list/flavour = flavours[j]
			if (!islist(flavour) || !istext(flavour["name"]) || length(flavour["name"]) > 64 || !isnum(flavour["strength"])) return FALSE
	// Volumes are rounded when they are written to disk.
	return total <= initial(prototype.volume) + 0.01

/// Replaces the contents of container I with its saved chemicals.
/proc/extraction_restore_chemicals(obj/item/I, list/chemicals, open)
	I.reagents.clear_reagents()
	for (var/list/chemical in chemicals)
		var/list/flavours
		if (islist(chemical["flavours"]))
			flavours = list()
			for (var/list/flavour in chemical["flavours"]) flavours[flavour["name"]] = flavour["strength"]
		I.reagents.add_reagent(chemical["id"], chemical["volume"], flavours, TRUE)
	if (open) I.flags |= OPENCONTAINER
	else I.flags &= ~OPENCONTAINER

#undef EXTRACTION_CARRY_CHEMICALS
#undef EXTRACTION_CARRY_FLAVOURS
