#define BOTTLE_SPRITES list("bottle-1", "bottle-2", "bottle-3", "bottle-4") //list of available bottle sprites
#define MAX_PILL_SPRITE 20 //max icon state of the pill sprites
#define REAGENTS_PER_SHEET 20


//////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////
//////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////


/obj/structure/chemical_dispenser
	name = "chemical dispenser"
	density = TRUE
	anchored = TRUE
	icon = 'icons/obj/chemical.dmi'
	icon_state = "dispenser"
	var/ui_title = "Chemical Dispenser"
	var/amount = 30
	var/accept_glass = FALSE //At FALSE ONLY accepts glass containers. Kinda misleading varname.
	var/obj/item/weapon/reagent_containers/beaker = null // carried
	var/list/dispensable_reagents = list()
	var/stat = 0
	var/is_medical = TRUE
	not_movable = FALSE
	not_disassemblable = TRUE
	flammable = TRUE

/obj/structure/chemical_dispenser/full
	New()
		..()
		var/list/elements = list("hydrogen", "helium", "lithium", "nitrogen", "oxygen", "fluorine", "sodium", "magnesium", "aluminum", "silicon", "phosphorus", "chlorine", "potassium", "calcium", "arsenic", "iodine", "tungsten", "radium", "thorium", "bromine")
		for (var/i in elements)
			dispensable_reagents += list(list(i,100))

/obj/structure/chemical_dispenser/ex_act(severity)
	switch(severity)
		if (1.0)
			qdel(src)
			return
		if (2.0)
			if (prob(50))
				qdel(src)
				return

/obj/structure/chemical_dispenser/drugs
	New()
		..()
		var/list/elements = list("thc", "ketamine", "methamphetamine", "cocaine", "oxygen")
		for (var/i in elements)
			dispensable_reagents += list(list(i,100))

/obj/structure/chemical_dispenser/debug
	New()
		..()
		var/list/elements = list("thc", "ketamine", "cocaine", "hydrogen", "helium", "lithium", "nitrogen", "oxygen", "fluorine", "sodium", "magnesium", "aluminum", "silicon", "phosphorus", "chlorine", "potassium", "calcium", "arsenic", "iodine", "tungsten", "radium", "thorium", "bromine", "blood", "phosgene_gas", "zyklon_b", "white_phosphorus_gas", "mustard_gas", "xylyl_bromide", "plasticide", "amatoxin", "carpotoxin", "plasma", "cyanide", "cholera", "potassium_chloride", "potassium_chlorophoride", "zombiepowder", "fertilizer", "eznutrient", "left4zed", "robustharvest", "pacid", "lexorin", "stoxin", "chloralhydrate", "peyote", "serotrotium", "cryptobiolin", "impedrezene", "mindbreaker", "psilocybin", "nicotine", "bleach", "solanine", "nitroglycerin", "gunpowder", "lube", "biodiesel", "diesel", "gasoline", "petroleum", "luminol", "glue", "cleaner", "adminordrazine", "adrenaline", "anti_toxin", "charcoal", "tricordrazine", "paracetamol", "tramadol", "oxycodone", "synaptizine", "alkysine", "imidazoline", "peridaxon", "hyperzine", "potassium_iodide", "penicillin", "prontosil", "opium", "methamphetamine", "paroxetine", "citalopram", "methylphenidate", "morphine", "pen_acid", "sal_acid")
		for (var/i in elements)
			dispensable_reagents += list(list(i,1000))

/obj/structure/chemical_dispenser/drinks
	is_medical = FALSE
	New()
		..()
		var/list/elements = list("honey", "cola", "mint", "banana", "grapejuice", "grapejuice", "milk", "coffee", "tonic", "milkshake", "cognac", "gin", "kahlua", "watermelonliquor", "rum", "tequilla", "vodka", "whiskey")
		for (var/i in elements)
			dispensable_reagents += list(list(i,400))

/obj/structure/chemical_dispenser/soda
	name = "soda dispenser"
	icon_state = "soda_dispenser"
	ui_title = "Soda Dispenser"
	accept_glass = TRUE
	is_medical = FALSE
	New()
		..()
		var/list/elements = list("ice","water","cola","lemonade","lemonjuice","limejuice","orangejuice","applejuice","tomatojuice","tonic")
		for (var/i in elements)
			dispensable_reagents += list(list(i,400))

/obj/structure/chemical_dispenser/juice
	name = "juice dispenser"
	icon_state = "soda_dispenser"
	ui_title = "Juice Dispenser"
	accept_glass = TRUE
	is_medical = FALSE
	New()
		..()
		var/list/elements = list("banana", "grapejuice", "berryjuice","carrotjuice","lemonjuice","limejuice","orangejuice","applejuice","tomatojuice","watermelonjuice")
		for (var/i in elements)
			dispensable_reagents += list(list(i,400))

/obj/structure/chemical_dispenser/alcohol
	name = "alcoholic beverages dispenser"
	icon_state = "booze_dispenser"
	ui_title = "Alcoholic Beverages Dispenser"
	accept_glass = TRUE
	is_medical = FALSE
	New()
		..()
		var/list/elements = list("ice","ale","beer","wheatbeer","cider","cognac", "gin", "kahlua", "watermelonliquor", "rum", "tequilla", "vodka", "whiskey","mezcal","vermouth")
		for (var/i in elements)
			dispensable_reagents += list(list(i,400))

/obj/structure/chemical_dispenser/coffee
	name = "coffee dispenser"
	icon_state = "coffee_dispenser"
	ui_title = "Coffee Dispenser"
	accept_glass = TRUE
	is_medical = FALSE
	New()
		..()
		var/list/elements = list("ice","coffee","tea","hot_coco","milkshake","milk","cream")
		for (var/i in elements)
			dispensable_reagents += list(list(i,400))
 /**
  * The ui_interact proc is used to open and update Nano UIs
  * If ui_interact is not used then the UI will not update correctly
  * ui_interact is currently defined for /atom/movable
  *
  * @param user /mob The mob who is interacting with this ui
  * @param ui_key string A string key to use for this ui. Allows for multiple unique uis on one obj/mob (default value "main")
  *
  * @return nothing
  */
/obj/structure/chemical_dispenser/ui_actions(ui_key)
	return list("amount", "dispense", "ejectBeaker")

