/obj/item/weapon/gun/projectile
	name = "gun"
	desc = "A gun that fires bullets."
	icon_state = "musket"
	w_class = ITEM_SIZE_NORMAL
	var/base_icon = null
	// Folding stock: the "Toggle Stock" verb calls toggle_folding_stock(). A folded
	// gun fits on the belt and draws "[base_icon]_folded"; collapsing the stock
	// multiplies recoil by stock_recoil_mult.
	var/folding_stock = FALSE
	var/folded = FALSE
	var/stock_recoil_mult = 1.5

	var/caliber = "musketball"		//determines which casings will fit
	var/caliber_group = null		//consolidated persistent-world caliber family
	var/feed_class = null			//universal feed form-factor (FEED_*)
	var/handle_casings = EJECT_CASINGS	//determines how spent casings should be handled
	var/load_method = SINGLE_CASING|SPEEDLOADER //1 = Single shells, 2 = box or quick loader, 3 = magazine
	var/obj/item/ammo_casing/chambered = null // carried
	var/is_hmg = FALSE
	var/is_laser_mg = FALSE
	var/has_telescopic = FALSE

	//gunporn stuff
	var/unload_sound 	= 'sound/weapons/guns/interact/pistol_magout.ogg'
	var/reload_sound 	= 'sound/weapons/guns/interact/pistol_magin.ogg'
	var/cocked_sound 	= 'sound/weapons/guns/interact/pistol_cock.ogg'
	var/bulletinsert_sound 	= 'sound/weapons/guns/interact/bullet_insert.ogg'
	//For SINGLE_CASING or SPEEDLOADER guns
	var/max_shells = FALSE			//the number of casings that will fit inside
	var/ammo_type = null		//the type of ammo that the gun comes preloaded with
	var/list/obj/item/ammo_casing/loaded = list()	//stored ammo

	//For MAGAZINE guns
	var/magazine_type = null	//the type of magazine that the gun comes preloaded with
	var/list/good_mags = list() //List of extra compatible mags
	var/list/bad_magazine_types = list(/obj/item/ammo_magazine) // list of magazine types that we can't use
	var/obj/item/ammo_magazine/ammo_magazine = null // carried: the stored magazine
	var/auto_eject = FALSE			//if the magazine should automatically eject itself when empty.
	var/auto_eject_sound = null
	var/ammo_mag = "default" // magazines + gun itself. if set to default, then not used
	var/image/mag_image = null
	var/image/barrel_image = null
	var/image/bayonet_image = null
	var/image/scope_image = null
	var/image/under_image = null
	var/image/launcher_image = null
	var/mag_x_offset = 0
	var/mag_y_offset = 0

	var/barrel_x_offset = 16
	var/barrel_y_offset = 16

	var/scope_x_offset = 0
	var/scope_y_offset = 0

	var/under_x_offset = 0
	var/under_y_offset = 0

	//TODO generalize ammo icon states for guns
	//var/magazine_states = FALSE
	//var/list/icon_keys = list()		//keys
	//var/list/ammo_states = list()	//values
	var/magazine_based = TRUE
	attachment_slots = ATTACH_BARREL|ATTACH_IRONSIGHTS

	var/load_shell_sound = 'sound/weapons/empty.ogg'

	var/cliploader = FALSE
	var/can_tactical_reload = FALSE

	var/tmp/executing = FALSE

	var/infinite_ammo = FALSE

	var/serial = ""

	map_storage_saved_vars = "density;icon_state;dir;name;pixel_x;pixel_y;chambered;ammo_magazine"

// A restored gun keeps its saved serial, including one filed out to "".
/obj/item/weapon/gun/projectile/on_runtime_spawn()
	..()
	serial = "[pick(alphabet_uppercase)][pick(alphabet_uppercase)][rand(0,9)][rand(0,9)][rand(0,9)][rand(0,9)][rand(0,9)][rand(0,9)]"

