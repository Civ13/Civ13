#define CELLS 8
#define CELLSIZE (32/CELLS)
#define FOOD_DECAY_MINUTE 600 // world time between age charges
#define FOOD_DECAY_RECHECK 10 // most minutes a food sleeps before it measures its keeping again

////////////////////////////////////////////////////////////////////////////////
/// Food.
////////////////////////////////////////////////////////////////////////////////
/obj/item/weapon/reagent_containers/food
	possible_transfer_amounts = null
	volume = 50 //Sets the default container amount for all food items.
	var/filling_color = "#FFFFFF" //Used by sandwiches.
	var/list/center_of_mass = list() // Used for table placement
	var/roasted = FALSE
	var/boiled = FALSE
	var/raw = FALSE
	var/decay = 0 //Decay time limit, in deciseconds. 0 means it doesn't decay.
	var/decaytimer = 0 //counter of decay
	var/satisfaction = 0
	var/disgusting = FALSE

	var/rots = FALSE
	var/rotten = FALSE
	var/rotten_icon_state = ""
	// Optional dedicated roasted art. Oven roasting uses it instead of the orange tint.
	var/roasted_icon = null
	var/roasted_icon_state = null
	var/roasted_rotten_icon_state = null // Must be in roasted_icon.
	// Decay is event-driven: the food charges its age in whole minutes when
	// something asks (food_age()) or when it wakes, at the step measured where
	// it sat. It is measured again when it moves or its keeping changes
	// (food_keeping_changed()), and it sleeps until its next rot or expiry,
	// or FOOD_DECAY_RECHECK minutes at most, instead of waking every minute.
	// The decay chain that is current: a fresh schedule supersedes any wake
	// still waiting, so a rack or reload restart never ages food twice.
	var/tmp/decay_chain = 0
	var/tmp/decay_step = 0 // age one minute adds where the food was last measured
	var/tmp/decay_since = 0 // world.time the next uncharged minute began
	var/tmp/decay_loc_ref = null // ref() of the loc decay_step was measured in

/obj/item/weapon/reagent_containers/food/New()
	..()
	decay_since = world.time
	if (decay > 0 && fertilizer_value <= 0) // fertilizer (manure, compost) never rots away
		food_decay()
	if (center_of_mass.len && !pixel_x && !pixel_y)
		pixel_x = rand(-6.0, 6) //Randomizes position
		pixel_y = rand(-6.0, 6)

/// Makes the food rotten, changing its name and icon and removing protein.
/obj/item/weapon/reagent_containers/food/proc/rot()
	if (rotten || !rots)
		return
	icon_state = rotten_icon_state
	name = "rotten [name]"
	if (reagents)
		reagents.remove_reagent("protein", 2)
		reagents.add_reagent("food_poisoning", 1)
		note_food_toxin("rotted while decaying")
	rotten = TRUE
	disgusting = TRUE
	satisfaction = -30
	// Rot no longer creates pests: mice, cockroaches and flies come from their own sources.


/// Restarts the food's decay: charges the minutes it spent where it was,
/// measures where it is now and sleeps until its next rot or expiry.
/obj/item/weapon/reagent_containers/food/proc/food_decay()
	food_decay_settle()
	decay_step = food_decay_step()
	decay_loc_ref = "\ref[loc]"
	food_decay_schedule()

/// Charges the whole minutes since the last charge at the step measured when
/// the food was last measured. Returns the minutes that passed.
/obj/item/weapon/reagent_containers/food/proc/food_decay_settle()
	if (world.time < decay_since)
		decay_since = world.time
	var/minutes = round((world.time - decay_since) / FOOD_DECAY_MINUTE)
	if (minutes <= 0)
		return 0
	decay_since += minutes * FOOD_DECAY_MINUTE
	if (decay > 0 && fertilizer_value <= 0 && decay_step > 0)
		decaytimer += decay_step * minutes
	return minutes

/// Brings the food's age up to date and returns it. Read age through this:
/// decaytimer alone only holds the minutes charged so far.
/obj/item/weapon/reagent_containers/food/proc/food_age()
	food_decay_recheck()
	return decaytimer