/obj/structure/chemical_dispenser/ui_interact(mob/user, ui_key = "main",var/datum/nanoui/ui = null, var/force_open = TRUE)
	if (user.stat || user.restrained()) return
	var/mob/living/human/H = user
	if (src.is_medical)
		if (istype(H) && H.getStatCoeff("medical") < GET_MIN_STAT_COEFF(STAT_MEDIUM_HIGH))
			to_chat(H, "<span class = 'danger'>These chemicals are too complex for you to understand.</span>")
			return
	// this is the data which will be sent to the ui
	var/data[0]
	data["amount"] = amount
	data["isBeakerLoaded"] = beaker ? TRUE : FALSE
	data["glass"] = accept_glass
	var beakerContents[0]
	var beakerCurrentVolume = FALSE
	if (beaker && beaker.reagents && beaker.reagents.reagent_list.len)
		for (var/datum/reagent/R in beaker.reagents.reagent_list)
			beakerContents.Add(list(list("name" = R.name, "volume" = R.volume))) // list in a list because Byond merges the first list...
			beakerCurrentVolume += R.volume
	data["beakerContents"] = beakerContents

	if (beaker)
		data["beakerCurrentVolume"] = beakerCurrentVolume
		data["beakerMaxVolume"] = beaker.volume
	else
		data["beakerCurrentVolume"] = null
		data["beakerMaxVolume"] = null

	var chemicals[0]
	for (var/list/re in dispensable_reagents)
		if (re[2] > 0)
			var/datum/reagent/temp = chemical_reagents_list[re[1]]
			if (temp)
				chemicals.Add(list(list("title" = "[temp.name] ([re[2]])", "id" = temp.id))) // list in a list because Byond merges the first list...
	data["chemicals"] = chemicals

	// update the ui if it exists, returns null if no ui is passed/found
	open_tgui(user, ui_key, "chem_disp.tmpl", ui_title, 390, 655, data, ui, force_open)

/obj/structure/chemical_dispenser/ui_act(action, list/params, mob/user, datum/nanoui/ui)
	var/value = params["value"]
	switch (action)
		if ("amount")
			if (!isnum(value))
				return TRUE
			amount = min(max(round(value, 5), 0), 120) // nearest 5
		if ("dispense")
			if (!istext(value))
				return TRUE
			dispense_into_beaker(value, amount)
		if ("ejectBeaker")
			if (beaker)
				var/obj/item/weapon/reagent_containers/B = beaker
				B.loc = loc
				beaker = null
		else
			return FALSE
	add_fingerprint(user)
	return TRUE // update UIs attached to this object

// Adds stock without mixing it with the dispensing beaker's contents.
/obj/structure/chemical_dispenser/proc/refill_stock(id, volume)
	for (var/list/stock in dispensable_reagents)
		if (stock[1] == id)
			stock[2] += volume
			return
	dispensable_reagents += list(list(id, volume))

/obj/structure/chemical_dispenser/attackby(var/obj/item/weapon/reagent_containers/B as obj, var/mob/user as mob)
	// Gasbags and cylinders have a valve, not a removable lid.
	if (is_medical && istype(B, /obj/item/weapon/reagent_containers/gas_vessel))
		var/id = gas_held(B.reagents)
		if (!id)
			to_chat(user, SPAN_WARNING("\The [B] has no gas to transfer."))
			return
		var/volume = B.reagents.get_reagent_amount(id)
		B.reagents.remove_reagent(id, volume)
		refill_stock(id, volume)
		sanitize_reagents()
		GLOB.nanomanager.update_uis(src)
		to_chat(user, SPAN_NOTICE("You transfer [volume] units of [gas_name(id)] into the dispenser's stock."))
		return
	if (beaker)
		if (B && B.reagents && B.reagents.reagent_list.len)
			if (!B.is_open_container())
				to_chat(user, "<span class='warning'>Take the lid off \the [B] first.</span>")
				return
			to_chat(user, "You transfer the reagents to the dispenser.")
			for (var/datum/reagent/R in B.reagents.reagent_list)
				refill_stock(R.id, R.volume)
			B.reagents.clear_reagents()
			sanitize_reagents()
			GLOB.nanomanager.update_uis(src) // show the new stock in open windows
			return
		else
			to_chat(user, "A beaker is already placed in the dispenser.")
			return
	if (istype(B, /obj/item/weapon/reagent_containers/glass) || istype(B, /obj/item/weapon/reagent_containers/food))
		if (!accept_glass && istype(B,/obj/item/weapon/reagent_containers/food))
			to_chat(user, "<span class='notice'>You should only use beakers to manage chemicals.</span>")
			return
		beaker =  B
		user.drop_item()
		B.loc = src
		to_chat(user, "You place [B] in the dispenser.")
		GLOB.nanomanager.update_uis(src) // update all UIs attached to src
		return
	..()

/obj/structure/chemical_dispenser/attack_hand(mob/user as mob)
	sanitize_reagents()
	ui_interact(user)

/// Removes empty entries from the dispenser's list of dispensable reagents.
/obj/structure/chemical_dispenser/proc/sanitize_reagents()
	var/list/temp_dr = list()
	for (var/list/r in dispensable_reagents)
		if (r[2] > 0)
			temp_dr += list(list(r[1],r[2]))
	dispensable_reagents = temp_dr
	return

/// Dispenses up to requested units of reagent id into the beaker from stock. Returns the amount added.
/obj/structure/chemical_dispenser/proc/dispense_into_beaker(id, requested)
	if(!beaker || beaker.loc != src || !beaker.is_open_container() || !beaker.reagents || !chemical_reagents_list[id] || !isnum(requested) || requested <= 0)
		return 0
	for(var/list/stock in dispensable_reagents)
		if(stock[1] == id && stock[2] > 0)
			var/added = min(requested, beaker.reagents.get_free_space(), stock[2])
			if(added <= 0 || !beaker.reagents.add_reagent(id, added))
				return 0
			stock[2] -= added
			sanitize_reagents()
			return added
	return 0

/obj/structure/chemical_dispenser/full/laboratory
	name = "laboratory feedstock dispenser"
	desc = "Stores laboratory feedstocks. It starts empty: pour in chemicals you have made from reagent containers, then fill beakers from it."

// It starts empty and is stocked only with what players pour in
// (docs/chemical-feedstocks.md). A saved dispenser keeps its saved stock.
/obj/structure/chemical_dispenser/full/laboratory/New()
	..()
	dispensable_reagents = list()


//////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////

/obj/structure/lab_distillery
	name = "laboratory distiller"
	desc = "A professional laboratory distillery, used to separate chemicals in a solution."
	density = FALSE
	anchored = FALSE
	icon = 'icons/obj/chemical.dmi'
	icon_state = "distill_empty_nocol"
	not_movable = FALSE
	not_disassemblable = TRUE
	var/active = FALSE
	var/obj/item/weapon/reagent_containers/glass/beaker/collector = null // carried
	var/mob/living/human/operator = null // who started the run (drug_refining.dm)
