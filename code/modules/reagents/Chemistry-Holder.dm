#define PROCESS_REACTION_ITER 5 //when processing a reaction, iterate this many times

/datum/reagents
	var/list/datum/reagent/reagent_list = list()
	var/total_volume = 0
	var/maximum_volume = 100
	var/atom/my_atom = null // holder

/datum/reagents/New(var/max = 100, atom/A = null)
	..()
	maximum_volume = max
	my_atom = A

	//I dislike having these here but map-objects are initialised before world/New() is called. >_>
	if (!chemical_reagents_list)
		//Chemical Reagents - Initialises all /datum/reagent into a list indexed by reagent id
		var/paths = typesof(/datum/reagent) - /datum/reagent
		chemical_reagents_list = list()
		for (var/path in paths)
			var/datum/reagent/D = new path()
			if (!D.name)
				continue
			chemical_reagents_list[D.id] = D

/datum/reagents/Destroy()
	if (processes.chemistry)
		processes.chemistry.active_holders -= src

	for (var/datum/reagent/R in reagent_list)
		qdel(R)
	reagent_list.Cut()
	reagent_list = null
	if (my_atom && my_atom.reagents == src)
		my_atom.reagents = null
	my_atom = null
	..()
/* Internal procs */

/// Returns the free volume left in this holder.
/datum/reagents/proc/get_free_space() // Returns free space.
	return maximum_volume - total_volume

/// Returns the reagent with the largest volume in this holder, or null.
/datum/reagents/proc/get_master_reagent() // Returns reference to the reagent with the biggest volume.
	var/the_reagent = null
	var/the_volume = 0

	for (var/datum/reagent/A in reagent_list)
		if (A.volume > the_volume)
			the_volume = A.volume
			the_reagent = A

	return the_reagent

/// Returns the name of the reagent with the largest volume, or null.
/datum/reagents/proc/get_master_reagent_name() // Returns the name of the reagent with the biggest volume.
	var/the_name = null
	var/the_volume = 0
	for (var/datum/reagent/A in reagent_list)
		if (A.volume > the_volume)
			the_volume = A.volume
			the_name = A.name

	return the_name

/// Returns the id of the reagent with the largest volume, or null.
/datum/reagents/proc/get_master_reagent_id() // Returns the id of the reagent with the biggest volume.
	var/the_id = null
	var/the_volume = 0
	for (var/datum/reagent/A in reagent_list)
		if (A.volume > the_volume)
			the_volume = A.volume
			the_id = A.id

	return the_id

/// Recalculates the total volume, removing reagents below the minimum amount.
/datum/reagents/proc/update_total() // Updates volume.
	var/list/depleted
	for (var/datum/reagent/R in reagent_list)
		if (R.volume < MINIMUM_CHEMICAL_VOLUME)
			if (!depleted)
				depleted = list()
			depleted += R
	if (depleted)
		for (var/datum/reagent/R in depleted)
			reagent_list -= R
			qdel(R)
	total_volume = 0
	for (var/datum/reagent/R in reagent_list)
		total_volume += R.volume
	if (depleted && my_atom)
		my_atom.on_reagent_change()
	return

/// Detaches the reagents from this holder and its owning atom.
/datum/reagents/proc/delete()
	for (var/datum/reagent/R in reagent_list)
		R.holder = null
	if (my_atom && my_atom.reagents == src)
		my_atom.reagents = null
	my_atom = null

/// Queues this holder for a reaction check.
/datum/reagents/proc/handle_reactions()
	if (processes.chemistry)
		processes.chemistry.mark_for_update(src)