/obj/item/weapon/gun/projectile/New()
	..()
	if (map && map.civilizations)
		loaded = list()
		chambered = null
	else if (!(istype(loc, /mob/living)))
		loaded = list()
		chambered = null
	else
		if (ispath(ammo_type) && ((load_method & (SINGLE_CASING|SPEEDLOADER)) && !cliploader || istype(src, /obj/item/weapon/gun/projectile/shotgun)))
			for (var/i in TRUE to max_shells)
				loaded += new ammo_type(src)
		if (ispath(magazine_type) && (load_method & MAGAZINE))
			ammo_magazine = new magazine_type(src)

	update_icon()
	if (has_telescopic)
		var/obj/item/weapon/attachment/scope/adjustable/sniper_scope/type99/A = new /obj/item/weapon/attachment/scope/adjustable/sniper_scope/type99(src)
		spawn_add_attachment(A, src)
	else
		var/obj/item/weapon/attachment/A = new /obj/item/weapon/attachment/scope/iron_sights(src)
		spawn_add_attachment(A, src)

/// Rebuilds the overlays for the attached scope, barrel, magazine and underbarrel parts.
/obj/item/weapon/gun/projectile/proc/update_attachment_icon()
	overlays -= mag_image
	overlays -= scope_image
	overlays -= barrel_image
	overlays -= bayonet_image
	overlays -= under_image
	overlays -= launcher_image

	var/part_icon = 'icons/obj/guns/parts.dmi'
	var/part_icon_state

	if (scope)
		part_icon_state = scope.icon_state
		scope_image = image(icon = part_icon, loc = src, icon_state = part_icon_state, pixel_x = scope_x_offset, pixel_y = scope_y_offset)
		overlays += scope_image

	if (silencer)
		part_icon_state = silencer.icon_state
		barrel_image = image(icon = part_icon, loc = src, icon_state = part_icon_state, pixel_x = barrel_x_offset, pixel_y = barrel_y_offset)
		overlays += barrel_image

	if (bayonet)
		part_icon_state = bayonet.icon_state
		bayonet_image = image(icon = part_icon, loc = src, icon_state = part_icon_state, pixel_x = barrel_x_offset, pixel_y = barrel_y_offset)
		overlays += bayonet_image

	if (under)
		part_icon_state = under.icon_state
		under_image = image(icon = part_icon, loc = src, icon_state = part_icon_state, pixel_x = under_x_offset, pixel_y = under_y_offset)
		overlays += under_image

	if (ammo_magazine)
		part_icon_state = ammo_magazine.attached_icon_state
		mag_image = image(icon = part_icon, loc = src, icon_state = part_icon_state, pixel_x = mag_x_offset, pixel_y = mag_y_offset)
		overlays += mag_image

	if (launcher)
		part_icon_state = launcher.icon_state
		launcher_image = image(icon = part_icon, loc = src, icon_state = part_icon_state, pixel_x = under_x_offset, pixel_y = under_y_offset)
		overlays += launcher_image

/obj/item/weapon/gun/projectile/update_icon()
	if(ammo_magazine)
		item_state = "[base_icon]"
	else
		item_state = "[base_icon]_open"
	update_attachment_icon()
	update_held_icon()
	if (folding_stock)
		icon_state = folded ? "[base_icon]_folded" : "[base_icon]"

/obj/item/weapon/gun/projectile
	var/tmp/stock_base_recoil = null
	var/tmp/stock_base_equiptimer = null

/// Purely recomputes recoil and equip time from base values and folding stock state.
/obj/item/weapon/gun/projectile/proc/recompute_folding_stock_stats()
	if (isnull(stock_base_recoil))
		stock_base_recoil = isnum(initial(recoil)) ? initial(recoil) : recoil
	if (isnull(stock_base_equiptimer))
		stock_base_equiptimer = isnum(initial(equiptimer)) ? initial(equiptimer) : equiptimer
	if (folded)
		recoil = stock_base_recoil * 1.40
		equiptimer = max(2, stock_base_equiptimer - 4)
	else
		recoil = stock_base_recoil * 0.95
		equiptimer = stock_base_equiptimer + 2

/// Folds or extends the gun's stock for user, adjusting recoil.
/obj/item/weapon/gun/projectile/proc/toggle_folding_stock(mob/user)
	folded = !folded
	recompute_folding_stock_stats()
	if (folded)
		to_chat(user, "You collapse the stock on \the [src].")
	else
		to_chat(user, "You extend the stock on \the [src].")
	set_stock()
	update_icon()

