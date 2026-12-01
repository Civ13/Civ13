/****************************************************
				EXTERNAL ORGANS
****************************************************/

//These control the damage thresholds for the various ways of removing limbs
//Numbers below 1.0 = more damage required
#define DROPLIMB_THRESHOLD_DESTROY 0.95
#define DROPLIMB_THRESHOLD_EDGE 1
#define DROPLIMB_THRESHOLD_TEAROFF 0.9

// new min_broken_damage, max_damage values based off of damage values defines
// in __projectiles.dm

/obj/item/organ/external
	name = "external"
	// Objects stuck in this organ by a hit, as opposed to surgical cavity implants (#6300).
	var/tmp/list/embedded_items
	min_broken_damage = 70
	max_damage = 0
	dir = SOUTH
	organ_tag = "limb"

	var/nationality = null

	// Appearance vars.
	var/icon_name = null
	var/body_part = null
	var/icon_position = FALSE
	var/model
	var/damage_state = "00"
	var/brute_dam = FALSE //sum of blunt, pierce and cut damage
	var/burn_dam = FALSE
	var/blunt_dam = FALSE // not sharp and not edged. More likely to break bones. Won't bleed.
	var/last_dam = -1
	var/icon/mob_icon
//	var/gendered_icon = FALSE
	var/limb_name
	var/disfigured = FALSE
	var/cannot_amputate
	var/cannot_break
	var/s_tone
	var/list/s_col
	var/list/h_col

	// Wound and structural data.
	var/list/wounds = list()
	var/number_wounds = FALSE 			// cache the number of wounds, which is NOT wounds.len!
	var/perma_injury = FALSE
	var/obj/item/organ/external/parent
	var/list/obj/item/organ/external/children
	var/list/internal_organs = list() 	// Internal organs of this body part
	var/broken_description
	var/open = FALSE
	var/incision_clamped = FALSE	// bleeders of the open incision are clamped until it closes (issue 6979)
	var/stage = FALSE
	var/cavity = FALSE
	var/sabotaged = FALSE 				// If a prosthetic limb is emagged, it will detonate when it fails.
	var/list/implants = list()
	var/wound_update_accuracy = TRUE 	// how often wounds should be updated, a higher number means less often
	var/joint = "joint"   				// Descriptive string used in dislocation.
	var/amputation_point  				// Descriptive string used in amputation.
	var/dislocated = FALSE				// If you target a joint, you can dislocate the limb, causing temporary damage to the organ.

	// Joint/state stuff.
	var/can_grasp 						//It would be more appropriate if these two were named "affects_grasp" and "affects_stand" at this point
	var/pain = FALSE
	var/fracturetimer = 0
	var/artery_name = "artery"		 	// Flavour text for carotid artery, aorta, etc.
	var/arterial_bleed_severity = 2		// Multiplier for bleeding in a limb.
	var/tourniquet = FALSE				// A tourniquet is tightened on this limb.
	var/tourniquet_ticks = 0			// Life ticks the tourniquet has been on (not world.time, so it survives saves).
	var/tourniquet_makeshift = 0		// Rope or twine: Life ticks until it slips loose (0 = a proper tourniquet).
	var/splint_type = null			// Item subtype consumed when this limb was splinted.
	var/fracture_heal_ticks = 0			// Life ticks of splinted healing toward a mended fracture.
	var/prosthesis = FALSE
	var/prosthesis_type = "none"
	var/pain_disability_threshold
	var/atom/movable/applied_pressure
	var/burn_ratio = 0
	var/brute_ratio = 0
	var/encased

/obj/item/organ/external/New()
	..()
	if(isnull(pain_disability_threshold))
		pain_disability_threshold = (max_damage * 0.75)

/obj/item/organ/external/Destroy()
	if (parent && parent.children)
		parent.children -= src

	if (children)
		for (var/obj/item/organ/external/C in children)
			qdel(C)

	if (internal_organs)
		for (var/obj/item/organ/O in internal_organs)
			qdel(O)
	applied_pressure = null
	return ..()

/obj/item/organ/external/emp_act(severity)
	switch (severity)
		if (1)
			take_damage(10)
		if (2)
			take_damage(5)
		if (3)
			take_damage(1)

/obj/item/organ/external/attack_self(var/mob/user)
	if (!contents.len)
		return ..()
	var/list/removable_objects = list()
	for (var/obj/item/organ/external/E in (contents + src))
		if (!istype(E))
			continue
		for (var/obj/item/I in E.contents)
			if (istype(I,/obj/item/organ))
				continue
			removable_objects |= I
	if (removable_objects.len)
		var/obj/item/I = pick(removable_objects)
		I.loc = get_turf(user) //just in case something was embedded that is not an item
		if (istype(I))
			if (!(user.l_hand && user.r_hand))
				user.put_in_hands(I)
		user.visible_message("<span class='danger'>\The [user] rips \the [I] out of \the [src]!</span>")
		return //no eating the limb until everything's been removed
	return ..()

/obj/item/organ/external/examine()
	..()
	if (in_range(usr, src) || isghost(usr))
		for (var/obj/item/I in contents)
			if (istype(I, /obj/item/organ))
				continue
			to_chat(usr, "<span class='danger'>There is \a [I] sticking out of it.</span>")
	return

/obj/item/organ/external/attackby(obj/item/weapon/W as obj, mob/user as mob)
	switch(stage)
		if (0)
			if (istype(W,/obj/item/weapon/surgery/scalpel))
				user.visible_message("<span class='danger'><b>[user]</b> cuts [src] open with [W]!</span>")
				stage++
				return
		if (1)
			if (istype(W,/obj/item/weapon/surgery/retractor))
				user.visible_message("<span class='danger'><b>[user]</b> cracks [src] open like an egg with [W]!</span>")
				stage++
				return
		if (2)
			if (istype(W,/obj/item/weapon/surgery/hemostat))
				if (contents.len)
					var/obj/item/removing = pick(contents)
					removing.loc = get_turf(user.loc)
					if (!(user.l_hand && user.r_hand))
						user.put_in_hands(removing)
					user.visible_message("<span class='danger'><b>[user]</b> extracts [removing] from [src] with [W]!</span>")
				else
					user.visible_message("<span class='danger'><b>[user]</b> fishes around fruitlessly in [src] with [W].</span>")
				return
	..()

/// Returns TRUE when this limb or any parent limb is dislocated.
/obj/item/organ/external/proc/is_dislocated()
	if (dislocated > 0)
		return TRUE
	if (parent)
		return parent.is_dislocated()
	return FALSE

/// Dislocates this limb, with primary marking it as the main dislocation rather than a spillover.
/obj/item/organ/external/proc/dislocate(var/primary)
	if (dislocated == -1)
		return
	if (primary)
		dislocated = 2
	else
		dislocated = 1
	if (owner)
		owner.verbs |= /mob/living/human/proc/undislocate
	if (children && children.len)
		for (var/obj/item/organ/external/child in children)
			child.dislocate()

/// Relocates this limb and any dislocated child limbs.
/obj/item/organ/external/proc/undislocate()
	if (dislocated != -1)
		dislocated = 0
	if (children && children.len)
		for (var/obj/item/organ/external/child in children)
			if (child.dislocated == TRUE)
				child.undislocate()
	if (owner)
		owner.shock_stage += 20
		for (var/obj/item/organ/external/limb in owner.organs)
			if (limb.dislocated == 2)
				return
		owner.verbs -= /mob/living/human/proc/undislocate

/obj/item/organ/external/update_health()
	damage = min(max_damage, (brute_dam + burn_dam))
	pain = min(max_damage, (brute_dam + burn_dam))
	if (damage > max_damage)
		if (prob(damage - max_damage))
			droplimb(0,DROPLIMB_EDGE)
			for(var/mob/living/human/NB in view(6,src))
				if (!NB.orc)
					NB.adjust_mood(-(10), "seeing someone maimed")
	return


/obj/item/organ/external/New(var/mob/living/human/holder)
	..(holder, FALSE)
	if (owner)
		replaced(owner)
		sync_colour_to_human(owner)
	spawn(1)
		// Native save hydration can yield before the owner/species links are ready.
		if (!QDELETED(src) && owner && owner.species && species && owner.body_build)
			get_icon()

