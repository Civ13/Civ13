
// 2017-07-08: 	Modified infection check proc to add a boolean proc to check if
//							wound can be infected -- Irra

/****************************************************
					WOUNDS
****************************************************/
/datum/wound
	var/current_stage = 0			// number representing the current stage
	var/desc = "wound" 				// description of the wound, default in case something borks
	var/damage = 0					// amount of damage this wound causes
	var/bleed_timer = 0				// ticks of bleeding left.
	var/min_damage = 0				// amount of damage the current wound type requires(less means we need to apply the next healing stage)
	var/bleed_threshold = 30		// Above this amount wounds you will need to treat the wound to stop bleeding, regardless of bleed_timer
	var/bandaged = FALSE			// is the wound bandaged?
	var/tmp/bandaged_at = null		// world.time when the bandage was applied, for the overlay
	var/clamped = FALSE				// Similar to bandaged, but works differently
	var/salved = FALSE				// is the wound salved?
	var/disinfected = FALSE			// is the wound disinfected?
	var/created = FALSE
	var/amount = TRUE				// number of wounds of this type
	var/germ_level = FALSE			// amount of germs in the wound
	var/obj/item/organ/external/parent_organ // holder: the organ the wound is on, if on an organ

	/*  These are defined by the wound type and should not be changed */
	
	var/list/stages					// stages such as "cut", "deep cut", etc.
	var/internal = FALSE			// internal wounds can only be fixed through surgery
	var/max_bleeding_stage = FALSE	// maximum stage at which bleeding should still happen. Beyond this stage bleeding is prevented.
	var/damage_type = CUT			// one of CUT, PIERCE, BRUISE, BURN
	// whether this wound needs a bandage/salve to heal at all
	var/autoheal_cutoff = 15		// the maximum amount of damage that this wound can have and still autoheal

	// helper lists
	var/tmp/list/embedded_objects
	var/tmp/list/desc_list = list()
	var/tmp/list/damage_list = list()

/datum/wound/New(var/_damage, var/obj/item/organ/external/organ = null)

	created = world.time

	// reading from a list("stage" = damage) is pretty difficult, so build two separate
	// lists from them instead
	for(var/V in stages)
		desc_list += V
		damage_list += stages[V]

	damage = _damage

	// initialize with the appropriate stage
	src.init_stage(damage)

	bleed_timer += damage

	if(istype(organ))
		parent_organ = organ

/datum/wound/Destroy()
	if(parent_organ)
		LAZYREMOVE(parent_organ.wounds, src)
		parent_organ = null
	LAZYCLEARLIST(embedded_objects)
	. = ..()

// returns 1 if there's a next stage, 0 otherwise
/// Sets the starting stage of the wound from initial_damage.
/datum/wound/proc/init_stage(var/initial_damage)
	if (!stages || !src)
		return 0
	current_stage = stages.len

	while(src.current_stage > 1 && src.damage_list[current_stage-1] <= initial_damage / src.amount)
		src.current_stage--

	src.min_damage = damage_list[current_stage]
	src.desc = desc_list[current_stage]

// the amount of damage per wound
/// Returns the damage per merged wound.
/datum/wound/proc/wound_damage()
	return src.damage / src.amount

/// Returns whether the wound can heal on its own, which needs no embedded objects and small or treated damage.
/datum/wound/proc/can_autoheal()
	if(LAZYLEN(embedded_objects))
		return 0
	return (wound_damage() <= autoheal_cutoff) ? 1 : is_treated()

// checks whether the wound has been appropriately treated
/// Returns whether the wound has been treated appropriately for its damage type.
/datum/wound/proc/is_treated()
	if(!LAZYLEN(embedded_objects))
		switch(damage_type)
			if(BRUISE, CUT, PIERCE)
				return bandaged
			if(BURN)
				return salved

	// Checks whether other other can be merged into src.
