/obj/structure/closet
	needs_world_init = TRUE
	name = "closet"
	desc = "It's a basic storage unit."
	icon = 'icons/obj/closet.dmi'
	icon_state = "closed"
	density = TRUE
	w_class = ITEM_SIZE_HUGE
	var/icon_closed = "closed"
	var/icon_opened = "open"
	var/opened = FALSE
	var/welded = FALSE
	var/wall_mounted = FALSE //never solid (You can always pass over it)
	health = 1000
	var/breakout = FALSE //if someone is currently breaking out. mutex
	var/storage_capacity = 2 * MOB_MEDIUM //This is so that someone can't pack hundreds of items in a locker/crate
							  //then open it in a populated area to crash clients.
	var/open_sound = 'sound/machines/Custom_closetopen.ogg'
	var/close_sound = 'sound/machines/Custom_closetclose.ogg'

	var/store_misc = TRUE
	var/store_items = TRUE
	var/store_mobs = TRUE
	flammable = TRUE
	not_movable = FALSE
	not_disassemblable = FALSE

	var/custom_code = 0
	var/locked = 0
	// Times longer a fitted lock on it takes to pick, cut or force (fitted_locks.dm).
	var/lock_hardness = 1
	map_storage_saved_vars = "density;icon_state;dir;name;pixel_x;pixel_y;opened;locked;custom_code"
/obj/structure/closet/initialize()
	..()
	if (!opened)		// if closed, any item at the crate's loc is put in the contents
		var/obj/item/I
		for (I in storey_contents(loc, src))
			if (I.density || I.anchored || I == src) continue
			I.forceMove(src)
		// adjust locker size to hold all items with 5 units of free store room
		var/content_size = occupied_item_units()
		if (content_size > 0 && content_size > storage_capacity-5)
			storage_capacity = content_size + 5

// max w_class/2 * items = enough to fit items amount of items no matter the size
/// Raises the closet's storage capacity to fit the given number of items.
/obj/structure/closet/proc/update_capacity(items)
	storage_capacity = max((2 * items) + 5,storage_capacity)

/// Returns the number of storage units used by the items inside, optionally excluding anchored ones.
/obj/structure/closet/proc/occupied_item_units(include_anchored = TRUE)
	var/units = 0
	for (var/obj/item/I in contents)
		if (include_anchored || !I.anchored)
			units += ceil(I.w_class / 2)
	return units

/obj/structure/closet/examine(mob/user)
	lock_examine(src, user)
	if (..(user, TRUE) && !opened)
		if (ground_unstocked)
			ground_ensure_stocked()
		if(istype(src, /obj/structure/closet/crate/wall_mailbox))
			var/obj/structure/closet/crate/wall_mailbox/WM = src
			var/item_count = closet_item_count(WM)
			if (!item_count)
				to_chat(user, "It is empty.")
			else if (item_count >= WM.storagecap)
				to_chat(user, "It is full.")
			else
				to_chat(user, "There is something inside.")
		else
			var/content_size = occupied_item_units(include_anchored = FALSE)
			if (!content_size)
				to_chat(user, "It is empty.")
			else if (storage_capacity > content_size*4)
				to_chat(user, "It is barely filled.")
			else if (storage_capacity > content_size*2)
				to_chat(user, "It is less than half full.")
			else if (storage_capacity > content_size)
				to_chat(user, "There is still some free space.")
			else
				to_chat(user, "It is full.")
			quartermaster_count(user)

/obj/structure/closet/CanPass(atom/movable/mover, turf/target, height=0, air_group=0)
	if (!istype(mover, /obj/item/projectile))
		if (air_group || (height==0 || wall_mounted)) return TRUE
		return !density
	if (prob(60))
		return !density
	else
		return TRUE

/// Returns TRUE when the closet can be opened, which it cannot while welded.
/obj/structure/closet/proc/can_open()
	if (welded)
		return FALSE
	return TRUE

/// Returns TRUE when the closet can be closed, which it cannot with another closet on its turf.
/obj/structure/closet/proc/can_close()
	for (var/obj/structure/closet/closet in storey_contents(get_turf(src), src))
		if (closet != src)
			return FALSE
	return TRUE