//returns TRUE if the holder should continue reactiong, FALSE otherwise.
/// Runs any chemical reactions possible in this holder. Returns FALSE when it cannot react.
/datum/reagents/proc/process_reactions()
	if (!my_atom) // No reactions in temporary holders
		return FALSE
	if (!my_atom.loc) //No reactions inside GC'd containers
		return FALSE
	if (my_atom.flags & NOREACT) // No reactions here
		return FALSE

	var/reaction_occured
	var/list/effect_reactions = list()
	var/list/eligible_reactions = list()
	for (var/i in TRUE to PROCESS_REACTION_ITER)
		reaction_occured = FALSE

		//need to rebuild this to account for chain reactions
		for (var/datum/reagent/R in reagent_list)
			eligible_reactions |= chemical_reactions_list[R.id]

		// No candidates means no priority work or reactions in this pass.
		if (!eligible_reactions.len)
			break

		var/list/highest_priority_reactions = list()
		var/max_priority = -1

		// First, identify all reactions that can actually happen and find the highest priority tier available
		for (var/datum/chemical_reaction/C in eligible_reactions)
			// Too hot for this mixture: it runs away instead (reaction_temperature.dm).
			if (C.check_runaway(src))
				continue
			if (C.can_happen(src))
				if (C.priority > max_priority)
					max_priority = C.priority
					highest_priority_reactions = list(C)
				else if (C.priority == max_priority)
					highest_priority_reactions |= C

		// Process only the reactions from the highest priority tier found
		if (highest_priority_reactions.len)
			for (var/datum/chemical_reaction/C in highest_priority_reactions)
				if (C.process(src))
					effect_reactions |= C
					reaction_occured = TRUE

		eligible_reactions.Cut()

		if (!reaction_occured)
			break

	for (var/datum/chemical_reaction/C in effect_reactions)
		C.post_reaction(src)

	update_total()
	return reaction_occured

/* Holder-to-chemical */

/// Adds amount of reagent id, with optional data, to this holder. Returns TRUE on success.
/datum/reagents/proc/add_reagent(var/id, var/amount, var/data = null, var/safety = FALSE, var/list/accepted_amount = null)
	if (accepted_amount)
		accepted_amount["amount"] = 0
	if (!isnum(amount) || amount <= 0)
		return FALSE

	update_total()
	amount = min(amount, get_free_space())
	// Callers requesting accounting must not accept a negative or empty fill.
	if (accepted_amount && amount <= 0)
		return FALSE

	for (var/datum/reagent/current in reagent_list)
		if (current.id == id)
			current.volume += amount
			if (accepted_amount)
				accepted_amount["amount"] = amount
			if (!isnull(data)) // For all we know, it could be zero or empty string and meaningful
				current.mix_data(data, amount)
			update_total()
			if (!safety)
				handle_reactions()
			if (my_atom)
				my_atom.on_reagent_change()
			return TRUE
	var/datum/reagent/D = chemical_reagents_list[id]
	if (D)
		var/datum/reagent/R = new D.type()
		reagent_list += R
		R.holder = src
		R.volume = amount
		if (accepted_amount)
			accepted_amount["amount"] = amount
		R.initialize_data(data)
		update_total()
		if (!safety)
			handle_reactions()
		if (my_atom)
			my_atom.on_reagent_change()
		return TRUE
	else
		warning("[my_atom] attempted to add a reagent called '[id]' which doesn't exist. ([usr])")

	return FALSE

/// Multiplies the amount of reagent id by mult. Returns FALSE if none is present.
/datum/reagents/proc/multiply_reagent(var/id, var/mult = 2.0)
	if (get_reagent_amount(id) > 0)
		return add_reagent(id, get_reagent_amount(id)*(mult-1.0))
	return FALSE

// exact: take only the entry with this id. Callers walking reagent_list and
// crediting current.id pass it, so "ethanol" does not drain beer instead (#6870).
/// Removes amount of reagent id from this holder. Returns TRUE on success.
/datum/reagents/proc/remove_reagent(var/id, var/amount, var/safety = FALSE, var/exact = FALSE)
	if (!isnum(amount))
		return FALSE
	if (id == "ethanol" && !exact)
		// "ethanol" means every alcohol (get_reagent_amount sums them), so draw
		// the amount from each alcohol in turn. Returning after the first entry
		// left ethanol unspent whenever another reagent had been added first.
		var/remaining = amount
		var/found = FALSE
		for (var/datum/reagent/current in reagent_list)
			if (remaining <= 0)
				break
			if (istype(current, /datum/reagent/ethanol))
				found = TRUE
				var/used = min(current.volume, remaining)
				current.volume -= used
				remaining -= used
		if (!found)
			return FALSE
		update_total() // Deletes emptied entries
		if (!safety)
			handle_reactions()
		if (my_atom)
			my_atom.on_reagent_change()
		return TRUE
	for (var/datum/reagent/current in reagent_list)
		if (current.id == id)
			current.volume -= amount // It can go negative, but it doesn't matter
			update_total() // Because this proc will delete it then
			if (!safety)
				handle_reactions()
			if (my_atom)
				my_atom.on_reagent_change()
			// if we're losing blood (amount > 0), the body spends some calories too
			if (id == "blood" && amount > 0)
				if (my_atom && ishuman(my_atom))
					var/mob/living/human/H = my_atom
					if (H.calories > CALORIE_LEAN)
						H.burn_food(amount/8)
			return TRUE
	return FALSE