/obj/structure/lab_distillery/New()
	..()
	reagents = new /datum/reagents(80)

// The cycle runs in a spawn() that a reload drops, so a saved run could never finish.
/obj/structure/lab_distillery/persistence_runtime_var(key)
	return key == "active" || key == "operator" || ..()

/obj/structure/lab_distillery/after_load()
	..()
	active = FALSE
	operator = null
	update_icon()

/obj/structure/lab_distillery/update_icon()
	..()
	if (reagents.total_volume > 0)
		if (collector)
			icon_state = "distill"
		else
			icon_state = "distill_nocol"
	else
		if (collector)
			icon_state = "distill_empty"
		else
			icon_state = "distill_empty_nocol"
	if (active)
		icon_state = "distill_active"

/obj/structure/lab_distillery/attack_hand(var/mob/living/human/H)
	if (istype(H) && H.getStatCoeff("medical") < GET_MIN_STAT_COEFF(STAT_MEDIUM_HIGH))
		to_chat(H, "<span class = 'danger'>These chemicals are too complex for you to understand.</span>")
		return
	if (reagents.total_volume <= 0)
		to_chat(H, "The distiller is empty.")
		return
	if (!collector && !active)
		to_chat(H, "You cannot turn the distiller active without a collector.")
		return
	if (collector && !active)
		to_chat(H, "You turn the distiller active.")
		operator = istype(H) ? H : null
		active = TRUE
		update_icon()
		process_machine()
	..()

/obj/structure/lab_distillery/attackby(var/obj/item/weapon/reagent_containers/B as obj, var/mob/living/human/H as mob)
	if (istype(H) && H.getStatCoeff("medical") < GET_MIN_STAT_COEFF(STAT_MEDIUM_HIGH))
		to_chat(H, "<span class = 'danger'>These chemicals are too complex for you to understand.</span>")
		return
	if (B.reagents)
		if (B.reagents.total_volume > 0)
			var/tamt = B.reagents.trans_to_holder(src.reagents, 10, TRUE, FALSE)
			to_chat(H, "You pour [tamt] units from \the [B] into the distiller.")
			update_icon()
			return
	if (istype(B, /obj/item/weapon/reagent_containers/glass/beaker) && !collector)
		if (B.reagents.total_volume > 0)
			to_chat(H, "The collector must be empty!")
			return
		else
			to_chat(H, "You place [B] as the collector for the distiller.")
			collector =  B
			H.drop_item()
			B.loc = src
			update_icon()
			return
	..()

/obj/structure/lab_distillery/verb/empty()
	set category = null
	set name = "Remove Beaker"
	set src in range(1)

	if (!collector)
		to_chat(usr, "There is no beaker to remove from \the [src].")
		return

	if (active)
		to_chat(usr, "<span class = 'danger'>You cannot remove the beaker while the distiller is running!</span>")
		return

	if (collector && !active)
		visible_message("You remove \the [collector].","[usr] removes \the [collector] from \the [src].")
		collector.loc = get_turf(src)
		collector = null
		return

	return

/// Runs the distillery cycle, refining its contents after a delay if a collector is in place.
/obj/structure/lab_distillery/proc/process_machine()
	if (!active)
		return
	else
		spawn(15 SECONDS)
			var/largest = reagents.get_master_reagent_id()
			if (collector && drug_refine(largest, operator))
				operator = null
				active = FALSE
				update_icon()
				return
			operator = null
			var/voltotransf = min(collector.reagents.get_free_space(),reagents.get_reagent_amount(largest))
			var/chems_got_back_div = 1 // Divider for how many chems you get back vs how much you put in (0.1, you get a tenth of the chems back)
			var/topick // What chems you got back

			switch (largest)
				if ("water")
					topick = pick("hydrogen","oxygen")
					chems_got_back_div = 10

			collector.reagents.add_reagent(topick,voltotransf / chems_got_back_div)
			reagents.remove_reagent(largest,voltotransf)
			active = FALSE
			update_icon()
			visible_message("\The [src] finishes distilling.")


//////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////

/obj/structure/centrifuge
	name = "laboratory centrifuge"
	desc = "A professional laboratory centrifuge, used to separate chemicals in a solution."
	icon = 'icons/obj/chemical.dmi'
	icon_state = "centrifuge"
	density = TRUE
	anchored = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	var/active = FALSE
	var/cycle_token = 0
	powerneeded = 30
	var/obj/item/weapon/reagent_containers/glass/beaker/collector = null // carried

/obj/structure/centrifuge/New()
	..()
	reagents = new /datum/reagents(80)

// The cycle runs in a spawn that a reload loses, so a saved cycle must not keep it busy.
/obj/structure/centrifuge/persistence_runtime_var(key)
	return key == "active" || key == "cycle_token" || ..()

/obj/structure/centrifuge/after_load()
	..()
	active = FALSE
	update_icon()

/// Updates and returns whether the centrifuge has power, drawing from its cable.
/obj/structure/centrifuge/proc/check_power()
	if (!powersource || !powerneeded)
		powered = FALSE
		return FALSE
	else
		powered = TRUE
		if (draw_cable_power())
			return TRUE
		else
			if (active)
				powersource.update_power(-powerneeded,1,src)
				active = FALSE
			return FALSE

// An idle centrifuge holds no grid capacity; only a running cycle does.
/// Releases the power the centrifuge draws from its source.
/obj/structure/centrifuge/proc/release_power()
	if (powersource)
		powersource.update_power(-powerneeded, 1, src)

/obj/structure/centrifuge/update_icon()
	..()
	if (powered)
		icon_state = "centrifuge_powered"
	else
		icon_state = "centrifuge"
	if (active)
		icon_state = "centrifuge_active"

/obj/structure/centrifuge/attack_hand(var/mob/living/human/H)
	if (!anchored)
		to_chat(H, SPAN_NOTICE("Fix \the [src] in place with a wrench first."))
		return
	else if (istype(H) && H.getStatCoeff("medical") < GET_MIN_STAT_COEFF(STAT_MEDIUM_HIGH))
		to_chat(H, SPAN_WARNING("These chemicals are too complex for you to understand."))
		return
	else if (active)
		return ..()
	// Rejected starts are checked before power so they reserve no capacity.
	else if (reagents.total_volume <= 0)
		to_chat(H, SPAN_NOTICE("\The [src] is empty."))
		return
	else if (!collector)
		to_chat(H, SPAN_NOTICE("You cannot turn \the [src] active without a collector."))
		return
	else if (!collector.is_open_container())
		to_chat(H, SPAN_NOTICE("Take the lid off \the [collector] first."))
		return
	else if (!check_power())
		to_chat(H, SPAN_WARNING("\The [src] doesn't have any power!"))
		return
	else
		to_chat(H, SPAN_NOTICE("You turn \the [src] active."))
		active = TRUE
		update_icon()
		process_machine()
	..()

