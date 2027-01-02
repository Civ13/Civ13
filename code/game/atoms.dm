/// The base of everything that exists on the map: turfs, areas, objects and mobs.
///
/// Holds what every map thing shares - examine text, fingerprints and blood, reagents, attack and click entry points, explosion and fire reactions. Things that can move add to it in [/atom/movable].
/atom
	layer = 2
	appearance_flags = TILE_BOUND
	var/level = 2
	var/flags = FALSE

	var/list/fingerprints
	var/list/fingerprintshidden
	var/fingerprintslast = null

	var/list/blood_DNA
	var/was_bloodied
	var/blood_color
	var/last_bumped = FALSE
	var/pass_flags = FALSE
	var/throwpass = FALSE
	var/germ_level = GERM_LEVEL_AMBIENT // The higher the germ level, the more germ on the atom.
	var/simulated = TRUE //filter for actions - used by lighting overlays
	var/fluorescent // Shows up under a UV light.
	var/allow_spin = TRUE
	var/initial_opacity = FALSE

	///Chemistry.
	var/datum/reagents/reagents = null

	//var/chem_is_open_container = FALSE
	// replaced by OPENCONTAINER flags and atom/proc/is_open_container()
	///Chemistry.

	var/radiation = 0

	var/list/mergewith
/atom/Destroy()
	if (reagents)
		qdel(reagents)
		reagents = null
	. = ..()

/// Whether this atom joins up with W, as walls and fences do. FALSE by default.
/atom/proc/can_join_with(var/atom/W)
	return FALSE
/// Recomputes joins with neighbouring atoms, updating self and others as asked. Does nothing by default.
/atom/proc/check_relatives(var/update_self = FALSE, var/update_others = FALSE)
	return FALSE

/// Joins an adjusting object to matching neighbours: with update_self its
/// icon_state becomes base_state plus the joined directions, and with
/// update_others each matching neighbour rejoins too. Shared by covers, the
/// Japanese barricade and the Abashiri and medieval windows.
/proc/join_neighbours(atom/A, adjusts, base_state, update_self, update_others)
	if (!adjusts)
		return
	var/junction
	if (update_self)
		junction = FALSE
	for (var/checkdir in cardinal)
		var/turf/T = get_step(A, checkdir)
		for(var/atom/CV in storey_contents(T, A))
			if (!A.can_join_with(CV))
				continue
			if (update_self)
				junction |= get_dir(A,CV)
			if (update_others)
				CV.check_relatives(1,0)
	if (!isnull(junction))
		A.icon_state = "[base_state][junction]"

/// Whether mover may enter this atom's turf towards target. By default anything passes a non-dense atom.
/atom/proc/CanPass(atom/movable/mover, turf/target, height=1.5, air_group = FALSE)
	//Purpose: Determines if the object (or airflow) can pass this atom.
	//Called by: Movement, airflow.
	//Inputs: The moving atom (optional), target turf, "height" and air group
	//Outputs: Boolean if can pass.

	return (!density || !height || air_group)


/// Shows hidden blood traces on this atom (luminol). Does nothing by default.
/atom/proc/reveal_blood()
	return

/// Adds gas giver to this atom's air. Unused stub; returns null.
/atom/proc/assume_air(datum/gas_mixture/giver)
	return null

/// Removes amount of gas from this atom's air. Unused stub; returns null.
/atom/proc/remove_air(amount)
	return null

/// The gas mixture this atom sits in, from its location.
/atom/proc/return_air()
	if (loc)
		return loc.return_air()
	else
		return null

/// Called when the atom's reagents change. Does nothing by default.
/atom/proc/on_reagent_change()
	return

/// Called when AM bumps into this atom. Does nothing by default.
/atom/proc/Bumped(AM as mob|obj)
	return

/// Convenience proc to see if a container is open for chemistry handling
/// returns true if open
/// false if closed
/atom/proc/is_open_container()
	return flags & OPENCONTAINER

/*//Convenience proc to see whether a container can be accessed in a certain way.

	proc/can_subract_container()
		return flags & EXTRACT_CONTAINER

	proc/can_add_container()
		return flags & INSERT_CONTAINER
*/

