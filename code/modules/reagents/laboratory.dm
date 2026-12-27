// Controlled game reactions avoid ambiguous automatic elemental mixtures.
// The reaction bench and the factory reaction vessel offer these recipes.
/// Returns the list of reaction types that need a controlled reaction site.
/proc/controlled_reaction_paths()
	return list(/datum/chemical_reaction/ethanoic_acid, /datum/chemical_reaction/calcium_carbonate, /datum/chemical_reaction/calcium_chloride, /datum/chemical_reaction/gluconic_acid, /datum/chemical_reaction/calcium_gluconate, /datum/chemical_reaction/sodium_sulfide, /datum/chemical_reaction/sodium_hydroxide, /datum/chemical_reaction/sulfurous_acid, /datum/chemical_reaction/hydrogen_sulfites, /datum/chemical_reaction/n_methylmorpholine_n_oxide, /datum/chemical_reaction/isobutylene, /datum/chemical_reaction/butylrubber, /datum/chemical_reaction/titaniumchloride, /datum/chemical_reaction/titaniumtrichloride, /datum/chemical_reaction/aluminumchloride, /datum/chemical_reaction/borontrifluoride, /datum/chemical_reaction/ethylene, /datum/chemical_reaction/propylene, /datum/chemical_reaction/polyethylene, /datum/chemical_reaction/octane, /datum/chemical_reaction/cyclopentane, /datum/chemical_reaction/toluene, /datum/chemical_reaction/butene, /datum/chemical_reaction/gasoline, /datum/chemical_reaction/hydrogen_chloride, /datum/chemical_reaction/hclacid, /datum/chemical_reaction/polypropylene, /datum/chemical_reaction/gelatin_acid, /datum/chemical_reaction/gelatin_enzyme, /datum/chemical_reaction/gelatin_fruit, /datum/chemical_reaction/gelatin_water, /datum/chemical_reaction/gelatin_ethanol, /datum/chemical_reaction/gelatin_mixed_solvent, /datum/chemical_reaction/gelatin_foam, /datum/chemical_reaction/enginefuel, /datum/chemical_reaction/rayon_fiber, /datum/chemical_reaction/lyocell_fiber, /datum/chemical_reaction/penicillin, /datum/chemical_reaction/prontosil, /datum/chemical_reaction/procaine, /datum/chemical_reaction/potassium_from_saltpeter, /datum/chemical_reaction/phosphorus_from_bone_ash, /datum/chemical_reaction/bromine_from_brine, /datum/chemical_reaction/iodine_from_brine, /datum/chemical_reaction/bordeaux_mixture, /datum/chemical_reaction/glyphosate)

var/global/list/controlled_reactions_by_id = null

// One shared reaction datum per controlled recipe id.
/// Returns the controlled reaction with the given id, building the lookup on first use.
/proc/controlled_reaction(id)
	if (!controlled_reactions_by_id)
		controlled_reactions_by_id = list()
		for (var/path in controlled_reaction_paths())
			var/datum/chemical_reaction/R = new path()
			controlled_reactions_by_id[R.id] = R
	return controlled_reactions_by_id[id]

// Whether holder sits where a controlled reaction may run: the secured beaker
// of a reaction bench, or a powered factory reaction vessel. Heat comes from
// the bench's burner or the vessel's power.
/// Returns TRUE when holder is at a valid controlled reaction site, optionally one that supplies heat.
/proc/controlled_reaction_site(datum/reagents/holder, needs_heat = FALSE)
	var/atom/A = holder ? holder.my_atom : null
	if (!A)
		return FALSE
	if (istype(A, /obj/structure/fluid_vessel))
		var/obj/structure/fluid_vessel/V = A
		return V.powered
	var/obj/structure/reaction_bench/bench = A.loc
	return istype(bench) && bench.collector == A && (!needs_heat || bench.is_heated())