/obj/structure/centrifuge/attackby(obj/item/W as obj, var/mob/living/human/user as mob)
	..()

	if (!anchored)
		to_chat(user, SPAN_NOTICE("Fix \the [src] in place with a wrench first."))
		return

	else if (istype(W,/obj/item/weapon/reagent_containers))
		if (istype(user) && user.getStatCoeff("medical") < GET_MIN_STAT_COEFF(STAT_MEDIUM_HIGH))
			to_chat(user, SPAN_WARNING("These chemicals are too complex for you to understand"))
			return
		var/obj/item/weapon/reagent_containers/B = W
		if (istype(B, /obj/item/weapon/reagent_containers/glass) && !B.is_open_container())
			to_chat(user, SPAN_NOTICE("Take the lid off \the [B] first."))
			return
		if (B.reagents)
			if (B.reagents.total_volume > 0)
				var/tamt = B.reagents.trans_to_holder(src.reagents, 10, TRUE, FALSE)
				to_chat(user, "You pour [tamt] units from \the [B] into \the [src].")
				update_icon()
				return
		if (istype(B, /obj/item/weapon/reagent_containers/glass/beaker/vial) && !collector)
			if (B.reagents.total_volume > 0)
				to_chat(user, "The collector must be empty!")
				return
			else
				to_chat(user, "You place [B] as the collector for \the [src].")
				collector =  B
				user.drop_item()
				B.loc = src
				update_icon()
				return
	
	else if (istype(W, /obj/item/stack/cable_coil))
		connect_cable(user,W)
		return

/obj/structure/centrifuge/verb/empty()
	set category = null
	set name = "Remove Vial"
	set src in range(1)

	if (!collector)
		to_chat(usr, "There is no vial to remove from \the [src].")
		return

	if (active)
		to_chat(usr, "<span class = 'danger'>You cannot remove the vial while \the [src] is running!</span>")
		return

	if (collector && !active)
		visible_message("You remove \the [collector].","[usr] removes \the [collector] from \the [src].")
		collector.loc = get_turf(src)
		collector = null
		return
	return

/// Runs the centrifuge cycle, stopping with a warning if power fails.
/obj/structure/centrifuge/proc/process_machine()
	var/this_cycle = ++cycle_token
	if (!check_power())
		active = FALSE
		update_icon()
		visible_message(SPAN_WARNING("\The [src] abruptly stops it's cycle and powers down."))
		return
	else
		spawn(15 SECONDS)
			if(!src || gcDestroyed || !active || this_cycle != cycle_token)
				return
			if (!check_power())
				active = FALSE
				update_icon()
				visible_message(SPAN_WARNING("\The [src] abruptly stops it's cycle and powers down."))
				return
			var/separated = separate_batch()
			active = FALSE
			release_power()
			update_icon()
			visible_message(separated ? "\The [src] completes its cycle." : "\The [src] stops without consuming inputs; check its collector and supported mixture.")
			playsound(loc, 'sound/machines/ping.ogg', 100, TRUE)

// Resolve supported outputs and their capacity before consuming any input.
/// Separates the centrifuge's contents into the collector. Returns TRUE on success.
/obj/structure/centrifuge/proc/separate_batch()
	if(!collector || collector.loc != src || !collector.reagents || !collector.is_open_container())
		return FALSE
	var/largest = reagents.get_master_reagent_id()
	var/list/products
	switch(largest)
		if("blood")
			products = list("blood_plasma" = 0.6, "red_blood_cells" = 0.3, "white_blood_cells" = 0.1)
		if("sodiumchloride")
			products = list("sodium" = 0.5, "chlorine" = 0.5)
		if("unpurified_gelatin")
			products = list("purified_gelatin" = 0.8)
		if("woodpulp")
			products = list("purified_cellulose" = 0.8)
		if("stomach_sample")
			products = list("water" = 0.5)
	if(!products)
		return FALSE
	var/yield_fraction = 0
	for(var/id in products)
		if(!chemical_reagents_list[id])
			return FALSE
		yield_fraction += products[id]
	var/input_amount = min(reagents.get_reagent_amount(largest), collector.reagents.get_free_space() / yield_fraction)
	// Avoid consuming tiny residues that reagent holders discard automatically.
	if(input_amount < 1)
		return FALSE
	// A blood sample is also a lab test: print what it carries before it splits.
	if(largest == "blood")
		print_blood_report()
	else if(largest == "stomach_sample")
		print_stomach_report()
	for(var/id in products)
		collector.reagents.add_reagent(id, input_amount * products[id], safety = TRUE)
	reagents.remove_reagent(largest, input_amount)
	collector.reagents.handle_reactions()
	return TRUE

// Lab confirmation of poisons and illness (docs/era-medicine.md).
/// Prints a blood test report paper for the centrifuge's contents, or returns null if there is none.
/obj/structure/centrifuge/proc/print_blood_report()
	var/text = blood_lab_report(reagents)
	if(!text)
		return null
	var/obj/item/weapon/paper/report = new /obj/item/weapon/paper(get_turf(src))
	report.name = "blood test report"
	report.info = text
	report.update_icon()
	justice_forensic_evidence(report, "blood test") // faction_witness.dm: court evidence
	visible_message(SPAN_NOTICE("\The [src] prints a blood test report."))
	return report

//////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////

/obj/structure/grinder
	name = "grinder"
	desc = "A professional grinder used to grind certain objects into a pulp."
	icon = 'icons/obj/chemical.dmi'
	icon_state = "grinder"
	density = TRUE
	anchored = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	var/active = FALSE
	var/tmp/datum/grinder_batch/grinding_batch = null
	powerneeded = 30
	var/obj/item/stack/inserted = null // carried

// Paid construction has no structural salvage. Keep mapped base grinders unchanged.
/obj/structure/grinder/constructed
	not_disassemblable = TRUE

/obj/structure/grinder/persistence_runtime_var(key)
	return key == "active" || key == "grinding_batch" || ..()

/// Updates and returns whether the grinder has power, stopping grinding when it does not.
/obj/structure/grinder/proc/check_power()
	powered = powersource && powerneeded > 0 && draw_cable_power()
	if (!powered)
		stop_grinding()
	return powered