/// Moves the closet's contents out onto its turf, except retained_item.
/obj/structure/closet/proc/dump_contents(obj/retained_item = null)
	//Cham Projector Exception
	for (var/obj/I in src)
		if (I != retained_item)
			I.forceMove(loc)
			storey_fitting_drop(src, I) // storey_fittings.dm: let out on its own storey

	for (var/mob/M in src)
		M.forceMove(loc)
		if (M.client)
			M.client.eye = M.client.mob
			M.client.perspective = MOB_PERSPECTIVE

/// Opens the closet and dumps its contents. Returns TRUE when it opened.
/obj/structure/closet/proc/open()
	if (!try_open_lid())
		return FALSE
	density = FALSE
	return TRUE

/// Tries to open the lid. Returns FALSE if it is already open.
/obj/structure/closet/proc/try_open_lid()
	if (opened)
		return FALSE

	if (!can_open())
		return FALSE
	if (ground_stock)
		ground_open()

	// Opened through the storage window, things stay inside (closet_storage.dm).
	if (keep_items)
		closet_release_all_but_items(src)
	else
		dump_contents()

	icon_state = icon_opened
	opened = TRUE
	playsound(loc, open_sound, 100, TRUE, -3)
	return TRUE

/// Closes the closet and takes in what is on its turf. Returns TRUE when it closed.
/obj/structure/closet/proc/close()
	if (!opened)
		return FALSE

	if (!can_close())
		return FALSE

	var/stored_units = FALSE

	if (store_misc)
		stored_units += store_misc(stored_units)
	if (store_items && !keep_items)
		stored_units += store_items(stored_units)
	if (store_mobs)
		stored_units += store_mobs(stored_units)

	icon_state = icon_closed
	opened = FALSE

	playsound(loc, close_sound, 100, TRUE, -3)
	density = TRUE
	return TRUE

//Cham Projector Exception
/// Hook for storing miscellaneous things when closing. Returns the units added, none by default.
/obj/structure/closet/proc/store_misc(var/stored_units)
	var/added_units = 0
	return added_units

/// Takes the items on the closet's turf into it, given the stored_units already used.
/obj/structure/closet/proc/store_items(var/stored_units)
	var/added_units = FALSE
	for (var/obj/item/I in storey_contents(loc, src))
		// Only what lies on the closet's own storey (loft_storeys.dm).
		if (storey_of(I) != storey_fitting)
			continue
		var/item_size = ceil(I.w_class / 2)
		if (stored_units + added_units + item_size > storage_capacity)
			continue
		if (!I.anchored)
			I.forceMove(src)
			added_units += item_size
	return added_units

/// Takes mobs on the closet's turf into it, given the stored_units already used.
/obj/structure/closet/proc/store_mobs(var/stored_units)
	var/added_units = FALSE
	for (var/mob/living/M in storey_contents(loc, src))
		if (M.buckled || M.pinned.len || storey_of(M) != storey_fitting)
			continue
		if (stored_units + added_units + M.mob_size > storage_capacity)
			break
		if (M.client)
			M.client.perspective = EYE_PERSPECTIVE
			M.client.eye = src
		M.forceMove(src)
		added_units += M.mob_size
	return added_units

/// user opens the closet if shut, or shuts it if open, when allowed.
/obj/structure/closet/proc/toggle(mob/user as mob)
	if (!opened && arcane_ward_refuses(user)) // arcane_ward.dm
		return
	if (!(opened ? close() : open()))
		to_chat(user, "<span class='notice'>It won't budge!</span>")
		return
	update_icon()

// this should probably use dump_contents()
/obj/structure/closet/ex_act(severity)
	switch(severity)
		if (1)
			if (ground_unstocked)
				ground_ensure_stocked()
			for (var/atom/movable/A as mob|obj in src)//pulls everything out of the locker and hits it with an explosion
				A.forceMove(loc)
				A.ex_act(severity + 1)
			qdel(src)
		if (2)
			if (prob(50))
				if (ground_unstocked)
					ground_ensure_stocked()
				for (var/atom/movable/A as mob|obj in src)
					A.forceMove(loc)
					A.ex_act(severity + 1)
				qdel(src)
		if (3)
			if (prob(5))
				if (ground_unstocked)
					ground_ensure_stocked()
				for (var/atom/movable/A as mob|obj in src)
					A.forceMove(loc)
				qdel(src)

/// Damages the closet by damage, spilling its contents if it is destroyed.
/obj/structure/closet/proc/damage(var/damage)
	health -= damage
	if (health <= 0)
		if (ground_unstocked)
			ground_ensure_stocked()
		for (var/atom/movable/A in src)
			A.forceMove(loc)
		qdel(src)