/// Charges the minutes so far, then measures the food's keeping again and
/// wakes it sooner or later if that changed. Moves and keeping changes call it.
/obj/item/weapon/reagent_containers/food/proc/food_decay_recheck()
	food_decay_settle()
	if (decay <= 0 || fertilizer_value > 0)
		return
	var/where = "\ref[loc]"
	var/step = food_decay_step()
	if (step == decay_step && where == decay_loc_ref)
		return
	decay_loc_ref = where
	if (step == decay_step)
		return
	decay_step = step
	food_decay_schedule()

/// Sleeps until the minute the food rots or expires at its current step, or
/// FOOD_DECAY_RECHECK minutes at most so an unnoticed change is still caught.
/obj/item/weapon/reagent_containers/food/proc/food_decay_schedule()
	var/chain = ++decay_chain
	if (decay <= 0 || fertilizer_value > 0)
		return // paused: food_decay() starts it again
	var/minutes = FOOD_DECAY_RECHECK
	if (decay_step > 0)
		var/due = decay
		if (rots && !rotten && decaytimer < decay / 2)
			due = decay / 2
		minutes = clamp(-round(-(due - decaytimer) / decay_step), 1, FOOD_DECAY_RECHECK)
	var/delay = max(1, decay_since + minutes * FOOD_DECAY_MINUTE - world.time)
	spawn(delay)
		food_decay_wake(chain)

/// The scheduled wake: charges the minutes that passed, rots or expires the
/// food when it is due, then measures it again and sleeps.
/obj/item/weapon/reagent_containers/food/proc/food_decay_wake(chain)
	if (chain != decay_chain || QDELETED(src))
		return
	if (decay == 0 || fertilizer_value > 0)
		return
	var/minutes = food_decay_settle()
	//temp until I put a continuing proc somewhere else like by the potatoes but i can't figure it right now because i have other stuff to do k thx bye.
	// A loose potato greens at 10% a minute, rolled for every minute that passed.
	if (minutes && isturf(loc) && istype(src, /obj/item/weapon/reagent_containers/food/snacks/grown/potato))
		if (prob(100 - 100 * (0.9 ** minutes)))
			new/obj/item/weapon/reagent_containers/food/snacks/grown/greenpotato(src.loc)
			qdel(src)
			return
	if (decaytimer >= decay)
		expire_food()
		return
	else if (decaytimer >= decay/2 && !rotten && rots)
		rot()
	decay_step = food_decay_step()
	decay_loc_ref = "\ref[loc]"
	food_decay_schedule()

/// The age one minute adds where the food sits now; 0 while it is kept from ageing.
/obj/item/weapon/reagent_containers/food/proc/food_decay_step()
	if (istype(loc, /obj/item/sealed_food)) // wax or vacuum sealed: slower wherever the pack is (sealed_food.dm)
		var/obj/item/sealed_food/P = loc
		return P.sealed_step(food_decay_step_at(P.loc))
	return food_decay_step_at(loc)

/// The age one minute adds when the food sits in loc. The argument shadows the
/// food's own loc, so a sealed pack can ask about the place the pack is in.
/obj/item/weapon/reagent_containers/food/proc/food_decay_step_at(atom/loc)
	if (istype(loc, /obj/structure/vending))
		return 0
	// Carried by a character kept away during an event (region_event.dm): its clock is stopped.
	if (!isturf(loc) && event_stash_holds(src))
		return 0
	else if (istype(loc, /obj/item/weapon/can))
		var/obj/item/weapon/can/C = loc
		if (!C.open)
			return 0
	if (civil_defence_rations_keep(loc)) // a sealed ration box (civil_defence.dm)
		return 0
	var/step = 0
	var/own_cold = FALSE // the place makes its own cold, whatever the air (food_temperature.dm)
	if (istype(loc, /obj/structure/closet/fridge))
		var/obj/structure/closet/fridge/F = loc
		if (F.refrigeration_powered())
			step = 75 //much slower
			own_cold = TRUE
		else
			step = 200 //unpowered fridge still better, than storage container
	else if (istype(loc, /obj/structure/closet/ice_house))
		var/obj/structure/closet/ice_house/IH = loc
		step = IH.is_cold() ? 50 : 300 // packed with snow it keeps food like a freezer
		own_cold = IH.is_cold()
	else if (istype(loc, /obj/structure/closet/crate/freezer))
		step = 50 //to be readjusted according to gameplay, since freezers don't require power
		own_cold = TRUE
	else if (istype(loc, /obj/item/weapon/storage/internal))
		step = storage_food_decay_step(loc) // a jar or pit keeps food longer (stone_age_storage.dm)
	else if (food_carrier_step(loc) > 0)
		step = food_carrier_step(loc) // a lunch box or food wrap (food_carriers.dm)
	else if (istype(loc, /obj/item/weapon/reagent_containers/glass/crock))
		step = crock_food_decay_step(src, loc) // potted food keeps in a closed crock (butter.dm)
	else if (isturf(loc) || istype(loc, /obj/structure/cutting_board)) // Exposed board food ages like loose food.
		step = 600
	else // Closed cans already returned above; opened cans age like ordinary storage.
		step = 300
	return food_temperature_step(src, step, own_cold) // cool air keeps food, heat spoils it (food_temperature.dm)

