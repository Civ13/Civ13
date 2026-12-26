// To clarify:
// For use_to_pickup and allow_quick_gather functionality,
// see item/attackby() (/game/objects/items.dm)
// Do not remove this functionality without good reason, cough reagent_containers cough.
// -Sayu


/obj/item/weapon/storage
	needs_world_init = TRUE
	name = "storage"
	icon = 'icons/obj/storage.dmi'
	w_class = ITEM_SIZE_NORMAL
	var/list/can_hold = new/list() //List of objects which this item can store (if set, it can't store anything else)
	var/list/cant_hold = new/list() //List of objects which this item can't store (in effect only if can_hold isn't set)
	var/list/is_seeing = new/list() //List of mobs which are currently seeing the contents of this item's storage
	var/max_w_class = 3 //Max size of objects that this object can store (in effect only if can_hold isn't set)
	var/max_storage_space = 8 //The sum of the storage costs of all the items in this storage item.
	var/storage_slots = null //The number of storage slots in this container.

	var/obj/screen/storage/boxes = null // owned
	var/obj/screen/storage/storage_start = null // owned: storage UI
	var/obj/screen/storage/storage_continue = null // owned
	var/obj/screen/storage/storage_end = null // owned
	var/obj/screen/storage/stored_start = null // owned
	var/obj/screen/storage/stored_continue = null // owned
	var/obj/screen/storage/stored_end = null // owned
	var/obj/screen/close/closer = null // owned
	// Whole-tile shift of the storage window, set from the viewer's HUD layout.
	var/hud_shift_x = 0
	var/hud_shift_y = 0

	var/use_to_pickup	//Set this to make it possible to use this item in an inverse way, so you can have the item in your hand and click items on the floor to pick them up.
	var/display_contents_with_number	//Set this to make the storage item group contents of the same type and display them as a number.
	var/allow_quick_empty	//Set this variable to allow the object to have the 'empty' verb, which dumps all the contents on the floor.
	var/allow_quick_gather	//Set this variable to allow the object to have the 'toggle mode' verb, which quickly collects all items from a tile.
	var/collection_mode = TRUE;  //0 = pick one at a time, TRUE = pick all on tile
	var/use_sound = "rustle"	//sound played when used. null for no sound.
	var/base_icon = ""
	var/list/startswith
	var/food_keeping = 0 // decay step for food carried inside; 0 = ordinary carrying (food_carriers.dm)

// Storage screen objects and viewers are rebuilt per runtime.  Skipping these
// fields on import also preserves constructor-created controls from old saves.
/obj/item/weapon/storage/persistence_runtime_var(key)
	if (key in list("is_seeing", "boxes", "storage_start", "storage_continue", "storage_end", "stored_start", "stored_continue", "stored_end", "closer", "hud_shift_x", "hud_shift_y"))
		return TRUE
	return ..()

/obj/item/weapon/storage/verb/name_storage()
	set category = null
	set name = "Name"
	set desc = "Name this."

	set src in view(1)
	var/yn = player_input(usr, "Give this [src] a name?", null, null, "anything", list("Yes", "No"), FALSE)
	if (yn == "Yes")
		var/_name = player_input(usr, "What name?", null, null, "text", null, FALSE)
		if (length(_name) <= 0)
			return
		name = sanitize(_name, 20)
	return

/obj/item/weapon/storage/initialize()
	if(startswith)
		for(var/item_path in startswith)
			var/list/data = startswith[item_path]
			if(islist(data))
				var/qty = data[1]
				var/list/argsl = data.Copy()
				argsl[1] = src
				for(var/i in 1 to qty)
					new item_path(arglist(argsl))
			else
				for(var/i in 1 to (isnull(data)? 1 : data))
					new item_path(src)
		update_icon()

/obj/item/weapon/storage/Destroy()
	close_all()
	qdel(boxes)
	qdel(storage_start)
	qdel(storage_continue)
	qdel(storage_end)
	qdel(stored_start)
	qdel(stored_continue)
	qdel(stored_end)
	qdel(closer)
	..()