// An old callback must never stop a replacement batch.
/// Stops grinding and frees the power draw. When expected_batch is given, only stops that batch.
/obj/structure/grinder/proc/stop_grinding(datum/grinder_batch/expected_batch)
	if (expected_batch && grinding_batch != expected_batch)
		return FALSE
	grinding_batch = null
	active = FALSE
	if (powersource)
		powersource.update_power(0, 1, src)
	update_icon()
	return TRUE

/obj/structure/grinder/Destroy()
	stop_grinding()
	var/turf/site = get_turf(src)
	if (site && inserted && !inserted.gcDestroyed && !inserted.gc_destroyed && inserted.loc == src)
		inserted.forceMove(site)
	inserted = null
	return ..()

// One abstract chip batch contains five log units; preserve integer input payment.
// Never consume fractional, burning, concurrently worked or unsupported stock.
/// Returns TRUE when the stack of wood stock is a valid input for the grinder.
/obj/structure/grinder/proc/can_grind_input(obj/item/stack/material/wood/stock)
	return istype(stock) && !stock.gcDestroyed && !stock.gc_destroyed && stock.material && stock.material.name == "wood" && !stock.onfire && !stock.splitting_in_progress && !stock.woodwork_owner && isnum(stock.amount) && stock.amount == round(stock.amount) && stock.amount >= wood_chip_logs_per_batch() && stock.amount <= stock.max_amount

/obj/structure/grinder/update_icon()
	..()
	if (powered)
		icon_state = "grinder_powered"
	else
		icon_state = "grinder"
	if (active)
		icon_state = "grinder_active"

/obj/structure/grinder/attack_hand(var/mob/living/human/H)
	if (!anchored)
		to_chat(H, SPAN_NOTICE("Fix \the [src] in place with a wrench first."))
		return
	else if (!check_power())
		to_chat(H, SPAN_WARNING("\The [src] doesn't have any power!"))
		return
	else if (!inserted && !active)
		to_chat(H, SPAN_NOTICE("\The [src] is empty."))
		return
	else if (inserted && !active)
		stop_grinding()
		to_chat(H, SPAN_NOTICE("You turn \the [src] active."))
		active = TRUE
		update_icon()
		process_machine()
		return
	..()

/obj/structure/grinder/attackby(var/obj/item/W as obj, var/mob/living/human/user as mob)
	..()

	if (!anchored)
		to_chat(user, SPAN_NOTICE("Fix \the [src] in place with a wrench first."))
		return

	if (istype(W, /obj/item/stack/cable_coil))
		connect_cable(user,W)
		return

	else if (istype(W, /obj/item/stack) && !inserted && !active && !grinding_batch)
		if (!can_grind_input(W))
			to_chat(user, SPAN_WARNING("The grinder needs at least five whole units of unworked, unburnt wood."))
			return
		if (!user || W.loc != user || !user.item_is_in_hands(W) || !user.drop_from_inventory(W, src) || W.loc != src)
			return
		to_chat(user, "You place \the [W] in \the [src] for grinding.")
		inserted =  W
		update_icon()
		return

/obj/structure/grinder/verb/empty()
	set category = null
	set name = "Remove Inserted"
	set src in range(1)

	if (!inserted)
		to_chat(usr, "There is no object to remove from \the [src].")
		return

	if (active)
		to_chat(usr, SPAN_WARNING(">You cannot remove \the [inserted] while \the [src] is running!</span>"))
		return

	if (inserted && !active)
		stop_grinding()
		visible_message("You remove \the [inserted].","[usr] removes \the [inserted] from \the [src].")
		inserted.loc = get_turf(src)
		inserted = null
		return
	return

/// Starts a grinding batch if none is running. Returns TRUE when it started.
/obj/structure/grinder/proc/process_machine()
	if (!active || grinding_batch)
		return FALSE
	var/datum/grinder_batch/batch = new(src)
	grinding_batch = batch
	if (!batch.valid())
		stop_grinding(batch)
		visible_message(SPAN_WARNING("\The [src] cannot grind this input; nothing was consumed."))
		return FALSE
	if (!check_power())
		visible_message(SPAN_WARNING("\The [src] abruptly stops grinding and powers down."))
		return FALSE
	spawn(10 SECONDS)
		if (!src || gcDestroyed || gc_destroyed)
			return
		if (!batch.valid())
			stop_grinding(batch)
			return
		if (!check_power())
			visible_message(SPAN_WARNING("\The [src] abruptly stops grinding and powers down."))
			return
		playsound(loc, 'sound/machines/grinder.ogg', 100, TRUE)
		spawn(5 SECONDS)
			if (!src || gcDestroyed || gc_destroyed)
				return
			var/completed = batch.commit()
			if (!stop_grinding(batch))
				return
			visible_message(completed ? "\The [src] stops grinding." : SPAN_WARNING("\The [src] stops without consuming inputs."))
	return TRUE

// The callback retains this snapshot, rather than reading replacement input.
/datum/grinder_batch
	should_save = FALSE
	var/obj/structure/grinder/machine
	var/obj/item/stack/material/wood/stock
	var/stock_type
	var/material/stock_material
	var/stock_amount
	var/turf/site
	var/obj/structure/cable/supply
	var/save_epoch
	var/committed = FALSE

/datum/grinder_batch/New(obj/structure/grinder/owner)
	machine = owner
	stock = owner.inserted
	if (istype(stock))
		stock_type = stock.type
		stock_material = stock.material
		stock_amount = stock.amount
	site = get_turf(owner)
	supply = owner.powersource
	save_epoch = persistence_admission_identity

/datum/grinder_batch/proc/valid()
	if (committed || !machine || machine.gcDestroyed || machine.gc_destroyed || machine.grinding_batch != src || !machine.active)
		return FALSE
	if (persistence_save_in_progress || persistence_active_operation || persistence_load_recovery_required || save_epoch != persistence_admission_identity)
		return FALSE
	if (!site || machine.loc != site || !machine.anchored || machine.powersource != supply || !supply || supply.gcDestroyed || supply.gc_destroyed)
		return FALSE
	return machine.can_grind_input(stock) && machine.inserted == stock && stock.loc == machine && stock.type == stock_type && stock.material == stock_material && stock.amount == stock_amount

/datum/grinder_batch/proc/commit()
	if (!valid() || !machine.check_power())
		return FALSE
	// Complete five-log gameplay batches only; leave the unpaid remainder installed.
	var/output_amount = round(stock_amount / wood_chip_logs_per_batch())
	var/input_amount = output_amount * wood_chip_logs_per_batch()
	if (!stock.use(input_amount))
		return FALSE
	committed = TRUE
	if (input_amount == stock_amount)
		machine.inserted = null
	// Explicit amount and merge=FALSE avoid constructor auto-merge before sizing.
	var/obj/item/stack/wood_chips/output = new(site, output_amount, FALSE)
	output.update_icon()
	output.update_strings()
	return TRUE

