/obj/item/ammo_casing
	name = "bullet casing"
	desc = "A bullet casing."
	icon = 'icons/obj/ammo.dmi'
	icon_state = "rifle-casing"
	flags = CONDUCT
	slot_flags = SLOT_EARS
	throwforce = TRUE
	w_class = ITEM_SIZE_TINY
	flammable = TRUE
	flags = CONDUCT
	var/leaves_residue = TRUE
	var/caliber = ""					//Which kind of guns it can be loaded into
	var/caliber_group = null			//consolidated persistent-world caliber family
	var/projectile_type					//The bullet type to create when New() is called
	var/obj/item/projectile/BB = null // carried: The loaded bullet - make it so that the projectiles are created only when needed?
	var/spent_icon = null
	var/thrown_force_divisor = 0.1
	var/btype = "normal" //normal, AP (armor piercing) and HP (hollow point)

// A restored casing keeps its saved offsets and rotation, and
// persistence_import_fields rebuilds its bullet and abandonment entry.
/obj/item/ammo_casing/on_runtime_spawn()
	..()
	if (ispath(projectile_type))
		BB = new projectile_type(src)
	pixel_x = rand(-10, 10)
	pixel_y = rand(-10, 10)
	randomrotation()
	register_abandoned_item()

/// Applies the casing's bullet type to its bullet and updates its name suffix.
/obj/item/ammo_casing/proc/checktype()
	if (BB)
		BB.btype = btype
		BB.checktype()
	name = replacetext(replacetext(name, " (AP)", ""), " (HP)", "")
	if (btype == "AP")
		name = "[name] (AP)"
	else if (btype == "HP")
		name = "[name] (HP)"

// Leaving the abandonment list now lets a deleted casing be freed at once,
// not after the decay process next reaches it.
/obj/item/ammo_casing/Destroy()
	unregister_abandoned_item()
	BB = null
	..()

// Projectiles are never saved (should_save = 0), so a saved BB reference would
// restore as null and every loaded round would come back spent. Saves record
// the bullet's type instead and the import rebuilds it.
/obj/item/ammo_casing/var/saved_bullet_type = null
// Set on every save, so a save that records it also says which rounds are
// really spent. Saves made before it lost the bullet of every round restored
// by an older build, so a spent round could not be told from a fired one.
/obj/item/ammo_casing/var/bullet_state_saved = FALSE

// A heap's overlays are rebuilt from heap_count on load.
/obj/item/ammo_casing/persistence_runtime_var(key)
	return key == "BB" || key == "bullet_state_unknown" || key == "overlays" || ..()

/obj/item/ammo_casing/before_save()
	. = ..()
	saved_bullet_type = BB ? BB.type : null
	bullet_state_saved = TRUE

/obj/item/ammo_casing/persistence_import_fields(list/saved_fields)
	..()
	var/bullet_type = null
	if (ispath(saved_bullet_type, /obj/item/projectile))
		bullet_type = saved_bullet_type
	else if ("BB" in saved_fields)
		// Older saves wrote BB only while a round was loaded, as a null entry.
		bullet_type = projectile_type
	saved_bullet_type = null
	bullet_state_unknown = !("bullet_state_saved" in saved_fields) && !bullet_type
	// The constructor's bullet may have been replaced by the contents import.
	for (var/obj/item/projectile/P in contents)
		if (P != BB || P.type != bullet_type)
			qdel(P)
	if (BB && (BB.loc != src || BB.type != bullet_type))
		BB = null
	if (!BB && ispath(bullet_type, /obj/item/projectile))
		BB = new bullet_type(src)
		BB.btype = btype
		BB.checktype()
	if (!BB)
		register_abandoned_item()
	// The holder may be imported after this round; it repairs it then.
	if (bullet_state_unknown && (istype(loc, /obj/item/ammo_magazine) || istype(loc, /obj/item/weapon/gun)))
		repair_unrecorded_bullet()
	if (heap_count > 1)
		heap_update_overlays()

// One-time repair for saves without the record: a round kept in a magazine,
// box, pouch or gun was loaded ammunition, not fired brass.
/obj/item/ammo_casing/var/tmp/bullet_state_unknown = FALSE

