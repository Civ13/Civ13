
//*****************************
//MINES
//*****************************
/obj/item/mine
	name = "proximity mine"
	desc = "An anti-personnel mine. Useful for setting traps or for area denial. "
	icon = 'icons/obj/grenade.dmi'
	icon_state = "mine"
	force = 5.0
	w_class = ITEM_SIZE_SMALL
	layer = OBJ_LAYER + 0.01 //because they go in crates
	throwforce = 5.0
	throw_range = 6
	throw_speed = 3
	anchored = FALSE
	flags = CONDUCT
	var/triggered = FALSE
	
	// failsafe to stop a horrible mine bug - kachnov
	var/nextCanExplode = -1
	// Bumped each time the mine is armed, so a disarm attempt only acts on the arming it began on (#6705).
	var/tmp/arm_generation = 0

//Arming
/obj/item/mine/attack_self(mob/living/user as mob)
	if (storey_locate(/obj/item/mine, get_turf(src), src))
		to_chat(user, "There's already a mine at this position!")
		return

	if (!anchored)
		user.visible_message("<span class = 'notice'>\The [user] starts to deploy \the [src].</span>")
		if (!do_after(user,rand(30,40)))
			user.visible_message("<span class = 'notice'>\The [user] decides not to deploy \the [src].</span>")
			return
		nextCanExplode = world.time + 5
		user.visible_message("<span class = 'notice'>\The [user] finishes deploying \the [src].</span>")
		arm_generation++
		anchored = TRUE
		layer = TURF_LAYER + 0.01
		icon_state = "mine_armed"
		user.drop_item()
		if (map.campaign)
			var/obj/map_metadata/campaign/CM = map
			if (istype(src, (/obj/item/mine/at)))
				CM.at_mines_placed++
			else
				CM.ap_mines_placed++
		return

//Disarming
/obj/item/mine/attackby(obj/item/W as obj, mob/user as mob)
	if (anchored)
		if (ishuman(user))
			var/mob/living/human/H = user
			if (is_tool(W, TOOL_WIRECUTTER))
				user.visible_message("<span class = 'notice'>\The [user] starts to disarm \the [src] with \the [W].</span>")
				var/generation = arm_generation
				var/turf/start = loc
				if (!do_after(user,60,src))
					user.visible_message("<span class = 'notice'>\The [user] decides not to disarm \the [src].</span>")
					return
				if (!disarm_attempt_valid(generation, start))
					return // moved, re-armed or already disarmed meanwhile
				if (prob(min(98*H.getStatCoeff("dexterity"),100)))
					user.visible_message("<span class = 'notice'>\The [user] finishes disarming \the [src]!</span>")
					finish_disarm()
					return
				else
					Bumped(user)
			else if (is_tool(W, TOOL_KNIFE) || istype(W, /obj/item/weapon/attachment/bayonet))
				user.visible_message("<span class = 'notice'>\The [user] starts to dig around \the [src] with the [W].</span>")
				var/generation = arm_generation
				var/turf/start = loc
				if (!do_after(user,120,src))
					user.visible_message("<span class = 'notice'>\The [user] decides not to dig up \the [src].</span>")
					return
				if (!disarm_attempt_valid(generation, start))
					return // moved, re-armed or already disarmed meanwhile
				if (prob(min(50*H.getStatCoeff("dexterity"),75)))
					user.visible_message("<span class = 'notice'>\The [user] finishes digging up \the [src], disarming it!!</span>")
					finish_disarm()
					return
				else
					Bumped(user)
			else
				Bumped(user)
		else
			Bumped(user)