/// Deletes the reagent with the given id entirely.
/datum/reagents/proc/del_reagent(var/id)
	for (var/datum/reagent/current in reagent_list.Copy())
		if (QDELETED(current))
			continue
		if (current.id == id || id == TRUE)
			reagent_list -= current
			qdel(current)
			update_total()
			if (my_atom)
				my_atom.on_reagent_change()
			if (id != TRUE)
				return FALSE

/// Deletes every reagent in this holder.
/datum/reagents/proc/del_reagents()
	return del_reagent(TRUE)

/// Returns TRUE when this holder has at least amount of reagent id.
/datum/reagents/proc/has_reagent(var/id, var/amount = 0)
	for (var/datum/reagent/current in reagent_list)
		if (id == "ethanol")
			if (istype(current,/datum/reagent/ethanol))
				if (current.volume >= amount)
					return TRUE
		else if (current.id == id)
			if (current.volume >= amount)
				return TRUE
			else
				return FALSE
	return FALSE

/// Returns TRUE when any listed reagent is present in at least its listed amount.
/datum/reagents/proc/has_any_reagent(var/list/check_reagents)
	for (var/datum/reagent/current in reagent_list)
		if (current.id in check_reagents)
			if (current.volume >= check_reagents[current.id])
				return TRUE
	return FALSE

/// Returns TRUE when every listed reagent is present in at least its listed amount.
/datum/reagents/proc/has_all_reagents(var/list/check_reagents)
	//this only works if check_reagents has no duplicate entries... hopefully okay since it expects an associative list
	var/missing = check_reagents.len
	for (var/datum/reagent/current in reagent_list)
		if (current.id in check_reagents)
			if (current.volume >= check_reagents[current.id])
				missing--
	return !missing

/// Removes every reagent from this holder.
/datum/reagents/proc/clear_reagents()
	for (var/datum/reagent/current in reagent_list.Copy())
		if (QDELETED(current))
			continue
		del_reagent(current.id)
	return

/// Returns the amount of reagent id in this holder, summing all alcohols for ethanol.
/datum/reagents/proc/get_reagent_amount(var/id)
	if (id == "ethanol")
		var/tvol = 0
		for (var/datum/reagent/current in reagent_list)
			if (istype(current,/datum/reagent/ethanol))
				tvol += current.volume
		return tvol
	else
		for (var/datum/reagent/current in reagent_list)
			if (current.id == id)
				return current.volume
	return FALSE

/// Returns the data of reagent id in this holder, or FALSE if absent.
/datum/reagents/proc/get_data(var/id)
	for (var/datum/reagent/current in reagent_list)
		if (current.id == id)
			return current.get_data()
	return FALSE

/// Returns a text list of the reagents and their volumes, or EMPTY.
/datum/reagents/proc/get_reagents()
	. = list()
	for (var/datum/reagent/current in reagent_list)
		. += "[current.id] ([current.volume])"
	return english_list(., "EMPTY", "", ", ", ", ")

/* Holder-to-holder and similar procs */

/// Removes up to amount of reagents in proportion to what is present. Returns the amount removed.
/datum/reagents/proc/remove_any(var/amount = 1) // Removes up to [amount] of reagents from [src]. Returns actual amount removed.
	amount = min(amount, total_volume)
	if (!amount)
		return 0
	var/part = amount / total_volume
	for (var/datum/reagent/current in reagent_list.Copy())
		if (QDELETED(current))
			continue
		var/amount_to_remove = current.volume * part
		remove_reagent(current.id, amount_to_remove, TRUE, exact = TRUE)
	update_total()
	handle_reactions()
	return amount