/// Whether mover may leave this atom's turf towards target. TRUE by default.
/atom/proc/CheckExit(atom/movable/mover, turf/target, exit_direction = null)
	return TRUE

/// Only an authenticated executing experimental large-animal pulse installs a
/// frame. Ordinary movement and native parent Uncross results stay unchanged.
/obj/Uncross(atom/movable/mover, atom/newloc)
	. = ..()
	if (!. || !istype(mover, /mob/living/simple_animal))
		return .
	var/mob/living/simple_animal/A = mover
	var/datum/npc_subtile_large_frame/F = A.npc_subtile_large_frame
	if (!F)
		return .
	return F.check_exit(src)

/// Reaction to an electromagnetic pulse of severity. Does nothing by default.
/atom/proc/emp_act(var/severity)
	return

/// Called before projectile P hits this atom. Does nothing by default.
/atom/proc/pre_bullet_act(var/obj/item/projectile/P)

/// Projectile P hits this atom at def_zone. Shells also blast structures.
/atom/proc/bullet_act(var/obj/item/projectile/P, def_zone)
	P.on_hit(src, FALSE, def_zone)
	if (istype(P, /obj/item/projectile/shell) && istype (src, /obj/structure))
		ex_act(3.0)
	. = FALSE

/// Whether this atom is inside container, given as a type or an instance.
/atom/proc/in_contents_of(container)//can take class or object instance as argument
	if (ispath(container))
		if (istype(loc, container))
			return TRUE
	else if (src in container)
		return TRUE
	return

/*
 *	atom/proc/search_contents_for (path,list/filter_path=null)
 * Recursevly searches all atom contens (including contents contents and so on).
 *
 * ARGS: path - search atom contents for atoms of this type
 *	   list/filter_path - if set, contents of atoms not of types in this list are excluded from search.
 *
 * RETURNS: list of found atoms
 */

/// Contents of this atom of type path, optionally only those also of a type in filter_path.
/atom/proc/search_contents_for (path,list/filter_path=null)
	var/list/found = list()
	for (var/atom/A in src)
		if (istype(A, path))
			found += A
		if (filter_path)
			var/pass = FALSE
			for (var/type in filter_path)
				pass |= istype(A, type)
			if (!pass)
				continue
		if (A.contents.len)
			found += A.search_contents_for (path,filter_path)
	return found





//All atoms
/// Shows user this atom's description at distance; infix and suffix are added to the name line.
/atom/proc/examine(mob/user, var/distance = -1, var/infix = "", var/suffix = "")
	//This reformat names to get a/an properly working on item descriptions when they are bloody
	var/f_name = "\a [src][infix]."
	if (blood_DNA && !istype(src, /obj/effect/decal))
		if (gender == PLURAL)
			f_name = "some "
		else
			f_name = "a "
		if (blood_color != "#030303")
			f_name += "<span class='danger'>blood-stained</span> [name][infix]!"
		else
			f_name += "oil-stained [name][infix]."

	// Bystanders cannot see inside a container, so examining its contents is private.
	if (!isobserver(user))
		if (istype(loc, /obj/item/weapon/storage))
			to_chat(user, "<font size =1>You look at \the [src].</font>")
		else
			user.visible_message("<font size=1>[user.name] looks at \the [src].</font>", "<font size =1>You look at \the [src].</font>")

	to_chat(user, "\icon[getFlatIcon(src)] That's [f_name] [suffix]")

	if(desc) // If the description is not null.
		to_chat(user, desc)
	user.recall_examined_thing(src) // recognition_references.dm
	examine_dye_prompt(user) // furniture_fabric_dye.dm

	return distance == -1 || within_reach(src, user, distance)

///called to set the atom's dir and used to add behaviour to dir-changes
/atom/proc/set_dir(new_dir)
	var/old_dir = dir
	if (new_dir == old_dir)
		return FALSE

	dir = new_dir
	GLOB.dir_set_event.raise_event(src, old_dir, new_dir)
#ifdef CORE_HAS_FOG_VIEW
	if (ismob(src))
		var/mob/M = src
		if (M.client && M.client.fog_view)
			fog_view_refresh_beam(M)