/// Sets the gun's slot flags according to whether the stock is folded.
/obj/item/weapon/gun/projectile/proc/set_stock()
	if (folded)
		slot_flags = SLOT_SHOULDER|SLOT_BELT
	else
		slot_flags = SLOT_SHOULDER

// base_icon names the gun's sprite family; "[base_icon]_open" and similar
// unloaded states are missing from many icon files.
/obj/item/weapon/gun/projectile/fallback_sprite_states()
	return list(base_icon) + ..()

/// Plays the cocking sound after a short delay for user.
/obj/item/weapon/gun/projectile/proc/cock_gun(mob/user)
	set waitfor = FALSE
	if (ishuman(user))
		var/mob/living/human/H = user
		H.limb_work_gun("cock", src)
	if (cocked_sound)
		sleep(3)
		if (user && loc) playsound(loc, cocked_sound, 75, TRUE)


/// Returns TRUE when a live round is chambered or a next casing can be taken.
/obj/item/weapon/gun/projectile/proc/has_next_projectile()

	// a live round already in the chamber (a pumped or bolted shell) fires first (#6329)
	if (chambered && chambered.BB)
		return TRUE

	// get the next casing
	if (loaded.len)
		return TRUE

	// get the ammo mag's next casing
	else if (ammo_magazine && ammo_magazine.stored_ammo.len)
		return TRUE

	return FALSE


/obj/item/weapon/gun/projectile/consume_next_projectile(var/check = FALSE)
	//get the next casing
	if (loaded.len)
		chambered = loaded[1] //load next casing.
		if (handle_casings != HOLD_CASINGS)
			loaded -= chambered
			if (infinite_ammo)
				loaded += new chambered.type

	else if (ammo_magazine && ammo_magazine.stored_ammo.len)
		chambered = ammo_magazine.stored_ammo[1]
		if (handle_casings != HOLD_CASINGS)
			ammo_magazine.stored_ammo -= chambered
			if (infinite_ammo)
				ammo_magazine.stored_ammo += new chambered.type

	if (chambered)
		if (gibs)
			chambered.BB.gibs = TRUE
		if (crushes)
			chambered.BB.crushes = TRUE
		return chambered.BB
	return null

/obj/item/weapon/gun/projectile/handle_post_fire(mob/user)
	note_field_work(user, "shots")
	..()
	if (chambered)
		chambered.expend()
		process_chambered()

/obj/item/weapon/gun/projectile/handle_click_empty()
	..()
	process_chambered()

/// Handles the chambered round after firing, such as residue, ejecting or keeping the casing.
/obj/item/weapon/gun/projectile/proc/process_chambered()
	if (!chambered) return

	// Aurora forensics port, gunpowder residue.
	if (chambered.leaves_residue)
		var/mob/living/human/H = loc
		if (istype(H))
			if (!H.gloves)
				H.gunshot_residue = chambered.name
			else
				var/obj/item/clothing/G = H.gloves
				G.gunshot_residue = chambered.name

	switch(handle_casings)
		if (EJECT_CASINGS) //eject casing onto ground.
			drop_casing(chambered)
			playsound(loc, casing_sound, 50, TRUE)

		if (CYCLE_CASINGS) //cycle the casing back to the end.
			if (ammo_magazine)
				ammo_magazine.stored_ammo += chambered
			else
				loaded += chambered

		if (REMOVE_CASINGS) //deletes the casing (arrows, for example, where the casing is effectively the projectile)
			qdel(chambered)
			chambered = null

	if (handle_casings != HOLD_CASINGS)
		chambered = null