/// Returns whether other is similar enough to merge into this wound.
/datum/wound/proc/can_merge(var/datum/wound/other)
	if (other.type != src.type) return 0
	if (other.current_stage != src.current_stage) return 0
	if (other.damage_type != src.damage_type) return 0
	if (!(other.can_autoheal()) != !(src.can_autoheal())) return 0
	if (other.is_surgical() != src.is_surgical()) return 0
	if (!(other.bandaged) != !(src.bandaged)) return 0
	if (!(other.clamped) != !(src.clamped)) return 0
	if (!(other.salved) != !(src.salved)) return 0
	if (!(other.disinfected) != !(src.disinfected)) return 0
	if (other.parent_organ != parent_organ) return 0
	return 1

/// Merges other into this wound, adding its damage, amount and bleeding.
/datum/wound/proc/merge_wound(var/datum/wound/other)
	if(LAZYLEN(other.embedded_objects))
		LAZYDISTINCTADD(src.embedded_objects, other.embedded_objects)
	src.damage += other.damage
	src.amount += other.amount
	src.bleed_timer += other.bleed_timer
	src.germ_level = max(src.germ_level, other.germ_level)
	src.created = max(src.created, other.created)	//take the newer created time
	qdel(other)

/// Returns TRUE when the wound is serious enough to become infected.
/datum/wound/proc/can_be_infected()
	if (damage < 8) 					//small cuts, tiny bruises, and moderate burns shouldn't be infectable.
		return FALSE
	if (is_treated() && damage < 18)	//anything less than a flesh wound (or equivalent) isn't infectable if treated properly
		return FALSE
	if (disinfected)
		germ_level = FALSE				//reset this, just in case
		return FALSE
	if (damage_type == BRUISE && !bleeding()) //bruises only infectable if bleeding
		return FALSE

// checks if wound is considered open for external infections
// untreated cuts (and bleeding bruises) and burns are possibly infectable, chance higher if wound is bigger
/// Returns the infection chance check for the wound, or 0 when it cannot be infected.
/datum/wound/proc/infection_check()
	if (damage < 17)					//small cuts, tiny bruises, and moderate burns shouldn't be infectable.
		return 0
	if (is_treated() && damage < 35)	//anything less than a flesh wound (or equivalent) isn't infectable if treated properly
		return 0
	if (disinfected)
		germ_level = 0					//reset this, just in case
		return 0

	if (damage_type == BRUISE && !bleeding()) //bruises only infectable if bleeding
		return 0

	var/dam_coef = round(damage/20)
	switch (damage_type)
		if (BRUISE)
			return prob(dam_coef*5)
		if (BURN)
			return prob(dam_coef*25)
		if (CUT)
			return prob(dam_coef*10)

	return 0

/// Marks the wound as bandaged, recording when.
/datum/wound/proc/bandage()
	if (!bandaged)
		bandaged_at = world.time
	bandaged = TRUE

/// Marks the wound as salved.
/datum/wound/proc/salve()
		salved = TRUE

/// Marks the wound as disinfected.
/datum/wound/proc/disinfect()
		disinfected = TRUE

// heal the given amount of damage, and if the given amount of damage was more
// than what needed to be healed, return how much heal was left
/// Heals amount damage from the wound. Returns the amount left over.
/datum/wound/proc/heal_damage(amount)
	if(LAZYLEN(embedded_objects))
		return amount // heal nothing
	if(parent_organ)
		if(damage_type == BURN && !(parent_organ.burn_ratio < 1))
			return amount	//We don't want to heal wounds on irreparable organs.
		else if(!(parent_organ.brute_ratio < 1))
			return amount

	var/healed_damage = min(src.damage, amount)
	amount -= healed_damage
	src.damage -= healed_damage

	while(src.wound_damage() < damage_list[current_stage] && current_stage < src.desc_list.len)
		current_stage++
	desc = desc_list[current_stage]
	src.min_damage = damage_list[current_stage]

	// return amount of healing still leftover, can be used for other wounds
	return amount