/// Recreates the bullet of a casing whose bullet state was not recorded.
/obj/item/ammo_casing/proc/repair_unrecorded_bullet()
	if (!bullet_state_unknown)
		return
	bullet_state_unknown = FALSE
	if (BB || !ispath(projectile_type, /obj/item/projectile))
		return
	BB = new projectile_type(src)
	BB.btype = btype
	BB.checktype()
	unregister_abandoned_item()
	if (spent_icon && icon_state == spent_icon)
		icon_state = initial(icon_state)
		name = initial(name)

/obj/item/ammo_magazine/persistence_import_fields(list/saved_fields)
	..()
	for (var/obj/item/ammo_casing/C in stored_ammo)
		if (C.loc == src)
			C.repair_unrecorded_bullet()

/obj/item/weapon/gun/projectile/persistence_import_fields(list/saved_fields)
	..()
	for (var/obj/item/ammo_casing/C in loaded)
		if (C.loc == src)
			C.repair_unrecorded_bullet()
	if (chambered && chambered.loc == src)
		chambered.repair_unrecorded_bullet()

// Spent casings of one cartridge and load heap together on a tile (item_heaps.dm).
/obj/item/ammo_casing/heap_matches(obj/item/other)
	var/obj/item/ammo_casing/C = other
	return istype(C) && C.type == type && C.btype == btype && spent_icon && !BB && !C.BB && isturf(loc)

/obj/item/ammo_casing/heap_copy(atom/where)
	var/obj/item/ammo_casing/C = new type(where)
	C.btype = btype
	C.checktype()
	qdel(C.expend())
	return C

/// Gives the casing a random rotation and small random pixel offset.
/obj/item/ammo_casing/proc/randomrotation()
	transform = matrixangle(rand(1,360))
	spawn(1)
		pixel_x = rand(-10, 10)
		pixel_y = rand(-10, 10)

//removes the projectile from the ammo casing
/// Expends the casing's bullet, leaving it spent. Returns the bullet that was inside.
/obj/item/ammo_casing/proc/expend()
	. = BB
	BB = null
	register_abandoned_item()
	reset_abandonment()
	set_dir(pick(cardinal)) //spin spent casings
	update_icon()

/obj/item/ammo_casing/update_icon()
	if (spent_icon && !BB)
		icon_state = spent_icon
		name = "empty [replacetext(name,"bullet", "casing")]"

/obj/item/ammo_casing/examine(mob/user)
	..()
	if (!BB)
		to_chat(user, "This one is spent.")
	else
		var/datum/ammo_profile/profile = ammo_profile(btype)
		if (profile.summary)
			to_chat(user, "<span class='notice'>[profile.summary]</span>")

//An item that holds casings and can be used to put them inside guns
/obj/item/ammo_magazine
	name = "ammo magazine"
	var/pouch = FALSE
	var/opened = FALSE
	flags = CONDUCT
	desc = "A magazine for some kind of gun."
	icon_state = "357"
	icon = 'icons/obj/ammo.dmi'
	flags = CONDUCT
	slot_flags = SLOT_BELT
	item_state = "syringe_kit"
	throwforce = 5
	w_class = ITEM_SIZE_SMALL
	throw_speed = 4
	throw_range = 10
	secondary_action = 1
	var/clip = FALSE
	var/belt = FALSE

	var/list/stored_ammo = list()
	var/mag_type = SPEEDLOADER //ammo_magazines can only be used with compatible guns. This is not a bitflag, the load_method var on guns is.
	var/caliber = "357"
	var/caliber_group = null
	var/feed_class = null
	var/disposable = FALSE
	var/ammo_mag = "default"
	var/max_ammo = 7

	var/ammo_type = /obj/item/ammo_casing //ammo type that is initially loaded
	var/initial_ammo = null

	var/multiple_sprites = FALSE
	//because BYOND doesn't support numbers as keys in associative lists
	var/list/icon_keys = list()		//keys
	var/list/ammo_states = list()	//values

	var/attached_icon_state = "none"

	// are we an ammo box
	var/is_box = FALSE
	// TRUE on generic empty containers (pouches, clips, belts, blank mags) that clear caliber when emptied.
	var/generic_caliber = FALSE
	map_storage_saved_vars = "density;icon_state;dir;name;pixel_x;pixel_y;stored_ammo"

