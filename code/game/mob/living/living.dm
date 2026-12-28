///mob verbs are faster than object verbs. See mob/verb/examine.
/mob/living/verb/pulled(atom/movable/AM as mob|obj in oview(1))
	set name = "Pull"
	set category = null

	if (AM.Adjacent(src))
		start_pulling(AM)

///mob verbs are faster than object verbs. See above.
/mob/living/pointed(atom/A as mob|obj|turf in view())
	if (stat || !canmove || restrained())
		return FALSE
	if (status_flags & FAKEDEATH)
		return FALSE
	if (!..())
		return FALSE

	visible_message("<b>[src]</b> points to [A].")
	if (ishuman(src))
		var/mob/living/human/H = src
		H.limb_point_at(A)
	point_out_hazards(A) // hazard_knowledge.dm: showing a trap you know
	return TRUE

/*one proc, four uses
swapping: if it's TRUE, the mobs are trying to switch, if FALSE, non-passive is pushing passive
default behaviour is:
 - non-passive mob passes the passive version
 - passive mob checks to see if its mob_bump_flag is in the non-passive's mob_bump_flags
 - if si, the proc returns
*/
/// Returns TRUE when this mob and swapped may move or swap past each other, based on their bump and swap flags.
/mob/living/proc/can_move_mob(var/mob/living/swapped, swapping = FALSE, passive = FALSE)
	if (!swapped)
		return TRUE
	if (!passive)
		return swapped.can_move_mob(src, swapping, TRUE)
	else
		var/context_flags = FALSE
		if (swapping)
			context_flags = swapped.mob_swap_flags
		else
			context_flags = swapped.mob_push_flags
		if (!mob_bump_flag) //nothing defined, go wild
			return TRUE
		if (mob_bump_flag & context_flags)
			return TRUE
		return FALSE

/// Ordinary human-animal help bumps stay solid: the two legacy forceMove
/// calls can invoke callbacks between legs and do not form an atomic swap.
/mob/living/proc/ordinary_human_animal_swap(var/mob/living/other)
	var/mob/living/human/H
	var/mob/living/simple_animal/A
	if (ishuman(src) && istype(other, /mob/living/simple_animal))
		H = src
		A = other
	else if (istype(src, /mob/living/simple_animal) && ishuman(other))
		H = other
		A = src
	else
		return FALSE
	if (istype(A, /mob/living/simple_animal/horse) || H.riding || H.riding_mob || A.ride || A.rider)
		return FALSE
	if (a_intent != I_HELP || restrained() || other.restrained() || H.throwing || A.throwing || (H.status_flags & LEAPING) || (A.status_flags & LEAPING))
		return FALSE
	if (H.pulling || H.pulledby || A.pulling || A.pulledby || (H.grab_list && H.grab_list.len) || (H.grabbed_by && H.grabbed_by.len) || (A.grab_list && A.grab_list.len) || (A.grabbed_by && A.grabbed_by.len))
		return FALSE
	return TRUE

/mob/living/Bump(atom/movable/AM, yes)
	// A shove stops at a body or obstacle, never starting a delayed push/swap.
	if (ishuman(src))
		var/mob/living/human/shoved = src
		if (istype(shoved.human_subtile_transaction, /datum/human_subtile_transaction/shove))
			return


	// no more pushing people past caribbean blocks - Kachnov
	if (istype(AM, /obj/structure/closet))
		for (var/mob/living/human/H in AM)
			if (map.check_caribbean_block(H, get_step(get_turf(AM), dir)))
				return

	else if (ishuman(AM))
		if (map && map.check_caribbean_block(AM, get_step(get_turf(AM), dir)))
			return

	// Decide now: the free-movement pulse that caused the bump is gone by spawn.
	var/swap_vetoed = FALSE
	if (ishuman(src) && isliving(AM))
		var/mob/living/human/swapper = src
		swap_vetoed = !swapper.human_subtile_swap_allowed(AM)
	spawn(0)
		if ((!( yes ) || now_pushing) || !loc)
			return
		now_pushing = TRUE
		if (istype(AM, /mob/living))
			var/mob/living/tmob = AM

			for (var/mob/living/M in range(tmob, TRUE))
				if (storey_out_of_reach(M, tmob))
					continue
				if (tmob.pinned.len ||  ((M.pulling == tmob && ( tmob.restrained() && !( M.restrained() ) && M.stat == FALSE)) || locate(/obj/item/weapon/grab, tmob.grabbed_by.len)) )
					if ( !(world.time % 5) )
						to_chat(src, "<span class='warning'>[tmob] is restrained, you cannot push past.</span>")
					now_pushing = FALSE
					return
				if ( tmob.pulling == M && ( M.restrained() && !( tmob.restrained() ) && tmob.stat == FALSE) )
					if ( !(world.time % 5) )
						to_chat(src, "<span class='warning'>[tmob] is restraining [M], you cannot push past.</span>")
					now_pushing = FALSE
					return

			//Leaping mobs just land on the tile, no pushing, no anything.
			if (status_flags & LEAPING)
				persistence_set_loc(tmob.loc)
				status_flags &= ~LEAPING
				now_pushing = FALSE
				return

			if (!swap_vetoed && can_swap_with(tmob)) // mutual brohugs all around!
				if (ordinary_human_animal_swap(tmob))
					now_pushing = FALSE
					return
				if (istype(src, /mob/living/human))
					var/mob/living/human/H = src
					if (H.riding)
						var/mob/living/simple_animal/horse/HR = H.riding_mob
						if (!tmob.anchored)
							var/t = get_dir(H, tmob)
							step(tmob, t)
						if (HR.loc != H.loc)
							HR.persistence_set_loc(H.loc)
							HR.forceMove(H.loc)
							HR.trample(tmob)
						H.riding_mob.update_icons()
					else
						swap_exact_positions(tmob)
						now_pushing = FALSE
				else if (istype(src, /mob/living/simple_animal/horse))
					var/mob/living/simple_animal/horse/HR = src
					if (!tmob.anchored)
						var/t = get_dir(HR, tmob)
						step(tmob, t)
				else
					swap_exact_positions(tmob)
					now_pushing = FALSE
					return

			if (!can_move_mob(tmob, FALSE, FALSE))
				now_pushing = FALSE
				return
			if (a_intent == I_HELP || restrained())
				now_pushing = FALSE
				return
			if (!(tmob.status_flags & CANPUSH))
				now_pushing = FALSE
				return
			if (intent_bump(tmob)) // carbon/human/intent_body.dm
				now_pushing = FALSE
				return

			tmob.LAssailant = src

		now_pushing = FALSE
		spawn(0)
			..()
			if (!istype(AM, /atom/movable))
				return
			if (!now_pushing)
				now_pushing = TRUE

				// Walking back into your own pulled thing under free movement
				// stops against it rather than shoving it a whole tile.
				var/own_rope = AM == pulling && (AM.step_x || AM.step_y || step_x || step_y)
				if (!AM.anchored && !own_rope)
					var/t = get_dir(src, AM)
					if (istype(AM, /obj/structure/window))
						for (var/obj/structure/window/win in storey_contents(get_step(AM,t), src))
							now_pushing = FALSE
							return
					shove_step(AM, t, src)
					if (ishuman(AM) && AM:grabbed_by)
						for (var/obj/item/weapon/grab/G in AM:grabbed_by)
							step(G:assailant, get_dir(G:assailant, AM))
							G.adjust_position()
				now_pushing = FALSE
			return
	return

