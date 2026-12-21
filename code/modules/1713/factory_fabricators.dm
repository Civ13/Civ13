// Fabricators (phase 3 of docs/factory-automation-design.md).
//
// A fabricator is set once to a recipe from the curated factory recipe list in
// config/crafting/factory_recipes.txt, then runs without a person: arms and
// belts fill its input buffer, each cycle needs cable power for its whole
// duration, and inputs are consumed only when a cycle completes, so a power
// cut pauses it without losing anything. Output is left on its own tile for
// arms to take. Higher tiers run longer recipes and cycle faster.
//
// A recipe may also take reagents ("reagent:id=units" in its input list).
// Those go into a small tank on the fabricator, filled by a pumped pipe
// network (the fabricator is a sink, see factory_pipes.dm) or poured by hand,
// and are spent with the items when a cycle completes.

#define FACTORY_FAB_BUFFER_CYCLES 2 // cycles of each input a fabricator buffers
#define FACTORY_FAB_OUTPUT_LIMIT 12 // loose items left on the tile before it waits
#define FACTORY_FAB_STEP 10 // deciseconds of work per powered step
#define FACTORY_FAB_TANK 200 // units of reagent a fabricator's tank holds

/datum/factory_recipe
	var/name = ""
	var/output_type = null
	var/output_amount = 1
	var/list/inputs = null // type => amount per cycle
	var/list/reagent_inputs = null // reagent id => units per cycle
	var/time = 10 // deciseconds at tier 1
	var/tier = 1
	var/node = null

var/global/list/factory_recipes = null // name => /datum/factory_recipe
var/global/list/factory_recipe_errors = list()
var/global/list/factory_active_fabricators = list()

/// Loads the factory fabricator recipes from the config file at path and returns them, recording any errors.
/proc/factory_load_recipes(path = "config/crafting/factory_recipes.txt")
	factory_recipes = list()
	factory_recipe_errors = list()
	if (!fexists(path))
		factory_recipe_errors += "missing [path]"
		return factory_recipes
	for (var/line in splittext(file2text(path), "\n"))
		line = trim(line)
		if (findtext(line, "FACTORY: ") != 1)
			continue
		var/list/fields = splittext(copytext(line, 10), "|")
		if (fields.len != 7)
			factory_recipe_errors += "expected 7 fields: [line]"
			continue
		var/datum/factory_recipe/R = new
		R.name = trim(fields[1])
		R.output_type = text2path(trim(fields[2]))
		R.output_amount = text2num(fields[3])
		R.time = text2num(fields[5])
		R.tier = text2num(fields[6])
		R.node = trim(fields[7])
		R.inputs = list()
		R.reagent_inputs = list()
		var/valid = R.name && ispath(R.output_type, /obj/item) && R.output_amount >= 1 && R.time >= FACTORY_FAB_STEP && R.tier >= 1 && R.node
		var/reagent_units = 0
		for (var/entry in splittext(fields[4], ";"))
			var/list/parts = splittext(entry, "=")
			var/key = parts.len == 2 ? trim(parts[1]) : ""
			var/amount = parts.len == 2 ? text2num(parts[2]) : 0
			if (findtext(key, "reagent:") == 1)
				var/id = copytext(key, 9)
				if (!factory_reagent_known(id) || amount < 1 || R.reagent_inputs[id])
					valid = FALSE
					break
				R.reagent_inputs[id] = amount
				reagent_units += amount
				continue
			var/input_type = text2path(key)
			if (!ispath(input_type, /obj/item) || amount < 1)
				valid = FALSE
				break
			R.inputs[input_type] = amount
		// Two cycles of every reagent must fit the tank at once.
		if (reagent_units * FACTORY_FAB_BUFFER_CYCLES > FACTORY_FAB_TANK)
			valid = FALSE
		if (!valid || !(R.inputs.len + R.reagent_inputs.len) || factory_recipes[R.name])
			factory_recipe_errors += "invalid recipe: [line]"
			continue
		factory_recipes[R.name] = R
	return factory_recipes

/// Returns TRUE when id is a known reagent.
/proc/factory_reagent_known(id)
	if (!id)
		return FALSE
	if (!chemical_reagents_list)
		initialize_chemical_reagents()
	return chemical_reagents_list[id] ? TRUE : FALSE