/obj/item/organ/external/replaced(var/mob/living/human/target)
	owner = target
	forceMove(owner)
	if (istype(owner))
		owner.organs_by_name[limb_name] = src
		owner.organs |= src
		for (var/obj/item/organ/organ in src)
			organ.replaced(owner,src)

	if (parent_organ)
		parent = owner.organs_by_name[parent_organ]
		if (parent)
			if (!parent.children)
				parent.children = list()
			parent.children.Add(src)
			parent.clear_grafted_limb_wound(limb_name)
			parent.update_damages()
	if (istype(owner))
		owner.refresh_held_items()


/****************************************************
			   DAMAGE PROCS
****************************************************/

// Set for the instant of an animal bite that should wound without breaking bone (tactical_ai.dm).
/mob/living/human
	var/tmp/bite_fracture_guard = 0

/// Returns TRUE when the limb can still take additional_damage without exceeding its maximum, or is vital.
/obj/item/organ/external/proc/is_damageable(var/additional_damage = FALSE)
	return (vital || brute_dam + burn_dam + additional_damage <= max_damage)


/obj/item/organ/external/take_damage(brute, burn, sharp, edge, used_weapon = null, silent = 0)
	if (owner && owner.offline_sleep_protected())
		return 0
	brute = round(brute * species.brute_mod, 0.1)
	burn = round(burn * species.burn_mod, 0.1)
	if((brute <= 0) && (burn <= 0))
		return 0

	/*
	if(used_weapon)
		add_autopsy_data("[used_weapon]", brute + burn)
	*/

	var/can_cut = (prob(brute*2) || sharp)
	var/spillover = 0
	var/pure_brute = brute
	var/pure_burn = burn
	if(!is_damageable(brute + burn))
		spillover =  brute_dam + burn_dam + brute - max_damage
		if(spillover > 0)
			brute -= spillover
		else
			spillover = brute_dam + burn_dam + brute + burn - max_damage
			if(spillover > 0)
				burn -= spillover
	
	owner.updatehealth() //droplimb will call updatehealth() again if it does end up being called
	//If limb took enough damage, try to cut or tear it off
	if(owner && loc == owner && !is_stump() && !cannot_amputate && config.limbs_can_break)
		var/edge_eligible = FALSE
		if(edge) // Check if the w_class is higher than our limb, so we don't cut off a limb with say, a scalpel
			if(istype(used_weapon,/obj/item))
				var/obj/item/W = used_weapon
				if(W.w_class >= w_class)
					edge_eligible = TRUE
			else
				edge_eligible = TRUE
		if (!(istype(used_weapon, /obj/item/projectile)))
			if (attempt_dismemberment(pure_brute, pure_burn, edge_eligible, used_weapon, spillover, (brute+burn>=max_damage*2)))
				for(var/mob/living/human/NB in view(6,src))
					if (!NB.orc)
						NB.adjust_mood(-(10), "seeing someone maimed")
				return

	// High brute damage or sharp objects may damage internal organs
	if(internal_organs?.len)
		var/internal_damage = pure_brute
		damage_internal_organs(internal_damage, sharp, edge)

	if(status & ORGAN_BROKEN && brute)
		jostle_bone(brute)
		if(can_feel_pain() && prob(40))
			//getting hit on broken hand hurts
			owner.emote("scream")
	//if the damage from this event is high enough OR the accumulated blunt damage is high enough
	if((brute >= min_broken_damage || (brute >= ceil(min_broken_damage * 0.5) && prob(blunt_dam))) && !(owner && owner.bite_fracture_guard > world.time)) //blunt damage is gud at fracturing
		if (istype(used_weapon, /obj/item/projectile))
			if (prob(35))
				fracture()
		else
			fracture()

	// If the limbs can break, make sure we don't exceed the maximum damage a limb can take before breaking
	// Non-vital organs are limited to max_damage. You can't kill someone by bludeonging their arm all the way to 200 -- you can
	// push them faster into paincrit though, as the additional damage is converted into shock.
	var/datum/wound/created_wound

	if(brute)
		var/to_create = BRUISE
		if(can_cut)
			//need to check sharp again here so that blunt damage that was strong enough to break skin doesn't give puncture wounds
			if(sharp && !edge)
				to_create = PIERCE
			else
				to_create = CUT
		created_wound = createwound(to_create, brute)

	if(burn)
		createwound(BURN, burn)

	/*
	//Initial pain spike
	add_pain(0.6*burn + 0.4*brute)
	*/

	//Disturb treated burns
	if(brute > 5)
		var/disturbed = 0
		for(var/datum/wound/burn/W in wounds)
			if((W.disinfected || W.salved) && prob((brute + W.damage)/2))
				W.disinfected = 0
				W.salved = 0
				disturbed += W.damage
		if(disturbed)
			to_chat(owner, SPAN_WARNING("Ow! Your burns were disturbed."))
			add_pain(0.5*disturbed)

	//If there are still hurties to dispense
	if (spillover)
		owner.shock_stage += spillover * config.organ_damage_spillover_multiplier

	// sync the organ's damage with its wounds
	update_damages()
	owner.updatehealth()

	if(owner && update_damstate())
		owner.UpdateDamageIcon()

	return created_wound

/// Spreads damage_amt from a hit to the internal organs inside this limb, depending on sharpness and edge.
/obj/item/organ/external/proc/damage_internal_organs(damage_amt = 0, sharp = FALSE, edge = FALSE)
	var/cur_damage = brute_dam

	var/organ_damage_threshold = 10
	if(sharp)
		if(edge)
			organ_damage_threshold *= 0.75
		else
			organ_damage_threshold *= 0.5
	//the bodypart needs to be a tiny bit beat up to cause organ damage
	var/bodypart_damage_minimum = ceil(max_damage * 0.15)
	//more damage, higher chance to damage organs
	var/organ_damage_prob = 30 * damage_amt/organ_damage_threshold
	//ribs protect
	if(encased && !(status & ORGAN_BROKEN))
		organ_damage_prob *= 0.5
	//if all goes well...
	if((cur_damage + damage_amt >= bodypart_damage_minimum || damage_amt >= organ_damage_threshold) && prob(organ_damage_prob))
		//damage one internal organ based on size
		var/list/victims = list()
		for(var/obj/item/organ/I in internal_organs)
			if(I.damage < I.max_damage)
				victims[I] = I.relative_size
		if(!victims.len)
			return FALSE
		var/obj/item/organ/victim = pickweight(victims)
		if(victim)
			if(istype(victim, /obj/item/organ/brain))
				victim.take_damage(damage_amt)
			else
				victim.take_damage(damage_amt*0.5)

/// Heals brute and burn damage on the limb and its wounds, optionally including internal damage. Awards healer for treating others.
/obj/item/organ/external/proc/heal_damage(brute, burn, internal = FALSE, robo_repair = FALSE, var/mob/living/human/healer = null)

	if (healer && healer != owner)
		healer.awards["medic"]+=(brute+burn)
		owner.awards["wounded"]+=(brute+burn)

	//Heal damage on the individual wounds
	for (var/datum/wound/W in wounds)
		if (brute == 0 && burn == 0)
			break

		// heal brute damage
		if (W.damage_type == BURN)
			burn = W.heal_damage(burn)
		else
			brute = W.heal_damage(brute)

	if (internal)
		status &= ~ORGAN_BROKEN
		perma_injury = FALSE

	/*if ((brute || burn) && children && children.len && (owner.species.flags & REGENERATES_LIMBS))
		var/obj/item/organ/external/stump/S = locate() in children
		if (S)
			to_chat(world, "Extra healing to go around ([brute+burn]) and [owner] needs a replacement limb."*/

	//Sync the organ's damage with its wounds
	update_damages()
	owner.updatehealth()

	return update_damstate()