#endif
	return TRUE

/// Explosion damage. Does nothing by default.
/atom/proc/ex_act()
	return


/// Fire reaches this atom: flammable objects may burn to ash.
/atom/proc/fire_act()
	if (isobject(src))
		var/obj/NS = src
		if (!NS.flammable)
			return
		else
			if(istype(NS, /obj/item/stack/material/wood))
				var/obj/item/stack/material/wood/W = NS
				if(W.ash_production) //Needed to not break the ash production from wood
					return
			if (prob(27))
				visible_message("<span class = 'warning'>\The [NS] is burned away.</span>")
				if (prob(3))
					new/obj/effect/effect/smoke(loc)
				qdel(src)
	else
		return

/// Melts the atom. Does nothing by default.
/atom/proc/melt()
	return

/// Thrown AM hits this atom; dense atoms stop it.
/atom/proc/hitby(atom/movable/AM as mob|obj)
	if (density)
		AM.throwing = FALSE
	if (istype(AM, /obj/item/weapon/snowball))
		var/obj/item/weapon/snowball/SB = AM
		SB.icon_state = "snowball_hit"
		SB.update_icon()
		spawn(6)
			qdel(SB)
		return
	return

/// Records M's touch in the admin-only hidden fingerprint log.
/atom/proc/add_hiddenprint(mob/living/M as mob)
	if (isnull(M)) return
	if (isnull(M.key)) return
	if (ishuman(M))
		var/mob/living/human/H = M
		if (!istype(H.dna, /datum/dna))
			return FALSE
		if (H.gloves)
			if (fingerprintslast != H.key)
				fingerprintshidden += text("\[[time_stamp()]\] (Wearing gloves). Real name: [], Key: []",H.real_name, H.key)
				fingerprintslast = H.key
			return FALSE
		if (!( fingerprints ))
			if (fingerprintslast != H.key)
				fingerprintshidden += text("\[[time_stamp()]\] Real name: [], Key: []",H.real_name, H.key)
				fingerprintslast = H.key
			return TRUE
	else
		if (fingerprintslast != M.key)
			fingerprintshidden += text("\[[time_stamp()]\] Real name: [], Key: []",M.real_name, M.key)
			fingerprintslast = M.key
	return

/// Leaves M's fingerprints on this atom (unless gloved, without ignoregloves) and logs the touch.
/atom/proc/add_fingerprint(mob/living/M as mob, ignoregloves = FALSE)
	if (isnull(M)) return
	if (isnull(M.key)) return
	if (ishuman(M))
		//Add the list if it does not exist.
		if (!fingerprintshidden)
			fingerprintshidden = list()

		//First, make sure their DNA makes sense.
		var/mob/living/human/H = M
		if (!istype(H.dna, /datum/dna) || !H.dna.uni_identity || (length(H.dna.uni_identity) != 32))
			if (!istype(H.dna, /datum/dna))
				H.dna = new /datum/dna(null)
				H.dna.real_name = H.real_name
		H.check_dna()

		//Now, deal with gloves.
		if (H.gloves && H.gloves != src)
			if (fingerprintslast != H.key)
				fingerprintshidden += text("\[[]\](Wearing gloves). Real name: [], Key: []",time_stamp(), H.real_name, H.key)
				fingerprintslast = H.key
			H.gloves.add_fingerprint(M)

		//Deal with gloves the pass finger/palm prints.
		if (!ignoregloves)
			if (H.gloves && H.gloves != src)
				if(istype(H.gloves, /obj/item/clothing/gloves))
					var/obj/item/clothing/gloves/G = H.gloves
					if(!prob(G.fingerprint_chance))
						return 0

		//More adminstuffz
		if (fingerprintslast != H.key)
			fingerprintshidden += text("\[[]\]Real name: [], Key: []",time_stamp(), H.real_name, H.key)
			fingerprintslast = H.key

		//Make the list if it does not exist.
		if (!fingerprints)
			fingerprints = list()

		//Hash this shit.
		var/full_print = H.get_full_print()

		// Add the fingerprints
		//
		if (fingerprints[full_print])
			switch(stringpercent(fingerprints[full_print]))		//tells us how many stars are in the current prints.

				if (28 to 32)
					if (prob(1))
						fingerprints[full_print] = full_print 		// You rolled a one buddy.
					else
						fingerprints[full_print] = stars(full_print, rand(0,40)) // 24 to 32

				if (24 to 27)
					if (prob(3))
						fingerprints[full_print] = full_print	 	//Sucks to be you.
					else
						fingerprints[full_print] = stars(full_print, rand(15, 55)) // 20 to 29

				if (20 to 23)
					if (prob(5))
						fingerprints[full_print] = full_print		//Had a good run didn't ya.
					else
						fingerprints[full_print] = stars(full_print, rand(30, 70)) // 15 to 25

				if (16 to 19)
					if (prob(5))
						fingerprints[full_print] = full_print		//Welp.
					else
						fingerprints[full_print]  = stars(full_print, rand(40, 100))  // FALSE to 21

				if (0 to 15)
					if (prob(5))
						fingerprints[full_print] = stars(full_print, rand(0,50)) 	// small chance you can smudge.
					else
						fingerprints[full_print] = full_print

		else
			fingerprints[full_print] = stars(full_print, rand(0, 20))	//Initial touch, not leaving much evidence the first time.


		return TRUE
	else
		//Smudge up dem prints some
		if (fingerprintslast != M.key)
			fingerprintshidden += text("\[[]\]Real name: [], Key: []",time_stamp(), M.real_name, M.key)
			fingerprintslast = M.key

	//Cleaning up shit.
	if (fingerprints && !fingerprints.len)
		qdel(fingerprints)
	return