/obj/item/mine/attack_hand(mob/user as mob)
	if (anchored)
		if (ishuman(user))
			var/mob/living/human/H = user
			user.visible_message("<span class = 'notice'>\The [user] starts to dig around \the [src] with their bare hands!</span>")
			var/generation = arm_generation
			var/turf/start = loc
			if (!do_after(user,100,src))
				user.visible_message("<span class = 'notice'>\The [user] decides not to dig up \the [src].</span>")
				return
			if (!disarm_attempt_valid(generation, start))
				return // moved, re-armed or already disarmed meanwhile
			if (prob(min(15*H.getStatCoeff("dexterity"),35)))
				user.visible_message("<span class = 'notice'>\The [user] finishes digging up \the [src], disarming it!</span>")
				finish_disarm()
				return
			else
				Bumped(user)
		else
			Bumped(user)
	else
		..()

/// Completes disarming the mine, unanchoring it and restoring its look.
/obj/item/mine/proc/finish_disarm()
	anchored = FALSE
	icon_state = "mine"
	layer = initial(layer)
	if (map.campaign)
		var/obj/map_metadata/campaign/CM = map
		if (istype(src, (/obj/item/mine/at)))
			CM.at_mines_placed--
		else
			CM.ap_mines_placed--

/// Returns TRUE when a disarm attempt is still valid for the same arming generation and place.
/obj/item/mine/proc/disarm_attempt_valid(generation, turf/start)
	return !QDELETED(src) && anchored && arm_generation == generation && loc == start

/obj/item/mine/kick_act(mob/user as mob)
	if (anchored)
		if(ishuman(user) && in_range(src, user))
			user.visible_message("<span class = 'warning'>\The [user] kicks \the [src]! What an idiot!</span>")
			Bumped(user)
	else
		..()

//Triggering
/obj/item/mine/Crossed(AM as mob|obj)
	if (!storey_crossed_here(src, AM)) // only what passes on this storey (storey_world_queries.dm)
		return
	if (isobserver(AM)) return
	if (istype(AM, /obj/item/projectile)) return
	if (istype(AM, /mob/living))
		var/mob/living/AMM = AM
		if (AMM.mob_size <= MOB_SMALL) return
	Bumped(AM)


/obj/item/mine/Bumped(AM as mob|obj)
	if (isobserver(AM)) return
	if (!anchored) return //If armed
	if (triggered) return
	if (istype(AM, /mob/living))
		var/mob/living/AMM = AM
		if (AMM.mob_size <= MOB_SMALL) return
	trigger(AM)

/// Triggers the mine when AM steps on it, unless it is a projectile or still cooling down.
/obj/item/mine/proc/trigger(atom/movable/AM)
	if (istype(AM, /obj/item/projectile))
		return
	if (world.time < nextCanExplode)
		return
	if (istype(AM, /mob/living))
		for (var/mob/O in viewers(7, loc))
			to_chat(O, "<font color='red'>[AM] triggered the [src]!</font>")
		triggered = TRUE
		visible_message("<span class = 'red'><b>Click!</b></span>")
		explosion(src,1,2,6)
		spawn(9)
			if (src)
				qdel(src)

//TYPES//

/obj/item/mine/ap
	name = "anti-personnel mine"
	desc = "Useful for setting traps or for area denial."
	icon = 'icons/obj/grenade.dmi'
	icon_state = "mine"
	force = 10.0
	w_class = ITEM_SIZE_SMALL
	throwforce = 5.0
	throw_range = 6
	throw_speed = 3
	anchored = FALSE
	var/origin = null
	var/explosion_size = 2
	var/fragment_type = /obj/item/projectile/bullet/pellet/fragment
	var/num_fragments = 30  //total number of fragments produced by the grenade
	var/fragment_damage = 15
	var/damage_step = 2	  //projectiles lose a fragment each time they travel this distance. Can be a non-integer.
	var/spread_range = 7

/obj/item/mine/ap/armed
	anchored = TRUE
	layer = TURF_LAYER + 0.01
	icon_state = "mine_armed"

/obj/item/mine/ap/trigger(atom/movable/AM)
	if (istype(AM, /obj/item/projectile))
		return
	if (triggered || world.time < nextCanExplode)
		return
	// Living victims and mine clearers (ECMS) set it off once.
	if (istype(AM, /mob/living))
		for (var/mob/O in viewers(7, loc))
			to_chat(O, "<font color='red'>[AM] triggered the [src]!</font>")
	triggered = TRUE
	visible_message("<span class = 'red'><b>Click!</b></span>")
	explosion(src,1,2,4)
	launch_mine_fragments(fragment_type, num_fragments, fragment_damage, damage_step, spread_range)