/// Returns the factory fabricator recipes, loading them on first use.
/proc/factory_get_recipes()
	if (!factory_recipes)
		factory_load_recipes()
	return factory_recipes

/obj/structure/factory_fabricator
	name = "assembly fabricator"
	desc = "A powered machine that turns parts fed by arms and belts into goods from the factory recipe list. Set its recipe by hand; cable it to run. Output is left in front of it on its own tile."
	icon = 'icons/obj/modern_structures.dmi'
	icon_state = "bakelizer"
	anchored = TRUE
	density = TRUE
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	powerneeded = 6
	var/base_state = "bakelizer"
	var/tier = 1
	var/work_speed = 1 // time multiplier
	var/recipe_name = null
	var/progress = 0 // powered deciseconds into the current cycle
	var/tmp/fab_active = FALSE
	var/tmp/fab_status = "idle" // for the factory monitor
	var/tmp/datum/factory_rate/output_rate = null

/obj/structure/factory_fabricator/automated
	name = "automated fabricator"
	icon_state = "uranium_refinery"
	base_state = "uranium_refinery"
	tier = 2
	work_speed = 0.75
	powerneeded = 25

/obj/structure/factory_fabricator/computerized
	name = "computerized fabricator"
	icon_state = "uranium_refinery"
	base_state = "uranium_refinery"
	color = "#9fc7ff"
	tier = 3
	work_speed = 0.5
	powerneeded = 40

// Digital Age (2026). Prints only the tier-4 printing recipes, from plastic
// feedstock. Unlike the other fabricators it also takes feedstock by hand, so
// a workshop without belts or arms can still run one.
#define FACTORY_PRINTER_TIER 4
/obj/structure/factory_fabricator/printer
	name = "3D printer"
	desc = "An additive manufacturing printer that builds plastic goods layer by layer. Set what it prints by hand, then load plastic by hand or with arms and belts. Cable it to run; prints are left in front of it."
	icon_state = "autoclaveb"
	base_state = "autoclaveb"
	tier = FACTORY_PRINTER_TIER
	work_speed = 0.5
	powerneeded = 20

/obj/structure/factory_fabricator/printer/update_icon()
	icon_state = base_state

/obj/structure/factory_fabricator/printer/available_recipes(faction, mob/living/human/user = null)
	var/list/result = list()
	for (var/name in ..(faction, user))
		var/datum/factory_recipe/R = factory_recipes[name]
		if (R.tier == FACTORY_PRINTER_TIER && factory_resin_print(R) == prints_resin()) // resin_printer.dm
			result += name
	return result

/obj/structure/factory_fabricator/printer/attackby(obj/item/W, mob/user)
	var/datum/factory_recipe/R = current_recipe()
	if (R && ishuman(user) && recipe_input_for(W, R))
		var/amount = factory_accepts(W)
		if (amount <= 0)
			to_chat(user, SPAN_WARNING("\The [src] is already loaded with enough [W.name]."))
			return
		if (amount >= factory_item_amount(W))
			user.remove_from_mob(W)
		if (factory_insert(W) > 0)
			to_chat(user, SPAN_NOTICE("You load [amount] [W.name] into \the [src]."))
		return
	return ..()

/obj/structure/factory_fabricator/New()
	..()
	update_icon()

/obj/structure/factory_fabricator/Destroy()
	fab_sleep()
	if (powersource)
		powersource.update_power(-powerneeded, 1, src)
	for (var/obj/item/I in contents)
		I.forceMove(get_turf(src))
	return ..()

/obj/structure/factory_fabricator/persistence_runtime_var(key)
	if (key == "fab_active" || key == "powered")
		return TRUE
	return ..()

/obj/structure/factory_fabricator/after_load()
	. = ..()
	powered = FALSE
	if (reagents)
		flags |= NOREACT
	if (recipe_name && !current_recipe())
		recipe_name = null
	drain_unused_reagents()
	var/datum/factory_recipe/R = current_recipe()
	progress = R ? clamp(round(progress), 0, cycle_time(R)) : 0
	if (R)
		fab_wake()
	update_icon()

/obj/structure/factory_fabricator/update_icon()
	icon_state = (fab_active && powered) ? "[base_state]_on" : base_state