/obj/structure/closet/Move()
	if (ground_unstocked && !ground_placing)
		ground_ensure_stocked()
	return ..()

/obj/structure/closet/forceMove(atom/destination)
	if (ground_unstocked && !ground_placing)
		ground_ensure_stocked()
	return ..()

/obj/structure/closet/bullet_act(var/obj/item/projectile/Proj)
	var/proj_damage = Proj.get_structure_damage()
	if (!proj_damage)
		return

	..()
	damage(proj_damage)

	return

/obj/structure/closet/attackby(obj/item/weapon/W as obj, mob/user as mob)
	if (lock_attackby(src, W, user))
		return
	if (medical_manifest_click(W, user, src)) // supply_manifests.dm
		return
	if (!opened && !istype(src, /obj/structure/closet/hideout) && !istype(src, /obj/structure/closet/coffin) && !istype(src, /obj/structure/closet/old_coffin))
		if (istype(W, /obj/item/weapon/key))
			var/obj/item/weapon/key/K = W
			if (custom_code == 0 && K.code != 0)
				var/choice = WWinput(user, "Are you sure you want to assign this key to \the [src]?", "Lock", "No", list("Yes","No"))
				if (choice != "Yes" || QDELETED(src) || QDELETED(user) || QDELETED(K) || opened || custom_code != 0 || K.code == 0 || K.loc != user || !user.Adjacent(src))
					return
				else
					locked = TRUE
					opened = FALSE
					custom_code = K.code
					visible_message("<span class = 'notice'>[user] locks \the [src].</span>")
					playsound(get_turf(user), 'sound/effects/door_lock_unlock.ogg', 100)
					return
			if (K.code == custom_code)
				locked = !locked
				if (locked == 1)
					visible_message("<span class = 'notice'>[user] locks \the [src].</span>")
					playsound(get_turf(user), 'sound/effects/door_lock_unlock.ogg', 100)
					return
				else if (locked == 0)
					visible_message("<span class = 'notice'>[user] unlocks \the [src].</span>")
					playsound(get_turf(user), 'sound/effects/door_lock_unlock.ogg', 100)
					return
		else if (istype(W, /obj/item/weapon/storage/belt/keychain) && custom_code != 0)
			for (var/obj/item/weapon/key/KK in W.contents)
				if (KK.code == custom_code)
					locked = !locked
					if (locked == 1)
						visible_message("<span class = 'notice'>[user] locks the [src].</span>")
						playsound(get_turf(user), 'sound/effects/door_lock_unlock.ogg', 100)
						return
					else if (locked == 0)
						visible_message("<span class = 'notice'>[user] unlocks the [src].</span>")
						playsound(get_turf(user), 'sound/effects/door_lock_unlock.ogg', 100)
						return
			to_chat(user, "No key in this keychain matches the lock!")
			return
		if (istype(W, /obj/item/weapon/key) && W.code != custom_code)
			to_chat(user, "This key does not match this lock!")
			return
	if (is_tool(W, TOOL_HAMMER) && user.a_intent == I_HARM)
		if (!opened)
			to_chat(user, "You need to open the crate first.")
		else
			visible_message("<span class='danger'>[user] begins to deconstruct the [src]!</span>")
			playsound(get_turf(src), 'sound/effects/wood_cutting.ogg', 100)
			user.do_attack_animation(src)
			if (do_after(user, 50, user.loc))
				qdel(src)
				return
	if (opened)
		if (istype(W, /obj/item/weapon/grab))
			var/obj/item/weapon/grab/G = W
			MouseDrop_T(G.affecting, user)	  //act like they were dragged onto the closet
			return FALSE
		if (W.loc != user) // This should stop mounted modules ending up outside the module.
			return
		if (closet_window_put(src, W, user))
			return
		usr.drop_item()
		if (W)
			if (istype(src, /obj/structure/closet/crate/dumpster))
				if (occupied_item_units() < storage_capacity)
					W.forceMove(src)
					to_chat(user, "You throw \the [W] into \the [src].")
					update_icon()
					return
				else
					to_chat(user, "<span class='warning'>\The [src] is too full!</span>")
					return
			else
				W.forceMove(loc)
	else
		attack_hand(user)
	return