/obj/item/ammo_magazine/secondary_attack_self(mob/living/human/user)
	if (disposable)
		to_chat(user, SPAN_WARNING("\The [src] is a sealed paper packet and cannot be refilled."))
		return
	if (stored_ammo.len >= max_ammo)
		to_chat(user, "<span class='warning'>[src] is full!</span>")
		return
	else if (!caliber)
		to_chat(user, "<span class='warning'>This [src] has no caliber associated - manually add ammunition first.</span>")
		return
	else
		var/count = 0
		for(var/obj/item/ammo_casing/AC in storey_contents(get_turf(user), user))
			if (ammo_caliber_matches(caliber, AC.caliber, caliber_group, AC.caliber_group) && stored_ammo.len < max_ammo)
				AC.loc = src
				stored_ammo.Insert(1, AC) //add to the head of the list
				count = 1
		if (count > 0)
			to_chat(user, "<span class='warning'>You fill the [src] with the ammunition on the floor.</span>")
			update_icon()
		return

/obj/item/ammo_magazine/ammo_box/paper
	name = "paper cartridge packet"
	desc = "A wrapped paper packet of cartridges that falls apart once emptied."
	icon_state = "pouch_closed"
	is_box = TRUE
	disposable = TRUE
	var/packet_filled = FALSE
	ammo_type = null
	caliber = null
	max_ammo = 25
	weight = 0.2
	w_class = ITEM_SIZE_SMALL

/obj/item/ammo_magazine/ammo_box/paper/update_icon()
	..()
	if (disposable && packet_filled && (!stored_ammo || !stored_ammo.len) && !QDELETED(src))
		qdel(src)

/obj/item/ammo_magazine/ammo_box/paper/attackby(obj/item/W, mob/user)
	if (disposable)
		to_chat(user, SPAN_WARNING("\The [src] is a sealed paper packet and cannot be refilled."))
		return
	return ..()

/obj/item/ammo_magazine/emptypouch
	name = "bullet pouch (20)"
	icon_state = "pouch_closed"
	ammo_type = null
	caliber = null
	generic_caliber = TRUE
	max_ammo = 20
	weight = 0.70
	multiple_sprites = TRUE
	pouch = TRUE

/obj/item/ammo_magazine/emptyclip
	name = "clip (5)"
	clip = TRUE
	icon_state = "clip"
	attached_icon_state = "none"
	ammo_type = null
	caliber = null
	generic_caliber = TRUE
	max_ammo = 5
	weight = 0.1
	multiple_sprites = TRUE

/obj/item/ammo_magazine/emptyspeedloader
	name = "speedloader (6)"
	mag_type = SPEEDLOADER
	icon_state = "38"
	ammo_type = null
	caliber = null
	generic_caliber = TRUE
	max_ammo = 6
	weight = 0.1
	multiple_sprites = TRUE

/obj/item/ammo_magazine/m44speedloader
	name = "speedloader (6)"
	mag_type = SPEEDLOADER
	icon_state = "38"
	ammo_type = /obj/item/ammo_casing/a44magnum
	caliber = "a44magnum"
	max_ammo = 6
	weight = 0.1
	multiple_sprites = TRUE

/obj/item/ammo_magazine/emptymagazine
	name = "drum magazine (65)"
	mag_type = MAGAZINE
	icon_state = "ppsh"
	caliber = null
	ammo_type = null
	generic_caliber = TRUE
	max_ammo = 65
	weight = 0.8
	multiple_sprites = TRUE


/obj/item/ammo_magazine/emptymagazine/rifle
	name = "magazine (30)"
	mag_type = MAGAZINE
	icon_state = "ak47"
	caliber = null
	ammo_type = null
	max_ammo = 30
	weight = 0.25
	multiple_sprites = TRUE

/obj/item/ammo_magazine/emptymagazine/rifle/m16
	icon_state = "m16"
/obj/item/ammo_magazine/emptymagazine/rifle/ak47
	icon_state = "ak47"