/*
This function completely restores a damaged organ to perfect condition.
*/
/obj/item/organ/external/rejuvenate()
	damage_state = "00"
	status = FALSE
	clear_splint()
	tourniquet = FALSE
	tourniquet_ticks = 0
	tourniquet_makeshift = 0
	fracture_heal_ticks = 0
	perma_injury = FALSE
	brute_dam = FALSE
	burn_dam = FALSE
	germ_level = FALSE
	pain = FALSE
	for(var/datum/wound/wound in wounds)
		if (wound.embedded_objects)
			wound.embedded_objects.Cut()
	wounds.Cut()
	number_wounds = FALSE

	// handle internal organs
	for (var/obj/item/organ/current_organ in internal_organs)
		current_organ.rejuvenate()

	// remove embedded objects and drop them on the floor
	for (var/obj/implanted_object in implants)
	/*	if (!istype(implanted_object,/obj/item/weapon/implant))*/	// We don't want to remove REAL implants. Just shrapnel etc.
		implanted_object.loc = owner.loc
		implants -= implanted_object

	owner.updatehealth()


/// Creates or enlarges a wound of the given type for damage, possibly causing an internal wound.
/obj/item/organ/external/proc/createwound(var/type = CUT, var/damage)
	if (damage == FALSE) return

	//moved this before the open_wound check so that having many small wounds for example doesn't somehow protect you from taking internal damage (because of the return)
	//Possibly trigger an internal wound, too.
	var/local_damage = brute_dam + burn_dam + damage
	if (damage > 15 && type == PIERCE && local_damage > 30 && prob(damage*0.8))
		var/datum/wound/internal_bleeding/I = new (min(damage - 17, 12), src)
		wounds += I
		owner.custom_pain("You feel something rip in your [name]!", 120)

	// first check whether we can widen an existing wound
	if (wounds.len > 0 && prob(max(50+(number_wounds-1)*10,90)))
		if ((type == CUT || type == BRUISE) && damage >= 5)
			//we need to make sure that the wound we are going to worsen is compatible with the type of damage...
			var/list/compatible_wounds = list()
			for (var/datum/wound/W in wounds)
				if (W.can_worsen(type, damage))
					compatible_wounds += W

			if (compatible_wounds.len)
				var/datum/wound/W = pick(compatible_wounds)
				W.open_wound(damage)
				return

	//Creating wound
	var/wound_type = get_wound_type(type, damage)

	if (wound_type)
		var/datum/wound/W = new wound_type(damage, src)

		//Check whether we can add the wound to an existing wound
		for (var/datum/wound/other in wounds)
			if (other.can_merge(W))
				other.merge_wound(W)
				W = null // to signify that the wound was added
				break
		if (W)
			wounds += W

/****************************************************
			   PROCESSING & UPDATING
****************************************************/

//external organs handle brokenness a bit differently when it comes to damage. Instead brute_dam is checked inside process()
//this also ensures that an external organ cannot be "broken" without broken_description being set.
/obj/item/organ/external/is_broken()
	return ((status & ORGAN_CUT_AWAY) || ((status & ORGAN_BROKEN) && !is_held_still()))

// A splint, or the owner's own free hand holding the limb, keeps a break still.
/// Returns TRUE when the limb is splinted or braced by a hand.
/obj/item/organ/external/proc/is_held_still()
	return (status & ORGAN_SPLINTED) || hand_braced()

/// Returns TRUE when the owner is bracing or pressing this limb with a free hand.
/obj/item/organ/external/proc/hand_braced()
	if (!owner)
		return FALSE
	for (var/which_hand in list("l_hand", "r_hand"))
		if (owner.self_brace_hand_limb(which_hand) == src || owner.self_pressure_hand_limb(which_hand) == src)
			if (owner.self_hand_free(which_hand))
				return TRUE
	return FALSE

//Determines if we even need to process this organ.
/// Returns TRUE when the limb has a status or damage that needs processing each tick.
/obj/item/organ/external/proc/need_process()
	if (status & (ORGAN_CUT_AWAY|ORGAN_BLEEDING|ORGAN_BROKEN|ORGAN_DESTROYED|ORGAN_SPLINTED|ORGAN_DEAD|ORGAN_MUTATED))
		return TRUE
	if (brute_dam || burn_dam)
		return TRUE
	if (last_dam != brute_dam + burn_dam) // Process when we are fully healed up.
		last_dam = brute_dam + burn_dam
		return TRUE
	else
		last_dam = brute_dam + burn_dam
	if (germ_level)
		return TRUE
	if (tourniquet)
		return TRUE
	return FALSE

/obj/item/organ/external/process()
	if (owner)
		//Dismemberment
		//if (parent && parent.is_stump()) //should never happen
		//	warning("\The [src] ([type]) belonging to [owner] ([owner.type]) was attached to a stump")
		//	remove()
		//	return

		// Process wounds, doing healing etc. Only do this every few ticks to save processing power
		if (owner.life_tick % wound_update_accuracy == FALSE)
			update_wounds()

		//Chem traces slowly vanish
		if (owner.life_tick % 10 == FALSE)
			for (var/chemID in trace_chemicals)
				trace_chemicals[chemID] = trace_chemicals[chemID] - 1
				if (trace_chemicals[chemID] <= 0)
					trace_chemicals.Remove(chemID)

		if (!(status & ORGAN_BROKEN))
			perma_injury = FALSE

		handle_tourniquet()
		handle_fracture_healing()

		//Infections
		update_germs()
	else
		..()

//Updating germ levels. Handles organ germ levels and necrosis.
/*
The INFECTION_LEVEL values defined in setup.dm control the time it takes to reach the different
infection levels. Since infection growth is exponential, you can adjust the time it takes to get
from one germ_level to another using the rough formula:

desired_germ_level = initial_germ_level*e^(desired_time_in_seconds/1000)

So if I wanted it to take an average of 15 minutes to get from level one (100) to level two
I would set INFECTION_LEVEL_TWO to 100*e^(15*60/1000) = 245. Note that this is the average time,
the actual time is dependent on RNG.

INFECTION_LEVEL_ONE		below this germ level nothing happens, and the infection doesn't grow
INFECTION_LEVEL_TWO		above this germ level the infection will start to spread to internal and adjacent organs
INFECTION_LEVEL_THREE	above this germ level the player will take additional toxin damage per second, and will die in minutes without
						antitox. also, above this germ level you will need to overdose on penicillin to reduce the germ_level.

Note that amputating the affected organ does in fact remove the infection from the player's body.
*/
/// Updates germ levels on the limb unless the owner is too cold, syncing with wounds.
/obj/item/organ/external/proc/update_germs()

	if (owner.bodytemperature >= 170)	//cryo stops germs from moving and doing their bad stuffs
		//** Syncing germ levels with external wounds
		handle_germ_sync()

		//** Handle antibiotics and curing infections
		handle_antibiotics()

		//** Handle the effects of infections
		handle_germ_effects()

/// Syncs germ levels between the owner, the limb and its wounds, applying antibiotic effects.
/obj/item/organ/external/proc/handle_germ_sync()
	var/antibiotics = owner.get_antibiotic_dose()
	for (var/datum/wound/W in wounds)
		//Open wounds can become infected
		if (owner.germ_level > W.germ_level && W.infection_check())
			W.germ_level+=0.5

	if (antibiotics < 5)
		for (var/datum/wound/W in wounds)
			//Infected wounds raise the organ's germ level
			if (W.germ_level > germ_level)
				germ_level+=0.5
				break	//limit increase to a maximum of one per second

/obj/item/organ/external/handle_germ_effects()

	if (germ_level < INFECTION_LEVEL_TWO)
		return ..()

	var/antibiotics = owner.get_antibiotic_dose()

	if (germ_level >= INFECTION_LEVEL_TWO)
		//spread the infection to internal organs
		var/obj/item/organ/target_organ = null	//make internal organs become infected one at a time instead of all at once
		for (var/obj/item/organ/I in internal_organs)
			if (I.germ_level > 0 && I.germ_level < min(germ_level, INFECTION_LEVEL_TWO))	//once the organ reaches whatever we can give it, or level two, switch to a different one
				if (!target_organ || I.germ_level > target_organ.germ_level)	//choose the organ with the highest germ_level
					target_organ = I

		if (!target_organ)
			//figure out which organs we can spread germs to and pick one at random
			var/list/candidate_organs = list()
			for (var/obj/item/organ/I in internal_organs)
				if (I.germ_level < germ_level)
					candidate_organs |= I
			if (candidate_organs.len)
				target_organ = pick(candidate_organs)

		if (target_organ)
			target_organ.germ_level+=0.5

		//spread the infection to child and parent organs
		if (children)
			for (var/obj/item/organ/external/child in children)
				if (child.germ_level < germ_level)
					if (child.germ_level < INFECTION_LEVEL_ONE*2 || prob(30))
						child.germ_level+=0.5

		if (parent)
			if (parent.germ_level < germ_level)
				if (parent.germ_level < INFECTION_LEVEL_ONE*2 || prob(30))
					parent.germ_level+=0.5

	if (germ_level >= INFECTION_LEVEL_THREE && antibiotics < 30)	//overdosing is necessary to stop severe infections
		if (!(status & ORGAN_DEAD))
			status |= ORGAN_DEAD
			to_chat(owner, "<span class='notice'>You can't feel your [name] anymore...</span>")
			owner.update_body(1)

		germ_level+=0.5
		owner.adjustToxLoss(1)