// opens the wound again
/// Adds damage to the wound, making it bleed more and worsening its stage.
/datum/wound/proc/open_wound(damage)
	src.damage += damage
	bleed_timer += damage

	while(src.current_stage > 1 && src.damage_list[current_stage-1] <= src.damage / src.amount)
		src.current_stage--

	src.desc = desc_list[current_stage]
	src.min_damage = damage_list[current_stage]

// returns whether this wound can absorb the given amount of damage.
// this will prevent large amounts of damage being trapped in less severe wound types
/// Returns whether damage of the given type can worsen this wound instead of making a new one.
/datum/wound/proc/can_worsen(damage_type, damage)
	if (src.damage_type != damage_type)
		return 0	//incompatible damage types

	if (src.amount > 1)
		return 0	//merged wounds cannot be worsened.

	//with 1.5*, a shallow cut will be able to carry at most 30 damage,
	//37.5 for a deep cut
	//52.5 for a flesh wound, etc.
	var/max_wound_damage = 1.5*src.damage_list[1]
	if (src.damage + damage > max_wound_damage)
		return 0
	return 1

/// Returns TRUE when the wound is currently bleeding.
/datum/wound/proc/bleeding()
	for(var/obj/item/thing in embedded_objects)
		if(thing.w_class > 1)
			return FALSE
	if(bandaged || clamped)
		return FALSE
	return ((bleed_timer > 0 || wound_damage() > bleed_threshold) && current_stage <= max_bleeding_stage)

/// Returns whether this is a surgical wound. FALSE by default.
/datum/wound/proc/is_surgical()
	return 0

/** WOUND DEFINITIONS **/

//Note that the MINIMUM damage before a wound can be applied should correspond to
//the damage amount for the stage with the same name as the wound.
//e.g. /datum/wound/cut/deep should only be applied for 15 damage and up,
//because in it's stages list, "deep cut" = 15.
/// Returns the wound type path for the given damage type and amount.
/proc/get_wound_type(var/type = CUT, var/damage)
	switch(type)
		if (CUT)
			switch(damage)
				if (70 to INFINITY)
					return /datum/wound/cut/massive
				if (60 to 70)
					return /datum/wound/cut/gaping_big
				if (50 to 60)
					return /datum/wound/cut/gaping
				if (25 to 50)
					return /datum/wound/cut/flesh
				if (15 to 25)
					return /datum/wound/cut/deep
				if (0 to 15)
					return /datum/wound/cut/small
		if (PIERCE)
			switch(damage)
				if (60 to INFINITY)
					return /datum/wound/puncture/massive
				if (50 to 60)
					return /datum/wound/puncture/gaping_big
				if (30 to 50)
					return /datum/wound/puncture/gaping
				if (15 to 30)
					return /datum/wound/puncture/flesh
				if (0 to 15)
					return /datum/wound/puncture/small
		if (BRUISE)
			return /datum/wound/bruise
		if(BURN)
			switch(damage)
				if(50 to INFINITY)
					return /datum/wound/burn/carbonised
				if(40 to 50)
					return /datum/wound/burn/deep
				if(30 to 40)
					return /datum/wound/burn/severe
				if(15 to 30)
					return /datum/wound/burn/large
				if(0 to 15)
					return /datum/wound/burn/moderate
	return null //no wound

/** CUTS **/
/datum/wound/cut/bleeding()
	return ..() && wound_damage() >= 5

/datum/wound/cut/small
	// link wound descriptions to amounts of damage
	// Minor cuts have max_bleeding_stage set to the stage that bears the wound type's name.
	// The major cut types have the max_bleeding_stage set to the clot stage (which is accordingly given the "blood soaked" descriptor).
	max_bleeding_stage = 3
	stages = list("ugly ripped cut" = 20, "ripped cut" = 10, "cut" = 5, "healing cut" = 2, "small scab" = FALSE)
	damage_type = CUT