/obj/structure/reaction_bench
	name = "laboratory reaction bench"
	desc = "Holds a beaker inert while you choose a game laboratory recipe. These conversions are not real synthesis instructions."
	icon = 'icons/obj/chemical.dmi'
	icon_state = "mixer0b"
	density = TRUE
	anchored = TRUE
	var/obj/item/weapon/reagent_containers/glass/collector = null // carried
	var/collector_was_inert = FALSE
	var/heated_until = 0
	var/list/reaction_paths = null

/// Installs beaker B as the bench's collector, taking it from user. Returns TRUE when installed.
/obj/structure/reaction_bench/proc/install_beaker(obj/item/weapon/reagent_containers/glass/B, mob/user)
	if(collector || !B || !B.reagents)
		return FALSE
	if(user)
		user.drop_item()
	collector = B
	heated_until = 0
	collector_was_inert = (B.flags & NOREACT) != 0
	B.flags |= NOREACT
	B.loc = src
	return TRUE

/// Removes the collector beaker from the bench, returning it to the world.
/obj/structure/reaction_bench/proc/remove_beaker()
	var/obj/item/weapon/reagent_containers/glass/B = collector
	collector = null
	heated_until = 0
	// ClearMap may retire the contents before their containing bench. Such a
	// beaker has no reagent holder and must not be moved back into the world.
	if(!B || B.gcDestroyed || B.gc_destroyed)
		return null
	if(!collector_was_inert)
		B.flags &= ~NOREACT
	B.loc = get_turf(src)
	if(B.reagents)
		B.reagents.handle_reactions()
	return B

/// Transfers amount from beaker B into the collector. Returns the amount moved.
/obj/structure/reaction_bench/proc/add_solution(obj/item/weapon/reagent_containers/glass/B, amount)
	if(!collector || collector.loc != src || !B || B == collector || !B.reagents || !isnum(amount) || amount <= 0)
		return 0
	return B.reagents.trans_to_holder(collector.reagents, amount)

/// Returns a new reaction datum with the given id, or null.
/obj/structure/reaction_bench/proc/find_reaction(id)
	for(var/path in reaction_paths)
		var/datum/chemical_reaction/R = new path()
		if(R.id == id)
			return R
	return null

// Pure check shared by the picker snapshot and the actual transaction.
// Whether a controlled reaction is allowed for the chemistry user on this map.
/// Returns TRUE when user meets the personal knowledge requirement for controlled reaction R on persistent worlds (or when no user/node check applies).
/proc/controlled_reaction_user_allowed(datum/chemical_reaction/R, mob/user)
	if (!R || !R.required_node || !persistence_era_gate_waived())
		return TRUE
	return ishuman(user) && crafting_node_allowed(user, R.required_node)

/obj/structure/reaction_bench/proc/reaction_refusal(datum/chemical_reaction/R, datum/reagents/holder, mob/user = null)
	if(!holder || !R || !R.result || !chemical_reagents_list[R.result] || !R.required_reagents.len)
		return "Product unavailable"
	if(user && !controlled_reaction_user_allowed(R, user))
		return "Requires knowledge of [R.required_node]"
	if(!holder.has_all_reagents(R.required_reagents))
		return "Missing inputs"
	if(!holder.has_all_reagents(R.catalysts))
		return "Missing catalysts"
	if(holder.has_any_reagent(R.inhibitors))
		return "Inhibitor present"
	if(!R.can_happen(holder))
		return "Check bench heat or era requirements"
	var/list/limits = list()
	var/input_per_batch = 0
	for(var/reagent_id in R.required_reagents)
		limits += holder.get_reagent_amount(reagent_id) / R.required_reagents[reagent_id]
		input_per_batch += R.required_reagents[reagent_id]
	var/limit = min(limits)
	var/progress = min(limit, R.calc_reaction_progress(holder, limit))
	if(progress <= 0)
		return "Mixture cannot react further"
	if(holder.total_volume + progress * (R.result_amount - input_per_batch) > holder.maximum_volume)
		return "Not enough room in the beaker"
	return null