/obj/item/weapon/storage/MouseDrop(obj/over_object as obj)
	if (!canremove)
		return
	if (ground_unstocked && !ground_placing)
		ground_ensure_stocked()

	if ((ishuman(usr) || issmall(usr)) && !ismouse(usr)) //so monkeys can take off their backpacks -- Urist

		if (over_object == usr && Adjacent(usr)) // this must come before the screen objects only block
			open(usr)
			return

		if (!( istype(over_object, /obj/screen) ))
			return ..()

		// Drops onto hand, equipment and storage HUD slots move the storage between inventories.
		if (inventory_drag_transfer(over_object, usr))
			return

		//makes sure that the storage is equipped, so that we can't drag it into our hand from miles away.
		//there's got to be a better way of doing this.
		if (!(loc == usr) || (loc && loc.loc == usr))
			return

		if (( usr.restrained() ) || ( usr.stat ))
			return


		if ((loc == usr) && !(istype(over_object, /obj/screen)) && !usr.unEquip(src))
			return

		if (istype(over_object, /obj/screen/inventory/hand))
			if ( !usr.get_active_hand() )
				var/obj/screen/inventory/hand/H = over_object
				switch(H.slot_id)
					if (slot_r_hand)
						if (!usr.r_hand)
							usr.u_equip(src)
							usr.put_in_r_hand(src)
						else
							to_chat(usr, "<span class='notice'>Your right hand is already holding the [usr.r_hand].</span>")
					if (slot_l_hand)
						if (!usr.l_hand)
							usr.u_equip(src)
							usr.put_in_l_hand(src)
						else
							to_chat(usr, "<span class='notice'>Your left hand is already holding the [usr.l_hand].</span>")
			else
				to_chat(usr, "<span class='notice'>Your hand is too busy to grab the [src].</span>")

		add_fingerprint(usr)


/// Everything inside, including the contents of storage inside it.
/obj/item/weapon/storage/proc/return_inv()

	var/list/L = list(  )

	L += contents

	for (var/obj/item/weapon/storage/S in src)
		L += S.return_inv()
	return L

/// Whether the contents can be reached now. TRUE by default.
/obj/item/weapon/storage/proc/storage_contents_accessible()
	return TRUE

/// Shows user the storage's contents on their HUD.
/obj/item/weapon/storage/proc/show_to(mob/user as mob)
	if (!storage_contents_accessible())
		return
	if (!closer || !boxes || !storage_start)
		ensure_storage_controls()
	if (user.s_active != src)
		for (var/obj/item/I in src)
			if (I.on_found(user))
				return
	if (!user.client)
		if (discord_play_session(user)) // the page draws s_active itself (agent_discord_play.dm)
			user.s_active?.hide_from(user)
			user.s_active = src
			is_seeing |= user
		return
	if (user.s_active)
		user.s_active.hide_from(user)
	user.client.screen -= boxes
	user.client.screen -= storage_start
	user.client.screen -= storage_continue
	user.client.screen -= storage_end
	user.client.screen -= closer
	user.client.screen -= contents
	if (closer)
		closer.icon = user.client.prefs.UI_file
		user.client.screen += closer
	user.client.screen += contents
	if (storage_slots)
		boxes.icon = user.client.prefs.UI_file
		user.client.screen += boxes
	else
		storage_start.icon = user.client.prefs.UI_file
		storage_end.icon = user.client.prefs.UI_file
		storage_continue.icon = user.client.prefs.UI_file
		user.client.screen += storage_start
		user.client.screen += storage_continue
		user.client.screen += storage_end
	user.s_active = src
	is_seeing |= user
	storage_strip_apply(user, src)
	return

/// Hides the storage's contents from user's HUD.
/obj/item/weapon/storage/proc/hide_from(mob/user as mob)
	if (!user)
		return
	if (user.client)
		user.client.screen -= boxes
		user.client.screen -= storage_start
		user.client.screen -= storage_continue
		user.client.screen -= storage_end
		user.client.screen -= closer
		user.client.screen -= contents
	storage_strip_closed(user, src)
	if (user.s_active == src)
		user.s_active = null
	is_seeing -= user