////////////////////////////////////////////////////////////////////////////////////////////////////////

/obj/structure/chem_master
	name = "pill maker"
	desc = "Makes pills out of reagents."
	density = TRUE
	anchored = FALSE
	icon = 'icons/obj/chemical.dmi'
	icon_state = "mixer0b"
//	use_power = TRUE
//	idle_power_usage = 20
	var/obj/item/weapon/reagent_containers/beaker = null // carried
	var/obj/item/weapon/storage/pill_bottle/loaded_pill_bottle = null // carried
	var/mode = FALSE
	var/condi = FALSE
	var/useramount = 30 // Last used amount
	var/pillamount = 10
	var/bottlesprite = "bottle"
	var/pillsprite = "1"
	var/client/has_sprites = list()
	var/max_pill_count = 20
	var/tmp/analyzing = null // id of the reagent whose details the window shows
	var/tmp/choosing = null // "pill" or "bottle" while the window shows the style list
	flags = OPENCONTAINER

/obj/structure/chem_master/New()
	..()
	var/datum/reagents/R = new/datum/reagents(120)
	reagents = R
	R.my_atom = src

/obj/structure/chem_master/ex_act(severity)
	switch(severity)
		if (1.0)
			qdel(src)
			return
		if (2.0)
			if (prob(50))
				qdel(src)
				return

/obj/structure/chem_master/attackby(var/obj/item/weapon/B as obj, var/mob/user as mob)
	..()

	if (!anchored && !istype(B,/obj/item/weapon/wrench))
		to_chat(user, SPAN_NOTICE("Fix \the [src] in place with a wrench first."))
		return
	if (istype(B,/obj/item/weapon/wrench))
		toggle_anchor(user)

	if (istype(B, /obj/item/weapon/reagent_containers/glass))

		if (beaker)
			to_chat(user, "A beaker is already loaded into the machine.")
			return
		beaker = B
		user.drop_item()
		B.loc = src
		to_chat(user, "You add the beaker to the machine!")
		updateUsrDialog()
		icon_state = "mixer1b"

	else if (istype(B, /obj/item/weapon/storage/pill_bottle))

		if (loaded_pill_bottle)
			to_chat(user, "A pill bottle is already loaded into the machine.")
			return

		loaded_pill_bottle = B
		user.drop_item()
		B.loc = src
		to_chat(user, "You add the pill bottle into the dispenser slot!")
		updateUsrDialog()
	return

/obj/structure/chem_master/Topic(href, href_list)
	if (..())
		return TRUE

	// A window button carries one value, the reagent id; its amount is in the action name.
	for (var/kind in list("add", "remove"))
		for (var/amount in list("1", "5", "10", "all"))
			var/id = href_list["[kind]_[amount]"]
			if (id)
				href_list[kind] = id
				href_list["amount"] = amount == "all" ? "200" : amount

	if (href_list["ejectp"])
		if (loaded_pill_bottle)
			loaded_pill_bottle.loc = loc
			loaded_pill_bottle = null
	else if (href_list["close"])
		GLOB.nanomanager.close_user_uis(usr, src)
		usr.unset_using_object()
		return

	if (beaker)
		var/datum/reagents/R = beaker.reagents
		if (href_list["analyze"])
			// The window looks the reagent up by id; nothing the client sends is shown.
			analyzing = href_list["analyze"]
			choosing = null

		else if (href_list["add"])

			if (href_list["amount"])
				var/id = href_list["add"]
				var/amount = Clamp((text2num(href_list["amount"])), FALSE, 200)
				R.trans_id_to(src, id, amount)

		else if (href_list["addcustom"])

			var/id = href_list["addcustom"]
			var/amount = player_input(usr, "Select the amount to transfer.", 30, useramount, "num", null, FALSE)
			if (QDELETED(src) || !isnum(amount))
				return
			useramount = Clamp(amount, FALSE, 200)
			Topic(null, list("amount" = "[useramount]", "add" = "[id]"))

		else if (href_list["remove"])

			if (href_list["amount"])
				var/id = href_list["remove"]
				var/amount = Clamp((text2num(href_list["amount"])), FALSE, 200)
				if (mode)
					reagents.trans_id_to(beaker, id, amount)
				else
					reagents.remove_reagent(id, amount)


		else if (href_list["removecustom"])

			var/id = href_list["removecustom"]
			var/amount = player_input(usr, "Select the amount to transfer.", 30, useramount, "num", null, FALSE)
			if (QDELETED(src) || !isnum(amount))
				return
			useramount = Clamp(amount, FALSE, 200)
			Topic(null, list("amount" = "[useramount]", "remove" = "[id]"))

		else if (href_list["toggle"])
			mode = !mode

		else if (href_list["main"])
			analyzing = null
			choosing = null
		else if (href_list["eject"])
			if (beaker)
				beaker.loc = loc
				beaker = null
				reagents.clear_reagents()
				icon_state = "mixer0b"
		else if (href_list["createpill"] || href_list["createpill_multiple"])
			var/count = TRUE

			if (reagents.total_volume/count < 1) //Sanity checking.
				return

			if (href_list["createpill_multiple"])
				count = player_input(usr, "Select the number of pills to make.", "Max [max_pill_count]", pillamount, "num", null, FALSE)
				if (!isnum(count))
					return
				count = Clamp(round(count), TRUE, max_pill_count)

			if (reagents.total_volume/count < 1) //Sanity checking.
				return

			var/datum/reagents/batch = reagents
			var/obj/item/weapon/reagent_containers/installed = beaker
			var/amount_per_pill = min(batch.total_volume / count, 60)
			var/default_name = batch.get_master_reagent_name()
			var/list/ingredient_volumes = list()
			for (var/datum/reagent/ingredient in batch.reagent_list)
				ingredient_volumes[ingredient] = ingredient.volume
			var/name = sanitizeSafe(player_input(usr, "Name:", "Name your pill!", "[default_name] ([amount_per_pill] units)", "text", null, FALSE), MAX_NAME_LEN)
			if (QDELETED(src) || !installed || beaker != installed || reagents != batch || batch.total_volume / count < amount_per_pill || batch.reagent_list.len != ingredient_volumes.len)
				to_chat(usr, SPAN_WARNING("The Pill Maker's contents changed. Start the batch again."))
				return
			for (var/datum/reagent/ingredient in batch.reagent_list)
				if (!(ingredient in ingredient_volumes) || ingredient_volumes[ingredient] != ingredient.volume)
					to_chat(usr, SPAN_WARNING("The Pill Maker's contents changed. Start the batch again."))
					return
			while (count--)
				var/obj/item/weapon/reagent_containers/pill/P = new/obj/item/weapon/reagent_containers/pill(get_turf(src))
				if (!name) name = default_name
				P.name = "[name] pill"
				P.pixel_x = rand(-7, 7) //random position
				P.pixel_y = rand(-7, 7)
				P.icon_state = "pill"+pillsprite
				batch.trans_to_obj(P, amount_per_pill)
				if (loaded_pill_bottle)
					if (loaded_pill_bottle.contents.len < loaded_pill_bottle.storage_slots)
						P.loc = loaded_pill_bottle
						updateUsrDialog()

		else if (href_list["createbottle"])
			if (!reagents || reagents.total_volume < 1)
				return
			if (!condi)
				var/name = sanitizeSafe(player_input(usr, "Name:", "Name your bottle!", reagents.get_master_reagent_name(), "text", null, FALSE), MAX_NAME_LEN)
				if (QDELETED(src) || !beaker || !reagents || reagents.total_volume < 1 || CanUseTopic(usr, default_state) != STATUS_INTERACTIVE)
					return
				var/obj/item/weapon/reagent_containers/glass/bottle/P = new/obj/item/weapon/reagent_containers/glass/bottle(get_turf(src))
				if (!name) name = reagents.get_master_reagent_name()
				P.name = "[name] bottle"
				P.pixel_x = rand(-7, 7) //random position
				P.pixel_y = rand(-7, 7)
				P.icon_state = bottlesprite
				reagents.trans_to_obj(P,60)
				P.update_icon()
			else
				var/obj/item/weapon/reagent_containers/food/condiment/P = new/obj/item/weapon/reagent_containers/food/condiment(get_turf(src))
				reagents.trans_to_obj(P,50)
		else if (href_list["change_pill"])
			choosing = "pill"
			analyzing = null
		else if (href_list["change_bottle"])
			choosing = "bottle"
			analyzing = null
		else if (href_list["pill_sprite"])
			var/chosen = text2num(href_list["pill_sprite"])
			if (isnum(chosen) && chosen == round(chosen) && chosen >= 1 && chosen <= MAX_PILL_SPRITE)
				pillsprite = "[chosen]"
			choosing = null
		else if (href_list["bottle_sprite"])
			if (href_list["bottle_sprite"] in BOTTLE_SPRITES)
				bottlesprite = href_list["bottle_sprite"]
			choosing = null

	playsound(loc, 'sound/machines/button.ogg', 100, TRUE)
	updateUsrDialog()
	return