/// Swap two mobs' exact positions, pixel offsets included. Free movement
/// leaves bodies between tiles; swapping only loc kept each body's own offset
/// and could push it into a wall next to the other's tile.
/mob/living/proc/swap_exact_positions(var/mob/living/tmob)
	var/turf/my_loc = loc
	var/my_sx = step_x
	var/my_sy = step_y
	var/turf/their_loc = tmob.loc
	var/their_sx = tmob.step_x
	var/their_sy = tmob.step_y
	if (my_loc != their_loc)
		forceMove(their_loc)
		tmob.forceMove(my_loc)
	var/same_shape = bound_x == tmob.bound_x && bound_y == tmob.bound_y && bound_width == tmob.bound_width && bound_height == tmob.bound_height
	if (loc == their_loc)
		step_x = same_shape ? their_sx : 0
		step_y = same_shape ? their_sy : 0
		swap_exact_offset_owner(src)
	if (tmob.loc == my_loc)
		tmob.step_x = same_shape ? my_sx : 0
		tmob.step_y = same_shape ? my_sy : 0
		swap_exact_offset_owner(tmob)
	// forceMove skips Move, so draw each one-tile swap as a slide too: a
	// clientless body was drawn on its new tile at once (all modes video).
	if (my_loc != their_loc)
		if (loc == their_loc)
			knockback_drawn(my_loc)
		if (tmob.loc == my_loc)
			tmob.knockback_drawn(their_loc)

/// Fixes the sub-tile offset of M before a position swap and notes whether it owns an offset.
/proc/swap_exact_offset_owner(var/mob/living/M)
	if (ishuman(M))
		var/mob/living/human/H = M
		H.human_subtile_anchor()
		H.human_subtile_offset_owned = !!(H.step_x || H.step_y)
	else
		subtile_refile_lower_left(M)

/// File a movable under the tile holding its lower-left corner, as a native
/// move would, keeping its pixel position. Offsets copied from a body filed
/// under its centre tile can be negative; other movers expect 0-31.
/proc/subtile_refile_lower_left(atom/movable/M)
	if (!M || !isturf(M.loc) || !isnum(M.step_x) || !isnum(M.step_y))
		return FALSE
	if (M.step_x >= 0 && M.step_x < 32 && M.step_y >= 0 && M.step_y < 32)
		return FALSE
	var/px = M.x * 32 + M.step_x
	var/py = M.y * 32 + M.step_y
	var/tx = round(px / 32)
	var/ty = round(py / 32)
	var/turf/T = locate(tx, ty, M.z)
	if (!T)
		return FALSE
	M.loc = T
	M.step_x = px - tx * 32
	M.step_y = py - ty * 32
	return TRUE

/// Returns TRUE when something at the swapper's tile would block swapee from standing there.
/proc/swap_density_check(var/mob/swapper, var/mob/swapee)
	var/turf/T = get_turf(swapper)
	if (T.density)
		return TRUE
	for (var/atom/movable/A in storey_contents(T, swapper))
		if (A == swapper)
			continue
		if (!A.CanPass(swapee, T, TRUE))
			return TRUE

/// Whenever two mobs could swap places, they walk through each other instead
/// and may share a tile: the same consent as a swap, without moving anyone.
/mob/living/proc/swap_passable(var/mob/living/tmob)
	if (ishuman(src))
		var/mob/living/human/shoved = src
		if (istype(shoved.human_subtile_transaction, /datum/human_subtile_transaction/shove))
			return FALSE
	if (!istype(tmob) || tmob == src || throwing || tmob.throwing)
		return FALSE
	if ((status_flags & LEAPING) || ordinary_human_animal_swap(tmob))
		return FALSE
	if (istype(src, /mob/living/simple_animal/horse))
		return FALSE
	if (ishuman(src))
		var/mob/living/human/H = src
		if (H.riding)
			return FALSE
	if (tmob.pinned.len || locate(/obj/item/weapon/grab, tmob.grabbed_by))
		return FALSE
	for (var/mob/living/M in range(tmob, TRUE))
		if (M.pulling == tmob && tmob.restrained() && !storey_out_of_reach(M, tmob) && !M.restrained() && M.stat == FALSE)
			return FALSE
	if (ishuman(src) && ishuman(tmob))
		var/mob/living/human/H = src
		var/mob/living/human/other = tmob
		if (H.slipping_past(other) || other.slipping_past(H))
			return TRUE
	return can_swap_consent(tmob)