/// Opens the storage for user, in a window or on the HUD.
/obj/item/weapon/storage/proc/open(mob/user as mob)
	if (!storage_contents_accessible())
		return
	if (ground_stock)
		ground_open()
	if (storage_window_open(user, src))
		return
	if (ishuman(user))
		storage_strip_hint(user)
	if (use_sound)
		playsound(loc, use_sound, 50, TRUE, -5)

	var/rebuilt_controls = ensure_storage_controls()
	orient2hud(user)
	if (rebuilt_controls)
		// Reattach the repaired controls only to viewers still viewing this storage.
		var/list/viewers = is_seeing.Copy()
		for (var/mob/M in viewers)
			if (window_viewer(M) && M.s_active == src)
				show_to(M)
			else
				is_seeing -= M
	if (user.s_active)
		user.s_active.close(user)
	show_to(user)

/// Closes the storage for user.
/obj/item/weapon/storage/proc/close(mob/user as mob)
	hide_from(user)
	return

/// Closes the storage for everyone looking in. Returns TRUE if anyone was.
/obj/item/weapon/storage/proc/close_all()
	for (var/mob/M in can_see_contents())
		close(M)
		. = TRUE

/// Mobs that have this storage open now.
/obj/item/weapon/storage/proc/can_see_contents()
	var/list/cansee = list()
	for (var/mob/M in is_seeing)
		if (M.s_active == src && window_viewer(M))
			cansee |= M
		else
			is_seeing -= M
	return cansee

//This proc draws out the inventory and places the items on it. tx and ty are the upper left tile and mx, my are the bottm right.
//The numbers are calculated from the bottom-left The bottom-left slot being TRUE,1.
/// Lays out the HUD boxes for contents in a grid from tx, ty to mx, my.
/obj/item/weapon/storage/proc/orient_objs(tx, ty, mx, my)
	tx += hud_shift_x
	mx += hud_shift_x
	ty += hud_shift_y
	my += hud_shift_y
	var/cx = tx
	var/cy = ty
	boxes.screen_loc = "[tx],[ty] to [mx],[my]"
	for (var/obj/O in contents)
		if (istype(O, /obj/false_bottom))
			continue
		O.screen_loc = "[cx],[cy]"
		O.layer = 20
		O.plane = HUD_PLANE
		cx++
		if (cx > mx)
			cx = tx
			cy--
	closer.screen_loc = "[mx+1],[my]"
	return

//This proc draws out the inventory and places the items on it. It uses the standard position.
/// Lays out slot-based storage of rows by cols on the HUD.
/obj/item/weapon/storage/proc/slot_orient_objs(var/rows, var/cols, var/list/obj/item/display_contents, Xcord=4, Ycord=2)
	Xcord += hud_shift_x
	Ycord += hud_shift_y
	var/cx = Xcord
	var/cy = Ycord+rows
	if (boxes)
		boxes.screen_loc = "[Xcord]:16,[Ycord]:16 to [Xcord+cols]:16,[Ycord+rows]:16"

	if (display_contents_with_number)
		for (var/datum/numbered_display/ND in display_contents)
			ND.sample_object.screen_loc = "[cx]:16,[cy]:16"
			ND.sample_object.maptext = "<font color='white'>[(ND.number > 1)? "[ND.number]" : ""]</font>"
			ND.sample_object.layer = 20
			ND.sample_object.plane = HUD_PLANE
			cx++
			if (cx > (Xcord+cols))
				cx = Xcord
				cy--
	else
		for (var/obj/O in contents)
			if (istype(O, /obj/false_bottom))
				continue
			O.screen_loc = "[cx]:16,[cy]:16"
			O.maptext = ""
			O.layer = 20
			O.plane = HUD_PLANE
			cx++
			if (cx > (Xcord+cols))
				cx = Xcord
				cy--
	closer.screen_loc = "[Xcord+cols+1]:16,[Ycord]:16"
	return