//Updating wounds. Handles wound natural I had some free spachealing, internal bleedings and infections
/// Removes healed wounds and merges or updates the limb's remaining wounds.
/obj/item/organ/external/proc/update_wounds()

	for (var/datum/wound/W in wounds)
		// wounds can disappear after 10 minutes at the earliest
		if (W.damage <= 0 && W.created + 10 * 10 * 60 <= world.time)
			wounds -= W
			continue
			// let the GC handle the deletion of the wound

		// Internal wounds get worse over time. Low temperatures (cryo) stop them.
		if (W.internal && W.damage > 0 && owner.bodytemperature >= 170)
			var/adrenaline = owner.reagents.get_reagent_amount("adrenaline")
			if (!(W.can_autoheal() || (adrenaline)))	//adrenaline stops internal wounds from growing bigger with time, unless it is so small that it is already healing
				W.open_wound(0.1 * wound_update_accuracy)
			var/blooddrop = W.damage/40
			if (applied_pressure)
				blooddrop *= 0.3
			owner.vessel.remove_reagent("blood", wound_update_accuracy * blooddrop) //line should possibly be moved to handle_blood, so all the bleeding stuff is in one place.
			if (prob(1 * wound_update_accuracy))
				owner.custom_pain("You feel a stabbing pain in your [name]!", min(60, W.damage))

		// slow healing
		var/heal_amt = FALSE

		// if damage >= 50 AFTER treatment then it's probably too severe to heal within the timeframe of a round.
		if (W.can_autoheal() && W.wound_damage() < 50)
			heal_amt += 0.5

		//salved wounds heal faster
		if (W.salved)
			heal_amt *= 1.2
		//we only update wounds once in [wound_update_accuracy] ticks so have to emulate realtime
		heal_amt *= wound_update_accuracy
		//configurable regen speed woo, no-regen hardcore or instaheal hugbox, choose your destiny
		heal_amt *= config.organ_regeneration_multiplier
		// amount of healing is spread over all the wounds
		heal_amt /= (wounds.len + 1)
		// making it look prettier on scanners
		heal_amt = round(heal_amt,0.1)
		W.heal_damage(heal_amt)

		// Salving also helps against infection
		if (W.germ_level > 0 && W.salved && prob(2))
			W.disinfected = TRUE
			W.germ_level = FALSE

	// sync the organ's damage with its wounds
	update_damages()
	if (update_damstate())
		owner.UpdateDamageIcon(1)

//Updates brute_damn and burn_damn from wound damages. Updates BLEEDING status.
/// Recalculates brute and burn damage, wound counts and bleeding status from the limb's wounds.
/obj/item/organ/external/proc/update_damages()

	number_wounds = 0
	brute_dam = 0
	burn_dam = 0
	status &= ~ORGAN_BLEEDING
	var/clamped = FALSE

	var/mob/living/human/H
	if (istype(owner,/mob/living/human))
		H = owner

	//update damage counts
	for (var/datum/wound/W in wounds)
		if (!W.internal) //so IB doesn't count towards crit/paincrit
			switch(W.damage_type)
				if (BURN)
					burn_dam += W.damage
				if (PIERCE)
					brute_dam += W.damage
				if (CUT)
					brute_dam += W.damage
				if (BRUISE)
					brute_dam += W.damage
					blunt_dam += W.damage
		if (W.bleeding() && (H && !(H.species.flags & NO_BLOOD)))
			W.bleed_timer--
			status |= ORGAN_BLEEDING

		clamped |= W.clamped

		number_wounds += W.amount

	// A closed incision forgets its clamps; an open one keeps them after its wound heals away.
	if (!open)
		incision_clamped = FALSE
	clamped |= incision_clamped

	//things tend to bleed if they are CUT OPEN
	if (open && !clamped && (H && !(H.species.flags & NO_BLOOD)))
		status |= ORGAN_BLEEDING

	if (!(brute_dam+burn_dam) || !number_wounds)
		disfigured = FALSE

	damage = brute_dam + burn_dam

	update_damage_ratios()

//Returns TRUE if damage_state changed
/// Refreshes the damage state text. Returns TRUE when it changed.
/obj/item/organ/external/proc/update_damstate()
	var/n_is = damage_state_text()
	if (n_is != damage_state)
		damage_state = n_is
		return TRUE
	return FALSE

// new damage icon system
// returns just the brute/burn damage code
/// Returns the text key describing the limb's brute and burn damage level, used for icons.
/obj/item/organ/external/proc/damage_state_text()

	var/tburn = FALSE
	var/tbrute = FALSE

	if (burn_dam ==0)
		tburn =0
	else if (burn_dam < (max_damage * 0.25 / 2))
		tburn = TRUE
	else if (burn_dam < (max_damage * 0.75 / 2))
		tburn = 2
	else
		tburn = 3

	if (brute_dam == FALSE)
		tbrute = FALSE
	else if (brute_dam < (max_damage * 0.25 / 2))
		tbrute = TRUE
	else if (brute_dam < (max_damage * 0.75 / 2))
		tbrute = 2
	else
		tbrute = 3
	return "[tbrute][tburn]"

/****************************************************
			   DISMEMBERMENT
****************************************************/