/mob/living/Cross(atom/movable/O)
	if (riding_pair(O))
		return TRUE
	if (isliving(O))
		var/mob/living/L = O
		if (L.swap_passable(src))
			return TRUE
	return ..()

/// Free-movement pulls: the pulled mob keeps the offset it was dragged to.
/mob/living/proc/pulled_offset_claim()
	return

/mob/living/CanPass(atom/movable/mover, turf/target, height=0, air_group=0)
	if (riding_pair(mover))
		return TRUE
	// A pulled thing only moves into a tile the puller has wholly left (see
	// human_subtile_pull_follow), so the puller's own offset never refuses it.
	if (mover && mover == pulling && (mover.step_x || mover.step_y || step_x || step_y))
		return TRUE
	if (isliving(mover))
		var/mob/living/L = mover
		if (L.swap_passable(src))
			return TRUE
	return ..()

/// Returns TRUE when this mob can trade places with tmob, if both consent and neither tile is blocked.
/mob/living/proc/can_swap_with(var/mob/living/tmob)
	if (!can_swap_consent(tmob))
		return FALSE

	if (swap_density_check(src, tmob))
		return FALSE

	if (swap_density_check(tmob, src))
		return FALSE

	return TRUE

/// Both mobs agree to swap: intent, restraints, buckles and football rules.
/mob/living/proc/can_swap_consent(var/mob/living/tmob)
	if (map && istype(map, /obj/map_metadata/football))
		return FALSE
	if (ishuman(src))
		var/mob/living/human/H = src
		if (H.shoes && istype(H.shoes, /obj/item/clothing/shoes/football))
			return FALSE
	if (tmob.buckled || buckled)
		return FALSE
	//BubbleWrap: people in handcuffs are always switched around as if they were on 'help' intent to prevent a person being pulled from being separated from their puller
	if (!(tmob.mob_always_swap || (tmob.a_intent == I_HELP || tmob.restrained()) && (a_intent == I_HELP || restrained())))
		return FALSE
	if (!tmob.canmove || !canmove)
		return FALSE
	return can_move_mob(tmob, TRUE, FALSE)

/// Verb that lets the player give up and die when badly hurt.
/mob/living/verb/succumb()
	set name = "Succumb"
	set desc = "Succumb to death."
	set category = "IC"

	if (map.ID == MAP_WIZARD_BOY)
		var/area/H_area = get_area(src)
		if (H_area && istype(H_area, /area/caribbean/houses/nml_three))
			to_chat(src, "<span class = 'notice'>You cannot succumb while in prison.</span>")
			return
	if (getTotalDmg() > 50)
		if (WWinput(src, "Are you sure you want to succumb? You only live once.", "", "Cancel", list("Succumb", "Cancel")) == "Succumb")
			adjustBrainLoss(300)
			death()
			to_chat(src, "<span class = 'notice'>You have given up life and succumbed to death.</span>")
			return
	else
		to_chat(src, "<span class = 'notice'>You can only succumb when you are badly hurt (more than 50 total damage). You have [round(getTotalDmg())].</span>")
		return


///This proc is used for mobs which are affected by pressure to calculate the amount of pressure that actually
///affects them once clothing is factored in. ~Errorage
/mob/living/proc/calculate_affecting_pressure(var/pressure)
	return


///sort of a legacy burn method for /electrocute, /shock, and the e_chair
/mob/living/proc/burn_skin(burn_amount)
	if (istype(src, /mob/living/human))
		//to_chat(world, "DEBUG: burn_skin(), mutations=[mutations]")
		var/mob/living/human/H = src	//make this damage method divide the damage to be done among all the body parts, then burn each body part for that much damage. will have better effect then just randomly picking a body part
		var/divided_damage = (burn_amount)/(H.organs.len)
		var/extradam = FALSE	//added to when organ is at max dam
		for (var/obj/item/organ/external/affecting in H.organs)
			if (!affecting)	continue
			if (affecting.take_damage(0, divided_damage+extradam))	//TODO: fix the extradam stuff. Or, ebtter yet...rewrite this entire proc ~Carn
				H.UpdateDamageIcon()
		H.updatehealth()
		return TRUE

/// Returns actual body temperature moved toward desired by incrementboost per 10 degrees of difference.
/mob/living/proc/adjustBodyTemp(actual, desired, incrementboost)
	var/temperature = actual
	var/difference = abs(actual-desired)	//get difference
	var/increments = difference/10 //find how many increments apart they are
	var/change = increments*incrementboost	// Get the amount to change by (x per increment)

	// Too cold
	if (actual < desired)
		temperature += change
		if (actual > desired)
			temperature = desired
	// Too hot
	if (actual > desired)
		temperature -= change
		if (actual < desired)
			temperature = desired
//	if (istype(src, /mob/living/human))
//		to_chat(world, "[src] ~ [bodytemperature] ~ [temperature]")
	return temperature


// ++++ROCKDTBEN++++ MOB PROCS -- Ask me before touching.
// Stop! ... Hammertime! ~Carn
// I touched them without asking... I'm soooo edgy ~Erro (added nodamage checks)

/// Returns the brute damage this mob has taken.
/mob/living/proc/getBruteLoss()
	return bruteloss

/// Adds amount to brute damage, clamped to the allowed range. Returns FALSE if the change is ignored.
/mob/living/proc/adjustBruteLoss(var/amount)
	if (status_flags & GODMODE)	return FALSE	//godmode
	if (amount > 0 && offline_sleep_protected())	return FALSE
	bruteloss = min(max(bruteloss + amount, FALSE),(maxHealth*2))
	if (amount > 0)
		check_arena_promotion()
	return TRUE