/// Lays out space-based storage on the HUD as a bar sized by item cost.
/obj/item/weapon/storage/proc/space_orient_objs(var/list/obj/item/display_contents,var/Xcord = 4,var/Ycord = 2)
	Xcord += hud_shift_x
	Ycord += hud_shift_y

	var/baseline_max_storage_space = 16 //should be equal to default backpack capacity
	var/storage_cap_width = 2 //length of sprite for start and end of the box representing total storage space
	var/stored_cap_width = 4 //length of sprite for start and end of the box representing the stored item
	var/storage_width = min( round( 224 * max_storage_space/baseline_max_storage_space ,1) ,284) //length of sprite for the box representing total storage space

	storage_start.overlays.Cut()

	var/matrix/M = matrix()
	M.Scale((storage_width-storage_cap_width*2+3)/32,1)
	storage_continue.transform = M

	storage_start.screen_loc = "[Xcord]:16,[Ycord]:16"
	storage_continue.screen_loc = "[Xcord]:[storage_cap_width+(storage_width-storage_cap_width*2)/2+2],[Ycord]:16"
	storage_end.screen_loc = "[Xcord]:[19+storage_width-storage_cap_width],[Ycord]:16"

	var/startpoint = FALSE
	var/endpoint = TRUE

	for (var/obj/item/O in contents)
		startpoint = endpoint + 1
		endpoint += storage_width * O.get_storage_cost()/max_storage_space

		var/matrix/M_start = matrix()
		var/matrix/M_continue = matrix()
		var/matrix/M_end = matrix()

		M_start.Translate(startpoint,0)
		M_continue.Scale((endpoint-startpoint-stored_cap_width*2)/32,1)
		M_continue.Translate(startpoint+stored_cap_width+(endpoint-startpoint-stored_cap_width*2)/2 - 16,0)
		M_end.Translate(endpoint-stored_cap_width,0)
		stored_start.transform = M_start
		stored_continue.transform = M_continue
		stored_end.transform = M_end
		storage_start.overlays += stored_start
		storage_start.overlays += stored_continue
		storage_start.overlays += stored_end

		O.screen_loc = "[Xcord]:[round((startpoint+endpoint)/2)+2],[Ycord]:16"
		O.maptext = ""
		O.layer = 20
		O.plane = HUD_PLANE

	closer.screen_loc = "[Xcord]:[storage_width+19],[Ycord]:16"
	return

/datum/numbered_display
	var/obj/item/sample_object
	var/number

	New(obj/item/sample as obj)
		if (!istype(sample))
			qdel(src)
		sample_object = sample
		number = TRUE

//This proc determines the size of the inventory to be displayed. Please touch it only if you know what you're doing.
/// Arranges the storage's HUD for user.
/obj/item/weapon/storage/proc/orient2hud(mob/user as mob)
	if (!closer)
		return

	var/adjusted_contents = shown_contents_count()

	var/Xcor = 4
	var/Ycor = 2
	var/ColCountDatum = 7
	var/Xslot = 6
	var/Yslot = 2

	if (user)
		var/datum/hud/HUDdatum = global.HUDdatums[user.defaultHUD]
		if (HUDdatum)
			Xcor = HUDdatum.ConteinerData["Xspace"]
			Ycor = HUDdatum.ConteinerData["Yspace"]
			ColCountDatum = HUDdatum.ConteinerData["ColCount"]
			Xslot = HUDdatum.ConteinerData["Xslot"]
			Yslot = HUDdatum.ConteinerData["Yslot"]

	//Numbered contents display
	var/list/datum/numbered_display/numbered_contents
	if (display_contents_with_number)
		numbered_contents = list()
		adjusted_contents = FALSE
		for (var/obj/item/I in contents)
			var/found = FALSE
			for (var/datum/numbered_display/ND in numbered_contents)
				if (ND.sample_object.type == I.type)
					ND.number++
					found = TRUE
					break
			if (!found)
				adjusted_contents++
				numbered_contents.Add( new/datum/numbered_display(I) )

	if (storage_slots == null)
		var/storage_width = min(round(224 * max_storage_space / 16, 1), 284)
		hud_place_window(user, Xcor, Ycor, storage_width + 51, 32)
		space_orient_objs(numbered_contents,Xcor,Ycor)
	else
		var/row_num = FALSE
		var/col_count = min(ColCountDatum,storage_slots) -1
		if (adjusted_contents > ColCountDatum)
			row_num = round((adjusted_contents-1) / ColCountDatum) // ColCountDatum is the maximum allowed width.
		hud_place_window(user, Xslot, Yslot, (col_count + 2) * 32, (row_num + 1) * 32)
		slot_orient_objs(row_num, col_count, numbered_contents,Xslot,Yslot)
	return