/obj/item/mine/at
	name = "anti-tank mine"
	desc = "Useful for setting traps or for area denial."
	icon = 'icons/obj/grenade.dmi'
	icon_state = "mine"
	force = 12.0
	w_class = ITEM_SIZE_LARGE
	throwforce = 2.0
	throw_range = 3
	throw_speed = 3
	anchored = FALSE
/obj/item/mine/at/armed
	anchored = TRUE
	layer = TURF_LAYER + 0.01
	icon_state = "mine_armed"
	var/origin = null

/obj/item/mine/at/Crossed(AM as mob|obj)
	if (!storey_crossed_here(src, AM)) // only what passes on this storey (storey_world_queries.dm)
		return
	if (isobserver(AM)) return
	if (!anchored) return //If armed
	if (triggered) return
	if (istype(AM, /obj/item/projectile)) return
	if (istype(AM, /obj/structure/vehicleparts/frame))
		trigger(AM)


/obj/item/mine/at/Bumped(AM as obj)
	if (isobserver(AM)) return
	if (!anchored) return //If armed
	if (triggered) return
	if (istype(AM, /obj/structure/vehicleparts/frame))
		trigger(AM)

/obj/item/mine/at/trigger(atom/movable/AM)
	for (var/mob/O in viewers(7, loc))
		to_chat(O, "<font color='red'>[AM] triggered the [src]!</font>")
	triggered = TRUE
	visible_message("<span class = 'red'><b>Click!</b></span>")
	for(var/obj/structure/vehicleparts/frame/F in range(1,src))
		for (var/mob/M in F.axis.transporting)
			shake_camera(M, 4, 4)

		F.w_left[5] -= 25
		F.w_right[5] -= 25
		F.w_front[5] -= 25
		F.w_back[5] -= 25
		F.try_destroy()

		for(var/obj/structure/vehicleparts/movement/MV in F)
			MV.broken = TRUE
			MV.update_icon()
		F.update_icon()
	explosion(src,0,0,1,3) // its light since damage is processed separately
	spawn(3)
		if (src)
			qdel(src)
			return

/obj/item/mine/boobytrap
	name = "booby trap"
	desc = "Useful for setting traps or for area denial."
	icon = 'icons/obj/grenade.dmi'
	icon_state = "boobytrap_armed"
	force = 10.0
	w_class = ITEM_SIZE_SMALL
	throwforce = 5.0
	throw_range = 6
	throw_speed = 3
	anchored = TRUE
	var/origin = null


//Disarming
/obj/item/mine/boobytrap/attackby(obj/item/W as obj, mob/user as mob)
	if (anchored)
		if (ishuman(user))
			var/mob/living/human/H = user
			if (is_tool(W, TOOL_WIRECUTTER))
				user.visible_message("<span class = 'notice'>\The [user] starts to disarm \the [src] with \the [W].</span>")
				var/generation = arm_generation
				var/turf/start = loc
				if (!do_after(user,60,src))
					user.visible_message("<span class = 'notice'>\The [user] decides not to disarm \the [src].</span>")
					return
				if (!disarm_attempt_valid(generation, start))
					return // moved, re-armed or already disarmed meanwhile
				if (prob(min(95*H.getStatCoeff("dexterity"),100)))
					user.visible_message("<span class = 'notice'>\The [user] finishes disarming \the [src]!</span>")
					if (origin)
						new origin(get_turf(user))
					qdel(src)
					return
				else
					Bumped(user)
			else if (is_tool(W, TOOL_KNIFE) || istype(W, /obj/item/weapon/attachment/bayonet))
				user.visible_message("<span class = 'notice'>\The [user] starts to disarm \the [src] with \the [W].</span>")
				var/generation = arm_generation
				var/turf/start = loc
				if (!do_after(user,80,src))
					user.visible_message("<span class = 'notice'>\The [user] decides not to disarm \the [src].</span>")
					return
				if (!disarm_attempt_valid(generation, start))
					return // moved, re-armed or already disarmed meanwhile
				if (prob(min(85*H.getStatCoeff("dexterity"),90)))
					user.visible_message("<span class = 'notice'>\The [user] finishes disarming \the [src]!</span>")
					if (origin)
						new origin(get_turf(user))
					qdel(src)
					return
				else
					Bumped(user)
			else
				Bumped(user)
		else
			Bumped(user)