/// Returns the selected recipe datum, or null when none is set or it cannot be made here.
/obj/structure/factory_fabricator/proc/current_recipe()
	if (!recipe_name)
		return null
	var/list/recipes = factory_get_recipes()
	var/datum/factory_recipe/R = recipes[recipe_name]
	return recipe_medium_allowed(R) ? R : null

/// Returns TRUE when recipe R can be made by this fabricator type.
/obj/structure/factory_fabricator/proc/recipe_medium_allowed(datum/factory_recipe/R)
	return R && !factory_plastic_molding(R)

/// Returns the time in ticks one cycle of recipe R takes, scaled by work speed.
/obj/structure/factory_fabricator/proc/cycle_time(datum/factory_recipe/R)
	return max(FACTORY_FAB_STEP, round(R.time * work_speed))

// Recipes this fabricator can run for a person of faction. With book research
// on, user's own knowledge decides instead of the faction's research.
/// Returns the names of recipes that faction or user has unlocked and this fabricator tier can make.
/obj/structure/factory_fabricator/proc/available_recipes(faction, mob/living/human/user = null)
	var/list/result = list()
	for (var/name in factory_get_recipes())
		var/datum/factory_recipe/R = factory_recipes[name]
		if (R.tier > tier || !recipe_medium_allowed(R))
			continue
		if (map && map.book_research_enabled())
			if (!research_node_known(user, R.node))
				continue
		else if (map && !map.is_node_done(faction, R.node))
			continue
		result += name
	return result

/obj/structure/factory_fabricator/examine(mob/user, distance)
	..(user, distance)
	var/datum/factory_recipe/R = current_recipe()
	if (!R)
		to_chat(user, SPAN_NOTICE("It has no recipe set."))
		return
	var/list/needs = list()
	for (var/input_type in R.inputs)
		var/atom/A = input_type
		needs += "[R.inputs[input_type]] [initial(A.name)] ([buffered(input_type)] loaded)"
	for (var/id in R.reagent_inputs)
		needs += "[R.reagent_inputs[id]] units of [factory_reagent_name(id)] ([round(tank_amount(id), 0.1)] in its tank)"
	var/atom/O = R.output_type
	to_chat(user, SPAN_NOTICE("It makes [R.output_amount] [initial(O.name)] from [english_list(needs)] every [cycle_time(R) / 10] seconds of power."))
	if (R.reagent_inputs.len)
		to_chat(user, SPAN_NOTICE("Its tank fills from a pumped pipe network or from a container poured into it."))
	if (fab_active && fab_status == "blocked")
		to_chat(user, SPAN_WARNING("Its output tile is full. Clear some space to resume."))
	else if (fab_active && !powered)
		to_chat(user, SPAN_WARNING("It is waiting for power."))

// Menu group for a recipe: gun parts and receivers by family, the rest "General".
/// Returns the menu group name that recipe R belongs to.
/proc/factory_recipe_group(datum/factory_recipe/R)
	if (!R)
		return "General"
	var/family = null
	if (ispath(R.output_type, /obj/item/weapon/gun_component))
		var/obj/item/weapon/gun_component/part_path = R.output_type
		var/datum/firearm_component/C = firearm_component_def(initial(part_path.component_id))
		family = C ? C.family : null
	else if (ispath(R.output_type, /obj/item/weapon/gun))
		var/obj/item/weapon/gun/gun_path = R.output_type
		family = initial(gun_path.firearm_family)
	return family ? "[firearm_family_labels[family]] parts" : "General"

// What it makes, what one cycle takes and how long it runs on this machine.
/// Returns the picker row for recipe R as user would set it on this fabricator.
/obj/structure/factory_fabricator/proc/fab_recipe_row(mob/living/human/user, datum/factory_recipe/R)
	var/list/needs = list()
	for (var/input_type in R.inputs)
		var/atom/A = input_type
		needs += "[R.inputs[input_type]] [initial(A.name)]"
	for (var/id in R.reagent_inputs)
		needs += "[R.reagent_inputs[id]] units of [factory_reagent_name(id)]"
	var/atom/O = R.output_type
	var/list/details = list("Makes [R.output_amount]", "[cycle_time(R) / 10] s a cycle", factory_recipe_group(R))
	if (R.name == recipe_name)
		details += "Set now"
	var/hint = crafting_node_manual_hint(user, R.node)
	var/made = initial(O.desc)
	return picker_option(R.name, "[made ? "[made] " : ""]Takes [needs.len ? english_list(needs) : "nothing"] each cycle.", R.output_type, details, hint ? hint : null)