// Moves the window to suit the viewer's HUD layout (scale and a dragged spot).
// Without a viewer the last viewer's placement stays.
/// Shifts the storage HUD so a w by h window at tile_x, tile_y stays on user's screen.
/obj/item/weapon/storage/proc/hud_place_window(mob/user, tile_x, tile_y, w, h)
	if (!ismob(user) || !user.client)
		return
	var/list/D = user.hud_storage_shift((tile_x - 1) * 32 + 16, (tile_y - 1) * 32 + 16, w, h)
	hud_shift_x = D[1]
	hud_shift_y = D[2]

//This proc return TRUE if the item can be picked up and FALSE if it can't.
//Set the stop_messages to stop it from printing messages
/// Whether W can be put in, telling usr why not unless stop_messages.
/obj/item/weapon/storage/proc/can_be_inserted(obj/item/W as obj, stop_messages = FALSE)
	if (!storage_contents_accessible())
		return FALSE
	if (W?.extraction_surface_source) return FALSE
	if (!istype(W)) return //Not an item

	if (usr && usr.isEquipped(W) && !usr.canUnEquip(W))
		return FALSE

	if (loc == W)
		return FALSE //Means the item is already in the storage item

	// A stack that tops up stacks already inside needs no room of its own.
	if (storage_stack_fits(src, W, usr))
		return TRUE

	if (storage_slots != null && shown_contents_count() >= storage_slots)
		if (!stop_messages)
			to_chat(usr, "<span class='notice'>[src] is full, make some space.</span>")
		return FALSE //Storage item is full

	if (W.anchored)
		return FALSE

	if (can_hold.len)
		if (!is_type_in_list(W, can_hold))
			if (!stop_messages)
				to_chat(usr, "<span class='notice'>[src] cannot hold \the [W].</span>")
			return FALSE
		var/max_instances = can_hold[W.type]
		if (max_instances && instances_of_type_in_list(W, contents) >= max_instances)
			if (!stop_messages)
				to_chat(usr, "<span class='notice'>[src] has no more space specifically for \the [W].</span>")
			return FALSE

	if (cant_hold.len && is_type_in_list(W, cant_hold))
		if (!stop_messages)
			to_chat(usr, "<span class='notice'>[src] cannot hold [W].</span>")
		return FALSE

	if (max_w_class != null && W.w_class > max_w_class)
		if (!stop_messages)
			to_chat(usr, "<span class='notice'>[W] is too long for this [src].</span>")
		return FALSE

	var/total_storage_space = W.get_storage_cost()
	for (var/obj/item/I in contents)
		total_storage_space += I.get_storage_cost() //Adds up the combined w_classes which will be in the storage item if the item is added to it.

	if (total_storage_space > max_storage_space)
		if (!stop_messages)
			to_chat(usr, "<span class='notice'>[src] is too full, make some space.</span>")
		return FALSE

	if (W.w_class >= w_class && (istype(W, /obj/item/weapon/storage)))
		if (!stop_messages)
			to_chat(usr, "<span class='notice'>[src] cannot hold [W] as it's a storage item of the same size.</span>")
		return FALSE //To prevent the stacking of same sized storage items.

	return TRUE

//This proc handles items being inserted. It does not perform any checks of whether an item can or can't be inserted. That's done by can_be_inserted()
//The stop_warning parameter will stop the insertion message from being displayed. It is intended for cases where you are inserting multiple items at once,
//such as when picking up all the items on a tile with one click.
/// Puts W in (merging stacks), with messages unless prevent_warning. Returns TRUE when stored.
/obj/item/weapon/storage/proc/handle_item_insertion(obj/item/W as obj, prevent_warning = FALSE)
	if (!istype(W)) return FALSE
	if (W.extraction_surface_source) return FALSE
	if (!persistence_movement_allowed(W, src)) return FALSE
	if (merge_stack_in(W, usr, prevent_warning)) return TRUE
	if (QDELETED(W)) return FALSE
	if (usr)
		usr.remove_from_mob(W)
		usr.update_icons()	//update our overlays
	if (!W.persistence_set_loc(src)) return FALSE
	storage_note_inserted(W, usr)
	W.on_enter_storage(src)
	if (usr)
		if (usr.client && usr.s_active != src)
			usr.client.screen -= W
		W.dropped(usr)
		add_fingerprint(usr)

		if (!prevent_warning)
			for (var/mob/M in viewers(usr, null))
				if (M == usr)
					to_chat(usr, "<span class='notice'>You put \the [W] into [src].</span>")
				else if (M in range(1)) //If someone is standing close enough, they can tell what it is...
					M.show_message("<span class='notice'>\The [usr] puts [W] into [src].</span>")
				else if (W && W.w_class >= 3) //Otherwise they can only see large or normal items from a distance...
					M.show_message("<span class='notice'>\The [usr] puts [W] into [src].</span>")
		// Only packs drawn with a bedroll strapped on have a "[base_icon]1"
		// state; any other pack would turn invisible on the HUD.
		if (istype(W, /obj/item/weapon/bedroll) && istype(src,/obj/item/weapon/storage/backpack) && base_icon && icon_has_state(icon, "[base_icon]1"))
			icon_state = "[base_icon]1"
