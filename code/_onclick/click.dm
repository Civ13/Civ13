// decisecond click delay (above and beyond mob/next_move)
/mob/var/next_click = 0

/*	Alternately, you could hardcode every mob's variation in a flat ClickOn() proc; however,
	that's a lot of code duplication and is hard to maintain.
	Note that this proc can be overridden, and is in the case of screen objects.*/
/atom/Click(var/location, var/control, var/params)
	if (src && usr)
		usr.blackout_click_trace("atom_entry")
		usr.ClickOn(los_click_target(usr, src), params)

/atom/DblClick(var/location, var/control, var/params)
	if (src && usr)
		usr.DblClickOn(los_click_target(usr, src), params)

// A click on a world object that geometric line of sight hides from the
// clicker acts on that object's tile instead. Shots and throws still go to the
// spot, but nothing names, examines or locks onto what is hidden there.
/proc/los_click_target(mob/user, atom/A)
	if (!ismovable(A) || !isturf(A.loc))
		return A
	// ClickOn refuses clicks inside the cooldown, so skip the sight check.
	if (world.time <= user.next_click)
		return A.loc
	if (los_read_allowed(user, A, "click"))
		return A
	return A.loc

/*	Standard mob ClickOn()
	Handles exceptions: Buildmode (unused), middle click, modified clicks, mech actions
	  After that, mostly just check your state, check whether you're holding an item,
	  check whether you're adjacent to the target, then pass off the click to whoever
	  is recieving it.
	The most common are:
	* mob/UnarmedAttack(atom,adjacent) - used here only when adjacent, with no item in hand; in the case of humans, checks gloves
	* atom/attackby(item,user) - used only when adjacent
	* item/afterattack(atom,user,adjacent,params) - used both ranged and adjacent
	* mob/RangedAttack(atom,params) - used only ranged, only used for tk and laser eyes but could be changed */