/// Copies this atom's fingerprints, hidden prints and fibres to A.
/atom/proc/transfer_fingerprints_to(var/atom/A)

	if (!istype(A.fingerprints,/list))
		A.fingerprints = list()

	if (!istype(A.fingerprintshidden,/list))
		A.fingerprintshidden = list()

	if (!istype(fingerprintshidden, /list))
		fingerprintshidden = list()

	//skytodo
	//A.fingerprints |= fingerprints			//detective
	//A.fingerprintshidden |= fingerprintshidden	//admin
	if (A.fingerprints && fingerprints)
		A.fingerprints |= fingerprints.Copy()			//detective
	if (A.fingerprintshidden && fingerprintshidden)
		A.fingerprintshidden |= fingerprintshidden.Copy()	//admin	A.fingerprintslast = fingerprintslast


///returns TRUE if made bloody, returns FALSE otherwise
/atom/proc/add_blood(mob/living/human/M as mob)
	if (flags & NOBLOODY)
		return FALSE

	if (!blood_DNA || !istype(blood_DNA, /list))	//if our list of DNA doesn't exist yet (or isn't a list) initialise it.
		blood_DNA = list()

	was_bloodied = TRUE
	blood_color = "#A10808"
	
	if (istype(M))
		if (!istype(M.dna, /datum/dna))
			M.dna = new /datum/dna(null)
			M.dna.real_name = M.real_name
		M.check_dna()
		if (M.species)
			blood_color = M.species.blood_color
		if (M.droid)
			blood_color = "#030303"
	. = TRUE
	return TRUE

/// Puts vomit from M on this turf; toxvomit gives the toxic look.
/atom/proc/add_vomit_floor(mob/living/human/M as mob, var/toxvomit = FALSE)
	if ( istype(src, /turf) )
		var/obj/effect/decal/cleanable/vomit/this = new /obj/effect/decal/cleanable/vomit(src)
		loft_decal_lay(this, storey_of(M)) // loft_storeys.dm: on the storey it was brought up on

		// Make toxins vomit look different
		if (toxvomit)
			this.icon_state = "vomittox_[pick(1,4)]"

/// Puts bloody vomit from M on this turf.
/atom/proc/add_vomit_floor_bloody(mob/living/human/M as mob, var/toxvomit = FALSE)
	if ( istype(src, /turf) )
		loft_decal_lay(new /obj/effect/decal/cleanable/vomit/bloody(src), storey_of(M))