/obj/item/ammo_magazine/emptymagazine/rifle/ak74
	icon_state = "ak74"
/obj/item/ammo_magazine/emptymagazine/rifle/mp40
	icon_state = "mp40"

/obj/item/ammo_magazine/emptymagazine/rifle/m16/filled
	name = "magazine (5.56x45mm)"
	caliber = "a556x45"
	ammo_type = /obj/item/ammo_casing/a556x45

/obj/item/ammo_magazine/emptymagazine/rifle/ak47/filled
	name = "magazine (7.62x39mm)"
	caliber = "a762x39"
	ammo_type = /obj/item/ammo_casing/a762x39

/obj/item/ammo_magazine/emptymagazine/pistol
	name = "pistol magazine (15)"
	mag_type = MAGAZINE
	icon_state = "m9beretta"
	ammo_type = null
	caliber = null
	max_ammo = 15
	weight = 0.15
	multiple_sprites = TRUE

/obj/item/ammo_magazine/emptymagazine/pistol/filled
	name = "pistol magazine (9mm)"
	caliber = "a9x19"
	ammo_type = /obj/item/ammo_casing/a9x19
	max_ammo = 15

/obj/item/ammo_magazine/emptymagazine/pistol/a45
	name = "pistol magazine (8)"
	mag_type = MAGAZINE
	icon_state = "waltherp"
	caliber = null
	ammo_type = null
	max_ammo = 8
	weight = 0.1
	multiple_sprites = TRUE

/obj/item/ammo_magazine/emptybelt
	name = "belt (100)"
	mag_type = MAGAZINE
	icon_state = "b762x54"
	caliber = null
	ammo_type = null
	generic_caliber = TRUE
	max_ammo = 100
	weight = 1
	w_class = ITEM_SIZE_LARGE
	multiple_sprites = TRUE
	belt = TRUE

/obj/item/ammo_magazine/emptybelt/filled_762x54
	name = "belt (7.62x54mm)"
	icon_state = "b762x54"
	caliber = "a762x54"
	ammo_type = /obj/item/ammo_casing/a762x54

/obj/item/ammo_magazine/emptybelt/filled_556x45
	name = "belt (5.56x45mm)"
	icon_state = "b762x54"
	caliber = "a556x45"
	ammo_type = /obj/item/ammo_casing/a556x45

/obj/item/ammo_magazine/emptymagazine/p90
	name = "P90 magazine (50)"
	mag_type = MAGAZINE
	icon_state = "p90"
	attached_icon_state = "p90_mag"
	caliber = null
	ammo_type = null
	max_ammo = 50
	weight = 0.2
	multiple_sprites = TRUE

/obj/item/ammo_magazine/verb/toggle_open()
	set category = null
	set src in view(1)
	set name = "Toggle Open"
	if (istype(src,/obj/item/ammo_magazine/tibannagas))
		return FALSE
	if (opened)
		opened=FALSE
		to_chat(usr, "You close the [src].")
	else
		opened=TRUE
		to_chat(usr, "You open the [src].")
	update_icon()
	return

/obj/item/ammo_magazine/AltClick()
	toggle_open()

/obj/item/ammo_magazine/attack_hand(mob/user as mob)
//	if (user.get_inactive_hand() == src)
	if (opened)
		unload_ammo(user, allow_dump=0)
	else
		return ..()

/// Unloads the magazine's rounds into the hand of user, or onto the floor when allow_dump is set.
/obj/item/ammo_magazine/proc/unload_ammo(var/mob/living/human/user, allow_dump=0)
	if (stored_ammo.len > 0)
		if (allow_dump)
			var/count = FALSE
			var/turf/T = get_turf(user)
			if (T)
				for (var/obj/item/ammo_casing/C in stored_ammo)
					C.loc = T
					count++
				stored_ammo.Cut()
			if (count)
				visible_message("[user] empties \the [src].", "<span class='notice'>You remove [count] round\s from [src].</span>")
			update_icon()
			if (disposable && !stored_ammo.len && !QDELETED(src))
				qdel(src)
			return
		else
			var/obj/item/ammo_casing/C = stored_ammo[stored_ammo.len]
			stored_ammo.len--
			user.put_in_hands(C)
			visible_message("[user] removes \a [C] from [src].", "<span class='notice'>You remove \a [C] from [src].</span>")
			update_icon()
			if (disposable && !stored_ammo.len && !QDELETED(src))
				qdel(src)
			return
	else
		to_chat(user, "<span class='warning'>[src] is empty.</span>")
		update_icon()
		return