/// Runs the reaction with the given id on the collector's contents. Returns TRUE when the product was made.
/obj/structure/reaction_bench/proc/synthesize(id, mob/user = null)
	if(!collector || collector.loc != src || !(collector.flags & NOREACT))
		return FALSE
	var/datum/reagents/holder = collector.reagents
	var/datum/chemical_reaction/R = find_reaction(id)
	if(reaction_refusal(R, holder, user))
		return FALSE
	return R.process(holder) > 0

/obj/structure/reaction_bench/proc/reaction_material_summary(list/reagents)
	var/list/names = list()
	for(var/id in reagents)
		var/datum/reagent/R = chemical_reagents_list[id]
		var/label = R ? R.name : id
		names += "[reagents[id]] u [label]"
	return jointext(names, ", ")

/obj/structure/reaction_bench/proc/reaction_picker_option(datum/chemical_reaction/R, datum/reagents/holder, mob/user = null)
	var/list/details = list("Inputs: [reaction_material_summary(R.required_reagents)]")
	if(length(R.catalysts))
		details += "Catalysts: [reaction_material_summary(R.catalysts)]"
	if(length(R.inhibitors))
		details += "Inhibitors: [reaction_material_summary(R.inhibitors)]"
	var/datum/reagent/product = chemical_reagents_list[R.result]
	var/product_name = product ? product.name : R.result
	var/description = "Produces [R.result_amount] u [product_name] per game batch."
	return picker_option(R.name, description, /obj/item/weapon/reagent_containers/glass/beaker, details, reaction_refusal(R, holder, user), R.id)

/obj/structure/reaction_bench/attackby(obj/item/W, mob/user)
	if(istype(W, /obj/item/weapon/reagent_containers/gas_vessel))
		pour_gas_vessel(W, user) // feedstock_routes.dm
		return
	if(istype(W, /obj/item/weapon/laboratory_burner))
		var/obj/item/weapon/laboratory_burner/burner = W
		if(burner.heat_bench(src))
			to_chat(user, SPAN_NOTICE("You fuel the burner and heat the secured beaker for one minute."))
		else
			to_chat(user, SPAN_WARNING("Secure a beaker and fill the burner with purified ethanol first."))
		return
	if(istype(W, /obj/item/weapon/reagent_containers/glass))
		var/obj/item/weapon/reagent_containers/glass/B = W
		if(!collector)
			if(install_beaker(B, user))
				to_chat(user, SPAN_NOTICE("You secure the beaker. Its mixture is held inert until you select a recipe."))
		else
			var/added = add_solution(B, B.amount_per_transfer_from_this)
			to_chat(user, SPAN_NOTICE("You transfer [added] units into the secured beaker."))
		return
	..()