// Drops a casing the gun's action threw out onto the gun's tile, where it can be
// picked up for handloading and decays like other spent brass. Spent casings
// join a heap of the same cartridge on the tile (item_heaps.dm), so a machine
// gun firing from one spot leaves one object, not hundreds. A heap holds at most
// CASINGS_PER_TILE casings; later ones are deleted. Live rounds are always kept.
/// Drops spent casing C on the turf under the gun, or deletes it if there is none.
/obj/item/weapon/gun/projectile/proc/drop_casing(obj/item/ammo_casing/C)
	if (!C)
		return
	var/turf/T = get_turf(src)
	if (!T)
		qdel(C)
		return
	if (!C.BB)
		var/obj/item/H = C.heap_find(T, src)
		if (H)
			if (H.heap_count < CASINGS_PER_TILE)
				H.heap_add(1)
			qdel(C)
			return
	C.loc = T
	// Fired up on a storey, the casing falls on that storey's floor.
	var/storey = storey_of(src)
	if (storey && loft_at(T, storey))
		C.loft_item_put_up(storey)
	C.randomrotation()

// Called only after a casing transfer into the internal loaded list.
/// Hook called after casings were loaded internally. Does nothing by default.
/obj/item/weapon/gun/projectile/proc/on_internal_casings_loaded()
	return

/// Returns TRUE when this gun is made for magazine, clip or speedloader AM: its own kind, one in good_mags, or a universal tag-matched feed on persistent worlds.
/obj/item/weapon/gun/projectile/proc/takes_magazine(obj/item/ammo_magazine/AM)
	if (!istype(AM) || !(load_method & AM.mag_type) || bad_magazine_types.Find(AM.type))
		return FALSE
	var/cal_ok = (caliber == AM.caliber)
	if (!cal_ok && real_life_parity_world())
		var/gun_grp = caliber_group || caliber_to_group(caliber)
		var/mag_grp = AM.caliber_group || caliber_to_group(AM.caliber)
		if (gun_grp && mag_grp && gun_grp == mag_grp)
			cal_ok = TRUE
	if (!cal_ok)
		return FALSE
	if (AM.type in good_mags)
		return TRUE
	if (AM.type == magazine_type && !AM.pouch)
		return TRUE
	if (real_life_parity_world() && !AM.pouch)
		var/g_feed = feed_class || derive_feed_class_for_gun(src)
		var/m_feed = AM.feed_class || derive_feed_class_for_mag(AM)
		if (g_feed && m_feed && g_feed == m_feed)
			return TRUE
	return FALSE