/obj/structure/chem_master/attack_hand(mob/user as mob)
	user.set_using_object(src)
	analyzing = null
	choosing = null
	ui_interact(user)

/obj/structure/chem_master/ui_actions(ui_key)
	return list("ejectp", "close", "eject", "toggle", "main", "analyze",
		"add_1", "add_5", "add_10", "add_all", "addcustom", "remove_1", "remove_5", "remove_10", "remove_all", "removecustom",
		"createpill", "createpill_multiple", "createbottle", "change_pill", "change_bottle", "pill_sprite", "bottle_sprite")

// One line of a reagent list: its amount and the buttons that move it.
/// Returns the panel row for reagent G with its amount and transfer buttons of the given kind.
/obj/structure/chem_master/proc/reagent_line(datum/reagent/G, kind)
	return panel_item(G.name, "[G.volume] units", list(panel_button("Analyze", "analyze", G.id),
		panel_button("1", "[kind]_1", G.id), panel_button("5", "[kind]_5", G.id), panel_button("10", "[kind]_10", G.id),
		panel_button("All", "[kind]_all", G.id), panel_button("Custom", "[kind]custom", G.id)))

// The reagent the window is describing, from the beaker or the buffer.
/// Returns the reagent currently being analyzed, or null.
/obj/structure/chem_master/proc/analyzed_reagent()
	if (!analyzing)
		return null
	for (var/datum/reagents/holder in list(beaker ? beaker.reagents : null, reagents))
		for (var/datum/reagent/G in holder.reagent_list)
			if (G.id == analyzing)
				return G
	return null

/obj/structure/chem_master/ui_interact(mob/user, ui_key = "main", var/datum/nanoui/ui = null, var/force_open = TRUE)
	var/datum/agent_character/discord/play = discord_play_session(user)
	if (play)
		for (var/i = TRUE to MAX_PILL_SPRITE)
			play.show_picture("pill[i].png", 'icons/obj/chemical.dmi', "pill" + num2text(i))
		for (var/sprite in BOTTLE_SPRITES)
			play.show_picture("[sprite].png", 'icons/obj/chemical.dmi', sprite)
	else if (user.client && !(user.client in has_sprites))
		has_sprites += user.client
		for (var/i = TRUE to MAX_PILL_SPRITE)
			user << browse_rsc(icon('icons/obj/chemical.dmi', "pill" + num2text(i)), "pill[i].png")
		for (var/sprite in BOTTLE_SPRITES)
			user << browse_rsc(icon('icons/obj/chemical.dmi', sprite), "[sprite].png")
	var/list/sections = list()
	var/datum/reagent/shown = analyzed_reagent()
	if (shown)
		var/list/rows = list(panel_row("Name", shown.name))
		var/datum/reagent/blood/B = shown
		if (istype(B) && islist(B.data))
			rows += list(panel_row("Blood type", B.data["blood_type"]), panel_row("DNA", B.data["blood_DNA"]))
		else
			rows += list(panel_row("Description", shown.description))
		sections += list(panel_section(condi ? "Condiment" : "Chemical", rows = rows, buttons = list(panel_button("Back", "main"))))
	else if (choosing == "pill" && beaker && !condi)
		var/list/styles = list()
		for (var/i = TRUE to MAX_PILL_SPRITE)
			styles += list(panel_item("Style [i]", null, list(panel_button("Use", "pill_sprite", i, selected = (pillsprite == "[i]"))), "pill[i].png"))
		sections += list(panel_section("Pill style", items = styles, buttons = list(panel_button("Back", "main"))))
	else if (choosing == "bottle" && beaker && !condi)
		var/list/styles = list()
		for (var/sprite in BOTTLE_SPRITES)
			styles += list(panel_item(sprite, null, list(panel_button("Use", "bottle_sprite", sprite, selected = (bottlesprite == sprite))), "[sprite].png"))
		sections += list(panel_section("Bottle style", items = styles, buttons = list(panel_button("Back", "main"))))
	else
		var/list/vessel = list(panel_row("Beaker", beaker ? "Loaded" : "Please insert beaker", beaker ? "good" : "muted",
			beaker ? list(panel_button("Eject beaker and clear buffer", "eject")) : null))
		vessel += list(panel_row("Pill bottle", loaded_pill_bottle ? "[loaded_pill_bottle.contents.len]/[loaded_pill_bottle.storage_slots] pills" : "None inserted", loaded_pill_bottle ? "good" : "muted",
			loaded_pill_bottle ? list(panel_button("Eject", "ejectp")) : null))
		sections += list(panel_section("Machine", rows = vessel))
		if (beaker)
			var/list/source = list()
			for (var/datum/reagent/G in beaker.reagents.reagent_list)
				source += list(reagent_line(G, "add"))
			sections += list(panel_section("Add to buffer", items = source, empty = "Beaker is empty."))
			var/list/buffer = list()
			for (var/datum/reagent/N in reagents.reagent_list)
				buffer += list(reagent_line(N, "remove"))
			sections += list(panel_section("Buffer", list("Amounts taken from the buffer go to [mode ? "the beaker" : "disposal"]."), items = buffer,
				buttons = list(panel_button("Send to [mode ? "disposal" : "the beaker"] instead", "toggle")), empty = "Empty"))
			if (!condi)
				sections += list(panel_section("Make", rows = list(
					panel_row("Pill", "60 units max", null, list(panel_button("Create pill", "createpill"), panel_button("Create multiple pills", "createpill_multiple"), panel_button("Change style", "change_pill"))),
					panel_row("Bottle", "60 units max", null, list(panel_button("Create bottle", "createbottle"), panel_button("Change style", "change_bottle")))),
					items = list(panel_item("Pill style [pillsprite]", null, null, "pill[pillsprite].png"), panel_item("Bottle style [bottlesprite]", null, null, "[bottlesprite].png"))))
			else
				sections += list(panel_section("Make", buttons = list(panel_button("Create bottle (50 units max)", "createbottle"))))
	open_panel(user, condi ? "Condimaster" : "Pill Maker", 620, 520, sections, ui = ui, force_open = force_open)