//Handles dismemberment
/// Severs the limb from the owner. Clean avoids gore, disintegrate sets the manner of loss, ignore_children skips attached limbs.
/obj/item/organ/external/proc/droplimb(var/clean, var/disintegrate = DROPLIMB_EDGE, var/ignore_children = null)

	if (cannot_amputate || !owner)
		return
	if (owner.offline_sleep_protected())
		return

	switch(disintegrate)
		if (DROPLIMB_EDGE)
			if (!clean)
				var/gore_sound = "ripping tendons and flesh"
				owner.visible_message(
					"<span class='danger'>\The [owner]'s [name] flies off in an arc!</span>",\
					"<span class='moderate'><b>Your [name] goes flying off!</b></span>",\
					"<span class='danger'>You hear a terrible sound of [gore_sound].</span>")
			playsound(owner, 'sound/effects/gore/severed.ogg', 100, FALSE) // Play the sound whether or not it's being amputated cleanly. Because I ilke that sound.
		if (DROPLIMB_BURN)
			var/gore = " of burning flesh"
			owner.visible_message(
				"<span class='danger'>\The [owner]'s [name] flashes away into ashes!</span>",\
				"<span class='moderate'><b>Your [name] flashes away into ashes!</b></span>",\
				"<span class='danger'>You hear a crackling sound[gore].</span>")
		if (DROPLIMB_BLUNT)
			if (!istype(src, /obj/item/organ/external/head))
				var/gore = " in a shower of gore"
				var/gore_sound = "sickening splatter of gore"
				owner.visible_message(
					"<span class='danger'>\The [owner]'s [name] explodes[gore]!</span>",\
					"<span class='moderate'><b>Your [name] explodes[gore]!</b></span>",\
					"<span class='danger'>You hear the [gore_sound].</span>")
				playsound(owner, "chop", 100 , FALSE) //Splat.
			else
				owner.death()
				playsound(owner, "chop", 100 , FALSE) //Splat.

	var/mob/living/human/victim = owner //Keep a reference for post-removed().
	var/obj/item/organ/external/parent_organ = parent

	var/use_flesh_colour = species.get_flesh_colour(owner)
	var/use_blood_colour = species.get_blood_colour(owner)

	removed(null, ignore_children)
	add_pain(60)
	if(!clean)
		victim.shock_stage += min_broken_damage

	if (parent_organ)
		var/datum/wound/lost_limb/W = new (src, disintegrate, clean)
		if(clean)
			parent_organ.wounds |= W
			parent_organ.update_damages()
		else
			var/obj/item/organ/external/stump/stump = new (victim, FALSE, src)
			stump.name = "stump of \a [name]"
			stump.artery_name = "mangled [artery_name]"
			stump.arterial_bleed_severity = arterial_bleed_severity
			stump.wounds |= W
			victim.organs |= stump
			if(disintegrate != DROPLIMB_BURN)
				stump.sever_artery()
			stump.update_damages()
	if (istype(victim))
		victim.refresh_held_items()
	spawn(1)
		victim.updatehealth()
		victim.UpdateDamageIcon()
		victim.regenerate_appearance()
		dir = 2

	victim.instadeath_check()
	switch(disintegrate)
		if (DROPLIMB_EDGE)
			compile_icon()
			add_blood(victim)
			var/matrix/M = matrix()
			M.Turn(rand(180))
			transform = M
			if (!clean)
				// Throw limb around.
				if (src && istype(loc,/turf))
					throw_at(get_edge_target_turf(src,pick(alldirs)),rand(1,3),30)
				dir = 2
		if (DROPLIMB_BURN)
			new /obj/effect/decal/cleanable/ash(get_turf(victim))
			for (var/obj/item/I in src)
				if (I.w_class > ITEM_SIZE_SMALL && !istype(I,/obj/item/organ))
					I.loc = get_turf(src)
			qdel(src)
		if (DROPLIMB_BLUNT)
			var/obj/effect/decal/cleanable/blood/gibs/gore = new victim.species.single_gib_type(get_turf(victim))
			if(species)
				gore.fleshcolor = use_flesh_colour
				gore.basecolor =  use_blood_colour
				gore.update_icon()

			gore.throw_at(get_edge_target_turf(src,pick(alldirs)),rand(1,3),30)

			for (var/obj/item/organ/I in internal_organs)
				I.removed()
				if (istype(loc,/turf))
					I.throw_at(get_edge_target_turf(src,pick(alldirs)),rand(1,3),30)

			for (var/obj/item/I in src)
				I.loc = get_turf(src)
				I.throw_at(get_edge_target_turf(src,pick(alldirs)),rand(1,3),30)

			qdel(src)

/****************************************************
			   HELPERS
****************************************************/

/// Clears the amputation wound belonging to a grafted limb in the given slot.
/obj/item/organ/external/proc/clear_grafted_limb_wound(slot)
	// The chest (arms) and groin (legs) each hold multiple amputation wounds.
	// Older unlabelled wounds cannot be safely attributed to either side.
	if (!istext(slot) || !length(slot))
		return
	for (var/datum/wound/lost_limb/W in wounds)
		if (W.lost_limb_slot != slot)
			continue
		wounds -= W
		qdel(W)
		break

/// Updates the brute and burn damage ratios relative to the limb's maximum damage.
/obj/item/organ/external/proc/update_damage_ratios()
	var/limb_loss_threshold = max_damage
	brute_ratio = brute_dam / (limb_loss_threshold * 2)
	burn_ratio = burn_dam / (limb_loss_threshold * 2)

/// Returns TRUE when this limb is a stump. FALSE by default.
/obj/item/organ/external/proc/is_stump()
	return FALSE

/// Removes handcuffs from the holder (default the owner) if they are restraining this limb.
/obj/item/organ/external/proc/release_restraints(var/mob/living/human/holder)
	if (!holder)
		holder = owner
	if (!holder)
		return
	if (holder.handcuffed && (body_part in list(ARM_LEFT, ARM_RIGHT, HAND_LEFT, HAND_RIGHT)))
		holder.visible_message(\
			"\The [holder.handcuffed.name] falls off of [holder.name].",\
			"\The [holder.handcuffed.name] falls off you.")
		holder.drop_from_inventory(holder.handcuffed)
	if (holder.legcuffed && (body_part in list(FOOT_LEFT, FOOT_RIGHT, LEG_LEFT, LEG_RIGHT)))
		holder.visible_message(\
			"\The [holder.legcuffed.name] falls off of [holder.name].",\
			"\The [holder.legcuffed.name] falls off you.")
		holder.drop_from_inventory(holder.legcuffed)

// checks if all wounds on the organ are bandaged
/// Returns TRUE when all external wounds are bandaged.
/obj/item/organ/external/proc/is_bandaged()
	for (var/datum/wound/W in wounds)
		if (W.internal) continue
		if (!W.bandaged)
			return FALSE
	return TRUE

// checks if all wounds on the organ are salved
/// Returns TRUE when all external wounds are salved.
/obj/item/organ/external/proc/is_salved()
	for (var/datum/wound/W in wounds)
		if (W.internal) continue
		if (!W.salved)
			return FALSE
	return TRUE

// checks if all wounds on the organ are disinfected
/// Returns TRUE when all external wounds are disinfected.
/obj/item/organ/external/proc/is_disinfected()
	for (var/datum/wound/W in wounds)
		if (W.internal) continue
		if (!W.disinfected)
			return FALSE
	return TRUE

// Expert field treatment: closes every treated external wound at once.
// Internal wounds (internal bleeding) still need surgery, so they stay.
/// Removes all external wounds from the limb and recalculates its damage.
/obj/item/organ/external/proc/clear_treated_external_wounds()
	for (var/datum/wound/W in wounds)
		if (W.internal)
			continue
		wounds -= W
	update_damages()
	if (owner)
		owner.UpdateDamageIcon()
		owner.updatehealth()

/// Bandages all external wounds and stops bleeding. Returns TRUE if anything changed.
/obj/item/organ/external/proc/bandage()
	var/rval = FALSE
	status &= ~ORGAN_BLEEDING
	for (var/datum/wound/W in wounds)
		if (W.internal) continue
		rval |= !W.bandaged
		W.bandage()
	return rval

/// Salves all external wounds. Returns TRUE if anything changed.
/obj/item/organ/external/proc/salve()
	var/rval = FALSE
	for (var/datum/wound/W in wounds)
		if (W.internal) continue
		rval |= !W.salved
		W.salved = TRUE
		W.germ_level *= 0.5
	return rval

/// Disinfects all external wounds. Returns TRUE if anything changed.
/obj/item/organ/external/proc/disinfect()
	var/rval = FALSE
	for (var/datum/wound/W in wounds)
		if (W.internal) continue
		rval |= !W.disinfected
		W.disinfected = TRUE
		W.germ_level = FALSE
	return rval

/// Clamps bleeding vessels, stopping bleeding and clamping an open incision. Returns TRUE if anything changed.
/obj/item/organ/external/proc/clamping()
	var/rval = FALSE
	status &= ~ORGAN_BLEEDING
	if (open)
		rval |= !incision_clamped
		incision_clamped = TRUE
	for (var/datum/wound/W in wounds)
		if (W.internal) continue
		rval |= !W.clamped
		W.clamped = TRUE
	return rval

/// Breaks the bone of this limb unless it is already broken or cannot break.
/obj/item/organ/external/proc/fracture()
	if ((status & ORGAN_BROKEN) || cannot_break)
		return

	if (owner)
		playsound(owner, "trauma", 75, FALSE)
		if (owner.species && !(owner.species.flags & NO_PAIN))
			owner.emote("painscream")

	status |= ORGAN_BROKEN
	fracture_heal_ticks = 0
	bone_set = FALSE
	broken_description = "broken"//pick("broken","fracture","hairline fracture")
	perma_injury = brute_dam

	// Fractures have a chance of getting you out of restraints
	if (prob(25))
		release_restraints()
	return

/// Clears the broken status and fracture healing state. Returns TRUE.
/obj/item/organ/external/proc/mend_fracture()
	status &= ~ORGAN_BROKEN
	fracture_heal_ticks = 0
	bone_set = FALSE
	perma_injury = 0
	return TRUE