//Attempts to load A into src, depending on the type of thing being loaded and the load_method
//Maybe this should be broken up into separate procs for each load method?
/mob/var/next_load = -1
/// Loads ammo A into the gun for user. Handles magazines, speed loaders and single casings.
/obj/item/weapon/gun/projectile/proc/load_ammo(var/obj/item/A, mob/user)
	if (gun_work_busy) return FALSE

	if (world.time < user.next_load)
		return

	// A gun that takes loose rounds is fed from an ammo box one round at a time.
	var/obj/item/ammo_magazine/box = null
	if (istype(A, /obj/item/ammo_magazine))
		var/obj/item/ammo_magazine/held = A
		if (held.is_box && (load_method & SINGLE_CASING) && ammo_caliber_matches(caliber, held.caliber, caliber_group, held.caliber_group) && !takes_magazine(held))
			box = held
			if (!box.stored_ammo.len)
				to_chat(user, SPAN_WARNING("\The [box] is empty."))
				return
			A = box.stored_ammo[box.stored_ammo.len]

	// Refuse a round that can never fit before the reload wait, not after it.
	if (istype(A, /obj/item/ammo_casing) && !ammo_casing_fits(A, user))
		return

	if (load_delay && !do_after(user, load_delay, src, can_move = TRUE))
		return
	if (gun_work_busy) return FALSE

	user.next_load = world.time + 1
	if (ishuman(user))
		var/mob/living/human/H = user
		H.limb_work_gun("magazine", src)

	if (istype(A, /obj/item/ammo_magazine))
		var/obj/item/ammo_magazine/AM = A

		if (!takes_magazine(AM))
			return // incompatible

		switch(AM.mag_type)
			if (MAGAZINE)
				if (AM.ammo_mag != ammo_mag && ammo_mag != "default")
					to_chat(user, SPAN_WARNING("[src] requires another magazine.</span>")) //wrong magazine
					return
				if (ammo_magazine)
					to_chat(user, "<span class='warning'>[src] already has a magazine loaded.</span>") //already a magazine here)
					return
				user.remove_from_mob(AM)
				if (src.is_laser_mg == TRUE)
					AM.loc = user.back
					ammo_magazine = AM
				else
					AM.loc = src
					ammo_magazine = AM

				if (reload_sound) playsound(loc, reload_sound, 75, TRUE)
				cock_gun(user)
			if (SPEEDLOADER)
				if (cliploader)
					if (src.ammo_magazine)
						if (loaded.len >= ammo_magazine.max_ammo)
							to_chat(user, "<span class='warning'>[src] is full!</span>")
							return
						var/count = FALSE
						for (var/obj/item/ammo_casing/C in AM.stored_ammo)
							if (src.ammo_magazine.stored_ammo.len >= src.ammo_magazine.max_ammo)
								to_chat(user, "<span class='warning'>[src] is full!</span>")
								break
							if (C.caliber == caliber)
								C.loc = src
								src.ammo_magazine.stored_ammo += C
								AM.stored_ammo -= C //should probably go inside an ammo_magazine proc, but I guess less proc calls this way...
								count++
						if (count)
							user.visible_message("[user] reloads [src].", "<span class='notice'>You load [count] round\s into \the [src].</span>")
							if (reload_sound) playsound(loc, reload_sound, 75, TRUE)
							cock_gun(user)
					else
						to_chat(user, "<span class='warning'>[src] has no magazine!</span>")
						return

				else
					if (loaded.len >= max_shells)
						to_chat(user, "<span class='warning'>[src] is full!</span>")
						return
					var/count = FALSE
					for (var/obj/item/ammo_casing/C in AM.stored_ammo)
						if (loaded.len >= max_shells)
							break
						if (C.caliber == caliber)
							C.loc = src
							loaded += C
							AM.stored_ammo -= C //should probably go inside an ammo_magazine proc, but I guess less proc calls this way...
							count++
					if (count)
						on_internal_casings_loaded()
						user.visible_message("[user] reloads [src].", "<span class='notice'>You load [count] round\s into \the [src].</span>")
						if (reload_sound) playsound(loc, reload_sound, 75, TRUE)
						cock_gun(user)
		AM.update_icon()

	else if (istype(A, /obj/item/ammo_casing))
		var/obj/item/ammo_casing/C = A
		if (!ammo_casing_fits(C, user))
			return

		if (box)
			if (!(C in box.stored_ammo)) // taken out during the wait
				return
			box.stored_ammo -= C
			box.update_icon()
		else
			user.remove_from_mob(C)
		C.loc = src
		loaded.Insert(1, C) //add to the head of the list
		on_internal_casings_loaded()
		user.visible_message("[user] inserts \a [C] into \the [src].", "<span class='notice'>You insert \a [C] into \the [src].</span>")
		if (bulletinsert_sound) playsound(loc, bulletinsert_sound, 75, TRUE)

	update_icon()

/// Returns TRUE when casing C can be loaded singly into the gun, telling user why when not.
/obj/item/weapon/gun/projectile/proc/ammo_casing_fits(obj/item/ammo_casing/C, mob/user)
	if (!(load_method & SINGLE_CASING))
		to_chat(user, "<span class='warning'>You can't load \the [src] with a single casing!</span>")
		return FALSE
	if (!ammo_caliber_matches(caliber, C.caliber, caliber_group, C.caliber_group))
		to_chat(user, "<span class='warning'>\The [C] is of the wrong caliber!</span>")
		return FALSE
	if (C.heap_count > 1)
		to_chat(user, "<span class='warning'>Take one casing from \the [C] first.</span>")
		return FALSE
	if (loaded.len >= max_shells)
		to_chat(user, "<span class='warning'>[src] is full.</span>")
		return FALSE
	return TRUE

// Loose balls or shot that a cartridge is made from, offered to the gun they fit.
/// Tells user to use gunpowder when they try loading loose projectile P into a gun that takes paper cartridges. Returns TRUE if hinted.
/obj/item/weapon/gun/projectile/proc/loose_projectile_hint(obj/item/stack/ammopart/P, mob/user)
	if (!P.resultpath || !ispath(P.resultpath, /obj/item/ammo_casing) || !(load_method & SINGLE_CASING))
		return FALSE
	var/obj/item/ammo_casing/R = P.resultpath
	if (initial(R.caliber) != caliber)
		return FALSE
	to_chat(user, SPAN_WARNING("\The [src] loads paper cartridges, not loose balls. Hold a container of gunpowder in your other hand and use \the [P] in your hand to make a cartridge, then load the cartridge."))
	return TRUE