/mob/proc/ClickOn(var/atom/A, var/params)
	blackout_click_trace("entry")
	if (!isatom(A))
		blackout_click_trace("invalid_target")
		return
	if (world.time <= next_click) // Hard check, before anything else, to avoid crashing
		blackout_click_trace("click_clock")
		return
	next_click = world.time + 1
	// Held still while they leave for another land (travel_hold.dm).
	if (travel_hold_input(src))
		return
	/*if (client.buildmode)  //unused now
		build_click(src, client.buildmode, params, A)
		return*/
	var/list/modifiers = params2list(params)
	// Travellers leaving, their things and their ship are not to be touched;
	// they can still be looked at (travel_hold.dm).
	if (travel_holds && !(modifiers["shift"] && !modifiers["ctrl"] && !modifiers["alt"] && !modifiers["middle"]) && travel_hold_refuses(src, A))
		return
	// A deliberate pile selection resumes here as one ordinary click, keeping
	// the normal facing, hand, reach, cooldown and attack dispatch below.
	if (modifiers["shift"] && modifiers["alt"] && !modifiers["ctrl"] && !modifiers["middle"] && !modifiers["right"] && ishuman(src))
		var/mob/living/human/H = src
		var/turf/site = isturf(A) ? A : A.loc
		if (isturf(site) && H.item_pile_can_choose(site))
			var/list/options = item_pile_options(H, site)
			if (item_pile_has_choice(options))
				var/obj/item/selected = H.item_pile_choose(site, options)
				if (!selected)
					return
				A = selected
				params = "left=1"
				modifiers = params2list(params)
	var/icon_x = text2num(modifiers["icon-x"])
	var/icon_y = text2num(modifiers["icon-y"])
	if (modifiers["shift"] && modifiers["ctrl"])
		blackout_click_trace("ctrl_shift")
		CtrlShiftClickOn(A)
		return
	if (modifiers["shift"] && modifiers["middle"])
		blackout_click_trace("shift_middle")
		ShiftMiddleClickOn(A)
		return
	if (modifiers["middle"])
		blackout_click_trace("middle")
		MiddleClickOn(A)
		return
	if (modifiers["shift"])
		blackout_click_trace("shift")
		ShiftClickOn(A)
		return
	if (modifiers["alt"])
		blackout_click_trace("alt")
		AltClickOn(A)
		return
	if (modifiers["ctrl"])
		blackout_click_trace("ctrl")
		CtrlClickOn(A)
		return
	blackout_click_trace("ordinary")
	if (ishuman(src)) //src is user who is click and human
		var/mob/living/human/H = src
		if (wall_marking_click(H, A)) // marking walls out (wall_marks.dm)
			return
		if (H.window_lob_click(A, modifiers["right"]))
			return
		if (istype(H.shoes, /obj/item/clothing/shoes/football)) //TODO TO DO: move it to football.dm
			if (H.football)
				var/obj/item/football/FB = H.football
				H.limb_blow_next = "kick"
				H.do_attack_animation(H.football)
				SET_WEAK_ON(H, football, null)
				SET_WEAK_ON(FB, owner, null)
				SET_WEAK_ON(FB, last_owner, H)
				FB.throw_at(A, FB.throw_range, FB.throw_speed, H)
				SET_WEAK_ON(FB, owner, null)
				SET_WEAK_ON(H, football, null)
				H.do_attack_animation(get_step(H,H.dir))
				playsound(loc, 'sound/effects/football_kick.ogg', 100, 1)
				visible_message("[src] kicks \the [FB.name].")
				return
			else if (ishuman(A) && within_reach(H, A)) //if we dont have the ball, try to apply pressure and take the ball without tackling
				H.football_pressure(A)
				return
		if (istype(H.get_active_hand(), /obj/item/weapon/flamethrower)) //TO DO TODO: move it to flamethrower.dm
			var/obj/item/weapon/flamethrower/FL = H.get_active_hand()
			var/cdir = get_dir(H,A)
			FL.fire(H,cdir,A)
		if (istype(H.get_active_hand(), /obj/item/weapon/reagent_containers/glass/fire_extinguisher)) //TO DO TODO: move it to tools.dm
			var/obj/item/weapon/reagent_containers/glass/fire_extinguisher/FE = H.get_active_hand()
			var/cdir = get_dir(H,A)
			FE.fire(H,cdir,A)
		if (istype(H.get_active_hand(), /obj/item/weapon/gun))
			var/obj/item/weapon/gun/GN = H.get_active_hand()
			var/is_firing_from_vehicle = FALSE
			var/turf/firer_turf = H.loc
			for (var/obj/structure/vehicleparts/frame/F in firer_turf)
				is_firing_from_vehicle = TRUE
			if (is_firing_from_vehicle)
				if ((H.loc != A.loc) && (A.x != 0 && A.y != 0))
					H.dir = get_dir(H,A)
					var/dt = world.time - GN.last_shot_time
					var/datum/firemode/CFM = GN.firemodes[GN.sel_mode]
					if(dt > CFM.burst_delay)
						GN.Fire(A,H,params)
					else
						addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(autofire_delayed_shot), H, GN, A, FALSE, params, TRUE), GN.last_shot_time + CFM.burst_delay - world.time)
		if (istype(H.buckled, /obj/structure/bed/chair/commander)) //TO DO TODO: move it to wheels.dm
			var/obj/item/weapon/attachment/scope/adjustable/binoculars/periscope/P
			if (istype(H.l_hand,/obj/item/weapon/attachment/scope/adjustable/binoculars/periscope))
				P = H.l_hand
				P.rangecheck(H,A)
			else if (istype(H.r_hand,/obj/item/weapon/attachment/scope/adjustable/binoculars/periscope))
				P = H.r_hand
				P.rangecheck(H,A)
		if (istype(H.get_active_hand(), /obj/item/weapon/attachment/scope/adjustable/binoculars/laser_designator))
			if (istype(H.back, /obj/item/weapon/radio) || istype(H.wear_id, /obj/item/weapon/radio/walkietalkie))
				if (!map.faction1_can_cross_blocks() && !map.faction2_can_cross_blocks())
					to_chat(H, SPAN_WARNING("You can't use this yet."))
					return
				else
					var/obj/item/weapon/attachment/scope/adjustable/binoculars/laser_designator/P = H.get_active_hand()
					if (P.needs_instruments)
						if (istype(H.get_inactive_hand(), /obj/item/weapon/compass))
							P.rangecheck(H,A)
						else
							to_chat(H, SPAN_WARNING("You need to have a compass in your other hand to this!"))
					else
						P.rangecheck(H,A)
			else
				to_chat(H, SPAN_WARNING("You need to have a radio to use this!"))
				return
		if (istype(H.get_active_hand(), /obj/item/weapon/attachment/scope/adjustable/binoculars/binoculars))
			var/obj/item/weapon/attachment/scope/adjustable/binoculars/binoculars/P = H.get_active_hand()
			P.rangecheck(H,A)
			H.RangedAttack(A)
	for (var/obj/structure/noose/N in get_turf(src)) // can't click on anything when we're hanged // any storey: a noose knows who hangs from it
		if (N.hanging == src)
			blackout_click_trace("hanging")
			return
	if (lying && istype(A, /turf/floor))
		if (A.Adjacent(src))
			blackout_click_trace("scramble")
			scramble(A)
			return
	if (weakened && A == src && ishuman(src) && !stat && !paralysis && !stunned && (a_intent == I_GRAB || a_intent == I_HELP))
		// Knocked down: grab yourself to press on a wound, or help yourself up.
		var/mob/living/human/self_helper = src
		if (canClick())
			setClickCooldown(10)
			if (a_intent == I_GRAB)
				self_helper.self_grab(self_helper.targeted_organ == "random" ? null : self_helper.targeted_organ)
			else
				self_helper.try_get_up()
		return
	if (stat || paralysis || stunned || weakened)
		blackout_click_trace("incapacitated")
		return
	blackout_click_trace("facing_stage")
	if (prone)
		dir = prone_facing_dir(get_dir(src, A))
		if (ishuman(src))
			var/mob/living/human/prone_human = src
			prone_human.update_posture_transform()
	else
		if (!using_drone)
			face_atom(A) // change direction to face what you clicked on
	
	if (!canClick()) // in the year 2000...
		blackout_click_trace("move_clock")
		return

	if(using_object && istype(using_object, /obj/item/weapon/gun/projectile/automatic/stationary))
		var/obj/item/weapon/gun/projectile/automatic/stationary/HMG = using_object
		if (HMG.full_auto)
			var/datum/firemode/F = HMG.firemodes[HMG.sel_mode]
			addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(autofire_delayed_shot), src, HMG, A, FALSE, params, FALSE), F.burst_delay)
		else
			HMG.afterattack(A, src, FALSE, params)
		return TRUE

	if (istype(A, /obj/structure/multiz/ladder/ww2)) // stop looking down a ladder 
		var/mob/living/human/H = src
		if (istype(H) && H.laddervision)
			var/ladder_direction = H.laddervision_direction()
			H.update_laddervision(null)
			H.visible_message("<span class = 'notice'>[H] stops looking [ladder_direction] the ladder.</span>")
			return
	if (restrained())
		blackout_click_trace("restrained")
		setClickCooldown(10)
		RestrainedClickOn(A)
		return
	blackout_click_trace("dispatch")
	magic_touch_hook(src, A) // repository.dm: a readied tie catches this touch; the click goes on as usual
	if (in_throw_mode)
		if (isturf(A) || isturf(A.loc))
			throw_item(A)
			return
		throw_mode_off()
	var/obj/item/W = get_active_hand() //trying to resolve an item in hand
	note_familiar_click(src, W, A) // research familiarity (familiarity.dm)
	if (W && W == A) // Handle attack_self (using item in hand)
		if (ishuman(src))
			var/mob/living/human/user = src
			user.limb_use(W)
		W.attack_self(src, icon_x, icon_y)
		if (hand)
			update_inv_l_hand(0)
		else
			update_inv_r_hand(0)
		return TRUE
	for(var/obj/structure/vehicleparts/frame/F in src.loc)
		var/found = FALSE
		if(istype(F, /obj/structure/vehicleparts/frame/ship))
			continue
		for(var/obj/structure/vehicleparts/frame/FR in get_turf(A))
			if (FR.axis != F.axis && FR != F)
				if (!F.CanPass(src, get_turf(A)) || !F.CheckExit(src, get_turf(A)))
					return
			if (FR.axis == F.axis)
				found = TRUE
		if (!found)
			return
	//Atoms on your person
	// A is your location but is not a turf; or is on you (backpack); or is on something on you (box in backpack); sdepth is needed here because contents depth does not equate inventory storage depth.
	var/sdepth = A.storage_depth(src)
	if ((!isturf(A) && A == loc) || (sdepth != -1 && sdepth <= 1))
		if (W)
			var/resolved = W.resolve_attackby(A, src, icon_x, icon_y) // Return TRUE in attackby() to prevent afterattack() effects (when safely moving items for example)
			if (!resolved && A && W)
				if (istype(W, /obj/item/weapon/gun))
					var/obj/item/weapon/gun/G = W
					if (G.full_auto)
						var/datum/firemode/F = G.firemodes[G.sel_mode]
						addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(autofire_delayed_shot), src, G, A, TRUE, params, FALSE), F.burst_delay) // TRUE indicates adjacency
					else
						W.afterattack(A, src, TRUE, params) // TRUE indicates adjacency
				else
					W.afterattack(A, src, TRUE, params) // TRUE indicates adjacency
		else
			if (ismob(A)) // No instant mob attacking
				setClickCooldown(DEFAULT_ATTACK_COOLDOWN)
			UnarmedAttack(A, TRUE, icon_x, icon_y)
		return
	if (!isturf(loc)) // This is going to stop you from telekinesing from inside a closet, but I don't shed many tears for that
		return
	//Atoms on turfs (not on your person)
	// A is a turf or is on a turf, or in something on a turf (pen in a box); but not something in something on a turf (pen in a box in a backpack)
	sdepth = A.storage_depth_turf()
	if (isturf(A) || isturf(A.loc) || (sdepth != -1 && sdepth <= 1))
		if (A.Adjacent(src)) // see adjacent.dm
			var/way = get_dir(src, A) || dir
			turn_to_use(A, way) // furniture_use.dm: furniture is faced squarely
			if (W && A.rangedAdjacent(src))
				if (get_active_hand() != W)
					return
				if (!A.Adjacent(src)) // if we're not adjacent.
					return	
				var/needs_to_be_in_front = istype(A, /turf)
				if (needs_to_be_in_front) // but if we're making a new sandbag wall, we have to click right in front of us.
					if (A != get_step(src, way))
						return
			// Up on a loft or under one: only the same storey is in reach
			// (loft_storeys.dm). A gun still fires.
			if (loft_reach_blocked(src, A))
				if (istype(W, /obj/item/weapon/gun))
					W.afterattack(A, src, FALSE, params)
				else
					loft_reach_refused(src, A)
				return
			// Up a tree, or at the foot of one: no melee across the canopy
			// (tree_climbing.dm). A gun still fires; anything else is refused.
			if (ismob(A) && tree_melee_blocked(src, A))
				if (istype(W, /obj/item/weapon/gun))
					W.afterattack(A, src, FALSE, params)
				else
					tree_melee_refused(src, A)
				return
			if (W)
				var/began = world.time
				var/resolved = W.resolve_attackby(A, src, icon_x, icon_y) // Return TRUE in attackby() to prevent afterattack() effects (when safely moving items for example)
				if (began == world.time && isobj(A) && ishuman(src))
					var/mob/living/human/user = src
					user.limb_put(A, W) // furniture_use.dm
				if (!resolved && A && W)
					if (istype(W, /obj/item/weapon/gun))
						var/obj/item/weapon/gun/G = W
						var/dt = world.time - G.last_shot_time
						var/datum/firemode/CFM = G.firemodes[G.sel_mode]
						if(dt > CFM.burst_delay)
							W.afterattack(A, src, TRUE, params) // TRUE indicates adjacency
					else
						W.afterattack(A, src, TRUE, params) // TRUE indicates adjacency
			else
				if (ismob(A)) // No instant mob attacking
					setClickCooldown(DEFAULT_ATTACK_COOLDOWN)
				UnarmedAttack(A, TRUE, icon_x, icon_y)
			return
		else // non-adjacent click
			if (W)
				if (istype(W, /obj/item/weapon/gun))
					var/obj/item/weapon/gun/G = W
					var/dt = world.time - G.last_shot_time
					var/datum/firemode/CFM = G.firemodes[G.sel_mode]
					if(dt > CFM.burst_delay)
						W.afterattack(A, src, FALSE, params)
				else
					W.afterattack(A, src, FALSE, params)
			else
				RangedAttack(A, params)
	return