/// Returns the burn damage this mob has taken.
/mob/living/proc/getBurnLoss()
	return burnloss

/// Adds amount to burn damage, clamped to the allowed range. Returns FALSE if the change is ignored.
/mob/living/proc/adjustBurnLoss(var/amount)
	if (status_flags & GODMODE)	return FALSE	//godmode
	if (amount > 0 && offline_sleep_protected())	return FALSE
	burnloss = min(max(burnloss + amount, FALSE),(maxHealth*2))
	if (amount > 0)
		check_arena_promotion()
	return TRUE

/// Returns the oxygen damage this mob has taken.
/mob/living/proc/getOxyLoss()
	return oxyloss

/// Adds amount to oxygen damage, clamped to the allowed range.
/mob/living/proc/adjustOxyLoss(var/amount)
	if (status_flags & GODMODE)	return FALSE	//godmode
	if (amount > 0 && offline_sleep_protected())	return FALSE
	oxyloss = min(max(oxyloss + amount, FALSE),(maxHealth*2))

/// Sets oxygen damage to amount.
/mob/living/proc/setOxyLoss(var/amount)
	if (status_flags & GODMODE)	return FALSE	//godmode
	oxyloss = amount

/// Returns the toxin damage this mob has taken.
/mob/living/proc/getToxLoss()
	return toxloss

/// Adds amount to toxin damage, clamped to the allowed range. Returns FALSE if the change is ignored.
/mob/living/proc/adjustToxLoss(var/amount)
	if (status_flags & GODMODE)	return FALSE	//godmode
	if (amount > 0 && offline_sleep_protected())	return FALSE
	toxloss = min(max(toxloss + amount, FALSE),(maxHealth*2))
	if (amount > 0)
		check_arena_promotion()
	return TRUE
/// Sets toxin damage to amount.
/mob/living/proc/setToxLoss(var/amount)
	if (status_flags & GODMODE)	return FALSE	//godmode
	toxloss = amount

/// Returns the clone damage this mob has taken.
/mob/living/proc/getCloneLoss()
	return cloneloss

/// Adds amount to clone damage, clamped to the allowed range.
/mob/living/proc/adjustCloneLoss(var/amount)
	if (status_flags & GODMODE)	return FALSE	//godmode
	if (amount > 0 && offline_sleep_protected())	return FALSE
	cloneloss = min(max(cloneloss + amount, FALSE),(maxHealth*2))

/// Sets clone damage to amount.
/mob/living/proc/setCloneLoss(var/amount)
	if (status_flags & GODMODE)	return FALSE	//godmode
	cloneloss = amount

/// Returns the brain damage this mob has taken.
/mob/living/proc/getBrainLoss()
	return brainloss

/// Adds amount to brain damage, clamped to the allowed range. Returns FALSE if the change is ignored.
/mob/living/proc/adjustBrainLoss(var/amount)
	if (status_flags & GODMODE)	return FALSE	//godmode
	if (amount > 0 && offline_sleep_protected())	return FALSE
	brainloss = min(max(brainloss + amount, FALSE),(maxHealth*2))
	if (amount > 0)
		check_arena_promotion()
	return TRUE

/// Sets brain damage to amount.
/mob/living/proc/setBrainLoss(var/amount)
	if (status_flags & GODMODE)	return FALSE	//godmode
	brainloss = amount

/// Returns the halloss (pain) damage of this mob, always 0 here.
/mob/living/proc/getHalLoss()
	return 0

/// Adds amount of pain damage, applied as half as much brute damage.
/mob/living/proc/adjustHalLoss(var/amount)
	adjustBruteLoss(amount * 0.5)

/// Sets pain damage to amount, applied as half as much brute damage.
/mob/living/proc/setHalLoss(var/amount)
	adjustBruteLoss((amount * 0.5)-getBruteLoss())

/// Returns the sum of all kinds of damage this mob has taken.
/mob/living/proc/getTotalLoss()
	return getBruteLoss() + getOxyLoss() + getToxLoss() + getBurnLoss() + getCloneLoss() + getBrainLoss() + getHalLoss()

/// Returns this mob's maximum health.
/mob/living/proc/getMaxHealth()
	return maxHealth
///since gettotalloss() counts halloss it broke the check_instadeath() proc
/mob/living/proc/getTotalDmg()
	return getBruteLoss() + getToxLoss() + getBurnLoss() + getBrainLoss()

/// Sets this mob's maximum health to newMaxHealth.
/mob/living/proc/setMaxHealth(var/newMaxHealth)
	maxHealth = newMaxHealth

/**
 * Performance-optimized check for arena promotions based on damage thresholds.
 */
/mob/living/proc/check_arena_promotion()
	if (!map || map.ID != MAP_WIZARD_BOY || !ishuman(src) || !lastattacker || lastattacker == src || !ishuman(lastattacker))
		return
	if (getTotalDmg() < 90)
		return
	var/mob/living/human/H = lastattacker
	if (!H.client)
		return
	if (!istype(get_area(src), /area/caribbean/houses/nml_one))
		return
	var/obj/map_metadata/wizard_boy/WB = map
	if (WB.check_level(H.client.ckey) == "4")
		WB.change_level(H.client.ckey, "5")
		to_chat(world, "<font size=3 class='wizard'><b>[H.real_name]</b> ([H.key]) has progressed to qualification level 5 (<b>C.H.A.D.</b>) by defeating <b>[real_name]</b> ([key]) in the Arena!</font>")

// ++++ROCKDTBEN++++ MOB PROCS //END

/// Hook returning everything this mob carries. Overridden by living mobs.
/mob/proc/get_contents()


///Recursive function to find everything a mob is holding.
/mob/living/get_contents(var/obj/item/weapon/storage/Storage = null)
	var/list/L = list()

	if (Storage) //If it called itself
		L += Storage.return_inv()
		return L

	else

		L += contents
		for (var/obj/item/weapon/storage/S in contents)	//Check for storage items
			L += get_contents(S)

		return L