// Loaded fields arrive after New() scheduled the default food: measure the saved age.
/obj/item/weapon/reagent_containers/food/after_load()
	..()
	decay_since = world.time
	if (decay > 0 && fertilizer_value <= 0)
		food_decay()

/obj/item/weapon/reagent_containers/food/before_save()
	..()
	food_decay_settle() // the saved age includes the minutes since the last wake

/obj/item/weapon/reagent_containers/food/Move()
	. = ..()
	if (. && decay > 0)
		food_decay_recheck()

/obj/item/weapon/reagent_containers/food/forceMove(atom/destination)
	. = ..()
	if (. && decay > 0)
		food_decay_recheck()

/obj/item/weapon/reagent_containers/food/persistence_set_loc(atom/destination)
	. = ..()
	if (. && decay > 0)
		food_decay_recheck()

/// Something about holder's keeping changed (power, cold, a seal, a lid):
/// food directly inside it, or in its storage, measures its decay again.
/proc/food_keeping_changed(atom/holder)
	if (!holder)
		return
	var/list/places = list(holder)
	var/obj/structure/storage_container/SC = holder
	if (istype(SC) && SC.storage)
		places += SC.storage
	for (var/atom/place in places)
		for (var/obj/item/weapon/reagent_containers/food/F in place)
			if (F.decay > 0)
				F.food_decay_recheck()
		for (var/obj/item/sealed_food/P in place) // sealed packs keep at a share of the place's step
			P.sealed_recheck()

/// Food anywhere inside A (a character taken out of play, a crate) measures
/// its decay again: what keeps it changed for everything A carries.
/proc/food_keeping_changed_within(atom/A, depth = 0)
	if (!A || depth > 16)
		return
	for (var/atom/movable/AM in A)
		var/obj/item/weapon/reagent_containers/food/F = AM
		if (istype(F) && F.decay > 0)
			F.food_decay_recheck()
		if (length(AM.contents))
			food_keeping_changed_within(AM, depth + 1)

/// Removes food that has reached its decay limit.
/obj/item/weapon/reagent_containers/food/proc/expire_food()
	var/obj/item/weapon/can/can = loc
	if (istype(can) && can.stored?.Remove(src))
		if (!can.stored.len)
			can.name = "empty [can.brand]can"
		can.update_icon()
	qdel(src)

/obj/item/weapon/reagent_containers/food/afterattack(atom/A, mob/user, proximity, params)
	if (center_of_mass.len && proximity && params && istype(A, /obj/structure/table))
		//Places the item on a grid
		var/list/mouse_control = params2list(params)

		var/mouse_x = text2num(mouse_control["icon-x"])
		var/mouse_y = text2num(mouse_control["icon-y"])

		if (!isnum(mouse_x) || !isnum(mouse_y))
			return

		var/cell_x = max(0, min(CELLS-1, round(mouse_x/CELLSIZE)))
		var/cell_y = max(0, min(CELLS-1, round(mouse_y/CELLSIZE)))

		pixel_x = (CELLSIZE * (0.5 + cell_x)) - center_of_mass["x"]
		pixel_y = (CELLSIZE * (0.5 + cell_y)) - center_of_mass["y"]

#undef CELLS
#undef CELLSIZE
#undef FOOD_DECAY_MINUTE
#undef FOOD_DECAY_RECHECK