/obj/structure/factory_fabricator/attack_hand(mob/living/human/H)
	if (!istype(H))
		return
	if (!anchored)
		to_chat(H, SPAN_WARNING("Fix \the [src] in place with a wrench first."))
		return
	var/list/choices = available_recipes(H.civilization, H)
	if (!choices.len)
		to_chat(H, SPAN_WARNING(map && map.book_research_enabled() ? "You don't know any recipe this fabricator can make." : "Your faction has not researched any recipe this fabricator can make."))
		return
	// One searchable list: a recipe's group is a detail, so typing it narrows the list.
	var/list/rows = list()
	for (var/recipe_choice in choices)
		rows += list(fab_recipe_row(H, factory_get_recipes()[recipe_choice]))
	if (recipe_name)
		rows += list(picker_option("Clear recipe", "Stop making [recipe_name]. Parts already loaded are put on the floor.", null, null, null, "(clear recipe)"))
	var/choice = pick_option(H, "Choose what \the [src] makes. It draws [powerneeded] power from its cable while it works.", "Fabricator recipe", rows, recipe_name)
	if (!choice || QDELETED(src) || !H.Adjacent(src) || H.incapacitated())
		return
	if (choice != "(clear recipe)")
		var/datum/factory_recipe/R = factory_get_recipes()[choice]
		if (!R || R.tier > tier || !recipe_medium_allowed(R) || !crafting_node_allowed(H, R.node)) return
	if (!set_recipe(choice == "(clear recipe)" ? null : choice))
		to_chat(H, SPAN_WARNING("The selected recipe cannot be changed right now."))
		return
	to_chat(H, SPAN_NOTICE(recipe_name ? "\The [src] will now make [recipe_name]." : "You clear \the [src]'s recipe."))

/obj/structure/factory_fabricator/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/stack/cable_coil))
		connect_cable(user, W)
		return
	var/datum/factory_recipe/R = current_recipe()
	if (R && R.reagent_inputs.len && istype(W, /obj/item/weapon/reagent_containers))
		if (user.Adjacent(src))
			fab_pour(W, user)
		return
	return ..()

// Changing the recipe returns the old buffer to the floor and restarts the cycle.
/// Selects the recipe called name, ejecting buffered items and resetting progress. Returns TRUE on success.
/obj/structure/factory_fabricator/proc/set_recipe(name)
	if (name && !recipe_medium_allowed(factory_get_recipes()[name]))
		return FALSE
	if (name == recipe_name)
		return TRUE
	for (var/obj/item/I in contents)
		I.forceMove(get_turf(src))
	recipe_name = name
	progress = 0
	drain_unused_reagents()
	fluid_mark_dirty()
	if (recipe_name)
		fab_wake()
	else
		fab_stop()
	update_icon()
	return TRUE

/// Returns the total amount of items of input_type buffered inside the fabricator.
/obj/structure/factory_fabricator/proc/buffered(input_type)
	var/total = 0
	for (var/obj/item/I in contents)
		if (istype(I, input_type))
			total += factory_item_amount(I)
	return total

/// Returns the recipe input type that item I satisfies, or null when none does.
/obj/structure/factory_fabricator/proc/recipe_input_for(obj/item/I, datum/factory_recipe/R)
	for (var/input_type in R.inputs)
		if (istype(I, input_type))
			return input_type
	return null

/obj/structure/factory_fabricator/factory_accepts(obj/item/I, from_dir = 0)
	var/datum/factory_recipe/R = current_recipe()
	if (!R || !anchored || !factory_movable_item(I) || I.loc == src)
		return 0
	var/input_type = recipe_input_for(I, R)
	if (!input_type)
		return 0
	var/room = R.inputs[input_type] * FACTORY_FAB_BUFFER_CYCLES - buffered(input_type)
	return max(0, min(factory_item_amount(I), room))