/*		if ((istype(W, /obj/item/weapon/bedroll) && istype(W, /obj/item/weapon/reagent_containers/glass/small_pot/hangou)) && istype(src,/obj/item/weapon/storage/backpack/ww2/jap))
			icon_state = "[base_icon]2"
		if ((istype(W, /obj/item/weapon/bedroll) && istype(W, /obj/item/weapon/reagent_containers/glass/small_pot/hangou) && istype(W, /obj/item/weapon/material/shovel/trench)) && istype(src,/obj/item/weapon/storage/backpack/ww2/jap))
			icon_state = "[base_icon]3"
		if ((istype(W, /obj/item/weapon/bedroll) && istype(W, /obj/item/weapon/reagent_containers/glass/small_pot/hangou) && istype(W, /obj/item/weapon/material/shovel/trench) && (istype(W, /obj/item/clothing/suit/storage/coat/ww2/japcoat) || istype(W, /obj/item/clothing/suit/storage/coat/ww2/japcoat_rain))) && istype(src,/obj/item/weapon/storage/backpack/ww2/jap))
			icon_state = "[base_icon]4"
		if ((istype(W, /obj/item/weapon/bedroll) && istype(W, /obj/item/weapon/reagent_containers/glass/small_pot/hangou) && istype(W, /obj/item/weapon/material/shovel/trench) && istype(W, /obj/item/clothing/head/helmet/ww2/japhelm) && (istype(W, /obj/item/clothing/suit/storage/coat/ww2/japcoat) || istype(W, /obj/item/clothing/suit/storage/coat/ww2/japcoat_rain))) && istype(src,/obj/item/weapon/storage/backpack/ww2/jap))
			icon_state = "[base_icon]5" */
		orient2hud(usr)
		if (usr.s_active)
			usr.s_active.show_to(usr)
	update_icon()
	return TRUE

//Call this proc to handle the removal of an item from the storage item. The item will be moved to the atom sent as new_target
/// Takes W out to new_location (default the storage's turf). Returns TRUE when removed.
/obj/item/weapon/storage/proc/remove_from_storage(obj/item/W as obj, atom/new_location)
	if (!istype(W)) return FALSE
	if (W?.extraction_surface_source) return FALSE
	if (!persistence_movement_allowed(W, new_location ? new_location : get_turf(src))) return FALSE


	for (var/mob/M in range(1, loc))
		if (M.s_active == src)
			if (M.client)
				M.client.screen -= W

	if (new_location)
		if (ismob(loc))
			W.dropped(usr)
		if (ismob(new_location))
			W.layer = 20
			W.plane = GAME_PLANE
		else
			W.layer = initial(W.layer)
			W.plane = GAME_PLANE
		if (!W.persistence_set_loc(new_location)) return FALSE
	else
		if (!W.persistence_set_loc(get_turf(src))) return FALSE

	if (istype(W, /obj/item/weapon/bedroll) && base_icon && icon_state == "[base_icon]1")
		icon_state = "[base_icon]"
	if (usr)
		orient2hud(usr)
		if (usr.s_active)
			usr.s_active.show_to(usr)
	if (W.maptext)
		W.maptext = ""
	W.on_exit_storage(src)
	update_icon()
	return TRUE