/mob/proc/setClickCooldown(var/timeout)
	next_move = max(world.time + timeout, next_move)

/mob/proc/canClick()
	// Held still while they leave for another land (travel_hold.dm).
	if (travel_held())
		return FALSE
	if (config.no_click_cooldown || next_move <= world.time)
		return TRUE
	return FALSE

// Default behavior: ignore double clicks, the second click that makes the doubleclick call already calls for a normal click
/mob/proc/DblClickOn(var/atom/A, var/params)
	return

/*
	Translates into attack_hand, etc.

	Note: proximity_flag here is used to distinguish between normal usage (flag=1),
	and usage when clicking on things telekinetically (flag=0).  This proc will
	not be called at ranged except with telekinesis.

	proximity_flag is not currently passed to attack_hand, and is instead used
	in human click code to allow glove touches only at melee range.
*/
/mob/proc/UnarmedAttack(var/atom/A, var/proximity_flag, icon_x, icon_y)
	return

/mob/living/UnarmedAttack(var/atom/A, var/proximity_flag, icon_x, icon_y)
	if (!ticker)
		to_chat(src, "You cannot attack people before the game has started.")
		return FALSE
	if (stat)
		return FALSE
	return TRUE

/*
	Ranged unarmed attack:

	This currently is just a default for all mobs, involving
	laser eyes and telekinesis.  You could easily add exceptions
	for things like ranged glove touches, spitting alien acid/neurotoxin,
	animals lunging, etc.
*/
/mob/proc/RangedAttack(var/atom/A, var/params)
	return