//////////////ETHANOL REFINERY/////////////////

/obj/structure/distillery
	name = "alcohol distiller"
	desc = "A copper pot still over a firebox, with a worm tub to cool the vapour. Turns any alcoholic drink into pure ethanol."
	density = FALSE
	anchored = FALSE
	icon = 'icons/obj/distillery.dmi'
	icon_state = "distillery"
	not_movable = FALSE
	not_disassemblable = TRUE
	var/active = FALSE
	var/obj/item/weapon/reagent_containers/glass/collector = null // carried
/obj/structure/distillery/New()
	..()
	reagents = new /datum/reagents(80)
// The spawn that finishes a cycle does not survive a load, so restart it.
/obj/structure/distillery/after_load()
	..()
	update_icon()
	process_machine()
/obj/structure/distillery/update_icon()
	..()
	if (active)
		icon_state = "distillery1"
	else
		icon_state = "distillery"

/obj/structure/distillery/attack_hand(var/mob/living/human/H)
	if (istype(H) && H.getStatCoeff("medical") < GET_MIN_STAT_COEFF(STAT_NORMAL))
		to_chat(H, "<span class = 'danger'>These chemicals are too complex for you to understand.</span>")
		return
	if (reagents.total_volume <= 0)
		to_chat(H, "The distiller is empty.")
		return
	if (!collector && !active)
		to_chat(H, "You cannot turn the distiller active without a collector.")
		return
	if (collector && !active)
		to_chat(H, "You turn the distiller active.")
		active = TRUE
		update_icon()
		process_machine()
	..()
/obj/structure/distillery/attackby(var/obj/item/weapon/reagent_containers/B as obj, var/mob/living/human/H as mob)
	if (istype(H) && H.getStatCoeff("medical") < GET_MIN_STAT_COEFF(STAT_MEDIUM_HIGH))
		to_chat(H, "<span class = 'danger'>These chemicals are too complex for you to understand.</span>")
		return
	if (B.reagents)
		if (B.reagents.total_volume > 0 && collector && collector.reagents.get_free_space() > 0)
			var/amt_transf = collector.reagents.get_free_space()
			var/tamt = B.reagents.trans_to_holder(src.reagents, min(10, amt_transf), TRUE, FALSE)
			to_chat(H, "You pour [tamt] units from \the [B] into the distiller.")
			update_icon()
			return
	if (istype(B, /obj/item/weapon/reagent_containers/glass/) && !collector)
		if (B.reagents.total_volume > 0)
			to_chat(H, "The collector must be empty!")
			return
		else
			to_chat(H, "You place [B] as the collector for the distiller.")
			collector =  B
			H.drop_item()
			B.loc = src
			update_icon()
			return
	..()

/obj/structure/distillery/verb/empty()
	set category = null
	set name = "Remove Collector"
	set src in range(1)

	if (!collector)
		to_chat(usr, "There is nothing to remove from \the [src].")
		return

	if (active)
		to_chat(usr, "<span class = 'danger'>You cannot remove the [collector] while the distiller is running!</span>")
		return

	if (collector && !active)
		visible_message("You remove \the [collector].","[usr] removes \the [collector] from \the [src].")
		collector.loc = get_turf(src)
		collector = null
		return

	return

/// Runs the distillery cycle, finishing distilling after a delay.
/obj/structure/distillery/proc/process_machine()
	if (!active)
		return
	spawn(150)
		finish_distilling()

/// Completes distilling into the collector. Returns TRUE when it ran.
/obj/structure/distillery/proc/finish_distilling()
	if (!active)
		return FALSE
	active = FALSE
	update_icon()

	if (QDELETED(collector) || collector.loc != src || !collector.reagents)
		warn_distillation_stopped("its collector is missing")
		return FALSE

	var/ethanol_sum = 0
	for (var/datum/reagent/r in reagents.reagent_list)
		if (istype(r, /datum/reagent/ethanol))
			ethanol_sum += r.volume * (1 - r.strength / 100)

	collector.reagents.update_total()
	if (ethanol_sum > collector.reagents.get_free_space())
		warn_distillation_stopped("the collector is too small or too full; use an empty or larger collector")
		return FALSE
	if (ethanol_sum > 0 && !collector.reagents.add_reagent("ethanol", ethanol_sum))
		warn_distillation_stopped("the collector cannot accept the distillate")
		return FALSE

	reagents.clear_reagents()
	visible_message("\The [src] finishes distilling.")
	return TRUE

/// Tells nearby players the distillery stopped for reason and nothing was consumed.
/obj/structure/distillery/proc/warn_distillation_stopped(reason)
	visible_message(SPAN_WARNING("\The [src] stops: [reason]. Nothing was consumed."))