//This proc is called when you want to place an item into the storage item.
/obj/item/weapon/storage/attackby(obj/item/W as obj, mob/user as mob)
	if (ground_unstocked && !ground_placing)
		ground_ensure_stocked()
	if (medical_manifest_click(W, user, src)) // supply_manifests.dm
		return TRUE
	..()

	if (!can_be_inserted(W, TRUE))
		// No room for the whole stack: still top up the stacks inside.
		if (stack_merge_room(W, user) > 0)
			merge_stack_in(W, user)
			return TRUE
		can_be_inserted(W) // says why
		return

	if (istype(W, /obj/item/weapon/tray))
		var/obj/item/weapon/tray/T = W
		if (T.calc_carry() > 0)
			if (prob(85))
				to_chat(user, "<span class='warning'>The tray won't fit in [src].</span>")
				return
			else
				W.loc = user.loc
				if ((user.client && user.s_active != src))
					user.client.screen -= W
				W.dropped(user)
				to_chat(user, "<span class='warning'>God damnit!</span>")

	W.add_fingerprint(user)
	return handle_item_insertion(W)
/*
/obj/item/weapon/storage/dropped(mob/user as mob)
	return ..()*/

/obj/item/weapon/storage/attack_hand(mob/user as mob)
	if (ground_unstocked)
		ground_ensure_stocked()
	if (ishuman(user))
		var/mob/living/human/H = user
		if (H.l_store == src && !H.get_active_hand())	//Prevents opening if it's in a pocket.
			H.put_in_hands(src)
			H.l_store = null
			return
		if (H.r_store == src && !H.get_active_hand())
			H.put_in_hands(src)
			H.r_store = null
			return

	if (loc == user)
		open(user)
	else
		..()
		for (var/mob/M in range(1))
			if (M.s_active == src)
				close(M)
	add_fingerprint(user)
	return

/obj/item/weapon/storage/verb/toggle_gathering_mode()
	set name = "Switch Gathering Method"
	set category = null

	collection_mode = !collection_mode
	switch (collection_mode)
		if (1)
			to_chat(usr, "[src] now picks up all items in a tile at once.")
		if (0)
			to_chat(usr, "[src] now picks up one item at a time.")


/obj/item/weapon/storage/verb/quick_empty()
	set name = "Empty Contents"
	set category = null
	if (!storage_contents_accessible())
		return
	if (ground_unstocked)
		ground_ensure_stocked()

	if ((!ishuman(usr) && (loc != usr)) || usr.stat || usr.restrained())
		return

	var/turf/T = get_turf(src)
	hide_from(usr)
	for (var/obj/item/I in contents)
		remove_from_storage(I, T)

// Rebuild only missing transient controls. Existing references may be shared by viewers.
/// Creates the storage's HUD screen objects if missing.
/obj/item/weapon/storage/proc/ensure_storage_controls()
	var/changed = FALSE
	if (!is_seeing)
		is_seeing = list()
		changed = TRUE
	if (!boxes)
		boxes = new /obj/screen/storage(  )
		boxes.name = "storage"
		boxes.master = src
		boxes.icon_state = "block"
		boxes.screen_loc = "7,7 to 10,8"
		boxes.layer = 19
		changed = TRUE
	if (!storage_start)
		storage_start = new /obj/screen/storage(  )
		storage_start.name = "storage"
		storage_start.master = src
		storage_start.icon_state = "storage_start"
		storage_start.screen_loc = "7,7 to 10,8"
		storage_start.layer = 19
		changed = TRUE
	if (!storage_continue)
		storage_continue = new /obj/screen/storage(  )
		storage_continue.name = "storage"
		storage_continue.master = src
		storage_continue.icon_state = "storage_continue"
		storage_continue.screen_loc = "7,7 to 10,8"
		storage_continue.layer = 19
		changed = TRUE
	if (!storage_end)
		storage_end = new /obj/screen/storage(  )
		storage_end.name = "storage"
		storage_end.master = src
		storage_end.icon_state = "storage_end"
		storage_end.screen_loc = "7,7 to 10,8"
		storage_end.layer = 19
		changed = TRUE
	if (!stored_start)
		stored_start = new /obj //we just need these to hold the icon
		stored_start.icon_state = "stored_start"
		stored_start.layer = 19
		changed = TRUE
	if (!stored_continue)
		stored_continue = new /obj
		stored_continue.icon_state = "stored_continue"
		stored_continue.layer = 19
		changed = TRUE
	if (!stored_end)
		stored_end = new /obj
		stored_end.icon_state = "stored_end"
		stored_end.layer = 19
		changed = TRUE
	if (!closer)
		closer = new /obj/screen/close(  )
		closer.master = src
		closer.icon_state = "x"
		closer.layer = 20
		changed = TRUE
	return changed