//attempts to unload  If allow_dump is set to FALSE, the speedloader unloading method will be disabled
/// Unloads the magazine or the loaded rounds into the hands or onto the floor for user.
/obj/item/weapon/gun/projectile/proc/unload_ammo(mob/user, var/allow_dump=1)
	if (ammo_magazine)
		user.put_in_hands(ammo_magazine)

		if (unload_sound) playsound(loc, unload_sound, 75, TRUE)
		ammo_magazine.update_icon()
		ammo_magazine = null
	else if (loaded.len)
		//presumably, if it can be speed-loaded, it can be speed-unloaded.
		if (allow_dump && (load_method & SPEEDLOADER))
			var/count = FALSE
			var/turf/T = get_turf(user)
			if (T)
				for (var/obj/item/ammo_casing/C in loaded)
					C.loc = T
					count++
				loaded.Cut()
			if (count)
				user.visible_message("[user] unloads [src].", "<span class='notice'>You unload [count] round\s from [src].</span>")
				if (bulletinsert_sound) playsound(loc, bulletinsert_sound, 75, TRUE)
		else if (load_method & SINGLE_CASING)
			var/obj/item/ammo_casing/C = loaded[loaded.len]
			loaded.len--
			user.put_in_hands(C)
			user.visible_message("[user] removes \a [C] from [src].", "<span class='notice'>You remove \a [C] from [src].</span>")
			if (bulletinsert_sound) playsound(loc, bulletinsert_sound, 75, TRUE)
	else
		to_chat(user, "<span class='warning'>[src] is empty.</span>")
	update_icon()

/// Swaps the loaded magazine for A, for user. Returns FALSE, leaving the loaded one in, when A can't be swapped in this way.
/obj/item/weapon/gun/projectile/proc/tactical_reload(var/obj/item/A as obj, mob/user)
	if (gun_work_busy) return FALSE
	if(!can_tactical_reload)
		return FALSE
	var/obj/item/ammo_magazine/AM = A
	if(!istype(AM) || AM.mag_type != MAGAZINE || !takes_magazine(AM) || world.time < user.next_load)
		return FALSE
	if(AM.ammo_mag != ammo_mag && ammo_mag != "default")
		return FALSE
	if(ammo_magazine)
		unload_ammo(user)
	load_ammo(A, user)
	return TRUE

/obj/item/weapon/gun/projectile/attackby(var/obj/item/A as obj, mob/user)
	if (istype(A, /obj/item/weapon/gun_cleaning_kit))
		if (!service_firearm(user,A,null))
			to_chat(user,SPAN_WARNING("Unload first. A cleaning kit works only from 50% up to 80% condition; worse damage needs a firearm maintenance bench."))
		return
	if (is_tool(A, TOOL_KNIFE))
		file_serial(A,user)
		return
	..()
	if(launcher && (istype(A, /obj/item/weapon/grenade)))//load check it for it's type
		playsound(src, 'sound/weapons/guns/interact/launcher_insertgrenade.ogg', 50, 1)
		launcher.load(A, user)
	if (istype(A, /obj/item/stack/ammopart))
		loose_projectile_hint(A, user)
		return
	if (istype(A, /obj/item/ammo_magazine) || istype(A, /obj/item/ammo_casing))
		if (istype(A, /obj/item/ammo_magazine) && !magazine_type && !(good_mags && good_mags.len))
			var/obj/item/ammo_magazine/AM = A
			if (!(AM.is_box && (load_method & SINGLE_CASING)))
				return
		if(!tactical_reload(A, user))
			load_ammo(A, user)

/obj/item/weapon/gun/projectile/attack_self(mob/user as mob)
	if (firemodes.len > 1)
		..()
	else
		unload_ammo(user)
		update_icon()