/mob/proc/RestrainedClickOn(var/atom/A)
	return

/*
	Middle click
	Only used for swapping hands
*/
/mob/proc/MiddleClickOn(var/atom/A)
	A.MiddleClick(src)
	return

/atom/proc/MiddleClick(var/mob/M)
	middle_click_intent_check(M)
	return
// In case of use break glass


/mob/proc/ShiftMiddleClickOn(var/atom/A)
	A.ShiftMiddleClick(src)
	return

/atom/proc/ShiftMiddleClick(var/mob/living/user)
	if (istype(user, /mob/living))
		user.pointed(src)
	return


// In case of use break glass
/*
/atom/proc/MiddleClick(var/mob/M as mob)
	return
*/

/*
	Shift click
	For most mobs, examine.
	This is overridden in ai.dm
*/


/mob/proc/ShiftClickOn(var/atom/A)
	A.ShiftClick(src)
	return

/atom/proc/ShiftClick(var/mob/user)
	if (user.client ? user.client.eye == user : discord_play_session(user)) // on the browser page there is no client
		user.examinate(src)
	return

/*
	Ctrl click
	For most objects, pull
*/
/mob/proc/CtrlClickOn(var/atom/A)
	// Ctrl+click on something next to you pulls it; anywhere else walks
	// there along the quickest route (click_route.dm).
	if (!(ismovable(A) && A.Adjacent(src)) && click_route_to(A))
		return
	A.CtrlClick(src)
	return