/obj/structure/closet/MouseDrop_T(atom/movable/O as mob|obj, mob/user as mob)
	if (istype(O, /obj/screen))	//fix for HUD elements making their way into the world	-Pete
		return
	if (O.loc == user)
		return
	if (user.restrained() || user.stat || user.weakened || user.stunned || user.paralysis)
		return
	if ((!( istype(O, /atom/movable) ) || O.anchored || !Adjacent(user) || !Adjacent(O) || !user.Adjacent(O) || user.contents.Find(src)))
		return
	if (!isturf(user.loc)) // are you in a container/closet/pod/etc?
		return
	if (!opened)
		return
	if (istype(O, /obj/structure/closet))
		return
	var/area/A = get_area(src)
	if (istype(A, /area/caribbean/no_mans_land/invisible_wall) && map && (!map.faction1_can_cross_blocks() || map.faction2_can_cross_blocks()))
		return
	finish_open_closet_drop(O, user)
	add_fingerprint(user)

/// Hook for handling an item O dropped onto the open closet by user. Returns FALSE by default.
/obj/structure/closet/proc/finish_open_closet_drop(atom/movable/O, mob/user)
	// Ordinary open closets can be walked into. Do not move things by dragging
	// them onto a closet; that interferes with the climbing interaction.
	return FALSE

/obj/structure/closet/relaymove(mob/user as mob)
	if (..(user))
		if (user.stat || !isturf(loc))
			return

		if (!open())
			to_chat(user, "<span class='notice'>It won't budge!</span>")

/obj/structure/closet/attack_hand(mob/user as mob)
	add_fingerprint(user)
	if (!opened && fitted_lock && !lock_hand_access(src, user))
		return
	if (locked && !opened)
		to_chat(user, "<span class='notice'>\The [src] is locked.</span>")
		return
	else if (!closet_window_toggle(src, user))
		toggle(user)

/obj/structure/closet/verb/verb_toggleopen()
	set src in oview(1)
	set category = null
	set name = "Toggle Open"

	if (!usr.canmove || usr.stat || usr.restrained())
		return

	if (locked)
		to_chat(usr, "<span class='warning'>\The [src]is locked!</span>")
		return
	if (!opened && fitted_lock && !lock_hand_access(src, usr))
		return

	if (!ishuman(usr))
		to_chat(usr, "<span class='warning'>This mob type can't use this verb.</span>")
		return

	add_fingerprint(usr)
	// A sealed old coffin needs a weapon (see its attackby); an open one closes by hand.
	if (istype(src, /obj/structure/closet/old_coffin) && !opened)
		to_chat(usr, "<span class='warning'>you're gonna need to use something to open this</span>")
		return
	if (!closet_window_toggle(src, usr))
		toggle(usr)

/obj/structure/closet/update_icon()//Putting the welded stuff in updateicon() so it's easy to overwrite for special cases (Fridges, cabinets, and whatnot)
	overlays.Cut()
	if (!opened)
		icon_state = icon_closed
		if (welded)
			overlays += "welded"
	else
		icon_state = icon_opened

/obj/structure/closet/attack_generic(var/mob/user, var/damage, var/attack_message = "destroys", var/wallbreaker)
	if (!damage || !wallbreaker)
		return
	attack_animation(user)
	visible_message("<span class='danger'>[user] [attack_message] the [src]!</span>")
	if (ground_unstocked)
		ground_ensure_stocked()
	dump_contents()
	spawn(1) qdel(src)
	return TRUE

/// Returns TRUE when a mob inside must break out because the closet is shut or welded.
/obj/structure/closet/proc/req_breakout()
	if (opened)
		return FALSE //Door's open... wait, why are you in it's contents then?
	if (!welded)
		return FALSE //closed but not welded...
	return TRUE

/// Lets escapee try to break out of the closet over time.
/obj/structure/closet/proc/mob_breakout(var/mob/living/escapee)
	var/breakout_time = 2 //2 minutes by default

	if (breakout || !req_breakout())
		return

	escapee.setClickCooldown(100)

	//okay, so the closet is either welded or locked... resist!!!
	to_chat(escapee, "<span class='warning'>You lean on the back of \the [src] and start pushing the door open. (this will take about [breakout_time] minutes)</span>")

	visible_message("<span class='danger'>\The [src] begins to shake violently!</span>")

	breakout = TRUE //can't think of a better way to do this right now.
	for (var/i in TRUE to (6*breakout_time * 2)) //minutes * 6 * 5seconds * 2
		if (!do_after(escapee, 50, src)) //5 seconds
			breakout = FALSE
			return
		if (!escapee || escapee.incapacitated() || escapee.loc != src)
			breakout = FALSE
			return //closet/user destroyed OR user dead/unconcious OR user no longer in closet OR closet opened
		//Perform the same set of checks as above for weld and lock status to determine if there is even still a point in 'resisting'...
		if (!req_breakout())
			breakout = FALSE
			return

		playsound(loc, 'sound/effects/grillehit.ogg', 100, TRUE)
		animate_shake()
		add_fingerprint(escapee)

	//Well then break it!
	breakout = FALSE
	to_chat(escapee, "<span class='warning'>You successfully break out!</span>")
	visible_message("<span class='danger'>\The [escapee] successfully broke out of \the [src]!</span>")
	playsound(loc, 'sound/effects/grillehit.ogg', 100, TRUE)
	break_open()
	animate_shake()