/obj/structure/reaction_bench/attack_hand(mob/user)
	if(!collector)
		to_chat(user, SPAN_NOTICE("Insert a beaker, then pour individual feedstocks into it."))
		return
	var/obj/item/weapon/reagent_containers/glass/opened_beaker = collector
	var/datum/admission = persistence_admission_identity
	var/datum/reagents/holder = opened_beaker.reagents
	var/list/options = list()
	var/list/rows = list()
	for(var/path in reaction_paths)
		var/datum/chemical_reaction/R = new path()
		if(R.known_by(user))
			options[R.name] = R.id
			if(user.client)
				rows += list(reaction_picker_option(R, holder, user))
	var/list/recipes = laboratory_product_recipes()
	for(var/id in recipes)
		if((id == "polyethylene_pellets" || id == "polypropylene_pellets") && !can_granulate(user))
			continue
		var/list/recipe = recipes[id]
		var/label = recipe[1]
		var/path = recipe[2]
		var/list/inputs = recipe[3]
		options[label] = id
		if(user.client)
			var/refusal = holder && holder.has_all_reagents(inputs) ? null : "Missing inputs"
			rows += list(picker_option(label, null, path, list("Inputs: [reaction_material_summary(inputs)]"), refusal, id))
	var/message = "Choose a game reaction. All required inputs and catalysts must be present; the output must fit."
	var/selected
	if(user.client)
		selected = pick_option(user, message, name, rows)
	else
		// Preserve case-insensitive agent answers and the existing prompt options.
		var/choice = player_input(user, message, name, null, "anything", options, TRUE)
		selected = options[choice]
	var/turf/user_turf = get_turf(user)
	var/turf/bench_turf = get_turf(src)
	if(!selected || !user || user.stat || user.restrained() || !user_turf || !bench_turf || user_turf.z != bench_turf.z || !within_reach(user, src))
		return
	// The picker is nonmodal: recheck the original beaker and world after yielding.
	if(QDELETED(src) || !opened_beaker || QDELETED(opened_beaker) || collector != opened_beaker || collector.loc != src || persistence_admission_changed(admission))
		return
	var/succeeded
	if(selected == "cloth_rayon")
		succeeded = finish_wood_fiber("rayon_fiber")
	else if(selected == "cloth_lyocell")
		succeeded = finish_wood_fiber("lyocell_fiber")
	else if(selected == "polyethylene_pellets" || selected == "polypropylene_pellets")
		succeeded = can_granulate(user) && finish_polymer_product(selected)
	else if(selected in recipes)
		succeeded = finish_polymer_product(selected)
	else
		var/datum/chemical_reaction/R = find_reaction(selected)
		succeeded = R && R.known_by(user) && synthesize(selected, user)
	if(succeeded)
		note_field_work(user, "reactions")
		to_chat(user, SPAN_NOTICE("The selected game reaction completes."))
	else
		to_chat(user, SPAN_WARNING("That reaction cannot proceed. Check inputs, catalysts, and available capacity. Nothing was consumed."))

/obj/structure/reaction_bench/verb/eject_beaker()
	set name = "Remove reaction beaker"
	set src in range(1)
	remove_beaker()

/obj/structure/reaction_bench/Destroy()
	remove_beaker()
	return ..()

/// Returns TRUE when the collector is in place and the bench is currently heated.
/obj/structure/reaction_bench/proc/is_heated()
	return collector && collector.loc == src && heated_until > world.time

// Display labels, output types and exact paid inputs are shared with the picker.
/obj/structure/reaction_bench/proc/laboratory_product_recipes()
	var/static/list/recipes
	if(!recipes)
		recipes = list(
			"cloth_rayon" = list("Make cloth from rayon fibre", /obj/item/stack/material/cloth, list("rayon_fiber" = 4)),
			"cloth_lyocell" = list("Make cloth from lyocell fibre", /obj/item/stack/material/cloth, list("lyocell_fiber" = 4)),
			"polymer_bottle" = list("Make stoppered plastic bottle", /obj/item/weapon/reagent_containers/food/drinks/bottle/plastic/stoppered, list("polyethylene" = 4, "butylrubber" = 1)),
			"polymer_bag" = list("Make plastic storage bag", /obj/item/weapon/evidencebag, list("polypropylene" = 4)),
			"polyethylene_sheet" = list("Make polyethylene sheet", /obj/item/stack/material/plastic, list("polyethylene" = 4)),
			"polypropylene_sheet" = list("Make polypropylene sheet", /obj/item/stack/material/plastic, list("polypropylene" = 4)),
			"polyethylene_pellets" = list("Granulate polyethylene into thermoplastic pellets", /obj/item/stack/polymer_pellets, list("polyethylene" = 4)),
			"polypropylene_pellets" = list("Granulate polypropylene into thermoplastic pellets", /obj/item/stack/polymer_pellets, list("polypropylene" = 4)),
			"polypropylene_cloth" = list("Make polypropylene cloth", /obj/item/stack/material/cloth, list("polypropylene" = 4)),
			"polypropylene_comb" = list("Make plastic comb", /obj/item/weapon/haircomb, list("polypropylene" = 4)),
			"polyethylene_ball" = list("Make plastic play ball", /obj/item/weapon/basketball/plastic, list("polyethylene" = 4)),
			"butyl_tape" = list("Make butyl adhesive tape", /obj/item/taperoll/butyl, list("butylrubber" = 2, "polypropylene" = 2)),
			"butyl_stopper" = list("Make butyl stopper", /obj/item/butyl_stopper, list("butylrubber" = 1)),
			"butyl_gasket" = list("Make butyl gasket", /obj/item/butyl_stopper/gasket, list("butylrubber" = 1))
		)
	return recipes