/datum/wound/cut/deep
	max_bleeding_stage = 3
	stages = list("ugly deep ripped cut" = 25, "deep ripped cut" = 20, "deep cut" = 15, "clotted cut" = 8, "scab" = 2, "fresh skin" = FALSE)
	damage_type = CUT

/datum/wound/cut/flesh
	max_bleeding_stage = 4
	stages = list("ugly ripped flesh wound" = 35, "ugly flesh wound" = 30, "flesh wound" = 25, "blood soaked clot" = 15, "large scab" = 5, "fresh skin" = FALSE)
	damage_type = CUT

/datum/wound/cut/gaping
	max_bleeding_stage = 3
	stages = list("gaping wound" = 50, "large blood soaked clot" = 25, "blood soaked clot" = 15, "small angry scar" = 5, "small straight scar" = FALSE)
	damage_type = CUT

/datum/wound/cut/gaping_big
	max_bleeding_stage = 3
	stages = list("big gaping wound" = 60, "healing gaping wound" = 40, "large blood soaked clot" = 25, "large angry scar" = 10, "large straight scar" = FALSE)
	damage_type = CUT

datum/wound/cut/massive
	max_bleeding_stage = 3
	stages = list("massive wound" = 70, "massive healing wound" = 50, "massive blood soaked clot" = 25, "massive angry scar" = 10,  "massive jagged scar" = FALSE)
	damage_type = CUT

/** PUNCTURES **/
/datum/wound/puncture/can_worsen(damage_type, damage)
	return FALSE
/datum/wound/puncture/can_merge(var/datum/wound/other)
	return FALSE
/datum/wound/puncture/bleeding()
	return ..() && wound_damage() >= 17

/datum/wound/puncture/small
	max_bleeding_stage = 2
	stages = list("puncture" = 5, "healing puncture" = 2, "small scab" = FALSE)
	damage_type = PIERCE

/datum/wound/puncture/flesh
	max_bleeding_stage = 2
	stages = list("puncture wound" = 15, "blood soaked clot" = 5, "large scab" = 2, "small round scar" = FALSE)
	damage_type = PIERCE

/datum/wound/puncture/gaping
	max_bleeding_stage = 3
	stages = list("gaping hole" = 30, "large blood soaked clot" = 15, "blood soaked clot" = 10, "small angry scar" = 5, "small round scar" = FALSE)
	damage_type = PIERCE

/datum/wound/puncture/gaping_big
	max_bleeding_stage = 3
	stages = list("big gaping hole" = 50, "healing gaping hole" = 20, "large blood soaked clot" = 15, "large angry scar" = 10, "large round scar" = FALSE)
	damage_type = PIERCE

/datum/wound/puncture/massive
	max_bleeding_stage = 3
	stages = list("massive wound" = 60, "massive healing wound" = 30, "massive blood soaked clot" = 25, "massive angry scar" = 10,  "massive jagged scar" = FALSE)
	damage_type = PIERCE

/** BRUISES **/
/datum/wound/bruise/bleeding()
	return ..() && wound_damage() >= 30

/datum/wound/bruise
	stages = list("monumental bruise" = 80, "huge bruise" = 50, "large bruise" = 30,
				  "moderate bruise" = 20, "small bruise" = 10, "tiny bruise" = 5)
	max_bleeding_stage = 3 //only large bruise and above can bleed.
	autoheal_cutoff = 30
	damage_type = BRUISE

/** BURNS **/
/datum/wound/burn
	max_bleeding_stage = FALSE
/datum/wound/burn/bleeding()
	return FALSE

/datum/wound/burn/moderate
	stages = list("ripped burn" = 10, "moderate burn" = 5, "healing moderate burn" = 2, "fresh skin" = FALSE)
	damage_type = BURN