/obj/structure/factory_fabricator/factory_insert(obj/item/I, from_dir = 0)
	var/amount = factory_accepts(I, from_dir)
	if (amount <= 0)
		return 0
	. = factory_move_units(I, src, amount)
	if (.)
		fab_wake()

/obj/structure/factory_fabricator/factory_offer(to_dir = 0, filter_type = null)
	var/datum/factory_recipe/R = current_recipe()
	if (!R)
		return null
	var/turf/T = get_turf(src)
	for (var/obj/item/I in storey_contents(T, src))
		if (istype(I, R.output_type) && (!filter_type || istype(I, filter_type)) && factory_movable_item(I))
			return I
	return null

/obj/structure/factory_fabricator/factory_take(obj/item/I, atom/destination)
	if (!destination || I.loc != get_turf(src) || !factory_movable_item(I))
		return FALSE
	I.forceMove(destination)
	return I.loc == destination

/// Returns TRUE when item and reagent inputs for recipe R are all buffered.
/obj/structure/factory_fabricator/proc/inputs_ready(datum/factory_recipe/R)
	for (var/input_type in R.inputs)
		if (buffered(input_type) < R.inputs[input_type])
			return FALSE
	for (var/id in R.reagent_inputs)
		if (tank_amount(id) < R.reagent_inputs[id])
			return FALSE
	return TRUE

//////////////////////////////////////////////////////////////////////////////
// Reagent inputs. The tank is made the first time a recipe needs it, so
// fabricators that only take items carry no reagent holder.

/// Returns the display name of the reagent id, or id itself if unknown.
/proc/factory_reagent_name(id)
	if (!chemical_reagents_list)
		initialize_chemical_reagents()
	var/datum/reagent/D = chemical_reagents_list[id]
	return D ? D.name : id

/// Returns the fabricator's reagent tank, creating it on first use.
/obj/structure/factory_fabricator/proc/fab_tank()
	if (!reagents)
		create_reagents(FACTORY_FAB_TANK)
		flags |= NOREACT // feedstock waits in the tank; it never reacts there
	return reagents

/// Returns how much of reagent id the tank holds.
/obj/structure/factory_fabricator/proc/tank_amount(id)
	return reagents ? reagents.get_reagent_amount(id) : 0

// Units of reagent id the current recipe still wants in the tank.
/// Returns how much more of reagent id the tank can accept for the current recipe.
/obj/structure/factory_fabricator/proc/tank_room(id)
	var/datum/factory_recipe/R = current_recipe()
	if (!R || !R.reagent_inputs || !R.reagent_inputs[id])
		return 0
	var/datum/reagents/tank = fab_tank()
	return max(0, min(R.reagent_inputs[id] * FACTORY_FAB_BUFFER_CYCLES - tank.get_reagent_amount(id), tank.get_free_space()))

// A new recipe empties what the old one left in the tank but does not use.
/// Removes tank reagents that the current recipe does not use.
/obj/structure/factory_fabricator/proc/drain_unused_reagents()
	if (!reagents)
		return
	var/datum/factory_recipe/R = current_recipe()
	for (var/datum/reagent/reagent in reagents.reagent_list.Copy())
		if (!R || !R.reagent_inputs || !R.reagent_inputs[reagent.id])
			reagents.del_reagent(reagent.id)

/// Adds amount of reagent id to the tank, limited by room. Returns the amount added.
/obj/structure/factory_fabricator/proc/tank_add(id, amount, data)
	amount = min(amount, tank_room(id))
	if (amount <= 0)
		return 0
	. = fluid_add_to(fab_tank(), id, amount, data)
	if (.)
		fab_wake()

/obj/structure/factory_fabricator/fluid_demand_tier()
	var/datum/factory_recipe/R = anchored && isturf(loc) ? current_recipe() : null
	return R && R.reagent_inputs.len ? FLUID_TIER_SINK : 0

/obj/structure/factory_fabricator/fluid_demand(id)
	return anchored ? tank_room(id) : 0

/obj/structure/factory_fabricator/fluid_receive(id, amount, data)
	return anchored ? tank_add(id, amount, data) : 0