/// Transfers amount of reagents to the target holder, optionally multiplied or copied. Returns the amount moved.
/datum/reagents/proc/trans_to_holder(var/datum/reagents/target, var/amount = TRUE, var/multiplier = TRUE, var/copy = FALSE) // Transfers [amount] reagents from [src] to [target], multiplying them by [multiplier]. Returns actual amount removed from [src] (not amount transferred to [target]).
	if (!target || !istype(target))
		return 0
	amount = max(0, min(amount, total_volume, target.get_free_space() / multiplier))
	if (!amount)
		return 0
	var/part = amount / total_volume
	var/carried_toxin = FALSE
	for (var/datum/reagent/current in reagent_list.Copy())
		if (QDELETED(current))
			continue
		var/amount_to_transfer = current.volume * part
		if (medicine_is_poison(current))
			carried_toxin = TRUE
		target.add_reagent(current.id, amount_to_transfer * multiplier, current.get_data(), safety = TRUE) // We don't react until everything is in place
		if (!copy)
			remove_reagent(current.id, amount_to_transfer, TRUE, exact = TRUE)
	// Carry the food toxin origin along so a later swallow can say where it came from.
	if (carried_toxin && isobj(my_atom) && isobj(target.my_atom) && my_atom != target.my_atom)
		var/cause = food_toxin_cause(my_atom, TRUE)
		if (cause)
			var/obj/to_obj = target.my_atom
			to_obj.note_food_toxin("[cause], from [my_atom.name]")
	if (!copy)
		handle_reactions()
	target.handle_reactions()
	return amount

/* Holder-to-atom and similar procs */

//The general proc for applying reagents to things. This proc assumes the reagents are being applied externally,
//not directly injected into the contents. It first calls touch, then the appropriate trans_to_*() or splash_mob().
//If for some reason touch effects are bypassed (e.g. injecting stuff directly into a reagent container or person),
//call the appropriate trans_to_*() proc.
/// Transfers amount of reagents to an atom target, handling mobs, turfs and objects appropriately.
/datum/reagents/proc/trans_to(var/atom/target, var/amount = TRUE, var/multiplier = TRUE, var/copy = FALSE)
	touch(target) //First, handle mere touch effects

	if (ismob(target))
		return splash_mob(target, amount, copy)
	if (isturf(target))
		return trans_to_turf(target, amount, multiplier, copy)
	if (isobj(target) && target.is_open_container())
		return trans_to_obj(target, amount, multiplier, copy)
	return 0

//Splashing reagents is messier than trans_to, the target's loc gets some of the reagents as well.
/// Splashes amount of reagents onto target, letting crops on dirt take the water share.
/datum/reagents/proc/splash(var/atom/target, var/amount = TRUE, copy = FALSE)
	// Crops only drink the water share of the splash, measured before it leaves this holder.
	var/water_given = splash_water_share(amount)
	trans_to(target, amount, 1, copy)
	if (water_given > 0 && istype(target, /turf/floor/dirt))
		for (var/obj/structure/farming/plant/P in target)
			P.water = min(P.water+water_given,P.max_water)

/// Returns how much of amount of this holder's splash is water.
/datum/reagents/proc/splash_water_share(var/amount)
	if (amount <= 0 || total_volume <= 0)
		return 0
	var/water = 0
	for (var/datum/reagent/R in reagent_list)
		if (istype(R, /datum/reagent/water))
			water += R.volume
	return min(amount, total_volume) * water / total_volume


/// Transfers amount of the single reagent id to target's reagents.
/datum/reagents/proc/trans_id_to(var/atom/target, var/id, var/amount = TRUE)
	if (!target || !target.reagents || !target.simulated)
		return

	amount = min(amount, get_reagent_amount(id))

	if (!amount)
		return

	var/datum/reagents/F = new /datum/reagents(amount)
	var/tmpdata = get_data(id)
	F.add_reagent(id, amount, tmpdata)
	remove_reagent(id, amount)

	return F.trans_to(target, amount) // Let this proc check the atom's type

// When applying reagents to an atom externally, touch() is called to trigger any on-touch effects of the reagent.
// This does not handle transferring reagents to things.
// For example, splashing someone with water will get them wet and extinguish them if they are on fire,
// even if they are wearing an impermeable suit that prevents the reagents from contacting the skin.
/// Applies the touch effects of these reagents to target, whether a mob, turf or object.
/datum/reagents/proc/touch(var/atom/target)
	if (ismob(target))
		touch_mob(target)
	if (isturf(target))
		touch_turf(target)
	if (isobj(target))
		touch_obj(target)
	return