/atom/proc/CtrlClick(var/mob/user)
	return

/atom/movable/CtrlClick(var/mob/user)
	if (Adjacent(user))
		user.start_pulling(src)

/*
	Alt click
	Unused except for AI
*/
/mob/proc/AltClickOn(var/atom/A)
	A.AltClick(src)
	return

/atom/proc/AltClick(var/mob/user)
	/*
	var/turf/T = get_turf(src)
	if (T && user.TurfAdjacent(T))
		if (user.listed_turf == T)
			user.listed_turf = null
		else
			user.listed_turf = T
			user.client.statpanel = "Turf"
	*/
	return TRUE

/mob/proc/TurfAdjacent(var/turf/T)
	return T.AdjacentQuick(src)

/*
	Control+Shift click
	Unused except for AI
*/
/mob/proc/CtrlShiftClickOn(var/atom/A)
	A.CtrlShiftClick(src)
	return

/atom/proc/CtrlShiftClick(var/mob/user)
	return

// Simple helper to face what you clicked on, in case it should be needed in more than one place
/mob/proc/face_atom(var/atom/A)
	if (!A || !x || !y || !A.x || !A.y) return
	var/dx = A.x - x
	var/dy = A.y - y
	if (!dx && !dy) return

	var/direction
	if (abs(dx) < abs(dy))
		if (dy > 0)	direction = NORTH
		else		direction = SOUTH
	else
		if (dx > 0)	direction = EAST
		else		direction = WEST
	if (direction != dir)
		facedir(direction)