/datum/wound/burn/large
	stages = list("ripped large burn" = 20, "large burn" = 15, "healing large burn" = 5, "fresh skin" = FALSE)
	damage_type = BURN

/datum/wound/burn/severe
	stages = list("ripped severe burn" = 35, "severe burn" = 30, "healing severe burn" = 10, "burn scar" = FALSE)
	damage_type = BURN

/datum/wound/burn/deep
	stages = list("ripped deep burn" = 45, "deep burn" = 40, "healing deep burn" = 15,  "large burn scar" = FALSE)
	damage_type = BURN

/datum/wound/burn/carbonised
	stages = list("carbonised area" = 50, "healing carbonised area" = 20, "massive burn scar" = FALSE)
	damage_type = BURN

/** INTERNAL BLEEDING **/
/datum/wound/internal_bleeding
	internal = TRUE
	stages = list("severed artery" = 30, "cut artery" = 20, "damaged artery" = 10, "bruised artery" = 5)
	autoheal_cutoff = 5
	max_bleeding_stage = 4	//all stages bleed. It's called internal bleeding after all.

/** EXTERNAL ORGAN LOSS **/
/datum/wound/lost_limb
	var/lost_limb_slot = null // Historical wounds have no identifiable slot.

/datum/wound/lost_limb/New(var/obj/item/organ/external/lost_limb, var/losstype, var/clean, var/restore_shell = FALSE)
	// Load_Entry registers this shell before decoding the saved organ/wound
	// cycle. Its saved stages and injury state replace these
	// neutral base values; ordinary amputations still require their limb.
	if(restore_shell)
		return ..(0)
	var/damage_amt = lost_limb.max_damage
	lost_limb_slot = lost_limb.limb_name
	if (clean) damage_amt /= 2

	switch(losstype)
		if (DROPLIMB_EDGE, DROPLIMB_BLUNT)
			damage_type = CUT
			max_bleeding_stage = 3 //clotted stump and above can bleed.
			stages = list(
				"ripped stump" = damage_amt*1.3,
				"bloody stump" = damage_amt,
				"clotted stump" = damage_amt*0.5,
				"scarred stump" = FALSE
				)
		if (DROPLIMB_BURN)
			damage_type = BURN
			stages = list(
				"ripped charred stump" = damage_amt*1.3,
				"charred stump" = damage_amt,
				"scarred stump" = damage_amt*0.5,
				"scarred stump" = FALSE
				)

	..(damage_amt)

/// Checks a restored lost-limb wound has its stage data and rebuilds cached state.
/datum/wound/lost_limb/proc/validate_restored_state()
	// Missing dynamic stage tables cannot be reconstructed from subtype defaults.
	// Reject incomplete historical data rather than silently healing the injury.
	if(!islist(stages) || !stages.len)
		throw EXCEPTION("Saved lost-limb wound is missing its stage table")
	// These caches are tmp and are never imported. Rebuild them from the
	// saved table without recalculating the injury or its current stage.
	desc_list = list()
	damage_list = list()
	for(var/i = 1, i <= stages.len, i++)
		var/stage = stages[i]
		if(!istext(stage) || !length(stage) || !isnum(stages[stage]) || stages[stage] < 0)
			throw EXCEPTION("Saved lost-limb wound has a malformed stage table")
		desc_list += stage
		damage_list += stages[stage]
	if(!isnum(current_stage) || current_stage != round(current_stage) || current_stage < 1 || current_stage > stages.len || !isnum(amount) || amount <= 0)
		throw EXCEPTION("Saved lost-limb wound has an invalid stage or amount")
	if(desc != desc_list[current_stage] || min_damage != damage_list[current_stage])
		throw EXCEPTION("Saved lost-limb wound has inconsistent current stage")
	return TRUE

/datum/wound/lost_limb/can_merge(var/datum/wound/other)
	return FALSE //cannot be merged