// A splinted break slowly knits back together; resting doubles the pace.
// Bone surgery remains the fast path.
/// Advances fracture healing for a splinted broken limb, mending it once enough ticks pass.
/obj/item/organ/external/proc/handle_fracture_healing()
	if (!owner || !(status & ORGAN_BROKEN) || !(status & ORGAN_SPLINTED) || (status & ORGAN_DEAD))
		return
	fracture_heal_ticks += owner.lying ? 2 : 1
	fracture_heal_ticks -= open_fracture_lag() // open_fractures.dm
	if (fracture_heal_ticks < FRACTURE_HEAL_TICKS)
		return
	mend_fracture()
	perma_injury = 0
	recover_splint(get_turf(owner), /obj/item/stack/medical/splint/small)
	to_chat(owner, SPAN_NOTICE("The bone in your [name] has knit back together. You take off the splint."))

// One unit returns, even when the original item was taken from a full stack.
/// Removes the splint and returns a new splint item at drop_site, or null if none was fitted.
/obj/item/organ/external/proc/recover_splint(turf/drop_site, fallback_type)
	if (!(status & ORGAN_SPLINTED))
		return null
	var/refund_type = ispath(splint_type, /obj/item/stack/medical/splint) ? splint_type : fallback_type
	clear_splint()
	return new refund_type(drop_site, 1, FALSE)

/// Clears the splinted status and splint type.
/obj/item/organ/external/proc/clear_splint()
	status &= ~ORGAN_SPLINTED
	splint_type = null

/// Returns TRUE when this limb is one a tourniquet can be applied to.
/obj/item/organ/external/proc/can_take_tourniquet()
	return limb_name in list("l_arm", "r_arm", "l_leg", "r_leg", "l_hand", "r_hand", "l_foot", "r_foot")

// TRUE when this limb, or a limb above it, is under a tourniquet.
/// Returns TRUE when this limb or a parent limb has a tourniquet.
/obj/item/organ/external/proc/is_tourniqueted()
	var/obj/item/organ/external/E = src
	while (E)
		if (E.tourniquet)
			return TRUE
		E = E.parent
	return FALSE

// TRUE when any outer wound on the limb is bandaged (pressure on the bleed).
/// Returns TRUE when any external wound on the limb is bandaged.
/obj/item/organ/external/proc/has_bandaged_wound()
	for (var/datum/wound/W in wounds)
		if (!W.internal && W.bandaged)
			return TRUE
	return FALSE

// Pressure from a hand is live state; it never saves.
/obj/item/organ/external/persistence_runtime_var(key)
	if (key == "applied_pressure" || key == "bone_set_on_fracture")
		return TRUE
	return ..()

// Set when bone setting begins on a broken bone (surgery/bones.dm), so a
// fracture that heals during the operation is not broken again.
/obj/item/organ/external
	var/tmp/bone_set_on_fracture = FALSE

// lasts: Life ticks a makeshift (rope, twine) tourniquet holds before slipping
// loose; 0 for a proper one.
/// Applies a tourniquet. Lasts is the number of ticks a makeshift one holds, 0 for a proper one.
/obj/item/organ/external/proc/apply_tourniquet(lasts = 0)
	tourniquet = TRUE
	tourniquet_ticks = 0
	tourniquet_makeshift = max(0, lasts)
	if (owner)
		owner.bad_external_organs |= src

/// Removes the tourniquet from the limb.
/obj/item/organ/external/proc/remove_tourniquet()
	tourniquet = FALSE
	tourniquet_ticks = 0
	tourniquet_makeshift = 0

// How well bleeding on this limb is stopped from above: TOURNIQUET_FULL stops
// it, TOURNIQUET_MAKESHIFT only slows it unless a hand also holds the wound.
/// Returns the grade of tourniquet on this limb or its parents (none, makeshift or proper).
/obj/item/organ/external/proc/tourniquet_grade()
	. = TOURNIQUET_NONE
	var/obj/item/organ/external/E = src
	while (E)
		if (E.tourniquet)
			if (!E.tourniquet_makeshift)
				return TOURNIQUET_FULL
			. = TOURNIQUET_MAKESHIFT
		E = E.parent

// A tourniquet stops all bleeding below it. A small (severity 1) artery under
// a tourniquet and a bandage clots closed after a while. Left on too long the
// limb goes numb and finally dies (debridement surgery treats necrosis).
/// Ticks the tourniquet, loosening a makeshift one when it runs out.
/obj/item/organ/external/proc/handle_tourniquet()
	if (!tourniquet || !owner)
		return
	tourniquet_ticks++
	if (tourniquet_makeshift && tourniquet_ticks >= tourniquet_makeshift)
		remove_tourniquet()
		to_chat(owner, SPAN_DANGER("The makeshift tourniquet on your [name] slips loose! Replace it with a proper one."))
		return
	if (tourniquet_ticks >= TOURNIQUET_CLOT_TICKS)
		clot_covered_arteries(src)
	if (tourniquet_ticks < TOURNIQUET_NUMB_TICKS)
		return
	if (tourniquet_ticks >= TOURNIQUET_NUMB_TICKS * 2)
		if (!(status & ORGAN_DEAD))
			status |= ORGAN_DEAD
			to_chat(owner, SPAN_DANGER("You can't feel your [name] anymore. The tourniquet was left on too long."))
			owner.update_body(1)
		return
	if (tourniquet_ticks % 60 == 0)
		owner.custom_pain("Your [name] throbs and tingles under the tourniquet!", 30, affecting = src)


// Run from the tied limb so the covered limbs use its timer and its removal site.
/// Clots arteries in the covered limb that this limb's tourniquet protects.
/obj/item/organ/external/proc/clot_covered_arteries(obj/item/organ/external/covered)
	if (covered.owner != owner || (covered.status & ORGAN_DESTROYED))
		return
	if ((covered.status & ORGAN_ARTERY_CUT) && covered.arterial_bleed_severity <= 1 && covered.has_bandaged_wound())
		covered.status &= ~ORGAN_ARTERY_CUT
		to_chat(owner, SPAN_NOTICE("The bleeding from your [covered.artery_name] has clotted under the tourniquet. Loosen it with a bandage before your [name] goes numb."))
	for (var/obj/item/organ/external/child in covered.children)
		if (child.parent == covered)
			clot_covered_arteries(child)


/// Returns the total damage of the limb, including lasting injury from a loose broken bone.
/obj/item/organ/external/proc/get_damage()	//returns total damage
	// perma_injury is the brute a fracture was dealt with; it only keeps hurting
	// while the bone is still broken and loose, so a healed, splinted or
	// hand-held limb reads its real damage.
	if (!(status & ORGAN_BROKEN) || is_held_still())
		return brute_dam + burn_dam
	return max(brute_dam + burn_dam - perma_injury, perma_injury)

/// Returns TRUE when any wound has an infection above the first level.
/obj/item/organ/external/proc/has_infected_wound()
	for (var/datum/wound/W in wounds)
		if (W.germ_level > INFECTION_LEVEL_ONE)
			return TRUE
	return FALSE

/obj/item/organ/external/is_usable()
	return !is_dislocated() && !(status & (ORGAN_MUTATED|ORGAN_DEAD))

/// Embeds weapon W in the limb unless it is too large. Silent suppresses messages, supplied_message replaces the default.
/obj/item/organ/external/proc/embed(var/obj/item/weapon/W, var/silent = FALSE, var/supplied_message)

	// w_class 2 tends to not embed, w_class 3+ never embeds - Kachnov
	if (W.w_class == 2 && prob(60))
		return
	else if (W.w_class > 2)
		return

	if (!owner || loc != owner)
		return
	if (!silent)
		if (supplied_message)
			owner.visible_message("<span class='danger'>[supplied_message]</span>")
		else
			owner.visible_message("<span class='danger'>\The [W] sticks in the wound!</span>")
	implants += W
	LAZYDISTINCTADD(embedded_items, W)
	owner.embedded_flag = TRUE
	owner.verbs += /mob/proc/yank_out_object
	W.add_blood(owner)
	if (ismob(W.loc))
		var/mob/living/H = W.loc
		H.drop_from_inventory(W)
	W.loc = owner