/mob/proc/scramble(var/turf/floor/F)
	if (!isturf(F))
		return
	if (F.density)
		return FALSE
	if (stat || buckled || paralysis || stunned || sleeping || (status_flags & FAKEDEATH) || restrained() || (weakened > 10))
		return FALSE
	if (!has_limbs)
		to_chat(src, "<span class = 'red'>You can't even move yourself - you have no limbs!</span>")
		return FALSE
	if (scrambling)
		return FALSE
	if (map.check_caribbean_block(src, F) || map.check_caribbean_block(src, get_turf(src))) // you somehow got here, fuck you - Kachnov
		return FALSE

	var/oloc = loc
	var/slowness = weakened ? 1.50 : 1.00
	scrambling = TRUE
	if (ishuman(src))
		var/mob/living/human/crawling_human = src
		crawling_human.body_motion_crawl(9*slowness)
		try
			if (crawling_human.human_subtile_crawl_move(F, 9*slowness, "scramble"))
				visible_message("<span class = 'red'><b>[src]</b> crawls with difficulty!</span>")
				scrambling = FALSE
				return
		catch (var/exception/crawl_error)
			scrambling = FALSE
			throw crawl_error
	sleep(9*slowness)
	visible_message("<span class = 'red'><b>[src]</b> crawls with difficulty!</span>")
	var/nloc = loc
	if (nloc == oloc)
		if (ishuman(src))
			var/mob/living/human/subtile_human = src
			if (subtile_human.human_subtile_offset_owned && (step_x || step_y))
				subtile_human.human_subtile_posture_move(F)
			else
				Move(F)
		else
			Move(F)
	scrambling = FALSE

/mob/proc/proning(var/turf/floor/F)
	if (!isturf(F))
		return FALSE
	if (F.density)
		return FALSE
	if (stat || buckled || paralysis || stunned || sleeping || (status_flags & FAKEDEATH) || restrained() || (weakened > 10))
		return FALSE
	if (!has_limbs)
		to_chat(src, "<span class = 'red'>You can't even move yourself - you have no limbs!</span>")
		return FALSE
	if (scrambling)
		return FALSE
	if (map.check_caribbean_block(src, F) || map.check_caribbean_block(src, get_turf(src))) // you somehow got here, fuck you - Kachnov
		return FALSE
	var/oloc = loc
	scrambling = TRUE
	lying = TRUE
	facing_dir = dir
	// The head leads an east or west crawl; a crawl north or south keeps its side.
	var/crawl_dir = get_dir(src, F)
	if (crawl_dir & WEST)
		dir = WEST
	else if (crawl_dir & EAST)
		dir = EAST
	else if (ishuman(src))
		var/mob/living/human/side_human = src
		dir = side_human.posture_drawn_dir ? side_human.posture_side : prone_facing_dir(dir)
	else
		dir = prone_facing_dir(dir)
	var/prone_delay = get_prone_delay()
	if (ishuman(src))
		var/mob/living/human/crawling_human = src
		crawling_human.update_posture_transform()
		crawling_human.body_motion_crawl(prone_delay)
		try
			if (crawling_human.human_subtile_crawl_move(F, prone_delay, "prone"))
				scrambling = FALSE
				return
		catch (var/exception/crawl_error)
			scrambling = FALSE
			throw crawl_error
	sleep(prone_delay)
	var/nloc = loc
	if (nloc == oloc)
		if (ishuman(src))
			var/mob/living/human/subtile_human = src
			if (subtile_human.human_subtile_offset_owned && (step_x || step_y))
				subtile_human.human_subtile_posture_move(F)
			else
				Move(F)
		else
			Move(F)
	scrambling = FALSE

/atom/proc/middle_click_intent_check(var/mob/M)
	if (map && istype(map, /obj/map_metadata/football))
		if (ishuman(M))
			var/mob/living/human/H = M
			if (H.football)
				SET_WEAK_ON(H.football, owner, null)
				SET_WEAK_ON(H.football, last_owner, H)
				SET_WEAK_ON(H, football, null)
		jump_act(src, M)
	else
		if ((M.middle_click_intent == "kick" || M.middle_click_intent == "jump" || M.middle_click_intent == "bite") && ismob(src) && tree_melee_refused(M, src))
			return
		if(M.middle_click_intent == "kick")
			return kick_act(M)
		else if(M.middle_click_intent == "jump")
			jump_act(src, M)
		else if(M.middle_click_intent == "bite")
			bite_act(M)
		else
			M.swap_hand()

// AUTOMATIC CLICKS