/// Returns TRUE when this mob carries an object of exactly type A.
/mob/living/proc/check_contents_for (A)
	var/list/L = get_contents()

	for (var/obj/B in L)
		if (B.type == A)
			return TRUE
	return FALSE


/// Returns TRUE when this mob can be injected by user. Always true by default.
/mob/living/proc/can_inject(var/mob/user, var/error_msg, var/target_zone)
	return TRUE

/// Returns the limb zone this mob aims at, picking randomly when targeting is random.
/mob/living/proc/get_organ_target()
	var/mob/shooter = src
	var/t = shooter:targeted_organ
	if (t == "random")
		t = pick("l_foot","r_foot","l_leg","r_leg","chest","groin","l_arm","r_arm","l_hand","r_hand","eyes","mouth","head")
	if ((t in list( "eyes", "mouth" )))
		t = "head"
	var/obj/item/organ/external/def_zone = ran_zone(t)
	return def_zone


/// heal ONE external organ, organ gets randomly selected from damaged ones.
/mob/living/proc/heal_organ_damage(var/brute, var/burn)
	adjustBruteLoss(-brute)
	adjustBurnLoss(-burn)
	updatehealth()

/// damage ONE external organ, organ gets randomly selected from damaged ones.
/mob/living/proc/take_organ_damage(var/brute, var/burn, var/emp=0)
	if (status_flags & GODMODE)	return FALSE	//godmode
	if (offline_sleep_protected())	return FALSE
	adjustBruteLoss(brute)
	adjustBurnLoss(burn)
	updatehealth()

/// heal MANY external organs, in random order
/mob/living/proc/heal_overall_damage(var/brute, var/burn)
	adjustBruteLoss(-brute)
	adjustBurnLoss(-burn)
	updatehealth()

/// damage MANY external organs, in random order
/mob/living/proc/take_overall_damage(var/brute, var/burn, var/used_weapon = null)
	if (status_flags & GODMODE)	return FALSE	//godmode
	if (offline_sleep_protected())	return FALSE
	adjustBruteLoss(brute)
	adjustBurnLoss(burn)
	updatehealth()

/// Hook for restoring all of this mob's organs. Does nothing by default.
/mob/living/proc/restore_all_organs()
	return



/// Fully revives this mob: heals it, unbuckles it and removes restraints it did not start with.
/mob/living/proc/revive(staff = FALSE)
	rejuvenate()
	if (buckled)
		buckled.unbuckle_mob()
	if (ishuman(src))
		var/mob/living/human/C = src

		if (C.handcuffed && !initial(C.handcuffed))
			C.drop_from_inventory(C.handcuffed)
		C.handcuffed = initial(C.handcuffed)

		if (C.legcuffed && !initial(C.legcuffed))
			C.drop_from_inventory(C.legcuffed)
		C.legcuffed = initial(C.legcuffed)
	ExtinguishMob()
	fire_stacks = 0

/// Fully heals this mob, clearing damage, reagents and bad effects.
/mob/living/proc/rejuvenate()
	if (reagents)
		reagents.clear_reagents()

	// shut down various types of badness
	setToxLoss(0)
	setOxyLoss(0)
	setCloneLoss(0)
	setBrainLoss(0)
	SetParalysis(0)
	SetStunned(0)
	SetWeakened(0)
	// setHalLoss() only heals brute damage, so clear the pain var itself.
	halloss = 0

	// shut down ongoing problems
	radiation = FALSE
	bodytemperature = T20C
	sdisabilities = FALSE
	disabilities = FALSE

	// fix all disseases
	if (ishuman(src))
		var/mob/living/human/H = src
		H.clear_disease()
		if (H.species)
			H.bodytemperature = H.species.body_temperature

	// fix blindness and deafness
	blinded = FALSE
	eye_blind = FALSE
	eye_blurry = FALSE
	ear_deaf = FALSE
	ear_damage = FALSE
	heal_overall_damage(getBruteLoss(), getBurnLoss())

	// fix all of our organs
	restore_all_organs()

	// remove the character from the list of the dead
	if (stat == DEAD)
		dead_mob_list -= src
		register_living_mob(src)
		timeofdeath = FALSE

	// restore us to consciousness
	set_stat(CONSCIOUS)

	// make the icons look correct
	regenerate_appearance()

	return

/// Hook for updating the mob's damage icon. Does nothing by default.
/mob/living/proc/UpdateDamageIcon()
	return