// Objects stuck in a human's organs can be seen and yanked out like mob-level ones;
// surgical cavity implants stay hidden (#6300).
/mob/living/human/get_visible_implants(var/class = FALSE)
	. = ..()
	for (var/obj/item/organ/external/organ in organs)
		for (var/obj/item/O in organ.embedded_items)
			if (O.loc == src && (O in organ.implants) && O.w_class > class)
				. |= O

/obj/item/organ/external/removed(var/mob/living/user, var/ignore_children = FALSE)

	if (!owner)
		return

	var/mob/living/human/victim = owner

	..()

	victim.bad_external_organs -= src

	for (var/atom/movable/implant in implants)
		//large items and non-item objs fall to the floor, everything else stays
		var/obj/item/I = implant
		if (istype(I) && I.w_class < 3)
			implant.loc = get_turf(victim.loc)
		else
			implant.loc = src

	implants.Cut()

	// Attached organs also fly off.
	if (!ignore_children)
		for (var/obj/item/organ/external/O in children)
			O.removed()
			if (O)
				O.loc = src
				for (var/obj/item/I in O.contents)
					I.loc = src

	// Grab all the internal giblets too.
	for (var/obj/item/organ/organ in internal_organs)
		organ.removed()
		organ.loc = src

	// Remove parent references
	parent.children -= src
	parent = null

	release_restraints(victim)
	victim.organs -= src
	victim.organs_by_name[limb_name] = null // Remove from owner's vars.


/// Disfigures the limb (brute or burn), which changes how the owner is identified.
/obj/item/organ/external/proc/disfigure(var/type = "brute")
	if (disfigured)
		return
	/*if (owner)
		if (type == "brute")
			owner.visible_message("\red You hear a sickening cracking sound coming from \the [owner]'s [name].",	\
			"\red <b>Your [name] becomes a mangled mess!</b>",	\
			"\red You hear a sickening crack.")
		else
			owner.visible_message("\red \The [owner]'s [name] melts away, turning into mangled mess!",	\
			"\red <b>Your [name] melts away!</b>",	\
			"\red You hear a sickening sizzle.")
	*/ //No! Fuck that shit.
	disfigured = TRUE

/// Returns a text description of the limb's wounds and condition.
/obj/item/organ/external/proc/get_wounds_desc()
	. = ""
	if (status & ORGAN_DESTROYED && !is_stump())
		. += "tear at [amputation_point] so severe that it hangs by a scrap of flesh"

	var/list/wound_descriptors = list()
	if (open > 1)
		wound_descriptors["an open incision"] = TRUE
	else if (open)
		wound_descriptors["an incision"] = TRUE
	for (var/datum/wound/W in wounds)
		if (W.internal && !open) continue // can't see internal wounds
		var/this_wound_desc = W.desc
		if (W.damage_type == BURN && W.salved) this_wound_desc = "salved [this_wound_desc]"
		if (W.bleeding()) this_wound_desc = "bleeding [this_wound_desc]"
		else if (W.bandaged) this_wound_desc = "bandaged [this_wound_desc]"
		if (W.germ_level > 600) this_wound_desc = "badly infected [this_wound_desc]"
		else if (W.germ_level > 330) this_wound_desc = "lightly infected [this_wound_desc]"
		if (wound_descriptors[this_wound_desc])
			wound_descriptors[this_wound_desc] += W.amount
		else
			wound_descriptors[this_wound_desc] = W.amount

	if (wound_descriptors.len)
		var/list/flavor_text = list()
		var/list/no_exclude = list("gaping wound", "big gaping wound", "massive wound", "large bruise",\
		"huge bruise", "massive bruise", "severe burn", "large burn", "deep burn", "carbonised area") //note to self make this more robust
		for (var/wound in wound_descriptors)
			switch(wound_descriptors[wound])
				if (1)
					flavor_text += "[prob(10) && !(wound in no_exclude) ? "what might be " : ""]a [wound]"
				if (2)
					flavor_text += "[prob(10) && !(wound in no_exclude) ? "what might be " : ""]a pair of [wound]s"
				if (3 to 5)
					flavor_text += "several [wound]s"
				if (6 to INFINITY)
					flavor_text += "a ton of [wound]\s"
		return english_list(flavor_text)

/****************************************************
			   ORGAN DEFINES
****************************************************/

/obj/item/organ/external/chest
	name = "upper body"
	limb_name = "chest"
	icon_name = "torso"
	min_broken_damage = 55
	max_damage = 101
	w_class = ITEM_SIZE_HUGE
	body_part = UPPER_TORSO
	vital = TRUE
	amputation_point = "spine"
	joint = "neck"
	dislocated = -1
//	gendered_icon = TRUE
	cannot_amputate = TRUE
	parent_organ = null
	artery_name = "aorta"
	arterial_bleed_severity = 2
	encased = "ribcage"

/obj/item/organ/external/groin
	name = "lower body"
	limb_name = "groin"
	icon_name = "groin"
	min_broken_damage = 55
	max_damage = 101
	w_class = ITEM_SIZE_HUGE
	body_part = LOWER_TORSO
	cannot_amputate = TRUE
	vital = TRUE
	parent_organ = "chest"
	amputation_point = "lumbar"
	joint = "hip"
	dislocated = -1
//	gendered_icon = TRUE
	artery_name = "iliac artery"
	arterial_bleed_severity = 2

/obj/item/organ/external/arm
	limb_name = "l_arm"
	name = "left arm"
	icon_name = "l_arm"
	min_broken_damage = 40
	max_damage = 60
	w_class = ITEM_SIZE_NORMAL
	body_part = ARM_LEFT
	parent_organ = "chest"
	joint = "left elbow"
	amputation_point = "left shoulder"
	can_grasp = TRUE
	artery_name = "basilic vein"
	arterial_bleed_severity = 1

/obj/item/organ/external/arm/right
	limb_name = "r_arm"
	name = "right arm"
	icon_name = "r_arm"
	body_part = ARM_RIGHT
	joint = "right elbow"
	amputation_point = "right shoulder"

/obj/item/organ/external/leg
	limb_name = "l_leg"
	name = "left leg"
	icon_name = "l_leg"
	min_broken_damage = 40
	max_damage = 70
	w_class = ITEM_SIZE_NORMAL
	body_part = LEG_LEFT
	icon_position = LEFT
	parent_organ = "groin"
	joint = "left knee"
	amputation_point = "left hip"
	artery_name = "femoral artery"
	arterial_bleed_severity = 1

/obj/item/organ/external/leg/right
	limb_name = "r_leg"
	name = "right leg"
	icon_name = "r_leg"
	body_part = LEG_RIGHT
	icon_position = RIGHT
	joint = "right knee"
	amputation_point = "right hip"

/obj/item/organ/external/foot
	limb_name = "l_foot"
	name = "left foot"
	icon_name = "l_foot"
	min_broken_damage = 35
	max_damage = 65
	w_class = ITEM_SIZE_SMALL
	body_part = FOOT_LEFT
	icon_position = LEFT
	parent_organ = "l_leg"
	joint = "left ankle"
	amputation_point = "left ankle"
	artery_name = "dorsal artery"
	arterial_bleed_severity = 1

/obj/item/organ/external/foot/removed()
	if (owner) owner.u_equip(owner.shoes)
	..()

/obj/item/organ/external/foot/right
	limb_name = "r_foot"
	name = "right foot"
	icon_name = "r_foot"
	body_part = FOOT_RIGHT
	icon_position = RIGHT
	parent_organ = "r_leg"
	joint = "right ankle"
	amputation_point = "right ankle"

/obj/item/organ/external/hand
	limb_name = "l_hand"
	name = "left hand"
	icon_name = "l_hand"
	min_broken_damage = 35
	max_damage = 60
	w_class = ITEM_SIZE_SMALL
	body_part = HAND_LEFT
	parent_organ = "l_arm"
	joint = "left wrist"
	amputation_point = "left wrist"
	can_grasp = TRUE
	artery_name = "radial artery"
	arterial_bleed_severity = 1

/obj/item/organ/external/hand/removed()
	owner.u_equip(owner.gloves)
	..()

/obj/item/organ/external/hand/right
	limb_name = "r_hand"
	name = "right hand"
	icon_name = "r_hand"
	body_part = HAND_RIGHT
	parent_organ = "r_arm"
	joint = "right wrist"
	amputation_point = "right wrist"