/obj/item/weapon/gun/projectile/attack_hand(mob/user as mob)
	if(launcher && user.get_inactive_hand() == src && use_launcher)
		playsound(src, 'sound/weapons/guns/interact/launcher_openbarrel.ogg', 50, 1)
		launcher.unload(user)
	else if (user.get_inactive_hand() == src)
		unload_ammo(user, allow_dump=0)
		update_icon()
	else
		return ..()

/obj/item/weapon/gun/projectile/Fire(atom/target, mob/living/user, clickparams=null, pointblank=0, reflex=0, forceburst = -1, force = FALSE, accuracy_mod = 1)
	if(launcher && use_launcher)
		launcher.Fire(target, user, clickparams, pointblank, reflex)
		if(!launcher.grenades.len)
			// Switch back to the rifle automatically, keeping its fire mode (#6924).
			use_launcher = FALSE
			if (user)
				to_chat(user, "<span class='notice'>\The [launcher] is empty; you switch back to your gun.</span>")
			playsound(src, 'sound/weapons/guns/interact/launcher_empty.ogg', 50, 1)
	else
		..()

/// Verb that toggles the grenade launcher on and off.
/obj/item/weapon/gun/projectile/proc/set_gp()
	set name = "Toggle Grenade Launcher"
	set category = null
	set src in usr

	if(launcher)
		if(do_after(usr, 5, src))
			use_launcher = !use_launcher
			to_chat(usr, "<span class='notice'>You [use_launcher ? "prepare the [launcher.name]." : "switch back to your gun."]</span>")
			playsound(src, 'sound/weapons/guns/interact/launcher_select.ogg', 50, 1)

/obj/item/weapon/gun/projectile/AltClick()
	..()
	set_gp()

/obj/item/weapon/gun/projectile/afterattack(atom/A, mob/living/user)
	..()
	if (auto_eject && ammo_magazine && ammo_magazine.stored_ammo && !ammo_magazine.stored_ammo.len)
		ammo_magazine.loc = get_turf(loc)
		user.visible_message(
			"[ammo_magazine] falls out and clatters on the floor!",
			"<span class='notice'>[ammo_magazine] falls out and clatters on the floor!</span>"
			)
		if (auto_eject_sound)
			playsound(user, auto_eject_sound, 40, TRUE)
		ammo_magazine.update_icon()
		ammo_magazine = null
		update_icon() //make sure to do this after unsetting ammo_magazine

/obj/item/weapon/gun/projectile/examine(mob/user)
	..(user)
	if (ammo_magazine)
		to_chat(user, "<span class='notice'>It has \a [ammo_magazine] loaded.</span>")
	if (!magazine_based)
		to_chat(user, "<span class='notice'>[inexactAmmo()]</span>")
	if (!(istype(src, /obj/item/weapon/gun/projectile/bow)))
		if (serial == "")
			to_chat(user, "<span class='warning'><b>The serial number has been filed out.</b></span>")
		else
			to_chat(user, "<i>Serial no. <b>[serial]</b></i>")

/// Returns the total number of rounds in the gun, including magazine and chamber.
/obj/item/weapon/gun/projectile/proc/getAmmo()
	var/bullets = FALSE
	if (loaded)
		bullets += loaded.len
	if (ammo_magazine && ammo_magazine.stored_ammo)
		bullets += ammo_magazine.stored_ammo.len
	if (chambered)
		bullets += 1
	return bullets

/// Returns a vague description of how much ammo the gun has left, shown to the holder.
/obj/item/weapon/gun/projectile/proc/inexactAmmo()
	var/ammo = getAmmo()
	var/message

	var/mob/living/M = loc
	if (istype(M))
		if (M.l_hand == src || M.r_hand == src)//Gotta be holding it or this won't work.
			if (ammo >= 6)
				message = "It feels very heavy."
			if (ammo > 3 && ammo < 6)
				message = "It feels heavy."
			if (ammo <= 3 && ammo != FALSE)
				message = "It feels light."
			if (ammo == FALSE)
				message = "It feels empty."
	return message

/* Unneeded -- so far.
//in case the weapon has firemodes and can't unload using attack_hand()
/obj/item/weapon/gun/projectile/verb/unload_gun()
	set name = "Unload Ammo"
	set category = null
	set src in usr

	if (usr.stat || usr.restrained()) return

	unload_ammo(usr)
*/