/obj/structure/reaction_bench/proc/can_granulate(mob/user)
	return ishuman(user) && map && (persistence_era_gate_waived() || map.persistence || map.ordinal_age >= 6) && crafting_node_allowed(user, "industrial_plastics")

// Four units of either fibre produce one ordinary cloth sheet.
/// Turns the collector's fibre solution id into cloth. Returns TRUE on success.
/obj/structure/reaction_bench/proc/finish_wood_fiber(id)
	if(id == "rayon_fiber")
		return finish_laboratory_product("cloth_rayon")
	if(id == "lyocell_fiber")
		return finish_laboratory_product("cloth_lyocell")
	return FALSE

// Paid polymer batches become existing functional containers.
/// Turns the collector's contents into the polymer product. Returns TRUE on success.
/obj/structure/reaction_bench/proc/finish_polymer_product(product)
	if(product == "cloth_rayon" || product == "cloth_lyocell")
		return FALSE
	return finish_laboratory_product(product)

/obj/structure/reaction_bench/proc/finish_laboratory_product(product)
	if(gcDestroyed || gc_destroyed || !collector || collector.gcDestroyed || collector.gc_destroyed || collector.loc != src || !(collector.flags & NOREACT) || !collector.reagents || !isturf(loc))
		return FALSE
	var/list/recipes = laboratory_product_recipes()
	var/list/recipe = recipes[product]
	if(!recipe)
		return FALSE
	var/list/inputs = recipe[3]
	var/datum/reagents/holder = collector.reagents
	if(!holder.has_all_reagents(inputs))
		return FALSE
	var/is_pellets = product == "polyethylene_pellets" || product == "polypropylene_pellets"
	for(var/id in inputs)
		var/removed = holder.remove_reagent(id, inputs[id], is_pellets)
		if(is_pellets && !removed)
			return FALSE
	var/path = recipe[2]
	if(ispath(path, /obj/item/stack))
		new path(loc, 1)
	else
		new path(loc)
	return TRUE

/obj/item/weapon/basketball/plastic
	name = "plastic play ball"
	desc = "A lightweight polyethylene ball for play."

/obj/item/butyl_stopper
	name = "butyl rubber stopper"
	desc = "A rubber stopper for sealing a small vial or drink bottle."
	icon = 'icons/obj/chemical.dmi'
	icon_state = "lid_bottle"
	w_class = ITEM_SIZE_SMALL

/obj/item/butyl_stopper/gasket
	name = "butyl rubber gasket"
	desc = "A rubber gasket for sealing a vial or drink bottle. Apply it to an open container."

/// Seals an open bottle with the butyl stopper. Returns TRUE when sealed.
/obj/item/butyl_stopper/proc/seal_bottle(obj/item/weapon/reagent_containers/container)
	if(gcDestroyed || gc_destroyed || !container || container.gcDestroyed || container.gc_destroyed || !container.is_open_container())
		return FALSE
	if(!istype(container, /obj/item/weapon/reagent_containers/glass/bottle) && !istype(container, /obj/item/weapon/reagent_containers/food/drinks/bottle))
		return FALSE
	if(istype(container, /obj/item/weapon/reagent_containers/food/drinks/bottle))
		var/obj/item/weapon/reagent_containers/food/drinks/bottle/drink = container
		if(drink.rag)
			return FALSE
	container.flags &= ~OPENCONTAINER
	container.update_icon()
	qdel(src)
	return TRUE