/obj/item/weapon/storage/New()
	..()
	if (allow_quick_empty)
		verbs += /obj/item/weapon/storage/verb/quick_empty
	else
		verbs -= /obj/item/weapon/storage/verb/quick_empty

	if (allow_quick_gather)
		verbs += /obj/item/weapon/storage/verb/toggle_gathering_mode
	else
		verbs -= /obj/item/weapon/storage/verb/toggle_gathering_mode

	spawn(5)
		var/total_storage_space = FALSE
		for (var/obj/item/I in contents)
			total_storage_space += I.get_storage_cost()
		max_storage_space = max(total_storage_space,max_storage_space) //prevents spawned containers from being too small for their contents

	if (!ground_placing)
		ensure_storage_controls()
		orient2hud()

/obj/item/weapon/storage/Move()
	if (ground_unstocked && !ground_placing)
		ground_ensure_stocked()
	return ..()

/obj/item/weapon/storage/forceMove(atom/destination)
	if (ground_unstocked && !ground_placing)
		ground_ensure_stocked()
	return ..()

/obj/item/weapon/storage/emp_act(severity)
	if (!istype(loc, /mob/living))
		for (var/obj/O in contents)
			O.emp_act(severity)
	..()

/obj/item/weapon/storage/attack_self(mob/user as mob)
	//Clicking on itself will empty it, if it has the verb to do that.
	if (user.get_active_hand() == src)
		if (/obj/item/weapon/storage/verb/quick_empty in verbs)
			quick_empty()
			return TRUE

/// Shrinks the storage to hold exactly what is in it now.
/obj/item/weapon/storage/proc/make_exact_fit()
	storage_slots = contents.len

	can_hold.Cut()
	max_w_class = FALSE
	max_storage_space = FALSE
	for (var/obj/item/I in src)
		can_hold[I.type]++
		max_w_class = max(I.w_class, max_w_class)
		max_storage_space += I.get_storage_cost()

//Returns the storage depth of an atom. This is the number of storage items the atom is contained in before reaching toplevel (the area).
//Returns -1 if the atom was not found on container.
/// Returns how many containers deep this atom is inside container, or -1 if it is not inside it.
/atom/proc/storage_depth(atom/container)
	var/depth = FALSE
	var/atom/cur_atom = src

	while (cur_atom && !(cur_atom in container.contents))
		if (isarea(cur_atom))
			return -1
		if (istype(cur_atom.loc, /obj/item/weapon/storage))
			depth++
		cur_atom = cur_atom.loc

	if (!cur_atom)
		return -1	//inside something with a null loc.

	return depth

//Like storage depth, but returns the depth to the nearest turf
//Returns -1 if no top level turf (a loc was null somewhere, or a non-turf atom's loc was an area somehow).
/// Returns how many containers deep this atom is below a turf, or -1 if it is not on one.
/atom/proc/storage_depth_turf()
	var/depth = FALSE
	var/atom/cur_atom = src

	while (cur_atom && !isturf(cur_atom))
		if (isarea(cur_atom))
			return -1
		if (istype(cur_atom.loc, /obj/item/weapon/storage))
			depth++
		cur_atom = cur_atom.loc

	if (!cur_atom)
		return -1	//inside something with a null loc.

	return depth

/// Storage space the item takes, from storage_cost or its size.
/obj/item/proc/get_storage_cost()
	if (storage_cost)
		return storage_cost
	else
		if (w_class == ITEM_SIZE_TINY)
			return TRUE
		if (w_class == ITEM_SIZE_SMALL)
			return 2
		if (w_class == ITEM_SIZE_NORMAL)
			return 4
		if (w_class == ITEM_SIZE_LARGE)
			return 8
		if (w_class == ITEM_SIZE_HUGE)
			return 16
		else
			return 1000

		//return 2**(w_class-1) //1,2,4,8,16,...

// Repairs packs saved with a sprite state their icon lacks (a bedroll once
// switched any pack to "[base_icon]1"), which drew nothing on the HUD.
/obj/item/weapon/storage/after_load()
	..()
	if (icon && icon_state && !icon_has_state(icon, icon_state))
		settle_icon_state()