/// Cleans blood and germs off this atom. Returns TRUE if it had blood.
/atom/proc/clean_blood()
	if (!simulated)
		return
	fluorescent = FALSE
	germ_level = FALSE
	if (istype(blood_DNA, /list))
		blood_DNA = null
		return TRUE

/// Whether this atom has pass flag passflag.
/atom/proc/checkpass(passflag)
	return pass_flags&passflag

/// Whether the atom is in space. Always FALSE here.
/atom/proc/isinspace()
	return FALSE

// Show a message to all mobs and objects in sight of this atom
// Use for objects performing visible actions
// message is output to anyone who can see, e.g. "The [src] does something!"
// blind_message (optional) is what blind people will hear e.g. "You hear something!"
/// Shows message to everyone who can see this atom and blind_message to those who only hear it.
/atom/proc/visible_message(var/message, var/blind_message)

	var/list/see = get_mobs_or_objects_in_view(7,src, TRUE, FALSE) | viewers(get_turf(src), null)
	// People named in the line are shown by the name each viewer knows (recognition.dm).
	var/list/subjects = recognition_subjects(message, see)

	for (var/I in see)
		if (isobj(I))
			spawn(0)
				if (I) //It's possible that it could be deleted in the meantime.
					var/obj/O = I
					O.show_message( message, TRUE, blind_message, 2)
		else if (ismob(I))
			var/mob/M = I
			// A viewer seeing past walls from high ground sees only what the
			// height rule shows it (los_terrain.dm).
			if (M.see_invisible >= invisibility && !los_height_message_hidden(M, src) && !storey_sight_hidden(M, src)) // Cannot view the invisible, nor through a loft floor
				M.show_message(subjects ? M.recognize_in(message, subjects) : message, TRUE, blind_message, 2)
			else if (blind_message)
				M.show_message(blind_message, 2)

/// Show a message to all mobs and objects in earshot of this atom
/// Use for objects performing audible actions
/// message is the message output to anyone who can hear.
/// deaf_message (optional) is what deaf people will see.
/// hearing_distance (optional) is the range, how many tiles away the message can be heard.
/atom/proc/audible_message(var/message, var/deaf_message, var/hearing_distance)

	var/range = 7
	if (hearing_distance)
		range = hearing_distance
	var/list/hear = get_mobs_or_objects_in_view(range,src)

	for (var/I in hear)
		if (isobj(I))
			spawn(0)
				if (I) //It's possible that it could be deleted in the meantime.
					var/obj/O = I
					O.show_message( message, 2, deaf_message, TRUE)
		else if (ismob(I))
			var/mob/M = I
			M.show_message( message, 2, deaf_message, TRUE)

/atom/Entered(var/atom/movable/AM, var/atom/old_loc, var/special_event)
	if (loc && special_event == MOVED_DROP)
		AM.forceMove(loc, MOVED_DROP)
		return CANCEL_MOVE_EVENT
	return ..()

/turf/Entered(var/atom/movable/AM, var/atom/old_loc, var/special_event)
	return ..(AM, old_loc, FALSE)

//Kicking
/// user kicks this atom, if adjacent and able.
/atom/proc/kick_act(mob/living/human/user)
	if (!user.canClick())
		return
	//They're not adjcent to us so we can't kick them. Can't kick in straightjacket or while being incapacitated (except lying), can't kick while legcuffed or while being locked in closet
	if(!Adjacent(user) || user.incapacitated(INCAPACITATION_STUNNED|INCAPACITATION_KNOCKOUT|INCAPACITATION_BUCKLED_PARTIALLY|INCAPACITATION_BUCKLED_FULLY) \
		|| istype(user.loc, /obj/structure/closet))
		return

	if(user.handcuffed && prob(45) && !user.incapacitated(INCAPACITATION_FORCELYING))//User can fail to kick smbd if cuffed
		user.visible_message(SPAN_DANGER("[user.name] loses \his balance while trying to kick \the [src]."), \
					" You lost your balance.")
		user.Weaken(1)
		return

	if(user.middle_click_intent == "kick")//We're in kick mode, we can kick.
		for(var/limbcheck in list("l_leg","r_leg"))//But we need to see if we have legs.
			var/obj/item/organ/affecting = user.get_organ(limbcheck)
			if(!affecting)//Oh shit, we don't have have any legs, we can't kick.
				return 0

		user.setClickCooldown(16)
		user.limb_act("kick", FALSE)
		return 1 //We do have legs now though, so we can kick.