/// Breaks the closet open, unwelding it.
/obj/structure/closet/proc/break_open()
	welded = FALSE
	update_icon()
	//Do this to prevent contents from being opened into nullspace (read: bluespace)
	open()

/// Plays a short shaking animation on the closet.
/obj/structure/closet/proc/animate_shake()
	var/init_px = pixel_x
	var/shake_dir = pick(-1, TRUE)
	animate(src, transform=turn(matrix(), 8*shake_dir), pixel_x=init_px + 2*shake_dir, time=1)
	animate(transform=null, pixel_x=init_px, time=6, easing=ELASTIC_EASING)

/obj/structure/closet/anchored
	anchored = TRUE

/obj/structure/closet/safe
	name = "safe"
	desc = "A sturdy safe, with a keyslot."
	icon = 'icons/obj/structures.dmi'
	icon_state = "safe"
	icon_closed = "safe"
	icon_opened = "safe-open"
	not_disassemblable = TRUE
	not_movable = TRUE
	anchored = TRUE
	var/faction = null

// Every safe, so company money can be counted without walking the world. Lazy: see civ13-global-init-limit.
var/global/list/all_safes

/obj/structure/closet/safe/New()
	..()
	LAZYADD(all_safes, src)

/obj/structure/closet/safe/Destroy()
	LAZYREMOVE(all_safes, src)
	return ..()

/obj/structure/closet/safe/red
	New()
		..()
		custom_code = REDCODE
		locked = TRUE
		faction = "Rednikov Industries"
		new /obj/item/stack/money/dollar/twenty(src)
/*
		new /obj/item/weapon/disk/red(src)
		new /obj/item/weapon/disk/red(src)
		new /obj/item/weapon/disk/red(src)
		new /obj/item/weapon/disk/red(src)
		new /obj/item/weapon/disk/red/fake(src)
		new /obj/item/weapon/disk/red/fake(src)
*/
/obj/structure/closet/safe/blue
	New()
		..()
		custom_code = BLUECODE
		locked = TRUE
		faction = "Giovanni Blu Stocks"
		new /obj/item/stack/money/dollar/twenty(src)
/*
		new /obj/item/weapon/disk/blue(src)
		new /obj/item/weapon/disk/blue(src)
		new /obj/item/weapon/disk/blue(src)
		new /obj/item/weapon/disk/blue(src)
		new /obj/item/weapon/disk/blue/fake(src)
		new /obj/item/weapon/disk/blue/fake(src)
*/
/obj/structure/closet/safe/yellow
	New()
		..()
		custom_code = YELLOWCODE
		locked = TRUE
		faction = "Goldstein Solutions"
		new /obj/item/stack/money/dollar/twenty(src)
/*
		new /obj/item/weapon/disk/yellow(src)
		new /obj/item/weapon/disk/yellow(src)
		new /obj/item/weapon/disk/yellow(src)
		new /obj/item/weapon/disk/yellow(src)
		new /obj/item/weapon/disk/yellow/fake(src)
		new /obj/item/weapon/disk/yellow/fake(src)
*/
/obj/structure/closet/safe/green
	New()
		..()
		custom_code = GREENCODE
		locked = TRUE
		faction = "Kogama Kraftsmen"
		new /obj/item/stack/money/dollar/twenty(src)
/*
		new /obj/item/weapon/disk/green(src)
		new /obj/item/weapon/disk/green(src)
		new /obj/item/weapon/disk/green(src)
		new /obj/item/weapon/disk/green(src)
		new /obj/item/weapon/disk/green/fake(src)
		new /obj/item/weapon/disk/green/fake(src)
*/