/obj/item/butyl_stopper/afterattack(atom/A, mob/user, proximity)
	if(istype(A, /obj/item/weapon/reagent_containers))
		if(!proximity || !user || user.stat || user.restrained() || user.get_active_hand() != src)
			return
		if(seal_bottle(A))
			to_chat(user, SPAN_NOTICE("You seal [A] with the rubber stopper."))
		return
	return ..()

/obj/item/taperoll/butyl
	name = "butyl adhesive tape"
	desc = "A roll of butyl adhesive tape. Use it on copper to make insulated cable, or to repair a broken drone."

/// Wraps copper conductor in butyl tape to make a cable coil. Returns TRUE on success.
/obj/item/taperoll/butyl/proc/insulate_copper(obj/item/stack/material/copper/conductor)
	var/turf/site = get_turf(src)
	if(gcDestroyed || gc_destroyed || !site || !conductor || conductor.gcDestroyed || conductor.gc_destroyed || !conductor.can_use(1))
		return FALSE
	conductor.use(1)
	new /obj/item/stack/cable_coil(site, 1)
	qdel(src)
	return TRUE

/obj/item/taperoll/butyl/afterattack(atom/A, mob/user, proximity)
	if(istype(A, /obj/item/stack/material/copper))
		if(!proximity || !user || user.stat || user.restrained() || user.get_active_hand() != src)
			return
		if(insulate_copper(A))
			to_chat(user, SPAN_NOTICE("You use the tape to insulate a copper cable."))
		return
	return ..()

/obj/item/weapon/reagent_containers/food/drinks/bottle/plastic/stoppered
	name = "stoppered plastic bottle"
	desc = "A plastic bottle closed with a butyl rubber stopper."

/obj/item/weapon/reagent_containers/food/drinks/bottle/plastic/stoppered/New()
	..()
	flags &= ~OPENCONTAINER

/obj/structure/reaction_bench/New()
	..()
	reaction_paths = controlled_reaction_paths()

/obj/item/weapon/laboratory_burner
	name = "laboratory burner"
	desc = "Uses one unit of purified ethanol to heat a secured reaction-bench beaker for one minute."
	icon = 'icons/obj/chemical.dmi'
	icon_state = "extraction_kit"
	flags = NOREACT | OPENCONTAINER

/obj/item/weapon/laboratory_burner/New()
	..()
	reagents = new /datum/reagents(20, src)

/// Heats the adjacent reaction bench for a while, using up fuel. Returns TRUE when heated.
/obj/item/weapon/laboratory_burner/proc/heat_bench(obj/structure/reaction_bench/bench)
	var/turf/burner_turf = get_turf(src)
	var/turf/bench_turf = get_turf(bench)
	if(!burner_turf || !bench_turf || burner_turf.z != bench_turf.z || get_dist(burner_turf, bench_turf) > 1 || storey_blocks(src, bench) || !bench.collector || bench.collector.loc != bench || !reagents.has_reagent("pethanol", 1))
		return FALSE
	reagents.remove_reagent("pethanol", 1)
	bench.heated_until = world.time + 1 MINUTE
	bench.collector.reagents.set_temperature_c(REAGENT_BENCH_BOIL_C)
	return TRUE

/obj/item/weapon/laboratory_burner/attackby(obj/item/W, mob/user)
	if(istype(W, /obj/item/weapon/reagent_containers/glass))
		var/obj/item/weapon/reagent_containers/glass/B = W
		var/amount = min(B.amount_per_transfer_from_this, B.reagents.get_reagent_amount("pethanol"), reagents.get_free_space())
		if(amount > 0)
			reagents.add_reagent("pethanol", amount)
			B.reagents.remove_reagent("pethanol", amount)
		to_chat(user, SPAN_NOTICE("You add [amount] units of purified ethanol to the burner."))
		return
	..()