//Biting
/// user bites this atom (a human), if adjacent and able.
/atom/proc/bite_act(mob/living/human/user)
	if (!user.canClick())
		return
	if(!Adjacent(user) || user.incapacitated(INCAPACITATION_STUNNED|INCAPACITATION_KNOCKOUT) || istype(user.loc, /obj/structure/closet) || !ishuman(src))
		return
	if(user.pacifist)
		to_chat(user, "<font color='yellow'><big><b>I don't want to bite!</b></big></font>")
		return
	var/mob/living/human/target = src
	if(user.middle_click_intent == "bite")//We're in bite mode, so bite the opponent
		var/limbcheck = bite_target_zone(user)
		if(limbcheck)
			var/obj/item/organ/external/affecting = target.get_organ(limbcheck)
			if(!affecting)
				to_chat(user, SPAN_NOTICE("[src] is missing that body part."))
				return FALSE
			else
				user.limb_act("bite")
				visible_message("<span class='danger'>[user] bites the [src]'s [affecting.name]!</span>","<span class='danger'>You bite the [src]'s [affecting.name]!</span>")
				if (ishuman(src) && ishuman(user))
					if (user.werewolf && user.body_build.name != "Default")
						affecting.createwound(BRUISE, rand(15,21)*user.getStatCoeff("strength"))
						if (prob(20))
							target.werewolf = 1
					else
						affecting.createwound(BRUISE, rand(6,9)*user.getStatCoeff("strength"))
					target.emote("painscream")
				else
					target.adjustBruteLoss(rand(6,7))
				if (prob(30))
					if (limbcheck == "l_hand")
						if (target.l_hand)
							// Disarm left hand
							//Urist McAssistant dropped the macguffin with a scream just sounds odd. Plus it doesn't work with NO_PAIN
							target.visible_message("<span class='danger'>[target] drops \the [target.l_hand]!</span>")
							target.drop_l_hand()
					if (limbcheck == "r_hand")
						if (target.r_hand)
							// Disarm right hand
							target.visible_message("<span class='danger'>[target] drops \the [target.r_hand]!</span>")
							target.drop_r_hand()
		else
			to_chat(user, SPAN_NOTICE("[src] has no arm or hand you can reach to bite!"))
			return FALSE

		user.setClickCooldown(25)
		return TRUE

// Standing people bite an arm or hand. An aimed arm or hand is bitten as aimed;
// any other aim (the default chest, head, legs) bites an arm or hand instead
// of refusing, on the same side for a leg or foot. Werewolves bite anywhere.
/// The body part user's bite lands on, from their aimed zone.
/atom/proc/bite_target_zone(mob/living/human/user)
	var/zone = user.targeted_organ
	if (zone == "random")
		zone = pick("l_arm","r_arm","l_hand","r_hand")
	if (user.werewolf || (zone in list("l_hand","r_hand","l_arm","r_arm")))
		return zone
	var/list/candidates
	if (zone in list("l_leg","l_foot"))
		candidates = list("l_hand","l_arm")
	else if (zone in list("r_leg","r_foot"))
		candidates = list("r_hand","r_arm")
	else
		candidates = list("l_arm","r_arm","l_hand","r_hand")
	if (ishuman(src))
		var/mob/living/human/target = src
		for (var/candidate in candidates.Copy())
			if (!target.get_organ(candidate))
				candidates -= candidate
		if (!candidates.len)
			for (var/fallback in list("l_arm","r_arm","l_hand","r_hand"))
				if (target.get_organ(fallback))
					candidates += fallback
	return candidates.len ? pick(candidates) : null