/obj/item/ammo_magazine/update_icon()
	if (pouch)
		if (!opened)
			icon_state = "pouch_closed"
		else
			if (multiple_sprites)
				if (stored_ammo.len >= max_ammo)
					icon_state = "pouch_full"
				else if (stored_ammo.len >= max_ammo*0.75)
					icon_state = "pouch_75"
				else if (stored_ammo.len >= max_ammo*0.50)
					icon_state = "pouch_50"
				else if (stored_ammo.len >= max_ammo*0.25)
					icon_state = "pouch_25"
				else if (stored_ammo.len != FALSE)
					icon_state = "pouch_0"
				else
					icon_state = "pouch_empty"
					if (generic_caliber)
						name = "bullet pouch ([max_ammo])"
						desc = "an ammo pouch."
						caliber = null
	else
		if (multiple_sprites && icon_keys && icon_keys.len)
			//find the lowest key greater than or equal to stored_ammo.len
			var/new_state = null
			for (var/idx in TRUE to icon_keys.len)
				var/ammo_count = icon_keys[idx]
				if (ammo_count >= stored_ammo.len)
					new_state = ammo_states[idx]
					break
			icon_state = (new_state)? new_state : initial(icon_state)
		if (generic_caliber && stored_ammo.len == FALSE)
			caliber = null
			if (clip)
				name = "clip ([max_ammo])"
			else if (belt)
				name = "belt ([max_ammo])"
			else if (mag_type == SPEEDLOADER)
				name = "speedloader ([max_ammo])"
			else
				name = "magazine ([max_ammo])"

/obj/item/ammo_magazine/New()
	..()
	if (multiple_sprites)
		initialize_magazine_icondata(src)

	if (isnull(initial_ammo) && ammo_type != null)
		initial_ammo = max_ammo

	if (initial_ammo && ammo_type != null)
		for (var/i in TRUE to initial_ammo)
			stored_ammo += new ammo_type(src)
	update_icon()
	if (istype(src, /obj/item/ammo_magazine/emptyclip))
		icon_keys = icon_keys ? icon_keys.Copy() : list()
		ammo_states = ammo_states ? ammo_states.Copy() : list()
		for (var/i = FALSE, i <= max_ammo, i++)
			var/ammo_state = "clip-[i]"
			icon_keys += i
			ammo_states += ammo_state

/obj/item/ammo_magazine/attackby(obj/item/weapon/W as obj, mob/user as mob)
	if (W == src)
		return
	if (istype(W, /obj/item/ammo_casing))
		var/obj/item/ammo_casing/C = W
		if (caliber != null && !ammo_caliber_matches(caliber, C.caliber, caliber_group, C.caliber_group))
			to_chat(user, "<span class='warning'>[C] does not fit into [src].</span>")
			return
		if (stored_ammo.len >= max_ammo)
			to_chat(user, "<span class='warning'>[src] is full!</span>")
			return
		user.remove_from_mob(C)
		C.loc = src
		stored_ammo.Insert(1, C) //add to the head of the list
		if (caliber == null)
			caliber = C.caliber
			if (pouch)
				name = "[C] ammo pouch"
			else if (clip)
				name = "[C] clip"
			else if (belt)
				name = "[C] belt ([max_ammo])"
			else if (mag_type == SPEEDLOADER)
				name = "[C] speedloader"
			else
				name = "[C] magazine ([max_ammo])"
		name = replacetext(name, " bullet","")
		update_icon()
	else if (istype(W, /obj/item/ammo_magazine))
		var/obj/item/ammo_magazine/M = W
		if (M.caliber != caliber && caliber != null)
			to_chat(user, "<span class='warning'>[M]'s ammo type does not fit into [src].</span>")
			return
		if (stored_ammo.len >= max_ammo)
			to_chat(user, "<span class='warning'>[src] is full!</span>")
			return
		if (M.stored_ammo.len == FALSE)
			to_chat(user, "<span class='warning'>[M] is empty!</span>")
			return

		var/filled = FALSE
		for (var/obj/item/ammo_casing/C in M.stored_ammo)
			if (stored_ammo.len >= max_ammo)
				break
			C.loc = src
			stored_ammo.Insert(1, C)
			M.stored_ammo -= C
			filled = TRUE
			if (caliber == null)
				caliber = C.caliber
				if (pouch)
					name = "[C] ammo pouch"
				else if (clip)
					name = "[C] clip"
				else if (belt)
					name = "[C] belt ([max_ammo])"
				else if (mag_type == SPEEDLOADER)
					name = "[C] speedloader"
				else
					name = "[C] magazine ([max_ammo])"
				name = replacetext(name, " bullet", "")
		if (filled)
			to_chat(user, "<span class = 'notice'>You fill [src] with [M]'s ammo.</span>")

		update_icon()
		W.update_icon()