// Pour the recipe's reagents from a container. Anything else stays in it.
/// Pours reagents the recipe needs from container C into the tank on behalf of user. Returns the amount moved.
/obj/structure/factory_fabricator/proc/fab_pour(obj/item/weapon/reagent_containers/C, mob/user)
	var/datum/factory_recipe/R = current_recipe()
	if (!R || !R.reagent_inputs.len)
		return 0
	if (!C.reagents || !C.is_open_container())
		to_chat(user, SPAN_WARNING("Open \the [C] first."))
		return 0
	var/moved = 0
	for (var/id in R.reagent_inputs)
		var/amount = min(C.reagents.get_reagent_amount(id), tank_room(id))
		if (amount <= 0)
			continue
		var/data = C.reagents.get_data(id)
		C.reagents.remove_reagent(id, amount)
		moved += tank_add(id, amount, data)
	if (moved > 0)
		to_chat(user, SPAN_NOTICE("You pour [round(moved, 0.1)] units into \the [src]."))
		playsound(loc, 'sound/effects/slosh.ogg', 25, TRUE)
	else
		var/list/names = list()
		for (var/id in R.reagent_inputs)
			names += factory_reagent_name(id)
		to_chat(user, SPAN_WARNING("\The [src] takes only [english_list(names)] for this recipe, and has no room for what \the [C] holds."))
	return moved

/// Wakes the fabricator so it is processed.
/obj/structure/factory_fabricator/proc/fab_wake()
	if (!QDELETED(src) && !fab_active)
		fab_active = TRUE
		factory_active_fabricators |= src

/// Puts the fabricator to sleep so it is no longer processed.
/obj/structure/factory_fabricator/proc/fab_sleep()
	fab_active = FALSE
	factory_active_fabricators -= src

/// Stops the fabricator, releases its power draw and marks it unpowered.
/obj/structure/factory_fabricator/proc/fab_stop()
	fab_sleep()
	if (powersource)
		powersource.update_power(-powerneeded, 1, src)
	powered = FALSE

// One powered step of work. A fabricator without inputs leaves the process
// until an insert wakes it.
/// Runs one fabricator update: checks recipe, inputs and power, and advances progress.
/obj/structure/factory_fabricator/proc/fab_step()
	var/datum/factory_recipe/R = current_recipe()
	if (!R || !anchored || !isturf(loc))
		fab_status = R ? "unanchored" : "no recipe"
		fab_stop()
		update_icon()
		return
	if (!inputs_ready(R))
		fab_status = "starved"
		fab_stop()
		update_icon()
		return
	var/turf/T = get_turf(src)
	if (factory_loose_items(T, src) >= FACTORY_FAB_OUTPUT_LIMIT)
		fab_status = "blocked"
		if (powered || (powersource && powersource.power_consumers[src]))
			if (powersource)
				powersource.update_power(-powerneeded, 1, src)
			powered = FALSE
			update_icon()
		return
	var/was_powered = powered
	powered = draw_cable_power() ? TRUE : FALSE
	if (powered != was_powered)
		update_icon()
	if (!powered)
		fab_status = "no power"
		return
	fab_status = "running"
	progress += FACTORY_FAB_STEP
	if (progress < cycle_time(R))
		return
	progress = 0
	// Inputs are committed only now, together with the output.
	for (var/input_type in R.inputs)
		var/needed = R.inputs[input_type]
		for (var/obj/item/I in contents)
			if (needed <= 0)
				break
			if (!istype(I, input_type))
				continue
			if (istype(I, /obj/item/stack))
				needed -= factory_consume_units(I, needed)
			else
				qdel(I)
				needed--
	for (var/id in R.reagent_inputs)
		reagents.remove_reagent(id, R.reagent_inputs[id])
	if (ispath(R.output_type, /obj/item/stack))
		new R.output_type(T, R.output_amount)
	else
		for (var/i in 1 to R.output_amount)
			new R.output_type(T)
	factory_rate_add(src, "output_rate", R.output_amount)

/// Advances every active factory fabricator by one step.
/proc/factory_fabricators_step()
	for (var/obj/structure/factory_fabricator/F in factory_active_fabricators.Copy())
		if (QDELETED(F))
			factory_active_fabricators -= F
			continue
		F.fab_step()

#undef FACTORY_FAB_BUFFER_CYCLES
#undef FACTORY_FAB_OUTPUT_LIMIT
#undef FACTORY_FAB_STEP
#undef FACTORY_FAB_TANK
#undef FACTORY_PRINTER_TIER