/mob/living/Move(a, b, flag)
	if (!persistence_movement_allowed(src, a))
		return FALSE
	if (buckled)
		return FALSE
	if (using_drone)
		return FALSE
	var/datum/subtile_pull_pair/paired_move = subtile_pull_ownership.owners[src]
	if (paired_move)
		// The pair owns follow planning. Never run this full-tile drag subtree
		// or its completion hook once for each physical pulse.
		if (!paired_move.issued || paired_move.issued.member != src)
			return FALSE
		return ..()

	if (restrained())
		stop_pulling()


	var/moved = FALSE
	var/t7 = TRUE
	if (restrained())
		for (var/mob/living/M in range(src, TRUE))
			if ((M.pulling == src && M.stat == FALSE && !( M.restrained() ) && !storey_out_of_reach(M, src)))
				t7 = null
	// Smooth steps move 2px at a time. Moving west or south, loc changes on the
	// first pulse while the body still covers the old tile, so the pulled object
	// is two tiles away by loc but still touching. Keep the pull and drag it
	// only once the step lands on the tile, when the tile behind is free.
	var/subtile_pull_step = FALSE
	var/mob/living/human/pull_walker
	if (pulling && ishuman(src))
		pull_walker = src
		subtile_pull_step = !!pull_walker.human_subtile_pulse
	if ((t7 && (pulling && ((get_dist(src, pulling) <= 1 || pulling.loc == loc || (subtile_pull_step && isturf(pulling.loc) && bounds_dist(src, pulling) < 32)) && ((client && client.moving) || pull_step_moving())))))
		var/turf/T = loc
		if (subtile_pull_step)
			// West/south steps change loc on the first pulse, so loc is not
			// the tile this step vacates. Drag toward the tile behind it.
			var/datum/human_subtile_pulse/pull_pulse = pull_walker.human_subtile_pulse
			T = get_step(pull_pulse.destination, turn(pull_pulse.direction, 180))
		moved = ..()
		if (subtile_pull_step && (step_x || step_y || (pull_walker.human_subtile_transaction && pull_walker.human_subtile_transaction.fine_step)))
			// Under free movement the pulled thing moves into the tile the
			// body last stood on once the body has wholly left it.
			if (pull_walker.human_subtile_transaction && pull_walker.human_subtile_transaction.fine_step && pulling && isturf(pulling.loc) && !pulling.anchored)
				pull_walker.human_subtile_pull_follow()
			return moved

		if (pulling && pulling.loc)
			if (!( isturf(pulling.loc) ))
				stop_pulling()
				return FALSE

			/////
			if (pulling && pulling.anchored)
				stop_pulling()
				return FALSE
			var/diag = get_dir(src, pulling)
			if ((diag - 1) & diag)
			else
				diag = null
			if ((get_dist(src, pulling) > 1 || diag))
				if (isliving(pulling))
					var/mob/living/M = pulling
					var/ok = TRUE
					if (locate(/obj/item/weapon/grab, M.grabbed_by))
						if (prob(75))
							var/obj/item/weapon/grab/G = pick(M.grabbed_by)
							if (istype(G, /obj/item/weapon/grab))
								for (var/mob/O in viewers(M, null))
									O.show_message(text("<span class = 'red'>[] has been pulled from []'s grip by [].</span>", G.affecting, G.assailant, src), TRUE)
								//G = null
								qdel(G)
						else
							ok = FALSE
						if (locate(/obj/item/weapon/grab, M.grabbed_by.len))
							ok = FALSE
					if (ok)
						var/atom/movable/t = M.pulling
						M.stop_pulling()

						var/area/A = get_area(M)
						if (A.has_gravity)
							//this is the gay blood on floor shit -- Added back -- Skie
							if (M.lying && (prob(M.getBruteLoss() / 6)))
								var/turf/location = M.loc
								if (istype(location, /turf))
									location.add_blood(M)


						step(pulling, get_dir(pulling.loc, T))
						if (t)
							M.start_pulling(t)
				else
					if (pulling)
						if (istype(pulling, /obj/structure/window))
							var/obj/structure/window/W = pulling
							if (W.is_full_window())
								for (var/obj/structure/window/win in storey_contents(get_step(pulling,get_dir(pulling.loc, T)), src))
									stop_pulling()
					if (pulling)
						step(pulling, get_dir(pulling.loc, T))
	else
		stop_pulling()
		moved = ..()

	if (ishuman(src))
		var/mob/living/human/subtile_human = src
		if (subtile_human.human_subtile_pulse)
			return moved
	if (istype(src, /mob/living/simple_animal))
		var/mob/living/simple_animal/subtile_npc = src
		if (subtile_npc.npc_subtile_pulse)
			return moved
	living_movement_completed()
	return moved

/// Returns TRUE when a move without a moving client is still a walked step that drags what the mob pulls (/mob/living/Move); any other move lets go.
/mob/living/proc/pull_step_moving()
	return FALSE

// A spear push or a blast moved a body with forceMove, which skips Move and so
// its slide: a clientless fighter was drawn on the new tile at once (all modes
// video, 2026-12-22 trace). The push slides it like a step.
/// Knocks this body back onto T and draws the push as a slide.
/mob/living/proc/knockback_to(turf/T)
	var/atom/old_loc = loc
	forceMove(T)
	knockback_drawn(old_loc)

/// Hook: a vehicle carrying this body crossed a tile of dx, dy pixels this tick (vehicle_offset.dm). Nothing by default.
/mob/living/proc/vehicle_carry_crossed(dx, dy)
	return

/// Draws a knockback from old_loc; bodies that slide their steps override it.
/mob/living/proc/knockback_drawn(atom/old_loc)
	return

/// Runs the upkeep that follows a completed move, such as closing storage that is out of reach.
/mob/living/proc/living_movement_completed()
	if (s_active && !( s_active in contents ) && get_turf(s_active) != get_turf(src))	//check !( s_active in contents ) first so we hopefully don't have to call get_turf() so much.
		s_active.close(src)

	update_vision_cone()
	if (isturf(loc))
		npc_spatial_index_mob(src)
	// Speech bubbles are client images on the speaker (chat_overlay.dm) and
	// follow them by themselves. Moving the bubble objects along dropped every
	// finished bubble onto the speaker's tile, where they piled up for good.

/// Verb that makes the mob try to break free of a grab, restraint or buckle.
/mob/living/verb/resist()
	set name = "Resist"
	set category = "IC"
	if (usr == src && client)
		client.agent_human_input()
	return attempt_resist()

/mob/living/proc/attempt_resist()
	if (!stat && canClick())
		setClickCooldown(20)
		resist_grab()
		if (!weakened)
			process_resist()
		else
			resist_knockdown()

/// Resist while knocked down; humans push themselves back up (self_help.dm).
/mob/living/proc/resist_knockdown()
	return FALSE