///////////////////////////
/////AUTOMATIC CLICKS//////
///////////////////////////
// Holding the mouse on a full-auto gun or a manned machine gun repeats the
// click on a timer, one cycle per burst_delay, until the button comes up or the
// shooter can no longer fire. Each client owns one /datum/autofire.
/client/MouseDown(object, location, control, params)
	agent_human_input()
	// PROTOTYPE, off unless a debug verb made it (orbit_map_turn.dm): what a
	// drag starts on is what is drawn under the pointer on a turned map.
	if (orbit_map_turn)
		orbit_map_turn.press(object, params)
	if (object == mob)
		return ..(object, location, control, params)
	var/delay = mob.CanMobAutoclick(object, location, params)
	if (delay)
		if (!autofire)
			autofire = new(src)
		autofire.start(object, location, control, params)
	else
		return ..(object, location, control, params)

/client/MouseUp(object, location, control, params)
	agent_human_input()
	if (autofire)
		autofire.stop()

/client/MouseDrag(src_object,atom/over_object,src_location,over_location,src_control,over_control,params)
	agent_human_input()
	if (autofire && over_object && over_object.IsAutoclickable())
		autofire.retarget(over_object, params)

/datum/autofire
	var/client/owner
	var/atom/target
	var/location
	var/control
	var/params
	var/timer_id
	// Bumped on every start and stop, so a cycle that slept inside Click()
	// cannot schedule a second chain after the button was released or pressed again.
	var/generation = 0

/datum/autofire/New(client/C)
	owner = C

/datum/autofire/Destroy()
	stop()
	owner = null
	return ..()

/datum/autofire/proc/start(atom/object, location, control, params)
	stop()
	target = object
	src.location = location
	src.control = control
	src.params = params
	cycle(generation)

/datum/autofire/proc/stop()
	generation++
	target = null
	location = null
	params = null
	if (timer_id)
		deltimer(timer_id)
		timer_id = null

/datum/autofire/proc/retarget(atom/object, params)
	if (!target)
		return
	target = object
	src.params = params

/datum/autofire/proc/cycle(expected_generation)
	if (expected_generation != generation)
		return
	timer_id = null
	var/mob/M = owner ? owner.mob : null
	if (!target || QDELETED(target) || !M || M.lying || M.stat != CONSCIOUS)
		stop()
		return
	// Asked again each cycle: dropping the gun, switching off full auto or
	// leaving the machine gun ends the hold.
	var/delay = M.CanMobAutoclick(target, location, params)
	if (!delay)
		stop()
		return
	if (!(M.using_object && istype(M.using_object, /obj/item/weapon/gun/projectile/automatic/stationary)))
		var/obj/item/weapon/gun/G = M.get_active_hand()
		if (istype(G))
			G.next_fire_time = 0 // no 'you can't fire' spam
	// A timer runs with no usr; Click() and ClickOn() need the shooter.
	usr = M
	owner.Click(target, location, control, params, human_input = FALSE)
	if (expected_generation != generation || !target)
		return
	timer_id = addtimer(CALLBACK(src, PROC_REF(cycle), expected_generation), delay, TIMER_STOPPABLE)

// The delayed shot of a full-auto click. The gun must still be in the
// shooter's hand (or still manned) and the shooter still able to fire.
/proc/autofire_delayed_shot(mob/living/user, obj/item/weapon/gun/G, atom/A, adjacent, params, vehicle_fire)
	if (QDELETED(user) || QDELETED(G) || QDELETED(A) || user.stat != CONSCIOUS)
		return
	if (G != user.get_active_hand() && G != user.using_object)
		return
	if (vehicle_fire)
		G.Fire(A, user, params)
	else
		G.afterattack(A, user, adjacent, params)

/mob/proc/CanMobAutoclick(object, location, params)
	return

/mob/living/human/CanMobAutoclick(atom/object, location, params)
	if (object)
		if (!object.IsAutoclickable())
			return
	if (using_object && istype(using_object, /obj/item/weapon/gun/projectile/automatic/stationary))
		var/obj/item/weapon/gun/projectile/automatic/stationary/HMG = using_object
		if (HMG.used_by_mob == src)
			return HMG.CanItemAutoclick(object, location, params)
	else
		var/obj/item/H = get_active_hand()
		if (H)
			return H.CanItemAutoclick(object, location, params)

/obj/item/proc/CanItemAutoclick(object, location, params)
	return

/obj/item/weapon/gun/CanItemAutoclick(object, location, params)
	if (full_auto)
		var/datum/firemode/F = firemodes[sel_mode]
		return F.burst_delay
	else
		return FALSE

/atom/proc/IsAutoclickable()
	return TRUE

/obj/screen/IsAutoclickable()
	return FALSE

/obj/screen/click_catcher/IsAutoclickable()
	return TRUE