//Jumping
/// user jumps towards target.
/atom/proc/jump_act(atom/target, mob/living/human/user)
	if (!user.canClick())
		return
	//No jumping on the ground dummy && No jumping in space && No jumping in straightjacket or while being incapacitated (except handcuffs) && No jumping vhile being legcuffed or locked in closet
	if(user.incapacitated(INCAPACITATION_STUNNED|INCAPACITATION_KNOCKOUT|INCAPACITATION_BUCKLED_PARTIALLY|INCAPACITATION_BUCKLED_FULLY|INCAPACITATION_FORCELYING) || user.isinspace() \
		|| istype(user.loc, /obj/structure/closet))
		return
	if (user.handcuffed && !isnull(user.pulledby)) // Can't jump while being handcuffed and pulled by someone
		return
	for(var/limbcheck in list("l_leg","r_leg"))//But we need to see if we have legs.
		var/obj/item/organ/affecting = user.get_organ(limbcheck)
		if(!affecting)//Oh shit, we don't have have any legs, we can't jump.
			return
	var/maxdist = 2
	if (ishuman(user))
		if (user.gorillaman)
			maxdist = 3
	if (istype(target, /turf/floor/beach/water) || user.stats["stamina"][1] <= 25 || get_dist(target,user)>maxdist)
		return
	if ((istype(target, /obj) && target.density == TRUE) || (istype(target, /turf) && target.density == TRUE))
		return
	for (var/obj/O in range(1,user))
		if (istype(O, /obj/structure/vehicleparts/frame))
			return
	for (var/obj/O in storey_contents(get_turf(target), user))
		if (O.density)
			to_chat(user, SPAN_DANGER("You hit the [O]!"))
			user.adjustBruteLoss(rand(2,7))
			user.Weaken(2)
			user.setClickCooldown(22)
			return

	//is there a wall in the way?
	if (get_dist(target,user)==2)
		var/dir_to_tgt = get_dir(user,target)
		for(var/obj/O in range(1,user))
			if ((get_dir(user,O) in nearbydirections(dir_to_tgt)) && (O.density == TRUE || istype(O, /obj/structure/window/barrier/railing)))
				to_chat(user, SPAN_DANGER("You hit the [O]!"))
				user.adjustBruteLoss(rand(2,7))
				user.Weaken(2)
				user.setClickCooldown(22)
				return
			if (istype(O, /obj/structure/vehicleparts/frame))
				var/obj/structure/vehicleparts/frame/F = O
				if (!F.CanPass())
					to_chat(user, SPAN_DANGER("You hit the [F.axis]!"))
					user.adjustBruteLoss(rand(2,7))
					user.Weaken(2)
					user.setClickCooldown(22)
					return

		for(var/turf/T in range(1,user))
			if ((get_dir(user,T) in nearbydirections(dir_to_tgt)) && T.density == TRUE)
				to_chat(user, SPAN_DANGER("You hit the [T]!"))
				user.adjustBruteLoss(rand(2,7))
				user.Weaken(2)
				user.setClickCooldown(22)
				return
	if (maxdist == 3 && get_dist(target,user)==3)
		var/dir_to_tgt = get_dir(user,target)
		for(var/obj/O in range(2,user))
			if ((get_dir(user,O) in nearbydirections(dir_to_tgt)) && (O.density == TRUE || istype(O, /obj/structure/window/barrier/railing)))
				to_chat(user, SPAN_DANGER("You hit the [O]!"))
				user.adjustBruteLoss(rand(2,7))
				user.Weaken(2)
				user.setClickCooldown(22)
				return
		for(var/turf/T in range(2,user))
			if ((get_dir(user,T) in nearbydirections(dir_to_tgt)) && T.density == TRUE)
				to_chat(user, SPAN_DANGER("You hit the [T]!"))
				user.adjustBruteLoss(rand(2,7))
				user.Weaken(2)
				user.setClickCooldown(22)
				return
	//Nice, we can jump, let's do that then.
	playsound(user, user.gender == MALE ? 'sound/effects/jump_male.ogg' : 'sound/effects/jump_female.ogg', 25)
	user.visible_message("[user] jumps.")
	user.stats["stamina"][1] = max(user.stats["stamina"][1] - rand(20,40), 0)
	user.body_motion_jump()
	user.throw_at(target, 5, 0.5, user)
	user.setClickCooldown(22)