/// Handles the effects of the mob resisting, such as unbuckling. Returns TRUE if it did something.
/mob/living/proc/process_resist()
	if(using_object && istype(using_object, /obj/item/weapon/gun/projectile/automatic/stationary))
		var/obj/item/weapon/gun/projectile/automatic/stationary/HMG = using_object
		HMG.stopped_using(src)

	//unbuckling yourself
	if (buckled)
		spawn() escape_buckle()
		return TRUE

	//Breaking out of a locker?
	if ( loc && (istype(loc, /obj/structure/closet)) )
		var/obj/structure/closet/C = loc
		spawn() C.mob_breakout(src)
		return TRUE


/// Makes this mob free itself from what it is buckled to.
/mob/living/proc/escape_buckle()
	if (buckled)
		buckled.user_unbuckle_mob(src)

/// Handles this mob struggling out of any grab or strangling hold on it.
/mob/living/proc/resist_grab()
	var/resisting = FALSE
	if (choked_by)
		resisting++
		if (prob(15))
			visible_message("<span class='warning'>[src] has struggled and broken free from [choked_by]'s strangling vine!</span>", "<span class='warning'>You have successfully struggled and broken free from [choked_by]'s strangling vine!</span>")
			choked_by.release_mob()
		else
			visible_message("<span class='warning'>[src] struggles desperately against [choked_by]'s strangling vine!</span>", "<span class='warning'>You struggle desperately but fail to break free from [choked_by]'s strangling vine!</span>")
	for (var/obj/O in requests)
		requests.Remove(O)
		qdel(O)
		resisting++
	for (var/obj/item/weapon/grab/G in grabbed_by)
		resisting++
		// Intent decides how: harm strikes, disarm twists, grab grabs back (intent_body.dm).
		if (resist_grab_back(G))
			continue
		switch(G.state)
			if (GRAB_PASSIVE)
				qdel(G)
			if (GRAB_AGGRESSIVE)
				// 19% between equals; strength and dexterity shift it (physical_contest.dm).
				// Grappling schools slip holds more easily (martial_moves.dm).
				if (prob(physical_contest_chance(19, physical_contest_ratio(src, G.assailant, 0.6, 0.4) * martial_grapple_edge(src, G.assailant) * resist_intent_share())))
					if (G.hand_partner)
						visible_message("<span class='warning'>[src] has pulled their hand free of [G.assailant]'s grip!</span>", "<span class='warning'>You have pulled your hand free of [G.assailant]'s grip!</span>")
					else
						visible_message("<span class='warning'>[src] has broken free of [G.assailant]'s grip!</span>", "<span class='warning'>You have broken free of [G.assailant]'s grip!</span>")
					qdel(G)
				else
					resist_strike(G)
			if (GRAB_NECK)
				//If you move when grabbing someone then it's easier for them to break free. Same if the affected mob is immune to stun.
				var/neck_ratio = physical_contest_ratio(src, G.assailant, 0.7, 0.3) * martial_grapple_edge(src, G.assailant) * resist_intent_share()
				if (((world.time - G.assailant.l_move_time < 30 || !stunned) && prob(physical_contest_chance(15, neck_ratio))) || prob(physical_contest_chance(3, neck_ratio)))
					visible_message("<span class='warning'>[src] has broken free of [G.assailant]'s headlock!</span>", "<span class='warning'>You have broken free of [G.assailant]'s headlock!</span>")
					qdel(G)
				else
					resist_strike(G)
	if (resisting)
		visible_message("<span class='danger'>[src] resists!</span>", "<span class ='warning'>You resist!</span>")


/// Verb that toggles whether the mob is resting.
/mob/living/verb/lay_down()
	set name = "Rest"
	set category = "IC"

	resting = !resting
	to_chat(src, SPAN_NOTICE("You are [resting ? "now resting" : "no longer resting"]."))

/// Returns TRUE when this mob has a brain.
/mob/living/proc/has_brain()
	return TRUE

/// Returns TRUE when this mob has eyes.
/mob/living/proc/has_eyes()
	return TRUE

/mob/living/human/drop_from_inventory(var/obj/item/W, var/atom/Target = null)
	if (W in internal_organs)
		return
	return ..()

///damage/heal the mob ears and adjust the deaf amount
/mob/living/adjustEarDamage(var/damage, var/deaf)
	ear_damage = max(0, ear_damage + damage)
	ear_deaf = max(0, ear_deaf + deaf)

///pass a negative argument to skip one of the variable
/mob/living/setEarDamage(var/damage, var/deaf)
	if (damage >= 0)
		ear_damage = damage
	if (deaf >= 0)
		ear_deaf = deaf

/// Returns TRUE when possessor, a ghost with a client, can take over this mob.
/mob/proc/can_be_possessed_by(var/mob/observer/ghost/possessor)
	return istype(possessor) && possessor.client

/mob/living/can_be_possessed_by(var/mob/observer/ghost/possessor)
	if (!..())
		return FALSE
	if (!possession_candidate)
		to_chat(possessor, SPAN_WARNING("That animal cannot be possessed."))
		return FALSE
	if (!possessor.MayRespawn(1,0))
		return FALSE
	return TRUE

/// Lets a ghost possess this mob if it has no player. Returns TRUE on success.
/mob/living/proc/do_possession(var/mob/observer/ghost/possessor)

	if (!(istype(possessor) && possessor.ckey))
		return FALSE

	if (ckey || client)
		to_chat(possessor, SPAN_WARNING("\The [src] already has a player."))
		return FALSE

	message_admins("<span class='adminnotice'>[key_name_admin(possessor)] has taken control of \the [src].</span>", key_name_admin(possessor))
	log_admin("[key_name(possessor)] took control of \the [src].")
	ckey = possessor.ckey
	qdel(possessor)