// empty the mag
/obj/item/ammo_magazine/attack_self(mob/user)

	var/cont = FALSE

	if (stored_ammo.len > 0 && !istype(src,/obj/item/ammo_magazine/tibannagas))
		if ((player_input(user, "Are you sure you want to empty the [src]?", "[src]", null, "anything", list ("Yes", "No"), FALSE)) == "Yes")
			cont = TRUE

	// The prompt waits on the player: only empty a magazine they still hold.
	if (cont && (QDELETED(src) || user.stat || (user.l_hand != src && user.r_hand != src)))
		cont = FALSE

	if (cont)
		var/turf/T = get_turf(src)
		// so people know who to lynch
		T.visible_message("<span class = 'notice'>[user] empties [src].</span>", "<span class='notice'>You empty [src].</span>")
		for (var/obj/item/ammo_casing/C in stored_ammo)
			C.loc = user.loc
			C.set_dir(pick(cardinal))
		stored_ammo.Cut()
		if (generic_caliber)
			caliber = null
		update_icon()

/obj/item/ammo_magazine/examine(mob/user)
	..()
	to_chat(user, "There [(stored_ammo.len == TRUE)? "is" : "are"] [stored_ammo.len] round\s left!")
	var/armor_piercing = 0
	var/hollow_point = 0
	for (var/obj/item/ammo_casing/C in stored_ammo)
		if (C.btype == "AP")
			armor_piercing++
		else if (C.btype == "HP")
			hollow_point++
	if (armor_piercing || hollow_point)
		to_chat(user, "<span class='notice'>[armor_piercing ? "[armor_piercing] armor-piercing" : ""][armor_piercing && hollow_point ? ", " : ""][hollow_point ? "[hollow_point] hollow-point" : ""] among them.</span>")

//magazine icon state caching
/var/global/list/magazine_icondata_keys = list()
/var/global/list/magazine_icondata_states = list()

/// Makes sure icon data for magazine M's type is cached.
/proc/initialize_magazine_icondata(var/obj/item/ammo_magazine/M)
	var/typestr = "[M.type]"
	if (!(typestr in magazine_icondata_keys) || !(typestr in magazine_icondata_states))
		magazine_icondata_cache_add(M)

	M.icon_keys = magazine_icondata_keys[typestr]
	M.ammo_states = magazine_icondata_states[typestr]

/// Stores the icon state data for magazine M's type in the icon cache.
/proc/magazine_icondata_cache_add(var/obj/item/ammo_magazine/M)
	if (!M.icon)
		return
	var/list/icon_keys = list()
	var/list/ammo_states = list()
	var/list/states = icon_states(M.icon)
	for (var/i = FALSE, i <= M.max_ammo, i++)
		var/ammo_state = "[M.icon_state]-[i]"
		if (ammo_state in states)
			icon_keys += i
			ammo_states += ammo_state

	magazine_icondata_keys["[M.type]"] = icon_keys
	magazine_icondata_states["[M.type]"] = ammo_states

//weight stuff
/obj/item/ammo_magazine/get_weight()
	. = ..()
	for (var/obj/item/I in stored_ammo)
		.+= I.get_weight()
	return .