/obj/item/mine/boobytrap/attack_hand(mob/user as mob)
	if (anchored)
		if (ishuman(user))
			var/mob/living/human/H = user
			user.visible_message("<span class = 'notice'>\The [user] starts to dig around \the [src] with their bare hands!</span>")
			var/generation = arm_generation
			var/turf/start = loc
			if (!do_after(user,100,src))
				user.visible_message("<span class = 'notice'>\The [user] decides not to dig up \the [src].</span>")
				return
			if (!disarm_attempt_valid(generation, start))
				return // moved, re-armed or already disarmed meanwhile
			if (prob(min(60*H.getStatCoeff("dexterity"),85)))
				user.visible_message("<span class = 'notice'>\The [user] finishes digging up \the [src], disarming it!</span>")
				if (origin)
					new origin(get_turf(user))
				qdel(src)
				return
			else
				Bumped(user)
		else
			Bumped(user)
	else
		..()

/obj/item/mine/boobytrap/trigger(atom/movable/AM)
	if (istype(AM, /obj/item/projectile))
		return
	if (world.time < nextCanExplode)
		return
	if (istype(AM, /mob/living))
		for (var/mob/O in viewers(7, loc))
			to_chat(O, "<font color='red'>[AM] triggered the [src]!</font>")
		triggered = TRUE
		visible_message("<span class = 'red'><b>Click!</b></span>")
		explosion(src,1,2,4)
		spawn(9)
			if (src)
				qdel(src)

/obj/item/mine/pipe
	name = "damaged pipe"
	desc = "Is that safe?"
	icon = 'icons/obj/grenade.dmi'
	icon_state = "damaged_pipe"
	force = 10.0
	w_class = ITEM_SIZE_LARGE
	anchored = TRUE
	layer = TURF_LAYER + 0.01
	icon_state = "mine_armed"
	var/origin = null
	var/explosion_size = 1
	var/fragment_type = /obj/item/projectile/bullet/pellet/fragment
	var/num_fragments = 5  //total number of fragments produced by the grenade
	var/fragment_damage = 15
	var/damage_step = 1	  //projectiles lose a fragment each time they travel this distance. Can be a non-integer.
	var/spread_range = 4

/obj/item/mine/pipe/trigger(atom/movable/AM)
	if (istype(AM, /obj/item/projectile))
		return
	if (triggered || world.time < nextCanExplode)
		return
	if (istype(AM, /mob/living))
		if (!prob(30))
			return
		for (var/mob/O in viewers(7, loc))
			to_chat(O, "<font color='red'>[AM] tripped over the [src]!</font>")
	triggered = TRUE
	visible_message("<span class = 'red'><b>SSSShh!</b></span>")
	explosion(src,1,2,3)
	launch_mine_fragments(fragment_type, num_fragments, fragment_damage, damage_step, spread_range)

// One fragment ring per detonation. The mine is removed shortly after, once,
// rather than queueing a deletion for every fragment.
/// Bursts the mine into fragments of fragment_type spread over spread_range.
/obj/item/mine/proc/launch_mine_fragments(fragment_type, num_fragments, fragment_damage, damage_step, spread_range)
	var/turf/T = get_turf(src)
	if (!T)
		return
	fragment_burst(T, fragment_type, num_fragments, fragment_damage, damage_step, spread_range, name, source_storey = storey_of(src))
	spawn(9)
		if (src)
			qdel(src)