/*
	if (round_is_spooky(6)) // Six or more active cultists.
		to_chat(src, "<span class='notice'>You reach out with tendrils of ectoplasm and invade the mind of \the [src]...</span>")
		to_chat(src, "<b>You have assumed direct control of \the [src].</b>")
		to_chat(src, "<span class='notice'>Due to the spookiness of the round, you have taken control of the poor animal as an invading, possessing spirit - roleplay accordingly.</span>")
		universal_speak = TRUE
		universal_understand = TRUE
		//cultify() // Maybe another time.
		return*/

	to_chat(src, "<b>You are now \the [src]!</b>")
	to_chat(src, SPAN_NOTICE("Remember to stay in character for a mob of this type!"))
	return TRUE

/mob/living/throw_mode_off()
	in_throw_mode = FALSE
	if (HUDneed.Find("throw"))
		var/obj/screen/HUDthrow/HUD = HUDneed["throw"]
		HUD.update_icon()

/mob/living/throw_mode_on()
	in_throw_mode = TRUE
	if (HUDneed.Find("throw"))
		var/obj/screen/HUDthrow/HUD = HUDneed["throw"]
		HUD.update_icon()

	/*if (var/obj/screen/HUDthrow/HUD in client.screen)
		if (HUD.name == "throw") //in case we don't have the HUD and we use the hotkey
			HUD.toggle_throw_mode()
			break*/

/mob/living/stop_pulling()

	set name = "Stop Pulling"
	set category = "IC"


	var/datum/subtile_pull_pair/paired_move = subtile_pull_ownership.owners[src]
	if (paired_move)
		paired_move.lifecycle_stop("pull_stopped")
	if (pulling)
		SET_LAZY_ON(pulling, pulledby, null)
		SET_LAZY(pulling, null)
/*		if (pullin)
			pullin.icon_state = "pull0"*/
		if (HUDneed.Find("pull"))
			var/obj/screen/HUDthrow/HUD = HUDneed["pull"]
			HUD.update_icon()

/mob/living/start_pulling(var/atom/movable/AM)

	if ( !AM || !usr || src==AM || !isturf(loc) )	//if there's no person pulling OR the person is pulling themself OR the object being pulled is inside something: abort!
		return
	if (subtile_pull_ownership.owners[src] || subtile_pull_ownership.owners[AM])
		to_chat(src, SPAN_NOTICE("Reverse an interrupted smooth pull to alignment before starting another pull."))
		return FALSE
	if (ishuman(src))
		var/mob/living/human/pull_actor = src
		if (pull_actor.human_subtile_pull_enabled && pull_actor.human_subtile_transaction)
			to_chat(src, SPAN_NOTICE("Finish the current smooth step before starting a pull."))
			return FALSE
		// Free movement stops wherever the key is released, so a standing body is
		// usually a few pixels off its tile. Settle it onto its centre tile (its
		// loc) instead of refusing every pull until it happens to stop aligned.
		if (pull_actor.human_subtile_pull_enabled && (pull_actor.step_x || pull_actor.step_y))
			trench_climb_align(pull_actor)

	if ((AM.anchored && !AM.pulls_free()) || istype(AM, /obj/item/football))
		to_chat(src, SPAN_WARNING("It won't budge!"))
		return

	var/mob/M = AM
	if (ismob(AM))

		if (!can_pull_mobs || !can_pull_size)
			to_chat(src, SPAN_WARNING("It won't budge!"))
			return

		if ((mob_size < M.mob_size) && (can_pull_mobs != MOB_PULL_LARGER))
			to_chat(src, SPAN_WARNING("It won't budge!"))
			return

		if ((mob_size == M.mob_size) && (can_pull_mobs == MOB_PULL_SMALLER))
			to_chat(src, SPAN_WARNING("It won't budge!"))
			return

		// If your size is larger than theirs and you have some
		// kind of mob pull value AT ALL, you will be able to pull
		// them, so don't bother checking that explicitly.

		if (!ishuman(src))
			M.LAssailant = null
		else
			M.LAssailant = usr

	else if (isobj(AM))
		var/obj/I = AM
		if (!can_pull_size || can_pull_size < I.w_class || istype(I, /obj/item/football))
			to_chat(src, SPAN_WARNING("It won't budge!"))
			return

	if (pulling)
		var/pulling_old = pulling
		stop_pulling()
		// Are we pulling the same thing twice? Just stop pulling.
		if (pulling_old == AM)
			return

	if (AM.anchored && !AM.pulled_free(src)) // anvil_moving.dm
		return

	SET_LAZY(pulling, AM)
	SET_LAZY_ON(AM, pulledby, src)

	if (HUDneed.Find("pull"))
		var/obj/screen/HUDthrow/HUD = HUDneed["pull"]
		HUD.update_icon()

	//Attempted fix for people flying away through space when cuffed and dragged.
	if (ismob(AM))
		var/mob/pulled = AM
		pulled.inertia_dir = FALSE

/// Shakes this object briefly to show it was hit.
/atom/movable/proc/receive_damage(atom/A)
	var/pixel_x_diff = rand(-3,3)
	var/pixel_y_diff = rand(-3,3)
	// Parallel, so a hit does not cut a walker's step slide (see do_attack_animation).
	animate(src, pixel_x = pixel_x + pixel_x_diff, pixel_y = pixel_y + pixel_y_diff, time = 2, flags = ANIMATION_PARALLEL)
	animate(pixel_x = initial(pixel_x), pixel_y = initial(pixel_y), time = 2)

/mob/living/receive_damage(atom/A)
	..()

/// Keeps the mob's Life running on a timer when it would otherwise be stalled, until it dies.
/mob/living/proc/forcelife()
	if (src && stat != DEAD)
		life_forced = TRUE
		spawn(10)
			if (world.realtime>=last_life_tick+9 && !persistence_life_frozen(src) && !persistence_load_holds_life() && !persistence_restore_holds_life(src))
				Life()
			forcelife()
	else if (src)
		life_forced = FALSE
	else
		return
/// Hook for slipping on slipped_on for stun_duration. Returns FALSE by default, so the mob does not slip.
/mob/living/proc/slip(var/slipped_on,stun_duration=8)
	return FALSE