/// Applies the touch effects of each reagent to mob target.
/datum/reagents/proc/touch_mob(var/mob/target)
	if (!target || !istype(target) || !target.simulated)
		return

	for (var/datum/reagent/current in reagent_list)
		current.touch_mob(target, current.volume)

	update_total()

/// Applies the touch effects of each reagent to turf target.
/datum/reagents/proc/touch_turf(var/turf/target)
	if (!target || !istype(target) || !target.simulated)
		return

	for (var/datum/reagent/current in reagent_list)
		current.touch_turf(target, current.volume)

	update_total()

/// Applies the touch effects of each reagent to object target.
/datum/reagents/proc/touch_obj(var/obj/target)
	if (!target || !istype(target) || !target.simulated)
		return

	for (var/datum/reagent/current in reagent_list)
		current.touch_obj(target, current.volume)

	update_total()

// Attempts to place a reagent on the mob's skin.
// Reagents are not guaranteed to transfer to the target.
// Do not call this directly, call trans_to() instead.
/// Splashes amount of reagents onto mob target, covering them rather than injecting. Returns the amount moved.
/datum/reagents/proc/splash_mob(var/mob/target, var/amount = TRUE, var/copy = FALSE)
	if (civil_defence_gas_blocked(src, target)) // a gas cloud in a filtered room (civil_defence.dm)
		return 0
	var/perm = TRUE
	if (isliving(target)) //will we ever even need to transfer reagents to non-living mobs?
		var/mob/living/L = target
		perm = L.reagent_permeability()
	return trans_to_mob(target, amount, CHEM_TOUCH, perm, copy)

/// Transfers amount of reagents into mob target by the given route, such as blood.
/datum/reagents/proc/trans_to_mob(var/mob/target, var/amount = TRUE, var/type = CHEM_BLOOD, var/multiplier = TRUE, var/copy = FALSE, var/smoked = FALSE) // Transfer after checking into which holder...
	if (!target || !istype(target) || !target.simulated)
		return
	if (ishuman(target))
		var/mob/living/human/C = target
		if (type == CHEM_BLOOD)
			var/datum/reagents/R = C.reagents
			return trans_to_holder(R, amount, multiplier, copy)
		if (type == CHEM_INGEST)
			var/datum/reagents/R = C.ingested
			return C.ingest(src,R, amount, multiplier, copy, smoked)
		if (type == CHEM_TOUCH)
			var/datum/reagents/R = C.touching
			return trans_to_holder(R, amount, multiplier, copy)
	else
		var/datum/reagents/R = new /datum/reagents(amount)
		. = trans_to_holder(R, amount, multiplier, copy)
		R.touch_mob(target)

/// Pours amount of reagents onto turf target. Returns the amount moved.
/datum/reagents/proc/trans_to_turf(var/turf/target, var/amount = TRUE, var/multiplier = TRUE, var/copy = FALSE) // Turfs don't have any reagents (at least, for now). Just touch it.
	if (!target || !target.simulated)
		return

	var/datum/reagents/R = new /datum/reagents(amount * multiplier)
	. = trans_to_holder(R, amount, multiplier, copy)
	R.touch_turf(target)
	return

/// Transfers amount of reagents into object target, which must be able to hold them. Returns the amount moved.
/datum/reagents/proc/trans_to_obj(var/obj/target, var/amount = TRUE, var/multiplier = TRUE, var/copy = FALSE) // Objects may or may not; if they do, it's probably a beaker or something and we need to transfer properly; otherwise, just touch.
	if (!target || !target.simulated)
		return 0
	if (!target.reagents)
		var/datum/reagents/R = new /datum/reagents(amount * multiplier)
		. = trans_to_holder(R, amount, multiplier, copy)
		R.touch_obj(target)
		return 0
	return trans_to_holder(target.reagents, amount, multiplier, copy)

/// Gives this atom a reagent holder with a capacity of max_vol.
/atom/proc/create_reagents(var/max_vol) /* Atom reagent creation - use it all the time */
	reagents = new/datum/reagents(max_vol, src)