/obj/item/organ/external/head
	limb_name = "head"
	icon_name = "head"
	name = "head"
	min_broken_damage = 40
	max_damage = 60
	w_class = ITEM_SIZE_NORMAL
	body_part = HEAD
	vital = TRUE
	parent_organ = "chest"
	joint = "jaw"
	amputation_point = "neck"
	artery_name = "carotid artery"
	arterial_bleed_severity = 2

	var/list/teeth_list = list()
	var/max_teeth = 32
/obj/item/organ/external/head/removed()
	if (owner)
		name = "[owner.real_name]'s head"
		owner.drop_from_inventory(owner.head)
		owner.drop_from_inventory(owner.l_ear)
		owner.drop_from_inventory(owner.r_ear)
		owner.drop_from_inventory(owner.wear_mask)
		var/mob/living/human/prev_owner = owner
		spawn(1)
			if (prev_owner)
				prev_owner.update_hair()
	..()

/obj/item/organ/external/head/take_damage(brute, burn, sharp, edge, used_weapon = null, list/forbidden_limbs = list(), silent = 0)
	..(brute, burn, sharp, edge, used_weapon, silent = silent)
	if (!disfigured)
		if (brute_dam > 40)
			if (prob(50))
				disfigure("brute")
		if (burn_dam > 40)
			disfigure("burn")


/// Returns the hair and facial hair overlay icon for the owner's head.
/obj/item/organ/external/head/proc/get_hair_icon()
	var/image/res = image(species.icon_template,"")
	if(owner.f_style)
		var/icon/facial_s = new/icon("icon" = 'icons/mob/human_face.dmi', "icon_state" = "[owner.f_style]_s")
		facial_s.Blend(rgb(owner.r_facial, owner.g_facial, owner.b_facial))
		res.overlays |= facial_s

	if(owner.h_style)
		var/icon/hair_s = new/icon("icon" = 'icons/mob/human_face.dmi', "icon_state" = "[owner.h_style]_s")
		if(islist(h_col) && h_col.len >= 3)
			hair_s.Blend(rgb(h_col[1], h_col[2], h_col[3]))
		res.overlays |= hair_s
	return res


/// Returns the total number of teeth in the head.
/obj/item/organ/external/head/proc/get_teeth() //returns collective amount of teeth
	var/amt = FALSE
	if (!teeth_list) teeth_list = list()
	for (var/obj/item/stack/teeth in teeth_list)
		amt += teeth.amount
	return amt

/// Knocks out up to num teeth, throwing them in throw_dir.
/obj/item/organ/external/head/proc/knock_out_teeth(throw_dir, num=32) //Won't support knocking teeth out of a dismembered head or anything like that yet.
	num = Clamp(num, TRUE, 32)
	var/done = knock_out_prosthetics() // dentistry.dm
	var/natural_before = get_teeth()
	if (teeth_list && teeth_list.len) //We still have teeth
		var/stacks = rand(1,3)
		for (var/curr = TRUE to stacks) //Random amount of teeth stacks
			var/obj/item/stack/teeth/teeth = pick(teeth_list)
			if (!teeth || teeth.zero_amount()) return //No teeth left, abort!
			var/drop = round(min(teeth.amount, num)/stacks) //Calculate the amount of teeth in the stack
			var/obj/item/stack/teeth/T = new teeth.type(owner.loc, drop)
			teeth.use(drop)
			T.mark_fresh(owner) // dentistry.dm: can be replanted for a while
			T.add_blood(owner)
			playsound(owner, "trauma", 75, FALSE)
			var/turf/target = get_turf(owner.loc)
			var/range = rand(1, 3)//T.throw_range)
			for (var/i = TRUE; i < range; i++)
				var/turf/new_turf = get_step(target, throw_dir)
				target = new_turf
				if (new_turf && new_turf.density)
					break
			T.throw_at(target,T.throw_range,T.throw_speed)
			teeth.zero_amount() //Try to delete the teeth
			done = TRUE
	if (natural_before > get_teeth())
		lose_dental_teeth(natural_before - get_teeth(), natural_before)
	return done


/obj/item/stack/teeth
	name = "teeth"
	singular_name = "tooth"
	w_class = ITEM_SIZE_TINY
	throwforce = 2
	max_amount = 32
	desc = "Welp. Someone had their teeth knocked out."
	icon = 'icons/mob/surgery.dmi'
	icon_state = "tooth"

/obj/item/stack/teeth/New()
	..()
	icon_state = "tooth"

/obj/item/stack/teeth/human
	name = "human teeth"
	singular_name = "human tooth"

/obj/item/stack/teeth/generic //Used for species without unique teeth defined yet
	name = "teeth"


/// Cuts the limb's artery, if the species has a heart.
/obj/item/organ/external/proc/sever_artery()
	if(!(status & ORGAN_ARTERY_CUT) && species && species.has_organ["heart"])
		status |= ORGAN_ARTERY_CUT
		if(artery_name == "carotid artery" && owner)
			playsound(owner.loc, 'sound/voice/throat.ogg', 50, 1, -1)
		return TRUE
	return FALSE


/// Jostles a broken bone with the given force, possibly causing extra damage.
/obj/item/organ/external/proc/jostle_bone(force)
	if(!(status & ORGAN_BROKEN)) //intact bones stay still
		return
	if(brute_dam + force < min_broken_damage/5)	//no papercuts moving bones
		return
	if(internal_organs.len && prob(brute_dam + force))
		owner.custom_pain("A piece of bone in your [encased ? encased : name] moves painfully!", 50)
		var/obj/item/organ/I = pick(internal_organs)
		I.take_damage(rand(3,5))

// Pain/halloss
/// Returns the limb's current pain, updating its health first.
/obj/item/organ/external/proc/get_pain()

	update_health()
	var/lasting_pain = 0
	if(is_broken())
		lasting_pain += 10
	else if(is_dislocated())
		lasting_pain += 5
	return pain + lasting_pain + (1.2 * brute_dam) + (1.5 * burn_dam)

/// Reduces the limb's pain by amount.
/obj/item/organ/external/proc/remove_pain(var/amount)

	update_health()
	var/last_pain = pain
	pain = max(0,min(max_damage,pain-amount))
	return -(pain-last_pain)

/// Increases the limb's pain by amount, unless it cannot feel pain.
/obj/item/organ/external/proc/add_pain(var/amount)
	if(!can_feel_pain())
		pain = 0
		return
	if(owner && owner.sleep_pain_hold())
		return 0
	update_health()
	var/last_pain = pain
	pain = max(0,min(max_damage,pain+amount))
	if(owner && ((amount > 15 && prob(20)) || (amount > 30 && prob(60))))
		owner.emote("painscream")
	return pain-last_pain

/// Hook for the limb reacting to stun_amount and agony_amount. Does nothing by default.
/obj/item/organ/external/proc/stun_act(var/stun_amount, var/agony_amount)
	return

/// Returns the multiplier applied to agony on this limb. 1 by default.
/obj/item/organ/external/proc/get_agony_multiplier()
	return 1

/// Decides whether a hit of the given brute, burn and edge causes the limb to be severed, or forces it with force_droplimb.
/obj/item/organ/external/proc/attempt_dismemberment(brute, burn, edge, used_weapon, spillover, force_droplimb)
	if(force_droplimb)
		if(brute >= burn)
			droplimb(FALSE, edge ? DROPLIMB_EDGE : DROPLIMB_BLUNT)
		else
			droplimb(FALSE, DROPLIMB_BURN)
		return TRUE

	if(edge && brute + brute_dam >= max_damage / DROPLIMB_THRESHOLD_EDGE)
		if((prob(brute/3) && !config.bones_can_break))
			droplimb(FALSE, DROPLIMB_EDGE)
			return TRUE
	else if(burn+burn_dam >= max_damage / DROPLIMB_THRESHOLD_DESTROY)
		if((prob(burn/3) && !config.bones_can_break))
			droplimb(FALSE, DROPLIMB_BURN)
			return TRUE
	else if(brute+brute_dam >= max_damage / DROPLIMB_THRESHOLD_DESTROY)
		if((prob(brute) && !config.bones_can_break))
			droplimb(FALSE, DROPLIMB_BLUNT)
			return TRUE
